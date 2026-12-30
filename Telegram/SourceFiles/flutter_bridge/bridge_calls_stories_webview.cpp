#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"

#include "api/api_stories.h"
#include "calls/calls_emoji_fingerprint.h"
#include "media/media_video_encode.h"
#include "webrtc/webrtc_video_track.h"

#include <tgcalls/desktop_capturer/DesktopCaptureSourceManager.h>

#include <cstring>

namespace FlutterBridge::detail {
namespace {

bool IsVideoStoryPath(const QString &path) {
	const QString ext = QFileInfo(path).suffix().toLower();
	return ext == u"mp4"_q
		|| ext == u"mov"_q
		|| ext == u"mkv"_q
		|| ext == u"webm"_q
		|| ext == u"avi"_q
		|| ext == u"m4v"_q;
}

Api::UserPrivacy::Rule ParseStoryPrivacy(const QString &raw) {
	using Option = Api::UserPrivacy::Option;
	Api::UserPrivacy::Rule rule;
	if (raw == u"contacts"_q) {
		rule.option = Option::Contacts;
	} else if (raw == u"close_friends"_q) {
		rule.option = Option::CloseFriends;
	} else if (raw == u"nobody"_q) {
		rule.option = Option::Nobody;
	} else {
		rule.option = Option::Everyone;
	}
	return rule;
}

QString FirstAvailableScreenSourceId() {
	using Type = tgcalls::DesktopCaptureType;
	auto screensManager = tgcalls::DesktopCaptureSourceManager(Type::Screen);
	for (const auto &source : screensManager.sources()) {
		if (!source.deviceIdKey().empty()) {
			return QString::fromStdString(source.deviceIdKey());
		}
	}
	auto windowsManager = tgcalls::DesktopCaptureSourceManager(Type::Window);
	for (const auto &source : windowsManager.sources()) {
		if (!source.deviceIdKey().empty()) {
			return QString::fromStdString(source.deviceIdKey());
		}
	}
	return {};
}

} // namespace

void CoreBridgeController::StartCall(int64_t peerIdRaw, bool video) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	if (auto *user = peer->asUser()) {
		if (user->callsStatus() == UserData::CallsStatus::Private) {
			QJsonObject err;
			err[u"ok"_q] = false;
			err[u"action"_q] = u"start_call"_q;
			err[u"error"_q] = u"This user restricts incoming calls"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(err));
			return;
		}
		Core::App().calls().startOutgoingCall(user, {
			.video = video,
			.isConfirmed = true,
		});
	}
}

void CoreBridgeController::CallAction(const std::string &actionUtf8) {
	auto *call = Core::App().calls().currentCall();
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("call_state", ToUtf8Json(off));
		return;
	}
	if (actionUtf8 == "answer") {
		call->answer();
	} else if (actionUtf8 == "hangup") {
		call->hangup();
	} else if (actionUtf8 == "mute") {
		call->setMuted(true);
	} else if (actionUtf8 == "unmute") {
		call->setMuted(false);
	} else if (actionUtf8 == "toggle_mute") {
		call->setMuted(!call->muted());
	}
}

void CoreBridgeController::BindActiveCall(Calls::Call *call) {
	_callLifetime.destroy();
	_callVideoLifetime.destroy();
	_callInLastFrameMs = 0;
	_callOutLastFrameMs = 0;
	_callSignalBars = Calls::Call::kSignalBarStarting;
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("call_state", ToUtf8Json(off));
		return;
	}
	rpl::combine(
		call->stateValue(),
		call->mutedValue(),
		call->remoteVideoStateValue(),
		call->signalBarCountValue(),
		call->videoOutgoing()->stateValue()
	) | rpl::on_next([this, call](
			Calls::Call::State st,
			bool muted,
			Webrtc::VideoState,
			int signalBars,
			Webrtc::VideoState) {
		_callSignalBars = signalBars;
		EmitCallState(call, st, muted);
	}, _callLifetime);

	const auto incoming = call->videoIncoming();
	incoming->renderNextFrame(
	) | rpl::on_next([this, incoming] {
		EmitCallVideoFrame(incoming, "frame:call:in", _callInLastFrameMs);
	}, _callVideoLifetime);

	const auto outgoing = call->videoOutgoing();
	outgoing->renderNextFrame(
	) | rpl::on_next([this, outgoing] {
		EmitCallVideoFrame(outgoing, "frame:call:out", _callOutLastFrameMs);
	}, _callVideoLifetime);
}

void CoreBridgeController::EmitCallVideoFrame(
		not_null<Webrtc::VideoTrack*> track,
		const std::string &channelKey,
		int64_t &lastEmitMs) {
	const QSize sz = track->frameSize();
	if (sz.isEmpty() || !FlutterBridge::IsHostWindowActive()) {
		track->markFrameShown();
		return;
	}
	const int64_t nowMs = SteadyNowUs() / 1000;
	if (lastEmitMs != 0 && (nowMs - lastEmitMs) < 33) {
		track->markFrameShown();
		return;
	}
	lastEmitMs = nowMs;
	const int maxDim = (channelKey == "frame:call:out") ? 480 : 1280;
	const QSize target = (sz.width() > maxDim || sz.height() > maxDim)
		? sz.scaled(maxDim, maxDim, Qt::KeepAspectRatio)
		: sz;
	QImage img = track->frame(Webrtc::FrameRequest{
		.resize = target,
		.outer = target,
	});
	track->markFrameShown();
	if (!img.isNull()) {
		EmitRgbaFrameUnified(channelKey, std::move(img), maxDim, true);
	}
}

