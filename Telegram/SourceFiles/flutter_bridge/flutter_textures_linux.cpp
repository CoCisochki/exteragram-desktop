#include "flutter_bridge/platform_texture_host.h"

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <limits>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

#include <flutter_linux/flutter_linux.h>

namespace FlutterBridge {
namespace {

struct PixelSlot {
	std::vector<uint8_t> pixels;
	uint32_t width = 0;
	uint32_t height = 0;
};

struct _TgRgbaTexture {
	FlPixelBufferTexture parent_instance;
	std::mutex *mutex;
	std::array<PixelSlot, 3> *slots;
	int *latestReady;
	int *activeRead;
};

G_DECLARE_FINAL_TYPE(TgRgbaTexture, tg_rgba_texture, TG, RGBA_TEXTURE, FlPixelBufferTexture)
G_DEFINE_TYPE(TgRgbaTexture, tg_rgba_texture, fl_pixel_buffer_texture_get_type())

gboolean TgRgbaTextureCopyPixels(
		FlPixelBufferTexture *texture,
		const uint8_t **outBuffer,
		uint32_t *width,
		uint32_t *height,
		GError **) {
	auto *self = TG_RGBA_TEXTURE(texture);
	if (!self || !self->mutex || !self->slots || !self->latestReady || !self->activeRead) {
		return FALSE;
	}
	std::lock_guard<std::mutex> lock(*self->mutex);
	const int ready = *self->latestReady;
	if (ready < 0 || ready >= 3) {
		return FALSE;
	}
	const auto &slot = (*self->slots)[ready];
	if (slot.width == 0 || slot.height == 0 || slot.pixels.empty()) {
		return FALSE;
	}
	*self->activeRead = ready;
	*outBuffer = slot.pixels.data();
	*width = slot.width;
	*height = slot.height;
	return TRUE;
}

void TgRgbaTextureFinalize(GObject *object) {
	auto *self = TG_RGBA_TEXTURE(object);
	delete self->mutex;
	self->mutex = nullptr;
	delete self->slots;
	self->slots = nullptr;
	delete self->latestReady;
	self->latestReady = nullptr;
	delete self->activeRead;
	self->activeRead = nullptr;
	G_OBJECT_CLASS(tg_rgba_texture_parent_class)->finalize(object);
}

void tg_rgba_texture_class_init(TgRgbaTextureClass *klass) {
	FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels = TgRgbaTextureCopyPixels;
	G_OBJECT_CLASS(klass)->finalize = TgRgbaTextureFinalize;
}

void tg_rgba_texture_init(TgRgbaTexture *self) {
	self->mutex = new std::mutex();
	self->slots = new std::array<PixelSlot, 3>();
	self->latestReady = new int(-1);
	self->activeRead = new int(-1);
}

FlTextureRegistrar *gRegistrar = nullptr;
std::mutex gRegistrarOpMutex;
std::mutex gRegistryMutex;
std::unordered_map<int64_t, TgRgbaTexture*> gTextures;

std::string ReadSmallFile(const std::string &path) {
	std::ifstream f(path);
	if (!f) {
		return {};
	}
	std::string s;
	std::getline(f, s);
	while (!s.empty() && (s.back() == '\n' || s.back() == '\r' || s.back() == ' ')) {
		s.pop_back();
	}
	return s;
}

} // namespace

void SetLinuxTextureRegistrar(FlTextureRegistrar *registrar) {
	FlTextureRegistrar *oldRegistrar = nullptr;
	if (registrar) {
		g_object_ref(registrar);
	}
	{
		// Lock order: gRegistrarOpMutex before gRegistryMutex.
		std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		oldRegistrar = gRegistrar;
		gRegistrar = registrar;
	}
	if (oldRegistrar) {
		g_object_unref(oldRegistrar);
	}
}

int64_t HostCreateRgbaTexture(const std::string &) {
	std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
	FlTextureRegistrar *registrar = nullptr;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		if (!gRegistrar) {
			return 0;
		}
		registrar = FL_TEXTURE_REGISTRAR(g_object_ref(gRegistrar));
	}
	auto *tex = TG_RGBA_TEXTURE(g_object_new(tg_rgba_texture_get_type(), nullptr));
	if (!fl_texture_registrar_register_texture(registrar, FL_TEXTURE(tex))) {
		g_object_unref(tex);
		g_object_unref(registrar);
		return 0;
	}
	const int64_t id = fl_texture_get_id(FL_TEXTURE(tex));
	if (id <= 0) {
		fl_texture_registrar_unregister_texture(registrar, FL_TEXTURE(tex));
		g_object_unref(tex);
		g_object_unref(registrar);
		return 0;
	}
	bool inserted = false;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		if (gRegistrar == registrar) {
			gTextures[id] = tex;
			inserted = true;
		}
	}
	if (!inserted) {
		fl_texture_registrar_unregister_texture(registrar, FL_TEXTURE(tex));
		g_object_unref(tex);
		g_object_unref(registrar);
		return 0;
	}
	g_object_unref(registrar);
	return id;
}

