#include "flutter_bridge/platform_texture_host.h"
#include "flutter_bridge/win/flutter_win_internal.h"

#include <array>
#include <cstdint>
#include <cstring>
#include <cwchar>
#include <limits>
#include <memory>
#include <mutex>
#include <new>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include <dxgi.h>
#include <flutter_texture_registrar.h>
#include <flutter_windows.h>

namespace FlutterBridge {
namespace {

constexpr uint32_t kMaxTextureDimension = 16384;

const GUID kIidIdxgifactory1 = {
	0x770aae78, 0xf26f, 0x4dba,
	{ 0xa8, 0x29, 0x25, 0x3c, 0x83, 0xd1, 0xb3, 0x87 }
};

struct PixelSlot {
	std::vector<uint8_t> pixels;
	uint32_t width = 0;
	uint32_t height = 0;
	uint32_t inUseCount = 0;
};

struct TextureState {
	std::mutex mutex;
	std::array<PixelSlot, 3> slots;
	int latestReady = -1;
};

struct RegistrarContext {
	std::shared_ptr<TextureState> state;
};

struct ActiveBuffer {
	FlutterDesktopPixelBuffer buffer{};
	std::shared_ptr<TextureState> state;
	int slotIndex = -1;
};

struct TextureEntry {
	std::shared_ptr<TextureState> state;
	RegistrarContext *registrarCtx = nullptr;
};

FlutterDesktopTextureRegistrarRef gRegistrar = nullptr;
// Lock order: gRegistrarOpMutex before gRegistryMutex. Never nest state->mutex.
std::mutex gRegistrarOpMutex;
std::mutex gRegistryMutex;
std::unordered_map<int64_t, TextureEntry> gTextures;

void OnReleasePixelBuffer(void *releaseContext) {
	auto *active = static_cast<ActiveBuffer*>(releaseContext);
	if (!active) {
		return;
	}
	if (active->state && active->slotIndex >= 0 && active->slotIndex < 3) {
		std::lock_guard<std::mutex> lock(active->state->mutex);
		auto &slot = active->state->slots[active->slotIndex];
		if (slot.inUseCount > 0) {
			--slot.inUseCount;
		}
	}
	delete active;
}

const FlutterDesktopPixelBuffer *OnCopyPixelBuffer(
		size_t,
		size_t,
		void *userData) {
	auto *ctx = static_cast<RegistrarContext*>(userData);
	if (!ctx || !ctx->state) {
		return nullptr;
	}
	auto *active = new (std::nothrow) ActiveBuffer();
	if (!active) {
		return nullptr;
	}
	{
		std::lock_guard<std::mutex> lock(ctx->state->mutex);
		const int ready = ctx->state->latestReady;
		if (ready < 0 || ready >= 3) {
			delete active;
			return nullptr;
		}
		auto &slot = ctx->state->slots[ready];
		if (slot.width == 0 || slot.height == 0 || slot.pixels.empty()) {
			delete active;
			return nullptr;
		}
		++slot.inUseCount;
		active->state = ctx->state;
		active->slotIndex = ready;
		active->buffer.buffer = slot.pixels.data();
		active->buffer.width = static_cast<size_t>(slot.width);
		active->buffer.height = static_cast<size_t>(slot.height);
		active->buffer.release_callback = OnReleasePixelBuffer;
		active->buffer.release_context = active;
	}
	return &active->buffer;
}

void OnUnregisterComplete(void *userData) {
	delete static_cast<RegistrarContext*>(userData);
}

} // namespace

void SetWinTextureRegistrar(FlutterDesktopTextureRegistrarRef registrar) {
	std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
	std::lock_guard<std::mutex> lock(gRegistryMutex);
	gRegistrar = registrar;
}

int64_t HostCreateRgbaTexture(const std::string &) {
	std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
	FlutterDesktopTextureRegistrarRef registrar = nullptr;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		if (!gRegistrar) {
			return 0;
		}
		registrar = gRegistrar;
	}
	auto state = std::make_shared<TextureState>();
	auto *ctx = new (std::nothrow) RegistrarContext{ state };
	if (!ctx) {
		return 0;
	}
	FlutterDesktopTextureInfo info{};
	info.type = kFlutterDesktopPixelBufferTexture;
	info.pixel_buffer_config.callback = OnCopyPixelBuffer;
	info.pixel_buffer_config.user_data = ctx;

	const int64_t id = FlutterDesktopTextureRegistrarRegisterExternalTexture(
		registrar, &info);
	if (id <= 0) {
		delete ctx;
		return 0;
	}

	bool inserted = false;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		if (gRegistrar == registrar) {
			const auto [it, emplaced] = gTextures.try_emplace(
				id, TextureEntry{ std::move(state), ctx });
			(void)it;
			inserted = emplaced;
		}
	}
	if (!inserted) {
		bool ownsId = false;
		{
			std::lock_guard<std::mutex> lock(gRegistryMutex);
			ownsId = (gTextures.find(id) == gTextures.end());
		}
		if (ownsId) {
			FlutterDesktopTextureRegistrarUnregisterExternalTexture(
				registrar, id, OnUnregisterComplete, ctx);
		} else {
			// Do not unregister a colliding ID still owned by an existing entry.
			delete ctx;
		}
		return 0;
	}
	return id;
}