void CoreBridgeController::EmitCallState(
		not_null<Calls::Call*> call,
		Calls::Call::State st,
		bool muted) {
	const auto user = call->user();
	const bool isEnded = (st == Calls::Call::State::Ended
		|| st == Calls::Call::State::EndedByOtherDevice
		|| st == Calls::Call::State::Failed
		|| st == Calls::Call::State::FailedHangingUp);
	QString stateStr = u"connecting"_q;
	switch (st) {
	case Calls::Call::State::Starting:
	case Calls::Call::State::WaitingInit:
	case Calls::Call::State::WaitingInitAck:
	case Calls::Call::State::Requesting:
		stateStr = u"calling"_q;
		break;
	case Calls::Call::State::WaitingIncoming:
		stateStr = u"incoming"_q;
		break;
	case Calls::Call::State::Waiting:
	case Calls::Call::State::Ringing:
		stateStr = u"ringing"_q;
		break;
	case Calls::Call::State::ExchangingKeys:
		stateStr = u"exchanging_keys"_q;
		break;
	case Calls::Call::State::Established:
		stateStr = u"active"_q;
		break;
	case Calls::Call::State::Busy:
		stateStr = u"busy"_q;
		break;
	case Calls::Call::State::HangingUp:
	case Calls::Call::State::MigrationHangingUp:
		stateStr = u"ending"_q;
		break;
	default:
		stateStr = isEnded ? u"ended"_q : u"connecting"_q;
		break;
	}

	QJsonArray fpArr;
	if (call->isKeyShaForFingerprintReady()) {
		const auto emojis = Calls::ComputeEmojiFingerprint(call);
		for (const auto emoji : emojis) {
			if (emoji) {
				fpArr.append(emoji->text());
			}
		}
	}

	const auto &settings = Core::App().settings();
	QJsonObject out;
	out[u"active"_q] = !isEnded;
	out[u"peerId"_q] = QString::number(user->id.value);
	out[u"peerName"_q] = user->name();
	out[u"colorIndex"_q] = static_cast<int>(user->colorIndex());
	out[u"initials"_q] = PeerInitials(user->name());
	out[u"state"_q] = stateStr;
	out[u"muted"_q] = muted;
	out[u"isIncoming"_q] = (call->type() == Calls::Call::Type::Incoming);
	out[u"isVideo"_q] = call->isSharingVideo()
		|| call->remoteVideoState() != Webrtc::VideoState::Inactive;
	out[u"cameraSharing"_q] = call->isSharingCamera();
	out[u"screenSharing"_q] = call->isSharingScreen();
	out[u"remoteVideoActive"_q] =
		(call->remoteVideoState() == Webrtc::VideoState::Active);
	out[u"playbackVolume"_q] = call->playbackVolume();
	out[u"durationMs"_q] = static_cast<qint64>(call->getDurationMs());
	out[u"emojiFingerprint"_q] = fpArr;
	out[u"signalBars"_q] = _callSignalBars;
	out[u"noiseSuppression"_q] = settings.groupCallNoiseSuppression();
	out[u"audioDucking"_q] = settings.callAudioDuckingEnabled();
	PostJsonEvent("call_state", ToUtf8Json(out));
}

void CoreBridgeController::LoadScreenSources() {
	using Type = tgcalls::DesktopCaptureType;
	auto screensManager = tgcalls::DesktopCaptureSourceManager(Type::Screen);
	auto windowsManager = tgcalls::DesktopCaptureSourceManager(Type::Window);
	QJsonArray arr;
	int screenIndex = 0;
	int windowIndex = 0;
	const auto append = [&](const tgcalls::DesktopCaptureSource &source) {
		QJsonObject o;
		o[u"id"_q] = QString::fromStdString(source.deviceIdKey());
		QString title;
		if (!source.isWindow()) {
			++screenIndex;
			title = !source.title().empty()
				? QString::fromStdString(source.title())
				: QStringLiteral("Screen %1").arg(screenIndex);
		} else {
			++windowIndex;
			title = !source.title().empty()
				? QString::fromStdString(source.title())
				: QStringLiteral("Window %1").arg(windowIndex);
		}
		o[u"title"_q] = title;
		o[u"isWindow"_q] = source.isWindow();
		arr.append(o);
	};
	for (const auto &source : screensManager.sources()) {
		append(source);
	}
	for (const auto &source : windowsManager.sources()) {
		append(source);
	}
	QJsonObject out;
	out[u"sources"_q] = arr;
	PostJsonEvent("screen_sources", ToUtf8Json(out));
}

void CoreBridgeController::CallToggleScreenShare(
		bool enabled,
		const std::string &sourceIdUtf8) {
	std::optional<QString> target;
	if (enabled) {
		QString id = QString::fromStdString(sourceIdUtf8);
		if (id.isEmpty()) {
			id = FirstAvailableScreenSourceId();
		}
		if (id.isEmpty()) {
			QJsonObject err;
			err[u"ok"_q] = false;
			err[u"action"_q] = u"screen_share"_q;
			err[u"error"_q] = u"No screen capture source available"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(err));
			return;
		}
		target = id;
	}
	if (auto *call = Core::App().calls().currentCall()) {
		call->toggleScreenSharing(target);
		EmitCallState(call, call->state(), call->muted());
	} else if (auto *groupCall = Core::App().calls().currentGroupCall()) {
		groupCall->toggleScreenSharing(target);
		EmitGroupCallState();
	}
}

void CoreBridgeController::SetCallAudioPrefs(
		bool noiseSuppression,
		bool audioDucking) {
	auto &settings = Core::App().settings();
	settings.setGroupCallNoiseSuppression(noiseSuppression);
	settings.setCallAudioDuckingEnabled(audioDucking);
	Core::App().saveSettingsDelayed();
	if (auto *groupCall = Core::App().calls().currentGroupCall()) {
		groupCall->setNoiseSuppression(noiseSuppression);
		EmitGroupCallState();
	}
	if (auto *call = Core::App().calls().currentCall()) {
		EmitCallState(call, call->state(), call->muted());
	}
	QJsonObject prefs;
	prefs[u"noiseSuppression"_q] = noiseSuppression;
	prefs[u"audioDucking"_q] = audioDucking;
	PostJsonEvent("call_audio_prefs", ToUtf8Json(prefs));
}

