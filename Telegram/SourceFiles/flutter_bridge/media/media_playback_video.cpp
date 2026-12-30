#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_common.h"
#include "flutter_bridge/bridge_frame_push.h"
#include "flutter_bridge/media/media_internal.h"
#include "chat_helpers/stickers_list_widget.h"
#include "data/data_emoji_statuses.h"
#include "data/stickers/data_custom_emoji.h"
#include "storage/localimageloader.h"
#include "ui/controls/tabbed_search.h"

#include <QtCore/QSet>

namespace FlutterBridge::detail {
namespace {

struct PendingVoiceSeek {
	AudioMsgId::Type type = AudioMsgId::Type::Voice;
	FullMsgId fullId;
	double progress = 0.0;
	bool active = false;
};

PendingVoiceSeek gPendingVoiceSeek;
std::string gActiveVnoteKey;
double gVideoViewerLastNonZeroVolume = 1.0;

} // namespace

void ReleaseActiveVnoteSlot() {
	if (!gActiveVnoteKey.empty()) {
		ReleaseGpuTextureSlot(gActiveVnoteKey);
		gActiveVnoteKey.clear();
	}
}

void ResetPendingVoiceSeek() {
	gPendingVoiceSeek = {};
}

void CoreBridgeController::VoicePlayPause(int64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	EnsurePlayerSubscribed();
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item || !item->media()) {
		return;
	}
	auto *doc = item->media()->document();
	if (!doc) {
		if (const auto *wp = item->media()->webpage()) {
			doc = wp->document;
		}
	}
	if (!doc
			|| (!doc->isVoiceMessage()
				&& !doc->isVideoMessage()
				&& !doc->isAudioFile())) {
		return;
	}
	const auto player = Media::Player::instance();
	player->playPause(AudioMsgId(doc, fullId));
}

void CoreBridgeController::VoiceSeek(int64_t peerIdRaw, int64_t msgId, double progress01) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	EnsurePlayerSubscribed();
	const auto fullId = FullMsgId(
		PeerId(static_cast<uint64>(peerIdRaw)),
		MsgId(msgId));
	const auto player = Media::Player::instance();
	auto type = AudioMsgId::Type::Voice;
	DocumentData *doc = nullptr;
	if (auto *item = _session->data().message(fullId)) {
		if (item->media()) {
			doc = item->media()->document();
			if (!doc && item->media()->webpage()) {
				doc = item->media()->webpage()->document;
			}
			if (doc && doc->isAudioFile()
					&& !doc->isVoiceMessage()
					&& !doc->isVideoMessage()) {
				type = AudioMsgId::Type::Song;
			}
		}
	} else if (player->current(AudioMsgId::Type::Song).contextId() == fullId) {
		type = AudioMsgId::Type::Song;
	}
	bool startingTrack = false;
	const auto current = player->current(type);
	if (current.contextId() != fullId && doc
			&& (doc->isVoiceMessage()
				|| doc->isVideoMessage()
				|| doc->isAudioFile())) {
		player->play(AudioMsgId(doc, fullId));
		startingTrack = true;
	}
	const auto clamped = std::clamp(progress01, 0.0, 1.0);
	const auto state = player->getState(type);
	if (startingTrack
			|| (current.contextId() == fullId
				&& (state.length <= 0 || state.length == Media::kTimeUnknown))) {
		gPendingVoiceSeek = {
			.type = type,
			.fullId = fullId,
			.progress = clamped,
			.active = true,
		};
		return;
	}
	if (current.contextId() != fullId) {
		return;
	}
	gPendingVoiceSeek.active = false;
	player->finishSeeking(type, clamped);
}

