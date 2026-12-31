#include "flutter_bridge/flutter_bridge_internal.h"
#include "flutter_bridge/win/flutter_win_internal.h"

#include <algorithm>
#include <cstdint>
#include <shellapi.h>
#include <string>
#include <vector>

// Hook WebView2 embedding here when <WebView2.h> is added to the Windows SDK.

namespace FlutterBridge {
namespace {

struct WebAppButtonState {
	std::string text;
	std::string bgColor;
	std::string textColor;
	std::string position = "left";
	bool visible = false;
	bool active = true;
	bool progress = false;
};

struct WebAppTabState {
	std::string tabId;
	std::string title;
	std::string url;
	std::string headerHex = "#17212b";
	std::string bgHex = "#17212b";
	std::string bottomBarHex = "#17212b";
	std::string themeParamsJson;
	int64_t botPeerId = 0;
	bool minimized = false;
	bool fullscreen = false;
	bool closingConfirm = false;
	bool backButtonVisible = false;
	bool settingsButtonVisible = false;
	WebAppButtonState mainButton;
	WebAppButtonState secondaryButton;
};

struct PendingLaunchMeta {
	int64_t botPeerId = 0;
	std::string title;
	std::string themeParamsJson;
	ULONGLONG timestampMs = 0;
};

std::vector<WebAppTabState> gWebAppTabs;
PendingLaunchMeta gPendingLaunch;

void AppendButtonJson(
		std::string &out,
		const WebAppButtonState &b,
		bool includePos) {
	out += "{\"visible\":";
	out += (b.visible ? "true" : "false");
	out += ",\"text\":\"" + EscapeJsonString(b.text)
		+ "\",\"bgColor\":\"" + EscapeJsonString(b.bgColor)
		+ "\",\"textColor\":\"" + EscapeJsonString(b.textColor)
		+ "\",\"active\":" + (b.active ? "true" : "false")
		+ ",\"progress\":" + (b.progress ? "true" : "false");
	if (includePos) {
		out += ",\"position\":\"" + EscapeJsonString(b.position) + "\"";
	}
	out.push_back('}');
}

void EmitWebAppTabsState() {
	std::string out = "{\"tabs\":[";
	for (size_t i = 0; i < gWebAppTabs.size(); ++i) {
		const auto &st = gWebAppTabs[i];
		if (i > 0) {
			out.push_back(',');
		}
		out += "{\"tabId\":\"" + EscapeJsonString(st.tabId)
			+ "\",\"title\":\"" + EscapeJsonString(st.title)
			+ "\",\"url\":\"" + EscapeJsonString(st.url)
			+ "\",\"botPeerId\":\""
			+ std::to_string(static_cast<long long>(st.botPeerId))
			+ "\",\"bgColor\":\"" + EscapeJsonString(st.bgHex)
			+ "\",\"headerColor\":\"" + EscapeJsonString(st.headerHex)
			+ "\",\"minimized\":" + (st.minimized ? "true" : "false")
			+ ",\"fullscreen\":" + (st.fullscreen ? "true" : "false")
			+ ",\"closingConfirm\":" + (st.closingConfirm ? "true" : "false")
			+ ",\"backVisible\":" + (st.backButtonVisible ? "true" : "false")
			+ ",\"settingsVisible\":"
			+ (st.settingsButtonVisible ? "true" : "false")
			+ ",\"mainButton\":";
		AppendButtonJson(out, st.mainButton, false);
		out += ",\"secondaryButton\":";
		AppendButtonJson(out, st.secondaryButton, true);
		out.push_back('}');
	}
	out += "]}";
	PostJsonEvent("webapp_tabs", out);
}

WebAppTabState *FindTabById(const std::string &tabId) {
	for (auto &st : gWebAppTabs) {
		if (st.tabId == tabId) {
			return &st;
		}
	}
	return nullptr;
}

const char *ProbeWebView2Reason() {
	HMODULE mod = LoadLibraryExW(
		L"WebView2Loader.dll",
		nullptr,
		LOAD_LIBRARY_SEARCH_APPLICATION_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
	if (!mod) {
		return "webview2_unavailable";
	}
	const bool hasEntry =
		GetProcAddress(mod, "CreateCoreWebView2EnvironmentWithOptions")
		!= nullptr;
	FreeLibrary(mod);
	return hasEntry ? "webview2_sdk_missing" : "webview2_unavailable";
}

} // namespace

void SendWinWebViewEvent(
		const std::string &tabId,
		const std::string &eventType,
		const std::string &eventDataJson) {
	if (tabId.empty() || eventType.empty()) {
		return;
	}
	if (!FindTabById(tabId)) {
		return;
	}
	(void)eventDataJson;
}

void HostOpenWebAppWindow(
		const std::string &,
		const std::string &urlUtf8,
		const std::string &,
		const std::string &) {
	if (!IsAllowedWebAppUrl(urlUtf8)) {
		PostJsonEvent(
			"wave5_action_result",
			"{\"ok\":false,\"action\":\"open_webapp\","
			"\"error\":\"INVALID_URL\",\"reason\":\"invalid_url\"}");
		return;
	}

	const ULONGLONG nowMs = GetTickCount64();
	if (gPendingLaunch.timestampMs > 0
			&& (nowMs - gPendingLaunch.timestampMs) <= 15000ULL) {
		gPendingLaunch = PendingLaunchMeta{};
	}

	const char *reason = ProbeWebView2Reason();
	const char *errorCode =
		(std::string(reason) == "webview2_sdk_missing")
		? "WEBVIEW2_SDK_MISSING"
		: "WEBVIEW2_UNAVAILABLE";
	const std::wstring wideUrl = Utf8ToWide(urlUtf8);
	const HINSTANCE res = wideUrl.empty()
		? nullptr
		: ShellExecuteW(
			nullptr, L"open", wideUrl.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
	const bool openedExternal =
		reinterpret_cast<INT_PTR>(res) > 32;

	PostJsonEvent(
		"wave5_action_result",
		std::string("{\"ok\":false,\"action\":\"open_webapp\",\"error\":\"")
			+ errorCode
			+ "\",\"reason\":\"" + reason
			+ "\",\"openedExternally\":"
			+ (openedExternal ? "true" : "false") + "}");
}

void HostCloseAllWebAppWindows() {
	gWebAppTabs.clear();
	EmitWebAppTabsState();
}

void HostWebViewControl(const std::string &jsonUtf8) {
	const std::string op = ExtractJsonStringField(jsonUtf8, "op");
	if (op == "prepare_launch") {
		gPendingLaunch.botPeerId = ExtractJsonInt64Field(
			jsonUtf8, "botPeerId", 0);
		gPendingLaunch.title = ExtractJsonStringField(jsonUtf8, "title");
		const std::string rawTheme = ExtractJsonRawField(
			jsonUtf8, "themeParams");
		gPendingLaunch.themeParamsJson = (!rawTheme.empty() && rawTheme[0] == '{')
			? rawTheme
			: ExtractJsonStringField(jsonUtf8, "themeParams");
		gPendingLaunch.timestampMs = GetTickCount64();
	} else if (op == "restore") {
		if (auto *st = FindTabById(ExtractJsonStringField(jsonUtf8, "tabId"))) {
			st->minimized = false;
			EmitWebAppTabsState();
		}
	} else if (op == "minimize") {
		if (auto *st = FindTabById(ExtractJsonStringField(jsonUtf8, "tabId"))) {
			st->minimized = true;
			EmitWebAppTabsState();
		}
	} else if (op == "close") {
		const std::string tabId = ExtractJsonStringField(jsonUtf8, "tabId");
		const auto it = std::find_if(
			gWebAppTabs.begin(),
			gWebAppTabs.end(),
			[&tabId](const WebAppTabState &st) { return st.tabId == tabId; });
		if (it != gWebAppTabs.end()) {
			gWebAppTabs.erase(it);
			EmitWebAppTabsState();
		}
	} else if (op == "close_all") {
		HostCloseAllWebAppWindows();
	} else if (op == "set_theme") {
		const std::string rawTheme = ExtractJsonRawField(
			jsonUtf8, "themeParams");
		const std::string themeJson = (!rawTheme.empty() && rawTheme[0] == '{')
			? rawTheme
			: ExtractJsonStringField(jsonUtf8, "themeParams");
		if (themeJson.empty() || themeJson[0] != '{') {
			return;
		}
		for (auto &st : gWebAppTabs) {
			st.themeParamsJson = themeJson;
			const std::string h = ExtractJsonStringField(
				themeJson, "header_bg_color");
			const std::string b = ExtractJsonStringField(themeJson, "bg_color");
			const std::string bot = ExtractJsonStringField(
				themeJson, "bottom_bar_bg_color");
			if (IsValidHexColor(h)) {
				st.headerHex = h;
			}
			if (IsValidHexColor(b)) {
				st.bgHex = b;
			}
			if (IsValidHexColor(bot)) {
				st.bottomBarHex = bot;
			}
		}
		EmitWebAppTabsState();
	} else if (op == "send_event") {
		const std::string tabId = ExtractJsonStringField(jsonUtf8, "tabId");
		const std::string eventType = ExtractJsonStringField(
			jsonUtf8, "eventType");
		if (!tabId.empty() && !eventType.empty()) {
			SendWinWebViewEvent(
				tabId,
				eventType,
				ExtractJsonRawField(jsonUtf8, "eventData"));
		}
	} else if (op == "list") {
		EmitWebAppTabsState();
	}
}

} // namespace FlutterBridge