void CoreBridgeController::LoadCallHistory(int32_t offsetId, int32_t limit) {
	if (!_session) {
		return;
	}
	const int clampedLimit = std::clamp(limit > 0 ? limit : 50, 1, 100);
	if (_callHistoryReqId) {
		_session->api().request(base::take(_callHistoryReqId)).cancel();
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_callHistoryReqId = _session->api().request(MTPmessages_Search(
		MTP_flags(0),
		MTP_inputPeerEmpty(),
		MTP_string(),
		MTP_inputPeerEmpty(),
		MTPInputPeer(),
		MTPVector<MTPReaction>(),
		MTPint(),
		MTP_inputMessagesFilterPhoneCalls(MTP_flags(0)),
		MTP_int(0),
		MTP_int(0),
		MTP_int(std::max(0, offsetId)),
		MTP_int(0),
		MTP_int(clampedLimit),
		MTP_int(0),
		MTP_int(0),
		MTP_long(0)
	)).done([this, alive, capturedSession, offsetId](
			const MTPmessages_Messages &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_callHistoryReqId = 0;
		QJsonArray arr;
		int32_t nextOffsetId = 0;
		bool hasMore = false;
		const auto process = [&](const auto &data, bool mayHaveMore) {
			_session->data().processUsers(data.vusers());
			_session->data().processChats(data.vchats());
			const auto &msgs = data.vmessages().v;
			hasMore = mayHaveMore && !msgs.isEmpty();
			for (const auto &message : msgs) {
				const auto msgId = IdFromMessage(message);
				const auto peerId = PeerFromMessage(message);
				nextOffsetId = static_cast<int32_t>(msgId.bare);
				if (!_session->data().peerLoaded(peerId)) {
					continue;
				}
				const auto item = _session->data().addNewMessage(
					message,
					MessageFlags(),
					NewMessageType::Existing);
				if (!item || !item->media()) {
					continue;
				}
				const auto *call = item->media()->call();
				if (!call) {
					continue;
				}
				const auto peer = item->history()->peer;
				QString stateStr = u"missed"_q;
				switch (call->state) {
				case Data::CallState::Active:
					stateStr = u"active"_q;
					break;
				case Data::CallState::Busy:
					stateStr = u"busy"_q;
					break;
				case Data::CallState::Disconnected:
					stateStr = u"disconnected"_q;
					break;
				case Data::CallState::Hangup:
					stateStr = u"hangup"_q;
					break;
				case Data::CallState::Invitation:
					stateStr = u"invitation"_q;
					break;
				case Data::CallState::MigrateConferenceCall:
					stateStr = u"migrated"_q;
					break;
				case Data::CallState::Missed:
				default:
					stateStr = u"missed"_q;
					break;
				}
				QJsonObject o;
				o[u"msgId"_q] = static_cast<qint64>(item->id.bare);
				o[u"peerId"_q] = QString::number(peer->id.value);
				o[u"peerName"_q] = peer->name();
				o[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
				o[u"initials"_q] = PeerInitials(peer->name());
				o[u"hasAvatar"_q] = peer->hasUserpic();
				o[u"isOutgoing"_q] = item->out();
				o[u"isVideo"_q] = call->video;
				o[u"duration"_q] = call->duration;
				o[u"reason"_q] = stateStr;
				o[u"isMissed"_q] = (call->state == Data::CallState::Missed
					|| call->state == Data::CallState::Busy);
				o[u"date"_q] = static_cast<qint64>(item->date());
				arr.append(o);
			}
		};
		switch (result.type()) {
		case mtpc_messages_messages:
			process(result.c_messages_messages(), false);
			break;
		case mtpc_messages_messagesSlice:
			process(result.c_messages_messagesSlice(), true);
			break;
		case mtpc_messages_channelMessages:
			process(result.c_messages_channelMessages(), true);
			break;
		default:
			break;
		}
		QJsonObject out;
		out[u"offsetId"_q] = offsetId;
		out[u"nextOffsetId"_q] = nextOffsetId;
		out[u"hasMore"_q] = hasMore;
		out[u"calls"_q] = arr;
		PostJsonEvent("call_history", ToUtf8Json(out));
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_callHistoryReqId = 0;
		QJsonObject out;
		out[u"calls"_q] = QJsonArray();
		out[u"hasMore"_q] = false;
		out[u"error"_q] = error.type();
		PostJsonEvent("call_history", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::StopStoryViewer(bool emitState) {
	_storyViewerLifetime.destroy();
	if (_storyViewer) {
		_storyViewer->stop();
		_storyViewer.reset();
	}
	_storyViewerPeerId = 0;
	_storyViewerId = 0;
	_storyViewerDefaultW = 0;
	_storyViewerDefaultH = 0;
	_storyViewerLastStateMs = 0;
	if (emitState) {
		EmitStoryVideoState(true);
	}
}

void CoreBridgeController::PumpStoryVideoFrame() {
	if (!_storyViewer || !FlutterBridge::IsHostWindowActive()) {
		return;
	}
	const auto &player = _storyViewer->player();
	if (!player.ready()) {
		return;
	}
	const QSize videoSz = player.videoSize();
	if (videoSz.isEmpty()) {
		return;
	}
	const QSize targetSz = (videoSz.width() > 1280 || videoSz.height() > 1280)
		? videoSz.scaled(1280, 1280, Qt::KeepAspectRatio)
		: videoSz;
	Media::Streaming::FrameRequest req;
	req.resize = targetSz;
	req.outer = targetSz;
	req.requireARGB32 = true;
	req.strict = false;
	QImage img = _storyViewer->frame(req);
	_storyViewer->markFrameShown();
	if (!img.isNull()) {
		EmitRgbaFrameUnified("frame:story", std::move(img), 1280, true);
	}
}

void CoreBridgeController::EmitStoryVideoState(
		bool force,
		const QString &error) {
	const auto now = crl::now();
	if (!force && (now - _storyViewerLastStateMs) < 100) {
		return;
	}
	_storyViewerLastStateMs = now;

	const bool active = (_storyViewer != nullptr);
	bool playing = false;
	bool paused = false;
	bool buffering = false;
	bool finished = false;
	bool stopped = !active;
	qint64 positionMs = 0;
	qint64 durationMs = 0;
	int width = _storyViewerDefaultW;
	int height = _storyViewerDefaultH;

	if (_storyViewer) {
		const auto &p = _storyViewer->player();
		playing = p.playing() && !p.buffering();
		paused = p.paused();
		buffering = p.buffering();
		finished = p.finished();
		stopped = !p.active();
		if (p.ready()) {
			const auto sanitizeMs = [](crl::time v) -> qint64 {
				return (v > 0 && v != Media::kDurationUnavailable)
					? static_cast<qint64>(v)
					: 0;
			};
			const auto &info = _storyViewer->info();
			positionMs = std::max({
				sanitizeMs(info.video.state.position),
				sanitizeMs(info.audio.state.position),
				sanitizeMs(p.videoPosition()),
			});
			durationMs = std::max(
				sanitizeMs(info.video.state.duration),
				sanitizeMs(info.audio.state.duration));
			const auto vsz = p.videoSize();
			if (!vsz.isEmpty()) {
				width = vsz.width();
				height = vsz.height();
			}
		}
	}

	QJsonObject out;
	out[u"active"_q] = active;
	out[u"peerId"_q] = QString::number(static_cast<qulonglong>(_storyViewerPeerId));
	out[u"storyId"_q] = _storyViewerId;
	out[u"playing"_q] = playing;
	out[u"paused"_q] = paused;
	out[u"buffering"_q] = buffering;
	out[u"finished"_q] = finished;
	out[u"stopped"_q] = stopped;
	out[u"muted"_q] = (_storyViewerOptions.volume <= 0.0);
	out[u"volume"_q] = _storyViewerOptions.volume;
	out[u"positionMs"_q] = positionMs;
	out[u"durationMs"_q] = durationMs;
	out[u"width"_q] = width;
	out[u"height"_q] = height;
	if (!error.isEmpty()) {
		out[u"error"_q] = error;
	}
	PostJsonEvent("story_video_state", ToUtf8Json(out));
}

void CoreBridgeController::StoryVideoControl(
		int64_t peerIdRaw,
		int32_t storyId,
		const std::string &actionUtf8,
		int32_t argMs) {
	if (actionUtf8 == "close") {
		StopStoryViewer(true);
		return;
	}
	if (actionUtf8 == "open") {
		if (!_session || peerIdRaw == 0 || storyId <= 0) {
			return;
		}
		StopStoryViewer(false);
		const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
		const FullStoryId fullId{ peerId, StoryId(storyId) };
		const auto looked = _session->data().stories().lookup(fullId);
		if (!looked) {
			_storyViewerPeerId = peerIdRaw;
			_storyViewerId = storyId;
			EmitStoryVideoState(true, u"Story not found"_q);
			return;
		}
		DocumentData *doc = (*looked)->document();
		if (!doc) {
			_storyViewerPeerId = peerIdRaw;
			_storyViewerId = storyId;
			EmitStoryVideoState(true, u"Story has no video"_q);
			return;
		}
		_storyViewerPeerId = peerIdRaw;
		_storyViewerId = storyId;
		_storyViewerDefaultW = doc->dimensions.width();
		_storyViewerDefaultH = doc->dimensions.height();
		_storyViewerLastStateMs = 0;
		_storyViewerOptions = Media::Streaming::PlaybackOptions{
			.mode = Media::Streaming::Mode::Both,
			.position = 0,
			.speed = 1.0,
			.volume = std::clamp(_storyViewerOptions.volume, 0.0, 1.0),
			.audioId = AudioMsgId(not_null<DocumentData*>(doc), FullMsgId()),
			.syncVideoByAudio = true,
			.seekable = true,
			.loop = true,
		};

		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		_storyViewer = std::make_unique<Media::Streaming::Instance>(
			not_null<DocumentData*>(doc),
			Data::FileOriginStory(peerId, StoryId(storyId)),
			[this, alive, capturedSession] {
				if (*alive && _session == capturedSession && _storyViewer) {
					EmitStoryVideoState(true);
				}
			});
		_storyViewer->player().updates(
		) | rpl::on_next_error([this, alive, capturedSession](
				Media::Streaming::Update &&upd) {
			if (!*alive || _session != capturedSession || !_storyViewer) {
				return;
			}
			using namespace Media::Streaming;
			v::match(upd.data, [&](const Information &) {
				EmitStoryVideoState(true);
				PumpStoryVideoFrame();
			}, [&](UpdateVideo) {
				PumpStoryVideoFrame();
				EmitStoryVideoState(false);
			}, [&](UpdateAudio) {
				EmitStoryVideoState(false);
			}, [&](PreloadedVideo) {
				EmitStoryVideoState(true);
			}, [&](PreloadedAudio) {
				EmitStoryVideoState(true);
			}, [&](WaitingForData) {
				EmitStoryVideoState(true);
			}, [](SpeedEstimate) {
			}, [](MutedByOther) {
			}, [&](Finished) {
				EmitStoryVideoState(true);
			});
		}, [this, alive, capturedSession](Media::Streaming::Error err) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			QString errMsg = u"Streaming error"_q;
			switch (err) {
			case Media::Streaming::Error::OpenFailed:
				errMsg = u"Failed to open story video"_q;
				break;
			case Media::Streaming::Error::LoadFailed:
				errMsg = u"Failed to load story video"_q;
				break;
			case Media::Streaming::Error::InvalidData:
				errMsg = u"Invalid story video data"_q;
				break;
			case Media::Streaming::Error::NotStreamable:
				errMsg = u"Story video is not streamable"_q;
				break;
			}
			EmitStoryVideoState(true, errMsg);
		}, _storyViewerLifetime);

		_storyViewer->play(_storyViewerOptions);
		EmitStoryVideoState(true);
		return;
	}
	if (actionUtf8 == "mute") {
		_storyViewerOptions.volume = 0.0;
		if (_storyViewer) {
			_storyViewer->setVolume(0.0);
			EmitStoryVideoState(true);
		}
		return;
	}
	if (actionUtf8 == "unmute") {
		_storyViewerOptions.volume = 1.0;
		if (_storyViewer) {
			_storyViewer->setVolume(1.0);
			EmitStoryVideoState(true);
		}
		return;
	}
	if (!_storyViewer) {
		return;
	}
	if (actionUtf8 == "play") {
		if (_storyViewer->paused()) {
			_storyViewer->resume();
		} else if (!_storyViewer->active()) {
			_storyViewer->play(_storyViewerOptions);
		}
		EmitStoryVideoState(true);
	} else if (actionUtf8 == "pause") {
		_storyViewer->pause();
		EmitStoryVideoState(true);
	} else if (actionUtf8 == "seek") {
		const bool wasPaused = _storyViewer->paused();
		_storyViewerOptions.position = std::max<crl::time>(
			0,
			static_cast<crl::time>(argMs));
		_storyViewer->play(_storyViewerOptions);
		if (wasPaused && _storyViewer->active()) {
			_storyViewer->pause();
		}
		EmitStoryVideoState(true);
	}
}

void CoreBridgeController::LoadStoryArchive(int64_t peerIdRaw, int32_t albumId) {
	if (!_session) {
		return;
	}
	const auto peerId = (peerIdRaw != 0)
		? PeerId(static_cast<uint64>(peerIdRaw))
		: _session->userPeerId();
	auto &stories = _session->data().stories();

	const auto emitArchive = [this, peerId, albumId] {
		if (!_session) {
			return;
		}
		auto &st = _session->data().stories();
		const auto &ids = st.albumIds(peerId, albumId);
		QJsonArray items;
		for (const auto id : ids.list) {
			QJsonObject o;
			o[u"id"_q] = static_cast<int>(id);
			if (const auto looked = st.lookup(FullStoryId{ peerId, id })) {
				const auto story = *looked;
				o[u"date"_q] = static_cast<qint64>(story->date());
				o[u"expires"_q] = static_cast<qint64>(story->expires());
				o[u"caption"_q] = story->caption().text;
				o[u"isVideo"_q] = (story->document() != nullptr);
				o[u"inProfile"_q] = story->inProfile();
				o[u"pinned"_q] = story->pinnedToTop();
				o[u"views"_q] = story->views();
				o[u"reactions"_q] = story->reactions();
			}
			items.append(o);
		}
		QJsonArray pinnedArr;
		for (const auto pid : ids.pinnedToTop) {
			pinnedArr.append(static_cast<int>(pid));
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peerId.value);
		out[u"albumId"_q] = albumId;
		out[u"total"_q] = st.albumIdsCount(peerId, albumId);
		out[u"pinnedToTop"_q] = pinnedArr;
		out[u"stories"_q] = items;
		PostJsonEvent("story_archive", ToUtf8Json(out));
	};

	_storyArchiveLifetime.destroy();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	stories.albumIdsChanged(
	) | rpl::on_next([this, alive, capturedSession, peerId, albumId, emitArchive](
			const Data::StoryAlbumIdsKey &key) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		if (key.peerId == peerId && key.albumId == albumId) {
			emitArchive();
		}
	}, _storyArchiveLifetime);

	stories.albumIdsLoadMore(peerId, albumId);
	emitArchive();
}

void CoreBridgeController::EmitStoryStealthState(const Data::StealthMode &stealth) {
	const auto now = base::unixtime::now();
	const auto active = (stealth.enabledTill > now);
	const auto canActivate = !active
		&& (stealth.cooldownTill <= now)
		&& _session
		&& _session->premium();
	QJsonObject out;
	out[u"activeUntil"_q] = static_cast<qint64>(stealth.enabledTill);
	out[u"cooldownUntil"_q] = static_cast<qint64>(stealth.cooldownTill);
	out[u"active"_q] = active;
	out[u"canActivate"_q] = canActivate;
	out[u"isPremium"_q] = _session ? _session->premium() : false;
	PostJsonEvent("story_stealth_state", ToUtf8Json(out));
}

void CoreBridgeController::ActivateStoryStealth() {
	if (!_session) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->data().stories().activateStealthMode(
		[this, alive, capturedSession] {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			EmitStoryStealthState(_session->data().stories().stealthMode());
		});
}

void CoreBridgeController::LoadStoryViews(
		int64_t peerIdRaw,
		int32_t storyId,
		const std::string &offsetUtf8) {
	if (!_session || peerIdRaw == 0 || storyId <= 0) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"storyId"_q] = storyId;
		out[u"viewers"_q] = QJsonArray();
		out[u"error"_q] = u"INVALID_PARAMS"_q;
		PostJsonEvent("story_views", ToUtf8Json(out));
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peerId.value);
		out[u"storyId"_q] = storyId;
		out[u"viewers"_q] = QJsonArray();
		out[u"error"_q] = u"PEER_NOT_FOUND"_q;
		PostJsonEvent("story_views", ToUtf8Json(out));
		return;
	}
	const auto offset = QString::fromStdString(offsetUtf8);
	const auto emitViews = [this, peerId, storyId](const Data::StoryViews &slice) {
		QJsonArray arr;
		for (const auto &v : slice.list) {
			QJsonObject vo;
			vo[u"peerId"_q] = QString::number(v.peer->id.value);
			vo[u"name"_q] = v.peer->name();
			vo[u"username"_q] = v.peer->username();
			vo[u"colorIndex"_q] = static_cast<int>(v.peer->colorIndex());
			vo[u"initials"_q] = PeerInitials(v.peer->name());
			vo[u"hasAvatar"_q] = v.peer->hasUserpic();
			vo[u"reactionEmoji"_q] = v.reaction.emoji();
			vo[u"reactionCustomId"_q] = QString::number(v.reaction.custom());
			vo[u"date"_q] = static_cast<qint64>(v.date);
			vo[u"repostId"_q] = static_cast<int>(v.repostId);
			vo[u"forwardId"_q] = static_cast<qint64>(v.forwardId.bare);
			arr.append(vo);
		}
		QJsonObject out;
		out[u"peerId"_q] = QString::number(peerId.value);
		out[u"storyId"_q] = storyId;
		out[u"nextOffset"_q] = slice.nextOffset;
		out[u"viewsCount"_q] = slice.views;
		out[u"reactionsCount"_q] = slice.reactions;
		out[u"forwardsCount"_q] = slice.forwards;
		out[u"total"_q] = slice.total;
		out[u"viewers"_q] = arr;
		PostJsonEvent("story_views", ToUtf8Json(out));
	};

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	if (peer->isSelf()) {
		_session->data().stories().loadViewsSlice(
			peer,
			StoryId(storyId),
			offset,
			[this, alive, capturedSession, emitViews](Data::StoryViews slice) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				emitViews(slice);
			});
	} else if (peer->isChannel()) {
		_session->data().stories().loadReactionsSlice(
			peer,
			StoryId(storyId),
			offset,
			[this, alive, capturedSession, emitViews](Data::StoryViews slice) {
				if (!*alive || _session != capturedSession || !_session) {
					return;
				}
				emitViews(slice);
			});
	} else {
		emitViews(Data::StoryViews{});
	}
}

