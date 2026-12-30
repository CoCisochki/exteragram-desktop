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
	ReleaseGpuTextureSlot("frame:call:in");
	ReleaseGpuTextureSlot("frame:call:out");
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
	if (isEnded) {
		ReleaseGpuTextureSlot("frame:call:in");
		ReleaseGpuTextureSlot("frame:call:out");
	}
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

} // namespace FlutterBridge
