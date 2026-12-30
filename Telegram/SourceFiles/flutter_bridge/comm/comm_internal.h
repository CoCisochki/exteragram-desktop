#pragma once

#include "flutter_bridge/bridge_controller.h"

namespace FlutterBridge::detail {

int64_t EncodeAdminRights(ChatAdminRights flags);
ChatAdminRights DecodeAdminRights(int64_t mask);
int64_t EncodeDefaultRestrictions(ChatRestrictions flags);
ChatRestrictions DecodeDefaultRestrictions(int64_t mask);

} // namespace FlutterBridge::detail