void CoreBridgeController::PlayerSetSpeed(double speed) {
	EnsurePlayerSubscribed();
	const double clamped = std::clamp(speed, Media::kSpeedMin, Media::kSpeedMax);
	const auto player = Media::Player::instance();
	const auto type = player->getActiveType();
	auto &settings = Core::App().settings();
	if (type == AudioMsgId::Type::Song) {
		settings.setAudioPlaybackSpeed(clamped);
	} else {
		settings.setVoicePlaybackSpeed(clamped);
	}
	Core::App().saveSettingsDelayed();
	player->setPlaybackSpeed(clamped);
	const auto state = player->getState(type);
	if (state.id) {
		EmitPlayerState(state);
	}
}

void CoreBridgeController::PlayerNextPrev(int32_t delta) {
	EnsurePlayerSubscribed();
	const auto player = Media::Player::instance();
	const auto type = player->getActiveType();
	if (delta >= 0) {
		player->next(type);
	} else {
		player->previous(type);
	}
}

void CoreBridgeController::EnsurePlayerSubscribed() {
	if (_playerSubscribed) {
		return;
	}
	_playerSubscribed = true;
	const auto player = Media::Player::instance();
	player->updatedNotifier(
	) | rpl::on_next([this](const Media::Player::TrackState &state) {
		if (state.id.type() == AudioMsgId::Type::Voice
				|| state.id.type() == AudioMsgId::Type::Song) {
			EmitPlayerState(state);
		}
	}, _playerLifetime);
}

void CoreBridgeController::EmitPlayerState(
		const Media::Player::TrackState &state) {
	const auto type = state.id.type();
	auto *doc = state.id.audio();
	const auto ctx = state.id.contextId();
	const int64 freq = (state.frequency > 0)
		? state.frequency
		: Media::Player::kDefaultFrequency;
	const qint64 posMs = (state.position > 0 && state.position != Media::kTimeUnknown)
		? static_cast<qint64>((state.position * 1000) / freq)
		: 0;
	const qint64 durMs = (state.length > 0 && state.length != Media::kTimeUnknown)
		? static_cast<qint64>((state.length * 1000) / freq)
		: (doc ? static_cast<qint64>(std::max<crl::time>(0, doc->duration())) : 0);

	QString typeStr = u"voice"_q;
	QString title;
	QString performer;
	if (type == AudioMsgId::Type::Song) {
		typeStr = u"song"_q;
		if (doc) {
			if (const auto *song = doc->song()) {
				title = song->title;
				performer = song->performer;
			}
			if (title.isEmpty()) {
				title = doc->filename();
			}
		}
	} else if (doc && doc->isVideoMessage()) {
		typeStr = u"video_note"_q;
	}
	const auto &settings = Core::App().settings();
	const double speed = (type == AudioMsgId::Type::Song)
		? settings.audioPlaybackSpeed()
		: settings.voicePlaybackSpeed();
	const auto player = Media::Player::instance();
	const bool stopped = Media::Player::IsStopped(state.state);
	const bool playing = Media::Player::IsActive(state.state);
	const bool paused = Media::Player::IsPaused(state.state);

	if (gPendingVoiceSeek.active && gPendingVoiceSeek.type == type) {
		if (stopped || gPendingVoiceSeek.fullId != ctx) {
			ResetPendingVoiceSeek();
		} else if (state.length > 0
				&& state.length != Media::kTimeUnknown) {
			const double pendingProgress = gPendingVoiceSeek.progress;
			ResetPendingVoiceSeek();
			player->finishSeeking(type, pendingProgress);
		}
	}

	QJsonObject ps;
	ps[u"type"_q] = typeStr;
	ps[u"active"_q] = (!stopped || playing || paused);
	ps[u"peerId"_q] = QString::number(ctx.peer.value);
	ps[u"msgId"_q] = QString::number(ctx.msg.bare);
	ps[u"docId"_q] = doc ? QString::number(doc->id) : u"0"_q;
	ps[u"title"_q] = title;
	ps[u"performer"_q] = performer;
	ps[u"isVoice"_q] = (type == AudioMsgId::Type::Voice);
	ps[u"playing"_q] = playing;
	ps[u"paused"_q] = paused;
	ps[u"stopped"_q] = stopped;
	ps[u"positionMs"_q] = posMs;
	ps[u"durationMs"_q] = durMs;
	ps[u"speed"_q] = speed;
	ps[u"songVolume"_q] = settings.songVolume();
	ps[u"canNext"_q] = player->nextAvailable(type);
	ps[u"canPrev"_q] = player->previousAvailable(type);
	PostJsonEvent("player_state", ToUtf8Json(ps));

	if (type == AudioMsgId::Type::Voice) {
		if (!doc || !doc->isVideoMessage() || stopped || !_session || !ctx) {
			ReleaseActiveVnoteSlot();
		} else {
			const auto vnoteKey = "frame:vnote:"
				+ std::to_string(ctx.peer.value)
				+ ":"
				+ std::to_string(ctx.msg.bare);
			if (gActiveVnoteKey != vnoteKey) {
				ReleaseActiveVnoteSlot();
			}
			if (!paused) {
				if (auto *item = _session->data().message(ctx)) {
					if (auto *streamed = player->roundVideoStreamed(item)) {
						if (streamed->player().ready()
								&& !streamed->player().videoSize().isEmpty()) {
							auto req = Media::Streaming::FrameRequest::NonStrict();
							req.requireARGB32 = true;
							QImage img = streamed->frame(req);
							streamed->markFrameShown();
							if (!img.isNull()) {
								gActiveVnoteKey = vnoteKey;
								EmitRgbaFrameUnified(
									vnoteKey,
									std::move(img),
									640,
									true);
							}
						}
					}
				}
			}
		}
	}
}

