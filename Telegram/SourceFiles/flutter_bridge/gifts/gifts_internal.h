#pragma once

#include "flutter_bridge/bridge_controller.h"

#include <QJsonObject>
#include <QString>

#include <memory>
#include <optional>

namespace FlutterBridge::detail {

QString SerializeSavedStarGiftId(const Data::SavedStarGift &gift);

std::optional<MTPInputSavedStarGift> ParseInputSavedStarGift(
	not_null<Main::Session*> session,
	const QString &savedId);

void SerializeStarGiftFields(
	CoreBridgeController &ctrl,
	not_null<Main::Session*> session,
	const Data::StarGift &info,
	const Data::SavedStarGift *saved,
	QJsonObject &o,
	PeerData *targetPeer = nullptr);

void SubmitStarGiftStarsInvoice(
	not_null<Main::Session*> session,
	const std::shared_ptr<bool> &alive,
	const MTPInputInvoice &invoice,
	Fn<void(bool ok, const QString &error)> done);

} // namespace FlutterBridge::detail
