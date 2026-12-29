#include "flutter_bridge/flutter_host.h"
#include "flutter_bridge/flutter_bridge_internal.h"

namespace FlutterBridge {

bool StartHost(std::function<void()>) {
	return false;
}

bool ActivateHost() {
	return false;
}

void HideHost() {
}

bool IsHostWindowVisible() {
	return false;
}

void ShutdownHost() {
}

void HostStartDrag() {
}

void HostStartResize(int32_t) {
}

void HostMinimize() {
}

void HostToggleMaximize() {
}

void HostHide() {
}

void HostClose() {
}

void HostPickFile(int64_t, bool) {
}

void HostPasteClipboardImage(int64_t) {
}

void HostPasteClipboardRich() {
}

void HostPickSavePath(int64_t, const std::string &) {
}

void HostOpenWebAppWindow(
		const std::string &,
		const std::string &,
		const std::string &,
		const std::string &) {
}

void HostCloseAllWebAppWindows() {
}

void HostWebViewControl(const std::string &) {
}

} // namespace FlutterBridge
