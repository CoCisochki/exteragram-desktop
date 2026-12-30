#pragma once

#include <atomic>
#include <memory>

namespace FlutterBridge::detail {

class CoreBridgeController;

extern std::atomic<bool> gBridgeShuttingDown;
extern std::unique_ptr<CoreBridgeController> gController;

} // namespace FlutterBridge::detail
