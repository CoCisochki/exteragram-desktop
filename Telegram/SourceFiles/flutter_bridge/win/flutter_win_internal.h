#pragma once

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <cstddef>
#include <cstdint>
#include <string>

struct FlutterDesktopEngine;
typedef struct FlutterDesktopEngine* FlutterDesktopEngineRef;

struct FlutterDesktopTextureRegistrar;
typedef struct FlutterDesktopTextureRegistrar* FlutterDesktopTextureRegistrarRef;

namespace FlutterBridge {

std::wstring Utf8ToWide(const std::string &utf8);
std::string WideToUtf8(const std::wstring &wide);

std::string EscapeJsonString(const std::string &s);
bool HasJsonField(const std::string &json, const char *key);
std::string ExtractJsonStringField(const std::string &json, const char *key);
int64_t ExtractJsonInt64Field(
	const std::string &json,
	const char *key,
	int64_t fallback = 0);
bool ExtractJsonBoolField(
	const std::string &json,
	const char *key,
	bool fallback = false);
std::string ExtractJsonRawField(const std::string &json, const char *key);

bool IsValidHexColor(const std::string &s);
bool IsAllowedWebAppUrl(const std::string &url);

uint64_t GetWinTotalRamMb();
std::wstring GetWinExeDir();
std::wstring GetWinTempFilePath(
	const std::wstring &prefix,
	const std::wstring &ext);

bool WriteRgbaToPngFile(
	const std::wstring &path,
	const uint8_t *rgba,
	uint32_t width,
	uint32_t height,
	uint32_t strideBytes);
bool WriteDibToPngFile(
	const std::wstring &path,
	const void *dibData,
	size_t dibSize);

void SetWinTextureRegistrar(FlutterDesktopTextureRegistrarRef registrar);
HWND GetWinMainHwnd();
FlutterDesktopEngineRef GetWinFlutterEngine();
void SendWinWebViewEvent(
	const std::string &tabId,
	const std::string &eventType,
	const std::string &eventDataJson);

} // namespace FlutterBridge
