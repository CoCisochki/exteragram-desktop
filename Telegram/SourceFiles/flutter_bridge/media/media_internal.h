#pragma once

#include "flutter_bridge/bridge_common.h"

namespace FlutterBridge::detail {

PhotoData *ResolveItemPhoto(not_null<HistoryItem*> item);
void EmitMediaError(const char *action, const char *error);
void ReleaseActiveVnoteSlot();
void ResetPendingVoiceSeek();
void ResetEmittedPhotoThumbPlaceholders();

} // namespace FlutterBridge::detail
