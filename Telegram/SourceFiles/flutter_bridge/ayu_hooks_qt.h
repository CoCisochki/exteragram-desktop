#pragma once

#include "base/basic_types.h"

class HistoryItem;
class QString;

namespace FlutterBridge {

void AyuSnapshotDeletedItem(not_null<HistoryItem*> item);
void AyuSnapshotPreEdit(
	uint64_t peerId,
	int64_t msgId,
	int64_t editedAt,
	const QString &prevText,
	const QString &prevMediaLabel);

} // namespace FlutterBridge
