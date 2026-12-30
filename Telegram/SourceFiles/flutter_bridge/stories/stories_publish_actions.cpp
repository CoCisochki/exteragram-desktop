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

} // namespace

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
