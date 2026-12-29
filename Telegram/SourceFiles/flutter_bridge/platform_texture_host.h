#pragma once

#include <cstdint>
#include <string>

namespace FlutterBridge {

// Cross-platform external RGBA texture host (Linux: FlPixelBufferTexture,
// Windows: FlutterDesktopPixelBufferTexture). Texture pixels are premultiplied
// RGBA8888, tightly packed per row when strideBytes == width * 4.
int64_t HostCreateRgbaTexture(const std::string &streamKey);
bool HostPushRgbaTextureFrame(
	int64_t textureId,
	const uint8_t *rgbaPremul,
	uint32_t width,
	uint32_t height,
	uint32_t strideBytes);
void HostDestroyRgbaTexture(int64_t textureId);
void HostDestroyAllRgbaTextures();

// Best-effort hardware hint for auto-selecting PerformanceTier (no GL context switch).
std::string HostGetGpuHint();

} // namespace FlutterBridge