bool HostPushRgbaTextureFrame(
		int64_t textureId,
		const uint8_t *rgbaPremul,
		uint32_t width,
		uint32_t height,
		uint32_t strideBytes) {
	if (textureId <= 0 || !rgbaPremul || width == 0 || height == 0
			|| width > (std::numeric_limits<uint32_t>::max() / 4)) {
		return false;
	}
	const size_t rowBytes = static_cast<size_t>(width) * 4;
	if (static_cast<size_t>(strideBytes) < rowBytes
			|| static_cast<size_t>(height) > (std::numeric_limits<size_t>::max() / rowBytes)) {
		return false;
	}
	TgRgbaTexture *tex = nullptr;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		const auto it = gTextures.find(textureId);
		if (it == gTextures.end() || !gRegistrar) {
			return false;
		}
		tex = it->second;
		g_object_ref(tex);
	}
	bool ok = false;
	{
		std::lock_guard<std::mutex> lock(*tex->mutex);
		int writeIdx = 0;
		for (int i = 0; i < 3; ++i) {
			if (i != *tex->activeRead && i != *tex->latestReady) {
				writeIdx = i;
				break;
			}
		}
		auto &slot = (*tex->slots)[writeIdx];
		const size_t total = rowBytes * static_cast<size_t>(height);
		if (slot.pixels.size() != total) {
			slot.pixels.resize(total);
		}
		if (static_cast<size_t>(strideBytes) == rowBytes) {
			std::memcpy(slot.pixels.data(), rgbaPremul, total);
		} else {
			for (uint32_t y = 0; y < height; ++y) {
				std::memcpy(
					slot.pixels.data() + static_cast<size_t>(y) * rowBytes,
					rgbaPremul + static_cast<size_t>(y) * strideBytes,
					rowBytes);
			}
		}
		slot.width = width;
		slot.height = height;
		*tex->latestReady = writeIdx;
		ok = true;
	}
	if (ok) {
		std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
		FlTextureRegistrar *registrar = nullptr;
		{
			std::lock_guard<std::mutex> lock(gRegistryMutex);
			const auto it = gTextures.find(textureId);
			if (gRegistrar && it != gTextures.end() && it->second == tex) {
				registrar = FL_TEXTURE_REGISTRAR(g_object_ref(gRegistrar));
			} else {
				ok = false;
			}
		}
		if (registrar) {
			fl_texture_registrar_mark_texture_frame_available(registrar, FL_TEXTURE(tex));
			g_object_unref(registrar);
		}
	}
	g_object_unref(tex);
	return ok;
}

void HostDestroyRgbaTexture(int64_t textureId) {
	if (textureId <= 0) {
		return;
	}
	std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
	FlTextureRegistrar *registrar = nullptr;
	TgRgbaTexture *tex = nullptr;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		const auto it = gTextures.find(textureId);
		if (it == gTextures.end()) {
			return;
		}
		if (gRegistrar) {
			registrar = FL_TEXTURE_REGISTRAR(g_object_ref(gRegistrar));
		}
		tex = it->second;
		gTextures.erase(it);
	}
	if (registrar) {
		fl_texture_registrar_unregister_texture(registrar, FL_TEXTURE(tex));
		g_object_unref(registrar);
	}
	g_object_unref(tex);
}

void HostDestroyAllRgbaTextures() {
	std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
	FlTextureRegistrar *registrar = nullptr;
	std::vector<TgRgbaTexture*> doomed;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		registrar = gRegistrar;
		gRegistrar = nullptr;
		doomed.reserve(gTextures.size());
		for (auto &[_, tex] : gTextures) {
			doomed.push_back(tex);
		}
		gTextures.clear();
	}
	for (auto *tex : doomed) {
		if (registrar) {
			fl_texture_registrar_unregister_texture(registrar, FL_TEXTURE(tex));
		}
		g_object_unref(tex);
	}
	if (registrar) {
		g_object_unref(registrar);
	}
}

std::string HostGetGpuHint() {
	if (const char *soft = std::getenv("LIBGL_ALWAYS_SOFTWARE")) {
		if (std::strcmp(soft, "1") == 0 || std::strcmp(soft, "true") == 0) {
			return "llvmpipe";
		}
	}
	if (const char *gallium = std::getenv("GALLIUM_DRIVER")) {
		if (std::strcmp(gallium, "llvmpipe") == 0 || std::strcmp(gallium, "softpipe") == 0) {
			return gallium;
		}
	}
	for (int i = 0; i < 4; ++i) {
		const auto vendor = ReadSmallFile(
			"/sys/class/drm/card" + std::to_string(i) + "/device/vendor");
		if (vendor == "0x10de") {
			return "NVIDIA";
		}
		if (vendor == "0x1002") {
			return "AMD Radeon";
		}
		if (vendor == "0x8086") {
			return "Intel";
		}
	}
	return {};
}

uint64_t HostGetTotalRamMb() {
	return 0;
}

} // namespace FlutterBridge