void CoreBridgeController::EnsureTranscribeSubscribed() {
	if (!_session || _transcribeSubscribedSession == _session) {
		return;
	}
	_transcribeLifetime.destroy();
	_transcribeSubscribedSession = _session;
	_session->data().itemResizeRequest(
	) | rpl::on_next([this](not_null<const HistoryItem*> item) {
		if (!_session) {
			return;
		}
		auto *mutableItem = const_cast<HistoryItem*>(item.get());
		const auto *media = mutableItem->media();
		const auto *doc = media ? media->document() : nullptr;
		if (!doc || (!doc->isVoiceMessage() && !doc->isVideoMessage())) {
			return;
		}
		const auto &entry = _session->api().transcribes().entry(mutableItem);
		if (!entry.shown
				&& !entry.pending
				&& !entry.failed
				&& entry.requestId == 0
				&& entry.result.isEmpty()) {
			return;
		}
		EmitTranscribeUpdate(mutableItem, entry);
	}, _transcribeLifetime);
}

void CoreBridgeController::EmitTranscribeUpdate(
		not_null<HistoryItem*> item,
		const Api::Transcribes::Entry &entry) {
	QJsonObject out;
	out[u"peerId"_q] = QString::number(item->history()->peer->id.value);
	out[u"msgId"_q] = QString::number(item->id.bare);
	out[u"text"_q] = entry.shown ? entry.result : QString();
	out[u"pending"_q] = entry.pending || (entry.requestId != 0);
	out[u"failed"_q] = entry.failed;
	out[u"shown"_q] = entry.shown;
	if (entry.failed) {
		out[u"error"_q] = entry.toolong
			? u"Voice message too long to transcribe"_q
			: u"Transcription failed"_q;
	}
	PostJsonEvent("transcribe_update", ToUtf8Json(out));
}

void CoreBridgeController::TranscribeVoice(uint64_t peerIdRaw, int64_t msgId) {
	if (!_session || peerIdRaw == 0 || msgId == 0) {
		return;
	}
	EnsureTranscribeSubscribed();
	const auto fullId = FullMsgId(
		PeerId(peerIdRaw),
		MsgId(msgId));
	auto *item = _session->data().message(fullId);
	if (!item) {
		return;
	}
	_session->api().transcribes().toggle(item);
	EmitTranscribeUpdate(item, _session->api().transcribes().entry(item));
}