void CoreBridgeController::ReplyStory(
		int64_t peerIdRaw,
		int32_t storyId,
		const std::string &textUtf8) {
	if (!_session || peerIdRaw == 0 || storyId <= 0) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"action"_q] = u"reply_story"_q;
		err[u"error"_q] = u"INVALID_PARAMS"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(err));
		return;
	}
	const auto text = QString::fromStdString(textUtf8);
	if (text.trimmed().isEmpty()) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"action"_q] = u"reply_story"_q;
		err[u"error"_q] = u"EMPTY_MESSAGE"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(err));
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto history = _session->data().history(peerId);
	Api::SendAction action(history);
	action.clearDraft = false;
	action.options.silent = Core::App().settings().sendSilentByDefault();
	action.replyTo.storyId = FullStoryId{ peerId, StoryId(storyId) };
	Api::MessageToSend message(action);
	message.textWithTags = { text, {} };
	_session->api().sendMessage(std::move(message));
}

void CoreBridgeController::SendStory(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto emitResult = [](
			bool ok,
			PeerId peerId,
			StoryId id,
			TimeId expiresAt,
			const QString &error) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"peerId"_q] = QString::number(peerId.value);
		out[u"storyId"_q] = static_cast<int>(id);
		out[u"expiresAt"_q] = static_cast<qint64>(expiresAt);
		if (!error.isEmpty()) {
			out[u"error"_q] = error;
		}
		PostJsonEvent("story_send_result", ToUtf8Json(out));
	};

	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		emitResult(false, _session->userPeerId(), 0, 0, u"Invalid JSON payload"_q);
		return;
	}
	const auto obj = doc.object();
	const auto peerVal = obj.value(u"peerId"_q);
	const auto peerRaw = peerVal.isString()
		? peerVal.toString().trimmed().toULongLong()
		: (peerVal.toInteger(0) > 0
			? static_cast<uint64_t>(peerVal.toInteger(0))
			: 0ULL);
	const auto peerId = (peerRaw != 0) ? PeerId(peerRaw) : _session->userPeerId();
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		peer = _session->user();
	}

	const QString path = obj.value(u"path"_q).toString().trimmed();
	if (path.isEmpty() || !QFileInfo::exists(path)) {
		emitResult(false, peer->id, 0, 0, u"Story media file not found"_q);
		return;
	}

	const bool isVideo = obj.contains(u"isVideo"_q)
		? obj.value(u"isVideo"_q).toBool()
		: IsVideoStoryPath(path);

	std::optional<Api::SendStoryMedia> media;
	if (isVideo) {
		const auto info = Media::Encode::ProbeSource(path);
		if (info.empty()) {
			emitResult(false, peer->id, 0, 0, u"Failed to read video file"_q);
			return;
		}
		const auto till = (info.duration > Api::kStoryVideoMaxDuration)
			? Api::kStoryVideoMaxDuration
			: crl::time(0);
		auto source = std::make_shared<Media::Encode::VideoSource>(
			Media::Encode::VideoSource{
				.path = path,
				.targetShorterSide = Api::kStoryVideoWidth,
				.till = till,
			});
		media = Api::SendStoryVideo{
			.source = std::move(source),
			.hasAudio = info.hasAudio,
		};
	} else {
		QImage img(path);
		if (img.isNull()) {
			emitResult(false, peer->id, 0, 0, u"Failed to decode image file"_q);
			return;
		}
		media = Api::SendStoryPhoto{
			.image = std::move(img),
			.path = path,
		};
	}

	const QString caption = obj.value(u"caption"_q).toString();
	const int period = obj.value(u"period"_q).toInt(Api::kStoryDefaultPeriod);
	const bool pinned = obj.value(u"pinned"_q).toBool(true);
	const bool noForwards = obj.value(u"noForwards"_q).toBool(false);
	const auto privacy = ParseStoryPrivacy(
		obj.value(u"privacy"_q).toString(u"everyone"_q));

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto targetPeerId = peer->id;
	_session->api().stories().send({
		.peer = peer,
		.media = std::move(media),
		.caption = { caption, {} },
		.privacy = privacy,
		.period = (period > 0) ? period : Api::kStoryDefaultPeriod,
		.pinned = pinned,
		.noForwards = noForwards,
		.sent = [this, alive, capturedSession, targetPeerId, emitResult](
				StoryId id,
				TimeId expiresAt) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			emitResult(true, targetPeerId, id, expiresAt, QString());
		},
		.failed = [this, alive, capturedSession, targetPeerId, emitResult](
				const QString &error) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			emitResult(false, targetPeerId, 0, 0, error);
		},
	});
}