bool HostPushRgbaTextureFrame(
		int64_t textureId,
		const uint8_t *rgbaPremul,
		uint32_t width,
		uint32_t height,
		uint32_t strideBytes) {
	if (textureId <= 0 || !rgbaPremul
			|| width == 0 || height == 0
			|| width > kMaxTextureDimension || height > kMaxTextureDimension) {
		return false;
	}
	const uint64_t rowBytes64 = static_cast<uint64_t>(width) * 4ULL;
	if (static_cast<uint64_t>(strideBytes) < rowBytes64
			|| static_cast<uint64_t>(height)
				> (std::numeric_limits<size_t>::max() / rowBytes64)) {
		return false;
	}
	const size_t rowBytes = static_cast<size_t>(rowBytes64);
	const size_t total = rowBytes * static_cast<size_t>(height);

	std::shared_ptr<TextureState> state;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		const auto it = gTextures.find(textureId);
		if (it == gTextures.end() || !gRegistrar) {
			return false;
		}
		state = it->second.state;
	}
	if (!state) {
		return false;
	}

	{
		std::lock_guard<std::mutex> lock(state->mutex);
		int writeIdx = -1;
		for (int i = 0; i < 3; ++i) {
			if (state->slots[i].inUseCount == 0 && i != state->latestReady) {
				writeIdx = i;
				break;
			}
		}
		if (writeIdx < 0) {
			// All slots are pinned by the raster thread; drop frame safely.
			return false;
		}
		auto &slot = state->slots[writeIdx];
		if (slot.pixels.size() != total) {
			try {
				slot.pixels.resize(total);
			} catch (...) {
				return false;
			}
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
		state->latestReady = writeIdx;
	}

	std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
	FlutterDesktopTextureRegistrarRef registrar = nullptr;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		const auto it = gTextures.find(textureId);
		if (gRegistrar && it != gTextures.end() && it->second.state == state) {
			registrar = gRegistrar;
		}
	}
	if (!registrar) {
		return false;
	}
	return FlutterDesktopTextureRegistrarMarkExternalTextureFrameAvailable(
		registrar, textureId);
}

void HostDestroyRgbaTexture(int64_t textureId) {
	if (textureId <= 0) {
		return;
	}
	std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
	FlutterDesktopTextureRegistrarRef registrar = nullptr;
	RegistrarContext *ctx = nullptr;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		const auto it = gTextures.find(textureId);
		if (it == gTextures.end()) {
			return;
		}
		registrar = gRegistrar;
		ctx = it->second.registrarCtx;
		gTextures.erase(it);
	}
	if (registrar) {
		FlutterDesktopTextureRegistrarUnregisterExternalTexture(
			registrar, textureId, OnUnregisterComplete, ctx);
	} else {
		delete ctx;
	}
}

void HostDestroyAllRgbaTextures() {
	std::lock_guard<std::mutex> opLock(gRegistrarOpMutex);
	FlutterDesktopTextureRegistrarRef registrar = nullptr;
	std::vector<std::pair<int64_t, RegistrarContext*>> doomed;
	{
		std::lock_guard<std::mutex> lock(gRegistryMutex);
		registrar = gRegistrar;
		doomed.reserve(gTextures.size());
		for (auto &[id, entry] : gTextures) {
			doomed.emplace_back(id, entry.registrarCtx);
		}
		gTextures.clear();
	}
	for (auto &[id, ctx] : doomed) {
		if (registrar) {
			FlutterDesktopTextureRegistrarUnregisterExternalTexture(
				registrar, id, OnUnregisterComplete, ctx);
		} else {
			delete ctx;
		}
	}
}

std::string HostGetGpuHint() {
	IDXGIFactory1 *factory = nullptr;
	if (FAILED(CreateDXGIFactory1(
			kIidIdxgifactory1,
			reinterpret_cast<void**>(&factory))) || !factory) {
		return {};
	}
	bool sawSoftware = false;
	bool foundHardware = false;
	uint64_t bestVram = 0;
	std::wstring bestName;

	for (UINT idx = 0;; ++idx) {
		IDXGIAdapter1 *adapter = nullptr;
		if (FAILED(factory->EnumAdapters1(idx, &adapter))) {
			break;
		}
		if (!adapter) {
			continue;
		}
		DXGI_ADAPTER_DESC1 desc{};
		if (SUCCEEDED(adapter->GetDesc1(&desc))) {
			const bool isSoftware =
				(desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) != 0;
			if (isSoftware) {
				sawSoftware = true;
			} else {
				const uint64_t vram =
					static_cast<uint64_t>(desc.DedicatedVideoMemory);
				if (!foundHardware || vram > bestVram) {
					foundHardware = true;
					bestVram = vram;
					bestName.assign(desc.Description, wcsnlen(desc.Description, 128));
				}
			}
		}
		adapter->Release();
	}
	factory->Release();

	if (foundHardware) {
		return WideToUtf8(bestName);
	}
	return sawSoftware ? std::string("software (warp)") : std::string();
}

uint64_t HostGetTotalRamMb() {
	return GetWinTotalRamMb();
}

} // namespace FlutterBridge