void CoreBridgeController::VideoViewerOpen(
		uint64_t peerIdRaw,
		int64_t msgId,
		uint64_t docIdRaw) {
	if (!_session || (peerIdRaw == 0 && docIdRaw == 0)) {
		return;
	}
	_videoViewerLifetime.destroy();
	if (_videoViewer) {
		_videoViewer->stop();
		_videoViewer.reset();
	}
	ReleaseGpuTextureSlot("frame:vview");
	DocumentData *doc = nullptr;
	Data::FileOrigin origin;
	FullMsgId fullId;
	_videoViewerCaption.clear();
	if (peerIdRaw != 0 && msgId != 0) {
		fullId = FullMsgId(PeerId(peerIdRaw), MsgId(msgId));
		if (auto *item = _session->data().message(fullId)) {
			if (const auto *media = item->media()) {
				doc = media->document();
				if (!doc && media->webpage()) {
					doc = media->webpage()->document;
				}
			}
			_videoViewerCaption = item->originalText().text;
			origin = Data::FileOrigin(fullId);
		}
	}
	if (!doc && docIdRaw != 0) {
		doc = LookupDocById(static_cast<DocumentId>(docIdRaw));
		if (!doc) {
			doc = _session->data().document(static_cast<DocumentId>(docIdRaw));
		}
		if (doc && doc->isNull()) {
			doc = nullptr;
		}
	}
	_videoViewerPeerId = peerIdRaw;
	_videoViewerMsgId = msgId;
	if (!doc) {
		_videoViewerDocId = docIdRaw;
		_videoViewerFileName.clear();
		_videoViewerLocalPath.clear();
		_videoViewerDocDurationMs = 0;
		_videoViewerDefaultW = 0;
		_videoViewerDefaultH = 0;
		EmitVideoViewerState(true, u"Video document not found"_q);
		return;
	}
	if (!origin) {
		origin = doc->stickerOrGifOrigin();
	}
	_videoViewerDocId = static_cast<uint64_t>(doc->id);
	_videoViewerFileName = doc->filename();
	_videoViewerLocalPath = ResolveDocLocalPath(doc);
	_videoViewerDocDurationMs = std::max<crl::time>(0, doc->duration());
	_videoViewerDefaultW = doc->dimensions.width();
	_videoViewerDefaultH = doc->dimensions.height();
	_videoViewerLastStateMs = 0;

	_videoViewerOptions = Media::Streaming::PlaybackOptions{
		.mode = Media::Streaming::Mode::Both,
		.position = 0,
		.speed = std::clamp(
			Core::App().settings().videoPlaybackSpeed(),
			Media::kSpeedMin,
			Media::kSpeedMax),
		.volume = std::clamp(_videoViewerOptions.volume, 0.0, 1.0),
		.audioId = AudioMsgId(not_null<DocumentData*>(doc), fullId),
		.syncVideoByAudio = true,
		.seekable = true,
		.loop = false,
	};

	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_videoViewer = std::make_unique<Media::Streaming::Instance>(
		not_null<DocumentData*>(doc),
		origin,
		[this, alive, capturedSession] {
			if (*alive && _session == capturedSession && _videoViewer) {
				EmitVideoViewerState(true);
			}
		});
	_videoViewer->player().updates(
	) | rpl::on_next_error([this, alive, capturedSession](
			Media::Streaming::Update &&upd) {
		if (!*alive || _session != capturedSession || !_videoViewer) {
			return;
		}
		using namespace Media::Streaming;
		v::match(upd.data, [&](const Information &) {
			EmitVideoViewerState(true);
			PumpVideoViewerFrame();
		}, [&](UpdateVideo) {
			PumpVideoViewerFrame();
			EmitVideoViewerState(false);
		}, [&](UpdateAudio) {
			EmitVideoViewerState(false);
		}, [&](PreloadedVideo) {
			EmitVideoViewerState(true);
		}, [&](PreloadedAudio) {
			EmitVideoViewerState(true);
		}, [&](WaitingForData) {
			EmitVideoViewerState(true);
		}, [](SpeedEstimate) {
		}, [](MutedByOther) {
		}, [&](Finished) {
			if (_videoViewerOptions.loop && _videoViewer) {
				_videoViewerOptions.position = 0;
				_videoViewer->play(_videoViewerOptions);
			}
			EmitVideoViewerState(true);
		});
	}, [this, alive, capturedSession](Media::Streaming::Error err) {
		if (!*alive || _session != capturedSession) {
			return;
		}
		QString errMsg = u"Streaming error"_q;
		switch (err) {
		case Media::Streaming::Error::OpenFailed:
			errMsg = u"Failed to open video"_q;
			break;
		case Media::Streaming::Error::LoadFailed:
			errMsg = u"Failed to load video"_q;
			break;
		case Media::Streaming::Error::InvalidData:
			errMsg = u"Invalid video data"_q;
			break;
		case Media::Streaming::Error::NotStreamable:
			errMsg = u"Video is not streamable"_q;
			break;
		}
		EmitVideoViewerState(true, errMsg);
	}, _videoViewerLifetime);

	_videoViewer->play(_videoViewerOptions);
	EmitVideoViewerState(true);
}

