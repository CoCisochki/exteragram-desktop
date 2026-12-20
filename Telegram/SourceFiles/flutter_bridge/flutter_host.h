#pragma once

#include <functional>

namespace FlutterBridge {

bool StartHost(std::function<void()> onWindowClosed);
bool ActivateHost();
void ShutdownHost();

} // namespace FlutterBridge