void CoreBridgeController::StoryAction(
		int64_t peerIdRaw,
		int32_t storyId,
		const std::string &actionUtf8) {
	if (!_session) {
		return;
	}
	if (!actionUtf8.empty() && actionUtf8[0] == '{') {
		const auto doc = QJsonDocument::fromJson(
			QByteArray::fromStdString(actionUtf8));
		if (!doc.isObject()) {
			return;
		}
		const auto obj = doc.object();
		const auto op = obj.value(u"op"_q).toString();
		const auto emitCloseFriends = [this] {
			if (!_session) {
				return;
			}
			QJsonArray arr;
			base::flat_set<PeerId> seen;
			const auto appendUser = [&](not_null<UserData*> user) {
				if (user->isSelf() || user->isBot() || seen.contains(user->id)) {
					return;
				}
				seen.insert(user->id);
				QJsonObject u;
				u[u"peerId"_q] = QString::number(user->id.value);
				u[u"name"_q] = user->name();
				u[u"username"_q] = user->username();
				u[u"initials"_q] = PeerInitials(user->name());
				u[u"colorIndex"_q] = static_cast<int>(user->colorIndex());
				u[u"hasAvatar"_q] = user->hasUserpic();
				u[u"isCloseFriend"_q] = user->isCloseFriend();
				arr.append(u);
			};
			_session->data().enumerateUsers([&](not_null<UserData*> user) {
				if (user->isCloseFriend()) {
					appendUser(user);
				}
			});
			for (const auto &row : _session->data().contactsList()->all()) {
				if (arr.size() >= 500) {
					break;
				}
				if (const auto peer = row->key().peer()) {
					if (const auto user = peer->asUser()) {
						appendUser(user);
					}
				}
			}
			QJsonObject out;
			out[u"users"_q] = arr;
			PostJsonEvent("close_friends_list", ToUtf8Json(out));
		};
		if (op == u"get_close_friends"_q) {
			emitCloseFriends();
			return;
		}
		if (op == u"save_close_friends"_q) {
			std::vector<not_null<PeerData*>> users;
			base::flat_set<PeerId> seen;
			for (const auto &v : obj.value(u"peerIds"_q).toArray()) {
				const auto rawId = v.isString()
					? v.toString().toULongLong()
					: static_cast<uint64_t>(v.toInteger(0));
				if (!rawId) {
					continue;
				}
				const auto pid = PeerId(rawId);
				if (seen.contains(pid)) {
					continue;
				}
				if (auto *p = _session->data().peerLoaded(pid)) {
					if (p->isUser()) {
						seen.insert(pid);
						users.push_back(p);
					}
				}
			}
			const auto alive = _aliveToken;
			auto *capturedSession = _session;
			_session->api().stories().saveCloseFriends(
				std::move(users),
				[this, alive, capturedSession, emitCloseFriends] {
					if (!*alive || _session != capturedSession || !_session) {
						return;
					}
					emitCloseFriends();
					QJsonObject res;
					res[u"ok"_q] = true;
					res[u"action"_q] = u"save_close_friends"_q;
					PostJsonEvent("wave4_action_result", ToUtf8Json(res));
				});
			return;
		}
		return;
	}
	if (peerIdRaw == 0 || storyId <= 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const std::vector<FullStoryId> ids{ FullStoryId{ peerId, StoryId(storyId) } };
	auto &stories = _session->data().stories();
	if (actionUtf8 == "delete") {
		stories.deleteList(ids);
	} else if (actionUtf8 == "pin") {
		if (!stories.canTogglePinnedList(ids, true)) {
			QJsonObject err;
			err[u"ok"_q] = false;
			err[u"action"_q] = u"story_pin"_q;
			err[u"error"_q] = u"Pinned stories limit reached"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(err));
			return;
		}
		stories.togglePinnedList(ids, true);
	} else if (actionUtf8 == "unpin") {
		stories.togglePinnedList(ids, false);
	} else if (actionUtf8 == "save_profile") {
		stories.toggleInProfileList(ids, true);
	} else if (actionUtf8 == "remove_profile") {
		stories.toggleInProfileList(ids, false);
	}
}