void CoreBridgeController::VideoViewerControl(
		const std::string &action,
		double value) {
	if (action == "close") {
		_videoViewerLifetime.destroy();
		if (_videoViewer) {
			_videoViewer->stop();
			_videoViewer.reset();
		}
		_videoViewerPeerId = 0;
		_videoViewerMsgId = 0;
		_videoViewerDocId = 0;
		_videoViewerFileName.clear();
		_videoViewerCaption.clear();
		_videoViewerLocalPath.clear();
		_videoViewerDocDurationMs = 0;
		_videoViewerDefaultW = 0;
		_videoViewerDefaultH = 0;
		ReleaseGpuTextureSlot("frame:vview");
		EmitVideoViewerState(true);
		return;
	}
	if (!_videoViewer) {
		return;
	}
	if (action == "play") {
		if (_videoViewer->paused()) {
			_videoViewer->resume();
		} else if (!_videoViewer->active()) {
			_videoViewer->play(_videoViewerOptions);
		}
		EmitVideoViewerState(true);
	} else if (action == "pause") {
		_videoViewer->pause();
		EmitVideoViewerState(true);
	} else if (action == "resume") {
		_videoViewer->resume();
		EmitVideoViewerState(true);
	} else if (action == "toggle") {
		if (_videoViewer->paused()) {
			_videoViewer->resume();
		} else if (_videoViewer->active()) {
			_videoViewer->pause();
		} else {
			_videoViewer->play(_videoViewerOptions);
		}
		EmitVideoViewerState(true);
	} else if (action == "seek_ms") {
		const bool wasPaused = _videoViewer->paused();
		_videoViewerOptions.position = std::max<crl::time>(
			0,
			static_cast<crl::time>(value));
		_videoViewer->play(_videoViewerOptions);
		if (wasPaused && _videoViewer->active()) {
			_videoViewer->pause();
		}
		EmitVideoViewerState(true);
	} else if (action == "speed") {
		const double clamped = std::clamp(
			value,
			Media::kSpeedMin,
			Media::kSpeedMax);
		_videoViewerOptions.speed = clamped;
		Core::App().settings().setVideoPlaybackSpeed(clamped);
		Core::App().saveSettingsDelayed();
		_videoViewer->setSpeed(clamped);
		EmitVideoViewerState(true);
	} else if (action == "volume") {
		const double clamped = std::clamp(value, 0.0, 1.0);
		if (clamped > 0.001) {
			gVideoViewerLastNonZeroVolume = clamped;
		}
		_videoViewerOptions.volume = clamped;
		_videoViewer->setVolume(clamped);
		EmitVideoViewerState(true);
	} else if (action == "mute") {
		const bool wantMute = (value > 0.0);
		if (wantMute) {
			if (_videoViewerOptions.volume > 0.001) {
				gVideoViewerLastNonZeroVolume = _videoViewerOptions.volume;
			}
			_videoViewerOptions.volume = 0.0;
		} else {
			_videoViewerOptions.volume = std::clamp(
				gVideoViewerLastNonZeroVolume > 0.001
					? gVideoViewerLastNonZeroVolume
					: 1.0,
				0.0,
				1.0);
		}
		_videoViewer->setVolume(_videoViewerOptions.volume);
		EmitVideoViewerState(true);
	} else if (action == "loop") {
		_videoViewerOptions.loop = (value > 0.0);
		EmitVideoViewerState(true);
	}
}

