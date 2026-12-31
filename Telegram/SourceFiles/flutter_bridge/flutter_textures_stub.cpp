#include "flutter_bridge/platform_texture_host.h"

namespace FlutterBridge {

int64_t HostCreateRgbaTexture(const std::string &) {
	return 0;
}

bool HostPushRgbaTextureFrame(
		int64_t,
		const uint8_t *,
		uint32_t,
		uint32_t,
		uint32_t) {
	return false;
}

void HostDestroyRgbaTexture(int64_t) {
}

void HostDestroyAllRgbaTextures() {
}

std::string HostGetGpuHint() {
	return {};
}

uint64_t HostGetTotalRamMb() {
	return 0;
}

} // namespace FlutterBridge