void CoreBridgeController::RepostStory(
		uint64_t fromPeerIdRaw,
		int32_t storyId,
		const std::string &captionUtf8,
		const std::string &privacyJsonUtf8,
		int32_t periodSec,
		bool pinned) {
	const uint64_t targetPeerId = _session ? _session->userPeerId().value : 0ULL;
	const auto emitResult = [targetPeerId](
			bool ok,
			const QString &error,
			StoryId newId = 0,
			TimeId expiresAt = 0) {
		QJsonObject out;
		out[u"ok"_q] = ok;
		out[u"kind"_q] = u"repost"_q;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(targetPeerId));
		out[u"error"_q] = error;
		if (newId > 0) {
			out[u"storyId"_q] = static_cast<int>(newId);
			out[u"expiresAt"_q] = static_cast<qint64>(expiresAt);
		}
		PostJsonEvent("story_send_result", ToUtf8Json(out));
	};
	if (!_session || fromPeerIdRaw == 0 || storyId <= 0) {
		emitResult(false, u"Invalid session or story id"_q);
		return;
	}
	const FullStoryId fullId{ PeerId(fromPeerIdRaw), StoryId(storyId) };
	const auto looked = _session->data().stories().lookup(fullId);
	if (!looked) {
		emitResult(false, u"Story not found"_q);
		return;
	}
	const auto story = *looked;
	if (!story->photo() && !story->document()) {
		emitResult(false, u"Story has no repostable media"_q);
		return;
	}

	Api::UserPrivacy::Rule privacy;
	const auto privRaw = QString::fromStdString(privacyJsonUtf8).trimmed();
	if (privRaw.startsWith(u'{')) {
		const auto pDoc = QJsonDocument::fromJson(privRaw.toUtf8());
		if (pDoc.isObject()) {
			const auto po = pDoc.object();
			const auto optStr = po.contains(u"option"_q)
				? po.value(u"option"_q).toString(u"everyone"_q)
				: po.value(u"privacy"_q).toString(u"everyone"_q);
			privacy = ParseStoryPrivacy(optStr);
			const auto appendPeers = [&](const QJsonArray &arr, auto &dst) {
				for (const auto &v : arr) {
					const auto pid = v.isString()
						? v.toString().toULongLong()
						: static_cast<uint64_t>(v.toInteger(0));
					if (pid != 0) {
						if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
							dst.peers.push_back(p);
						}
					}
				}
			};
			appendPeers(po.value(u"always"_q).toArray(), privacy.always);
			appendPeers(po.value(u"never"_q).toArray(), privacy.never);
		} else {
			privacy = ParseStoryPrivacy(u"everyone"_q);
		}
	} else {
		privacy = ParseStoryPrivacy(privRaw.isEmpty() ? u"everyone"_q : privRaw);
	}

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().stories().send({
		.peer = _session->user(),
		.media = Api::SendStoryRepost{
			.peer = story->peer(),
			.id = story->id(),
			.photo = story->photo(),
			.document = story->document(),
		},
		.caption = { QString::fromStdString(captionUtf8), {} },
		.privacy = std::move(privacy),
		.period = (periodSec > 0) ? periodSec : Api::kStoryDefaultPeriod,
		.pinned = pinned,
		.sent = [this, alive, capturedSession, emitResult](
				StoryId id,
				TimeId expiresAt) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			emitResult(true, QString(), id, expiresAt);
			EmitStoriesSources(_storiesHiddenMode);
		},
		.failed = [this, alive, capturedSession, emitResult](
				const QString &error) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			emitResult(false, error);
		},
	});
}

} // namespace FlutterBridge::detail


