#pragma once

#include <functional>

namespace FlutterBridge {

bool StartHost(std::function<void()> onWindowClosed);
bool ActivateHost();
void HideHost();
bool IsHostWindowVisible();
void ShutdownHost();

} // namespace FlutterBridge
