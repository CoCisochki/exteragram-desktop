#pragma once

#include "flutter_bridge/flutter_bridge_internal.h"
#include "flutter_bridge/platform_texture_host.h"

#include <QtCore/QByteArray>
#include <QtGui/QImage>

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <limits>
#include <mutex>
#include <string>
#include <unordered_map>

namespace FlutterBridge::detail {

inline std::string EscapeTextureJsonKey(const std::string &src) {
	std::string out;
	out.reserve(src.size() + 8);
	for (unsigned char c : src) {
		switch (c) {
		case '"': out += "\\\""; break;
		case '\\': out += "\\\\"; break;
		case '\b': out += "\\b"; break;
		case '\f': out += "\\f"; break;
		case '\n': out += "\\n"; break;
		case '\r': out += "\\r"; break;
		case '\t': out += "\\t"; break;
		default:
			if (c < 0x20) {
				char buf[8];
				std::snprintf(buf, sizeof(buf), "\\u%04x", c);
				out += buf;
			} else {
				out.push_back(static_cast<char>(c));
			}
			break;
		}
	}
	return out;
}

struct TextureSlotEntry {
	int64_t textureId = 0;
	uint32_t width = 0;
	uint32_t height = 0;
	uint64_t lastTouch = 0;
};

inline constexpr size_t kMaxActiveGpuTextures = 24;

inline std::mutex &TextureSlotsMutex() {
	static std::mutex m;
	return m;
}

inline std::unordered_map<std::string, TextureSlotEntry> &TextureSlotsMap() {
	static std::unordered_map<std::string, TextureSlotEntry> map;
	return map;
}

inline uint64_t &TextureSlotsClock() {
	static uint64_t c = 0;
	return c;
}

inline void ReleaseGpuTextureSlot(const std::string &channelKey) {
	int64_t doomedId = 0;
	{
		std::lock_guard<std::mutex> lock(TextureSlotsMutex());
		auto &map = TextureSlotsMap();
		const auto it = map.find(channelKey);
		if (it == map.end()) {
			return;
		}
		doomedId = it->second.textureId;
		map.erase(it);
	}
	if (doomedId > 0) {
		HostDestroyRgbaTexture(doomedId);
		PostJsonEvent(
			"texture_destroy",
			"{\"key\":\"" + EscapeTextureJsonKey(channelKey)
				+ "\",\"textureId\":" + std::to_string(doomedId) + "}");
	}
}

inline void ResetAllGpuTextureSlots() {
	{
		std::lock_guard<std::mutex> lock(TextureSlotsMutex());
		TextureSlotsMap().clear();
	}
	HostDestroyAllRgbaTextures();
}

// Unified premultiplied RGBA8888 frame emitter. When preferTexture is true and
// the platform registrar accepts textures, pixels go straight to the external
// texture (zero Dart_PostCObject_DL copy / decodeImageFromPixels).
inline void EmitRgbaFrameUnified(
		const std::string &fullChannelKey,
		QImage img,
		int maxDim = 0,
		bool preferTexture = true) {
	if (img.isNull()) {
		return;
	}
	if (maxDim > 0 && (img.width() > maxDim || img.height() > maxDim)) {
		img = img.scaled(
			maxDim,
			maxDim,
			Qt::KeepAspectRatio,
			Qt::SmoothTransformation);
	}
	if (img.format() != QImage::Format_RGBA8888_Premultiplied) {
		img = img.convertToFormat(QImage::Format_RGBA8888_Premultiplied);
	}
	const uint32_t w = static_cast<uint32_t>(img.width());
	const uint32_t h = static_cast<uint32_t>(img.height());
	if (w == 0 || h == 0) {
		return;
	}

	if (preferTexture) {
		int64_t textureId = 0;
		bool announce = false;
		std::string evictedKey;
		int64_t evictedId = 0;
		{
			std::lock_guard<std::mutex> lock(TextureSlotsMutex());
			auto &map = TextureSlotsMap();
			auto &tick = TextureSlotsClock();
			const auto it = map.find(fullChannelKey);
			if (it != map.end()) {
				textureId = it->second.textureId;
				it->second.lastTouch = ++tick;
				if (it->second.width != w || it->second.height != h) {
					it->second.width = w;
					it->second.height = h;
					announce = true;
				}
			} else {
				if (map.size() >= kMaxActiveGpuTextures) {
					auto oldest = map.begin();
					for (auto scan = map.begin(); scan != map.end(); ++scan) {
						if (scan->second.lastTouch < oldest->second.lastTouch) {
							oldest = scan;
						}
					}
					if (oldest != map.end()) {
						evictedKey = oldest->first;
						evictedId = oldest->second.textureId;
						map.erase(oldest);
					}
				}
			}
		}
		if (evictedId > 0) {
			HostDestroyRgbaTexture(evictedId);
			PostJsonEvent(
				"texture_destroy",
				"{\"key\":\"" + EscapeTextureJsonKey(evictedKey)
					+ "\",\"textureId\":" + std::to_string(evictedId) + "}");
		}
		if (textureId <= 0) {
			textureId = HostCreateRgbaTexture(fullChannelKey);
			if (textureId > 0) {
				int64_t loserId = 0;
				{
					std::lock_guard<std::mutex> lock(TextureSlotsMutex());
					auto &map = TextureSlotsMap();
					const auto [it, inserted] = map.try_emplace(
						fullChannelKey,
						TextureSlotEntry{
							.textureId = textureId,
							.width = w,
							.height = h,
							.lastTouch = ++TextureSlotsClock(),
						});
					if (inserted) {
						announce = true;
					} else {
						loserId = textureId;
						textureId = it->second.textureId;
						it->second.lastTouch = ++TextureSlotsClock();
						if (it->second.width != w || it->second.height != h) {
							it->second.width = w;
							it->second.height = h;
							announce = true;
						}
					}
				}
				if (loserId > 0) {
					HostDestroyRgbaTexture(loserId);
				}
			}
		}
		if (textureId > 0) {
			if (HostPushRgbaTextureFrame(
					textureId,
					img.constBits(),
					w,
					h,
					static_cast<uint32_t>(img.bytesPerLine()))) {
				if (announce) {
					PostJsonEvent(
						"texture_frame",
						"{\"key\":\"" + EscapeTextureJsonKey(fullChannelKey)
							+ "\",\"textureId\":" + std::to_string(textureId)
							+ ",\"width\":" + std::to_string(w)
							+ ",\"height\":" + std::to_string(h) + "}");
				}
				return;
			}
			ReleaseGpuTextureSlot(fullChannelKey);
		}
	}

	QByteArray payload;
	const size_t rowBytes = static_cast<size_t>(w) * 4;
	const size_t maxBytes = static_cast<size_t>(
		std::numeric_limits<int>::max() - 8);
	if (rowBytes > maxBytes / h) {
		return;
	}
	payload.resize(8 + static_cast<int>(rowBytes * h));
	auto *hdr = reinterpret_cast<uint32_t*>(payload.data());
	hdr[0] = w;
	hdr[1] = h;
	auto *dst = reinterpret_cast<uint8_t*>(payload.data() + 8);
	for (uint32_t y = 0; y < h; ++y) {
		std::memcpy(
			dst + y * rowBytes,
			img.constScanLine(static_cast<int>(y)),
			rowBytes);
	}
	PostMediaBytesEvent(
		fullChannelKey,
		reinterpret_cast<const uint8_t*>(payload.constData()),
		static_cast<size_t>(payload.size()));
}

} // namespace FlutterBridge::detail