namespace FlutterBridge {

using detail::TryController;

void DispatchStartCall(int64_t peerIdRaw, bool video) {
	DispatchOnQtMain([peerIdRaw, video] {
		if (auto *c = TryController()) {
			c->StartCall(peerIdRaw, video);
		}
	});
}

void DispatchCallAction(std::string actionUtf8) {
	DispatchOnQtMain([actionUtf8 = std::move(actionUtf8)] {
		if (auto *c = TryController()) {
			c->CallAction(actionUtf8);
		}
	});
}

void DispatchLoadScreenSources() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->LoadScreenSources();
		}
	});
}

void DispatchCallToggleScreenShare(bool enabled, std::string sourceIdUtf8) {
	DispatchOnQtMain([enabled, sourceIdUtf8 = std::move(sourceIdUtf8)] {
		if (auto *c = TryController()) {
			c->CallToggleScreenShare(enabled, sourceIdUtf8);
		}
	});
}

void DispatchLoadCallHistory(int32_t offsetId, int32_t limit) {
	DispatchOnQtMain([offsetId, limit] {
		if (auto *c = TryController()) {
			c->LoadCallHistory(offsetId, limit);
		}
	});
}

void DispatchSetCallAudioPrefs(bool noiseSuppression, bool audioDucking) {
	DispatchOnQtMain([noiseSuppression, audioDucking] {
		if (auto *c = TryController()) {
			c->SetCallAudioPrefs(noiseSuppression, audioDucking);
		}
	});
}

