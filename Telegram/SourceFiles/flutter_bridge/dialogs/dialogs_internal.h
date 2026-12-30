#pragma once

#include "flutter_bridge/bridge_common.h"

#include <QJsonObject>
#include <QString>

class HistoryItem;

namespace Data {
class ChatFilter;
class ForumTopic;
} // namespace Data

namespace FlutterBridge::detail {

int LookupTopicMessageCount(
		Main::Session *session,
		Data::ForumTopic *topic);
void ResetTopicMsgCountCache();
void ResetFolderLinksState();
void PopulateLastMessageExtras(
		CoreBridgeController &ctrl,
		not_null<Main::Session*> session,
		HistoryItem *last,
		QJsonObject &obj);
QString FilterIconKey(const Data::ChatFilter &f);

} // namespace FlutterBridge::detail
