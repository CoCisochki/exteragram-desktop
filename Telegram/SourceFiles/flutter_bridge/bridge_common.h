#pragma once

#include "flutter_bridge/bridge_controller.h"

#include "data/data_channel.h"
#include "data/data_session.h"
#include "data/data_user.h"

#include <cmath>
#include <optional>

namespace FlutterBridge::detail {

inline bool PeerInputValid(PeerData *peer) {
	if (!peer) {
		return false;
	}
	if (const auto *channel = peer->asChannel()) {
		return channel->accessHash() != 0
			|| (!channel->isLoaded()
				&& channel->owner().messageWithPeer(channel->id) != nullptr);
	}
	if (const auto *user = peer->asUser()) {
		return user->isSelf()
			|| user->accessHash() != 0
			|| (!user->isLoaded()
				&& user->owner().messageWithPeer(user->id) != nullptr);
	}
	return true;
}

inline bool HasValidPeerInput(PeerData *peer) {
	return PeerInputValid(peer);
}

inline std::optional<int64_t> ParseExactInt64(const QJsonValue &v) {
	if (v.isString()) {
		bool ok = false;
		const auto n = v.toString().trimmed().toLongLong(&ok);
		return ok
			? std::optional<int64_t>(static_cast<int64_t>(n))
			: std::nullopt;
	}
	if (v.isDouble()) {
		const double d = v.toDouble();
		constexpr double kMaxExact = 9007199254740991.0; // 2^53 - 1
		if (!std::isfinite(d)
				|| std::floor(d) != d
				|| d < -kMaxExact
				|| d > kMaxExact) {
			return std::nullopt;
		}
		return static_cast<int64_t>(d);
	}
	return std::nullopt;
}

void ResetDialogsFoldersBridgeStateImpl();
void ResetWalletBridgeStateImpl();

void CacheTopicMessageCount(
	Main::Session *session,
	PeerId peerId,
	MsgId topicRootId,
	int count);
void EnsureTopicMessageCountRequested(
	Main::Session *session,
	PeerData *peer,
	Data::ForumTopic *topic,
	const std::shared_ptr<bool> &alive,
	Fn<void()> onLoaded);
void OpenUniqueGiftBySlugFromBridge(
	CoreBridgeController &ctrl,
	not_null<Main::Session*> session,
	const QString &slug,
	const std::shared_ptr<bool> &alive);

} // namespace FlutterBridge::detail