void DispatchStoryVideoControl(
		int64_t peerIdRaw,
		int32_t storyId,
		std::string actionUtf8,
		int32_t argMs) {
	DispatchOnQtMain([peerIdRaw, storyId, actionUtf8 = std::move(actionUtf8), argMs] {
		if (auto *c = TryController()) {
			c->StoryVideoControl(peerIdRaw, storyId, actionUtf8, argMs);
		}
	});
}

void DispatchLoadStoryArchive(int64_t peerIdRaw, int32_t albumId) {
	DispatchOnQtMain([peerIdRaw, albumId] {
		if (auto *c = TryController()) {
			c->LoadStoryArchive(peerIdRaw, albumId);
		}
	});
}

void DispatchActivateStoryStealth() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) {
			c->ActivateStoryStealth();
		}
	});
}

void DispatchLoadStoryViews(
		int64_t peerIdRaw,
		int32_t storyId,
		std::string offsetUtf8) {
	DispatchOnQtMain([peerIdRaw, storyId, offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadStoryViews(peerIdRaw, storyId, offsetUtf8);
		}
	});
}

void DispatchReplyStory(
		int64_t peerIdRaw,
		int32_t storyId,
		std::string textUtf8) {
	DispatchOnQtMain([peerIdRaw, storyId, textUtf8 = std::move(textUtf8)] {
		if (auto *c = TryController()) {
			c->ReplyStory(peerIdRaw, storyId, textUtf8);
		}
	});
}

void DispatchSendStory(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) {
			c->SendStory(jsonUtf8);
		}
	});
}

void DispatchStoryAction(
		int64_t peerIdRaw,
		int32_t storyId,
		std::string actionUtf8) {
	DispatchOnQtMain([peerIdRaw, storyId, actionUtf8 = std::move(actionUtf8)] {
		if (auto *c = TryController()) {
			c->StoryAction(peerIdRaw, storyId, actionUtf8);
		}
	});
}

void DispatchRepostStory(
		uint64_t fromPeerIdRaw,
		int32_t storyId,
		std::string captionUtf8,
		std::string privacyJsonUtf8,
		int32_t periodSec,
		bool pinned) {
	DispatchOnQtMain([
			fromPeerIdRaw,
			storyId,
			captionUtf8 = std::move(captionUtf8),
			privacyJsonUtf8 = std::move(privacyJsonUtf8),
			periodSec,
			pinned] {
		if (auto *c = TryController()) {
			c->RepostStory(
				fromPeerIdRaw,
				storyId,
				captionUtf8,
				privacyJsonUtf8,
				periodSec,
				pinned);
		}
	});
}

} // namespace FlutterBridge
