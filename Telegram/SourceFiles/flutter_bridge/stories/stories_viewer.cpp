#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"

#include "api/api_editing.h"
#include "api/api_stories.h"
#include "base/random.h"
#include "calls/calls_emoji_fingerprint.h"
#include "data/data_forum_icons.h"
#include "data/data_msg_id.h"
#include "data/data_photo.h"
#include "data/data_photo_media.h"
#include "data/data_statistics.h"
#include "data/data_statistics_chart.h"
#include "data/data_statistics_lists.h"
#include "data/data_web_page.h"
#include "history/history.h"
#include "history/history_item.h"
#include "history/history_item_components.h"
#include "media/media_video_encode.h"
#include "storage/storage_account.h"
#include "webrtc/webrtc_video_track.h"

#include <tgcalls/desktop_capturer/DesktopCaptureSourceManager.h>

#include <cstring>

namespace FlutterBridge::detail {
namespace {

std::vector<std::string> gStoryDocOrder;

} // namespace

void ResetStoryDocOrder() {
	gStoryDocOrder.clear();
}

// ---------------------------------------------------------------------------
// 4C. Stories
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadStories(bool hidden) {
	if (!_session) {
		return;
	}
	const auto list = hidden
		? Data::StorySourcesList::Hidden
		: Data::StorySourcesList::NotHidden;
	if (_storiesHiddenMode != hidden) {
		_storiesLifetime.destroy();
		_storiesSubscribed = false;
		_storiesHiddenMode = hidden;
	}
	auto &stories = _session->data().stories();
	if (!_storiesSubscribed) {
		_storiesSubscribed = true;
		stories.sourcesChanged(list) | rpl::on_next([this, list] {
			EmitStoriesSources(list == Data::StorySourcesList::Hidden);
		}, _storiesLifetime);
	}
	stories.loadMore(list);
	EmitStoriesSources(hidden);
}

void CoreBridgeController::EmitStoriesSources(bool hidden) {
	if (!_session) {
		return;
	}
	const auto list = hidden
		? Data::StorySourcesList::Hidden
		: Data::StorySourcesList::NotHidden;
	QJsonArray arr;
	for (const auto &info : _session->data().stories().sources(list)) {
		auto *peer = _session->data().peerLoaded(info.id);
		if (!peer) {
			continue;
		}
		QJsonObject o;
		o[u"peerId"_q] = QString::number(peer->id.value);
		o[u"name"_q] = peer->name();
		o[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
		o[u"initials"_q] = PeerInitials(peer->name());
		o[u"hasAvatar"_q] = peer->hasUserpic();
		o[u"count"_q] = static_cast<int>(info.count);
		o[u"unreadCount"_q] = static_cast<int>(info.unreadCount);
		o[u"premium"_q] = (info.premium != 0);
		arr.append(o);
	}
	QJsonObject out;
	out[u"hidden"_q] = hidden;
	out[u"sources"_q] = arr;
	PostJsonEvent("stories_sources", ToUtf8Json(out));
}

void CoreBridgeController::OpenPeerStories(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto &stories = _session->data().stories();
	const auto *src = stories.source(peerId);
	if (!src) {
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		stories.requestPeerStories(peer, [this, alive, capturedSession, peerId] {
			if (!*alive || _session != capturedSession || !_session) return;
			EmitPeerStories(peerId);
		});
		return;
	}
	EmitPeerStories(peerId);
}

void CoreBridgeController::EmitPeerStories(PeerId peerId) {
	if (!_session || !peerId) {
		return;
	}
	auto *peer = _session->data().peerLoaded(peerId);
	if (!peer) {
		return;
	}
	auto &stories = _session->data().stories();
	const auto *src = stories.source(peerId);
	if (!src) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	QJsonArray arr;
	bool resolving = false;
	for (const auto &entry : src->ids) {
		const FullStoryId fullId{ peerId, entry.id };
		const auto looked = stories.lookup(fullId);
		if (!looked) {
			if (looked.error() == Data::NoStory::Unknown && !resolving) {
				resolving = true;
				stories.resolve(fullId, [this, alive, capturedSession, peerId] {
					if (!*alive || _session != capturedSession || !_session) return;
					EmitPeerStories(peerId);
				});
			}
			continue;
		}
		const auto story = *looked;
		QJsonObject o;
		o[u"id"_q] = static_cast<int>(story->id());
		o[u"date"_q] = static_cast<qint64>(story->date());
		o[u"expires"_q] = static_cast<qint64>(story->expires());
		o[u"caption"_q] = story->caption().text;
		o[u"isVideo"_q] = (story->document() != nullptr);
		o[u"unread"_q] = stories.isUnread(story);
		o[u"views"_q] = story->views();
		o[u"reactions"_q] = story->reactions();
		o[u"sentEmoji"_q] = story->sentReactionId().emoji();
		o[u"canDelete"_q] = story->canDelete();
		o[u"inProfile"_q] = story->inProfile();
		o[u"pinned"_q] = story->pinnedToTop();
		o[u"forwards"_q] = story->forwards();

		QJsonArray areasArr;
		const auto makeArea = [](const Data::StoryArea &area, const QString &type) {
			QJsonObject a;
			a[u"x"_q] = area.geometry.x();
			a[u"y"_q] = area.geometry.y();
			a[u"w"_q] = area.geometry.width();
			a[u"h"_q] = area.geometry.height();
			a[u"rotation"_q] = area.rotation;
			a[u"type"_q] = type;
			return a;
		};
		for (const auto &loc : story->locations()) {
			auto a = makeArea(loc.area, u"location"_q);
			a[u"title"_q] = loc.title;
			if (!loc.address.isEmpty()) {
				a[u"address"_q] = loc.address;
			}
			a[u"lat"_q] = loc.point.lat();
			a[u"lon"_q] = loc.point.lon();
			areasArr.append(a);
		}
		for (const auto &sr : story->suggestedReactions()) {
			auto a = makeArea(sr.area, u"reaction"_q);
			const auto em = sr.reaction.emoji();
			a[u"emoji"_q] = em;
			if (sr.reaction.custom()) {
				a[u"customEmojiDocId"_q] = QString::number(sr.reaction.custom());
			}
			a[u"count"_q] = sr.count;
			areasArr.append(a);
		}
		for (const auto &cp : story->channelPosts()) {
			auto a = makeArea(cp.area, u"channel_post"_q);
			a[u"peerId"_q] = QString::number(cp.itemId.peer.value);
			a[u"msgId"_q] = static_cast<qint64>(cp.itemId.msg.bare);
			if (auto *cpPeer = _session->data().peerLoaded(cp.itemId.peer)) {
				a[u"title"_q] = cpPeer->name();
			}
			areasArr.append(a);
		}
		for (const auto &ua : story->urlAreas()) {
			auto a = makeArea(ua.area, u"url"_q);
			a[u"url"_q] = ua.url;
			a[u"title"_q] = ua.url;
			areasArr.append(a);
		}
		for (const auto &wa : story->weatherAreas()) {
			auto a = makeArea(wa.area, u"weather"_q);
			const double tempC = wa.millicelsius / 1000.0;
			a[u"emoji"_q] = wa.emoji;
			a[u"temperatureC"_q] = tempC;
			a[u"title"_q] = QString::number(tempC, 'f', 1) + u"°C"_q;
			areasArr.append(a);
		}
		o[u"areas"_q] = areasArr;
		arr.append(o);
	}
	QJsonObject out;
	out[u"peerId"_q] = QString::number(peerId.value);
	out[u"peerName"_q] = peer->name();
	out[u"stories"_q] = arr;
	PostJsonEvent("peer_stories", ToUtf8Json(out));
}

void CoreBridgeController::MarkStoryRead(int64_t peerIdRaw, int32_t storyId) {
	if (!_session || peerIdRaw == 0 || storyId <= 0) {
		return;
	}
	if (FlutterBridge::AyuShouldSuppressStoryRead()) {
		return;
	}
	_session->data().stories().markAsRead(
		FullStoryId{ PeerId(static_cast<uint64>(peerIdRaw)), storyId },
		true);
}

void CoreBridgeController::ReactStory(
		int64_t peerIdRaw,
		int32_t storyId,
		const std::string &emojiUtf8) {
	if (!_session || peerIdRaw == 0 || storyId <= 0) {
		return;
	}
	const auto emoji = QString::fromStdString(emojiUtf8);
	const Data::ReactionId rid = emoji.isEmpty()
		? Data::ReactionId()
		: Data::ReactionId{ emoji };
	_session->data().stories().sendReaction(
		FullStoryId{ PeerId(static_cast<uint64>(peerIdRaw)), storyId },
		rid);
	EmitPeerStories(PeerId(static_cast<uint64>(peerIdRaw)));
}

void CoreBridgeController::RequestStoryMedia(int64_t peerIdRaw, int32_t storyId) {
	if (!_session || peerIdRaw == 0 || storyId <= 0) {
		return;
	}
	const auto peerId = PeerId(static_cast<uint64>(peerIdRaw));
	const auto key = "story:" + std::to_string(peerId.value)
		+ ":" + std::to_string(storyId);
	const auto looked = _session->data().stories().lookup(
		FullStoryId{ peerId, storyId });
	if (!looked) {
		return;
	}
	const auto story = *looked;
	const FullStoryId fullId{ peerId, storyId };
	if (auto *photo = story->photo()) {
		auto view = photo->createMediaView();
		while (_storyPhotoViews.size() >= 32) {
			_storyPhotoViews.erase(_storyPhotoViews.begin());
		}
		_storyPhotoViews[key] = view;
		photo->load(Data::FileOriginStory(peerId, storyId));
		if (const auto *img = view->image(Data::PhotoSize::Large)
				? view->image(Data::PhotoSize::Large)
				: view->image(Data::PhotoSize::Small)) {
			const auto bytes = EncodePhotoForBridge(img->original(), true);
			if (!bytes.isEmpty()) {
				FlutterBridge::PostMediaBytesEvent(
					key,
					reinterpret_cast<const uint8_t*>(bytes.constData()),
					static_cast<size_t>(bytes.size()));
				return;
			}
		}
		_pendingStoryMedia[key] = fullId;
	} else if (auto *doc = story->document()) {
		auto view = doc->createMediaView();
		gStoryDocOrder.erase(
			std::remove(gStoryDocOrder.begin(), gStoryDocOrder.end(), key),
			gStoryDocOrder.end());
		if (_storyDocViews.find(key) == _storyDocViews.end()) {
			while (_storyDocViews.size() >= 32) {
				bool erased = false;
				while (!gStoryDocOrder.empty()) {
					const auto evict = std::move(gStoryDocOrder.front());
					gStoryDocOrder.erase(gStoryDocOrder.begin());
					if (_storyDocViews.erase(evict) > 0) {
						erased = true;
						break;
					}
				}
				if (!erased) {
					_storyDocViews.erase(_storyDocViews.begin());
				}
			}
		}
		gStoryDocOrder.push_back(key);
		_storyDocViews[key] = view;
		doc->loadThumbnail(Data::FileOriginStory(peerId, storyId));
		if (const auto *img = view->thumbnail()) {
			const auto bytes = EncodePhotoForBridge(img->original(), true);
			if (!bytes.isEmpty()) {
				FlutterBridge::PostMediaBytesEvent(
					key,
					reinterpret_cast<const uint8_t*>(bytes.constData()),
					static_cast<size_t>(bytes.size()));
				return;
			}
		}
		_pendingStoryMedia[key] = fullId;
	}
}

void CoreBridgeController::StopStoryViewer(bool emitState) {
	_storyViewerLifetime.destroy();
	if (_storyViewer) {
		_storyViewer->stop();
		_storyViewer.reset();
	}
	ReleaseGpuTextureSlot("frame:story");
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

} // namespace FlutterBridge::detail

namespace FlutterBridge {

using detail::TryController;

void DispatchLoadStories(bool hidden) {
	DispatchOnQtMain([hidden] {
		if (auto *c = TryController()) c->LoadStories(hidden);
	});
}

void DispatchOpenPeerStories(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->OpenPeerStories(peerIdRaw);
	});
}

void DispatchMarkStoryRead(int64_t peerIdRaw, int32_t storyId) {
	DispatchOnQtMain([peerIdRaw, storyId] {
		if (auto *c = TryController()) c->MarkStoryRead(peerIdRaw, storyId);
	});
}

void DispatchReactStory(int64_t peerIdRaw, int32_t storyId, std::string emojiUtf8) {
	DispatchOnQtMain([peerIdRaw, storyId, emojiUtf8 = std::move(emojiUtf8)] {
		if (auto *c = TryController()) c->ReactStory(peerIdRaw, storyId, emojiUtf8);
	});
}

void DispatchRequestStoryMedia(int64_t peerIdRaw, int32_t storyId) {
	DispatchOnQtMain([peerIdRaw, storyId] {
		if (auto *c = TryController()) c->RequestStoryMedia(peerIdRaw, storyId);
	});
}

} // namespace FlutterBridge