void CoreBridgeController::PumpVideoViewerFrame() {
	if (!_videoViewer || !FlutterBridge::IsHostWindowActive()) {
		return;
	}
	const auto &player = _videoViewer->player();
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
	QImage img = _videoViewer->frame(req);
	_videoViewer->markFrameShown();
	if (!img.isNull()) {
		EmitRgbaFrameUnified("frame:vview", std::move(img), 1280, true);
	}
}

void CoreBridgeController::EmitVideoViewerState(
		bool force,
		const QString &error) {
	const auto now = crl::now();
	if (!force && (now - _videoViewerLastStateMs) < 100) {
		return;
	}
	_videoViewerLastStateMs = now;

	bool active = (_videoViewer != nullptr);
	bool playing = false;
	bool paused = false;
	bool buffering = false;
	bool finished = false;
	bool stopped = !active;
	qint64 positionMs = 0;
	qint64 durationMs = static_cast<qint64>(_videoViewerDocDurationMs);
	double speed = _videoViewerOptions.speed;
	double volume = _videoViewerOptions.volume;
	int width = _videoViewerDefaultW;
	int height = _videoViewerDefaultH;

	if (_videoViewer) {
		const auto &p = _videoViewer->player();
		playing = p.playing() && !p.buffering();
		paused = p.paused();
		buffering = p.buffering();
		finished = p.finished();
		stopped = !p.active();
		speed = p.speed();
		const auto vs = p.videoSize();
		if (!vs.isEmpty()) {
			width = vs.width();
			height = vs.height();
		}
		const auto st = p.prepareLegacyState();
		const int64 freq = (st.frequency > 0)
			? st.frequency
			: Media::Player::kDefaultFrequency;
		if (st.position > 0 && st.position != Media::kTimeUnknown) {
			positionMs = static_cast<qint64>((st.position * 1000) / freq);
		}
		if (st.length > 0 && st.length != Media::kTimeUnknown) {
			durationMs = static_cast<qint64>((st.length * 1000) / freq);
		}
		if (finished && durationMs > 0) {
			positionMs = durationMs;
		}
	}

	QJsonObject o;
	o[u"active"_q] = active;
	o[u"peerId"_q] = QString::number(static_cast<qulonglong>(_videoViewerPeerId));
	o[u"msgId"_q] = QString::number(_videoViewerMsgId);
	o[u"docId"_q] = QString::number(static_cast<qulonglong>(_videoViewerDocId));
	o[u"fileName"_q] = _videoViewerFileName;
	o[u"caption"_q] = _videoViewerCaption;
	o[u"localPath"_q] = _videoViewerLocalPath;
	o[u"playing"_q] = playing;
	o[u"paused"_q] = paused;
	o[u"buffering"_q] = buffering;
	o[u"finished"_q] = finished;
	o[u"stopped"_q] = stopped;
	o[u"muted"_q] = (volume <= 0.001);
	o[u"loop"_q] = _videoViewerOptions.loop;
	o[u"positionMs"_q] = positionMs;
	o[u"durationMs"_q] = durationMs;
	o[u"speed"_q] = speed;
	o[u"volume"_q] = volume;
	o[u"width"_q] = width;
	o[u"height"_q] = height;
	o[u"error"_q] = error;
	PostJsonEvent("video_viewer_state", ToUtf8Json(o));
}

} // namespace FlutterBridge::detail
