#include "flutter_bridge/flutter_bridge_internal.h"

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <memory>
#include <string>
#include <vector>

#include <gdk/gdk.h>
#include <gtk/gtk.h>
#include <webkit2/webkit2.h>

namespace FlutterBridge {
namespace {

struct WebAppButtonState {
	std::string text, bgColor, textColor, position = "left";
	bool visible = false, active = true, progress = false, hasShineEffect = false;
};

struct WebAppWindowState {
	std::string tabId, title, url, headerHex, bgHex, bottomBarHex, themeParamsJson;
	int64_t botPeerId = 0;
	bool minimized = false, fullscreen = false, closingConfirm = false;
	bool backButtonVisible = false, settingsButtonVisible = false;
	bool destroying = false, confirmOpen = false, allowCloseOnce = false, webViewReady = false;
	int lastWidth = 0, lastHeight = 0;
	WebAppButtonState mainButton, secondaryButton;

	GtkWidget *window = nullptr, *headerBar = nullptr, *titleLabel = nullptr;
	GtkWidget *backBtn = nullptr, *settingsBtn = nullptr, *minimizeBtn = nullptr, *closeBtn = nullptr;
	GtkWidget *bottomBar = nullptr, *bottomBox = nullptr;
	GtkWidget *mainBtn = nullptr, *mainBtnLabel = nullptr, *mainBtnSpinner = nullptr;
	GtkWidget *secondaryBtn = nullptr, *secondaryBtnLabel = nullptr, *secondaryBtnSpinner = nullptr;
	GtkWidget *webView = nullptr;
	WebKitUserContentManager *ucm = nullptr;
	gulong ucmHandlerId = 0;
	GtkCssProvider *headerCss = nullptr, *bgCss = nullptr, *bottomCss = nullptr;
	GtkCssProvider *mainBtnCss = nullptr, *secondaryBtnCss = nullptr;
};

struct PendingLaunchMeta {
	int64_t botPeerId = 0;
	std::string title, themeParamsJson;
	gint64 timestampUs = 0;
};

std::vector<WebAppWindowState*> gWebAppTabs;
uint64_t gNextTabSeq = 1;
PendingLaunchMeta gPendingLaunch;

bool IsValidHexColor(const std::string &s) {
	if (s.size() != 7 || s[0] != '#') return false;
	return std::all_of(s.begin() + 1, s.end(), [](unsigned char c) { return std::isxdigit(c) != 0; });
}

std::string SanitizeHexColor(const std::string &s, const char *fallback) {
	return IsValidHexColor(s) ? s : std::string(fallback);
}

bool IsHttpsUrl(const std::string &url) { return url.rfind("https://", 0) == 0; }

double HexLuminance(const std::string &hex) {
	if (!IsValidHexColor(hex)) return 0.0;
	const auto nib = [](char c) -> int {
		if (c >= '0' && c <= '9') return c - '0';
		if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
		return (c >= 'A' && c <= 'F') ? 10 + (c - 'A') : 0;
	};
	const int r = (nib(hex[1]) << 4) | nib(hex[2]);
	const int g = (nib(hex[3]) << 4) | nib(hex[4]);
	const int b = (nib(hex[5]) << 4) | nib(hex[6]);
	return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;
}

std::string EscapeJsonString(const std::string &s) {
	std::string out;
	out.reserve(s.size() + 8);
	for (size_t i = 0; i < s.size(); ++i) {
		const unsigned char c = static_cast<unsigned char>(s[i]);
		if (c == '"') out += "\\\"";
		else if (c == '\\') out += "\\\\";
		else if (c == '\b') out += "\\b";
		else if (c == '\f') out += "\\f";
		else if (c == '\n') out += "\\n";
		else if (c == '\r') out += "\\r";
		else if (c == '\t') out += "\\t";
		else if (c == 0xE2 && i + 2 < s.size() && static_cast<unsigned char>(s[i + 1]) == 0x80
				&& (static_cast<unsigned char>(s[i + 2]) == 0xA8 || static_cast<unsigned char>(s[i + 2]) == 0xA9)) {
			// Escape U+2028/U+2029 so embedded JS string literals stay valid.
			out += (static_cast<unsigned char>(s[i + 2]) == 0xA8) ? "\\u2028" : "\\u2029";
			i += 2;
		} else if (c < 0x20) {
			char buf[8];
			std::snprintf(buf, sizeof(buf), "\\u%04x", static_cast<unsigned int>(c));
			out += buf;
		} else {
			out.push_back(static_cast<char>(c));
		}
	}
	return out;
}

void AppendUtf8(std::string &out, uint32_t cp) {
	if (cp <= 0x7F) out.push_back(static_cast<char>(cp));
	else if (cp <= 0x7FF) {
		out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
		out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
	} else if (cp <= 0xFFFF) {
		out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
		out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
		out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
	} else if (cp <= 0x10FFFF) {
		out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
		out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
		out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
		out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
	}
}

size_t SkipWs(const std::string &s, size_t i) {
	while (i < s.size() && std::isspace(static_cast<unsigned char>(s[i]))) ++i;
	return i;
}

size_t SkipJsonString(const std::string &s, size_t i) {
	if (i >= s.size() || s[i] != '"') return i;
	for (++i; i < s.size(); ++i) {
		if (s[i] == '\\') ++i;
		else if (s[i] == '"') return i + 1;
	}
	return s.size();
}

size_t SkipJsonValue(const std::string &s, size_t i) {
	i = SkipWs(s, i);
	if (i >= s.size()) return i;
	if (s[i] == '"') return SkipJsonString(s, i);
	if (s[i] == '{' || s[i] == '[') {
		int depth = 0;
		while (i < s.size()) {
			if (s[i] == '"') { i = SkipJsonString(s, i); continue; }
			if (s[i] == '{' || s[i] == '[') ++depth;
			else if ((s[i] == '}' || s[i] == ']') && --depth <= 0) return i + 1;
			++i;
		}
		return s.size();
	}
	while (i < s.size() && s[i] != ',' && s[i] != '}' && s[i] != ']'
			&& !std::isspace(static_cast<unsigned char>(s[i]))) ++i;
	return i;
}

std::string ParseJsonStringAt(const std::string &s, size_t pos) {
	if (pos >= s.size() || s[pos] != '"') return {};
	std::string out;
	for (size_t i = pos + 1; i < s.size(); ++i) {
		const char c = s[i];
		if (c == '\\' && i + 1 < s.size()) {
			const char n = s[++i];
			if (n == '"' || n == '\\' || n == '/') out.push_back(n);
			else if (n == 'b') out.push_back('\b');
			else if (n == 'f') out.push_back('\f');
			else if (n == 'n') out.push_back('\n');
			else if (n == 'r') out.push_back('\r');
			else if (n == 't') out.push_back('\t');
			else if (n == 'u' && i + 4 < s.size()) {
				unsigned int cp = 0;
				if (std::sscanf(s.c_str() + i + 1, "%4x", &cp) == 1) {
					AppendUtf8(out, cp);
					i += 4;
				}
			} else out.push_back(n);
		} else if (c == '"') {
			return out;
		} else {
			out.push_back(c);
		}
	}
	return {};
}

// Top-level object field lookup so nested objects cannot shadow sibling keys.
size_t FindJsonValuePos(const std::string &json, const char *key) {
	const std::string target(key);
	size_t i = SkipWs(json, 0);
	if (i >= json.size() || json[i] != '{') return std::string::npos;
	for (++i; i < json.size();) {
		i = SkipWs(json, i);
		if (i >= json.size() || json[i] == '}') return std::string::npos;
		if (json[i] == ',') { ++i; continue; }
		if (json[i] != '"') return std::string::npos;
		const std::string k = ParseJsonStringAt(json, i);
		i = SkipWs(json, SkipJsonString(json, i));
		if (i >= json.size() || json[i] != ':') return std::string::npos;
		i = SkipWs(json, i + 1);
		if (k == target) return i;
		i = SkipJsonValue(json, i);
	}
	return std::string::npos;
}

bool HasJsonField(const std::string &json, const char *key) {
	return FindJsonValuePos(json, key) != std::string::npos;
}

std::string ExtractJsonStringField(const std::string &json, const char *key) {
	const size_t pos = FindJsonValuePos(json, key);
	return (pos != std::string::npos && pos < json.size() && json[pos] == '"')
		? ParseJsonStringAt(json, pos)
		: std::string();
}

std::string ExtractJsonRawField(const std::string &json, const char *key) {
	const size_t pos = FindJsonValuePos(json, key);
	if (pos == std::string::npos) return {};
	const size_t end = SkipJsonValue(json, pos);
	return (end > pos) ? json.substr(pos, end - pos) : std::string();
}

bool ExtractJsonBoolField(const std::string &json, const char *key, bool fallback) {
	const size_t pos = FindJsonValuePos(json, key);
	if (pos == std::string::npos) return fallback;
	if (json.compare(pos, 4, "true") == 0) return true;
	if (json.compare(pos, 5, "false") == 0) return false;
	if (json[pos] == '"') {
		const std::string v = ParseJsonStringAt(json, pos);
		if (v == "true" || v == "1") return true;
		if (v == "false" || v == "0") return false;
	}
	return fallback;
}

int64_t ExtractJsonInt64Field(const std::string &json, const char *key, int64_t fallback) {
	const std::string raw = ExtractJsonStringField(json, key);
	const char *p = !raw.empty() ? raw.c_str() : nullptr;
	if (!p) {
		const size_t pos = FindJsonValuePos(json, key);
		if (pos == std::string::npos) return fallback;
		p = json.c_str() + pos;
	}
	char *end = nullptr;
	const long long v = std::strtoll(p, &end, 10);
	return (end && end != p) ? static_cast<int64_t>(v) : fallback;
}

std::string BuildDefaultThemeParams(const std::string &headerHex, const std::string &bgHex) {
	const bool light = HexLuminance(bgHex) > 0.55;
	return std::string("{\"bg_color\":\"") + bgHex
		+ "\",\"secondary_bg_color\":\"" + (light ? "#f1f3f6" : "#0e1621")
		+ "\",\"header_bg_color\":\"" + headerHex
		+ "\",\"bottom_bar_bg_color\":\"" + headerHex
		+ "\",\"text_color\":\"" + (light ? "#10141b" : "#f2f4f8")
		+ "\",\"hint_color\":\"" + (light ? "#6f7a88" : "#8b98a8")
		+ "\",\"link_color\":\"#2ea6ff\",\"button_color\":\"#2ea6ff\",\"button_text_color\":\"#ffffff\"}";
}

std::string ResolveThemeColor(const WebAppWindowState *st, const char *key, const char *fallback) {
	if (st && !st->themeParamsJson.empty()) {
		const std::string c = ExtractJsonStringField(st->themeParamsJson, key);
		if (IsValidHexColor(c)) return c;
	}
	return fallback;
}

WebAppWindowState *FindTabById(const std::string &tabId) {
	for (auto *st : gWebAppTabs) {
		if (st && !st->destroying && st->tabId == tabId) return st;
	}
	return nullptr;
}

void AppendButtonJson(std::string &out, const WebAppButtonState &b, bool includePos) {
	out += "{\"visible\":" + std::string(b.visible ? "true" : "false")
		+ ",\"text\":\"" + EscapeJsonString(b.text)
		+ "\",\"bgColor\":\"" + EscapeJsonString(b.bgColor)
		+ "\",\"textColor\":\"" + EscapeJsonString(b.textColor)
		+ "\",\"active\":" + (b.active ? "true" : "false")
		+ ",\"progress\":" + (b.progress ? "true" : "false")
		+ (includePos ? ",\"position\":\"" + EscapeJsonString(b.position) + "\"" : "")
		+ "}";
}

void EmitWebAppTabsState() {
	std::string out = "{\"tabs\":[";
	bool first = true;
	for (const auto *st : gWebAppTabs) {
		if (!st || st->destroying) continue;
		if (!first) out.push_back(',');
		first = false;
		out += "{\"tabId\":\"" + EscapeJsonString(st->tabId)
			+ "\",\"title\":\"" + EscapeJsonString(st->title)
			+ "\",\"url\":\"" + EscapeJsonString(st->url)
			+ "\",\"botPeerId\":\"" + std::to_string(static_cast<long long>(st->botPeerId))
			+ "\",\"bgColor\":\"" + EscapeJsonString(st->bgHex)
			+ "\",\"headerColor\":\"" + EscapeJsonString(st->headerHex)
			+ "\",\"minimized\":" + (st->minimized ? "true" : "false")
			+ ",\"fullscreen\":" + (st->fullscreen ? "true" : "false")
			+ ",\"closingConfirm\":" + (st->closingConfirm ? "true" : "false")
			+ ",\"backVisible\":" + (st->backButtonVisible ? "true" : "false")
			+ ",\"settingsVisible\":" + (st->settingsButtonVisible ? "true" : "false")
			+ ",\"mainButton\":";
		AppendButtonJson(out, st->mainButton, false);
		out += ",\"secondaryButton\":";
		AppendButtonJson(out, st->secondaryButton, true);
		out.push_back('}');
	}
	out += "]}";
	PostJsonEvent("webapp_tabs", out);
}

void SendTabEvent(WebAppWindowState *st, const std::string &eventType, const std::string &jsonData) {
	if (!st || st->destroying || !st->webView || !WEBKIT_IS_WEB_VIEW(st->webView)) return;
	const std::string js =
		"(function(){try{if(window.Telegram&&window.Telegram.WebView&&"
		"typeof window.Telegram.WebView.receiveEvent==='function'){"
		"window.Telegram.WebView.receiveEvent(\"" + EscapeJsonString(eventType) + "\","
		+ (jsonData.empty() ? "null" : jsonData) + ");}}catch(_){}})();";
#if WEBKIT_CHECK_VERSION(2, 40, 0)
	webkit_web_view_evaluate_javascript(
		WEBKIT_WEB_VIEW(st->webView), js.c_str(), static_cast<gssize>(js.size()),
		nullptr, nullptr, nullptr, nullptr, nullptr);
#else
	webkit_web_view_run_javascript(WEBKIT_WEB_VIEW(st->webView), js.c_str(), nullptr, nullptr, nullptr);
#endif
}

void SendThemeChanged(WebAppWindowState *st) {
	if (!st) return;
	const std::string params = st->themeParamsJson.empty()
		? BuildDefaultThemeParams(st->headerHex, st->bgHex)
		: st->themeParamsJson;
	SendTabEvent(st, "theme_changed", "{\"theme_params\":" + params + "}");
}

void SendViewportChanged(WebAppWindowState *st, bool stable) {
	if (!st || !st->webView) return;
	GtkAllocation alloc{};
	gtk_widget_get_allocation(st->webView, &alloc);
	const int h = alloc.height > 0 ? alloc.height : 640;
	const bool expanded = st->fullscreen || h >= 720;
	SendTabEvent(st, "viewport_changed",
		"{\"height\":" + std::to_string(h)
		+ ",\"is_expanded\":" + (expanded ? "true" : "false")
		+ ",\"is_state_stable\":" + (stable ? "true" : "false") + "}");
}

void ApplyHeaderColor(WebAppWindowState *st, const std::string &hex) {
	if (!st || !st->headerCss || !IsValidHexColor(hex)) return;
	st->headerHex = hex;
	const bool light = HexLuminance(hex) > 0.55;
	const std::string css =
		".extera-webapp-header { background-color: " + hex + "; border-bottom: 1px solid "
		+ (light ? "rgba(0,0,0,0.08)" : "rgba(255,255,255,0.08)") + "; }"
		".extera-webapp-title { color: " + (light ? "#10141b" : "#f2f4f8") + "; font-weight: 600; font-size: 13px; }"
		".extera-webapp-icon { color: " + (light ? "#495464" : "#d5dce6") + "; background: transparent;"
		" border: none; border-radius: 14px; min-width: 28px; min-height: 28px; padding: 0; }"
		".extera-webapp-icon:hover { background: " + (light ? "rgba(0,0,0,0.08)" : "rgba(255,255,255,0.12)")
		+ "; color: " + (light ? "#000000" : "#ffffff") + "; }";
	gtk_css_provider_load_from_data(st->headerCss, css.c_str(), -1, nullptr);
}

void ApplyBackgroundColor(WebAppWindowState *st, const std::string &hex) {
	if (!st || !st->bgCss || !IsValidHexColor(hex)) return;
	st->bgHex = hex;
	const std::string css = ".extera-webapp-win { background-color: " + hex + "; }";
	gtk_css_provider_load_from_data(st->bgCss, css.c_str(), -1, nullptr);
	GdkRGBA rgba;
	if (st->webView && gdk_rgba_parse(&rgba, hex.c_str())) {
		webkit_web_view_set_background_color(WEBKIT_WEB_VIEW(st->webView), &rgba);
	}
}

void ApplyBottomBarColor(WebAppWindowState *st, const std::string &hex) {
	if (!st || !st->bottomCss || !IsValidHexColor(hex)) return;
	st->bottomBarHex = hex;
	const std::string css = ".extera-webapp-bottom { background-color: " + hex + "; border-top: 1px solid "
		+ (HexLuminance(hex) > 0.55 ? "rgba(0,0,0,0.09)" : "rgba(255,255,255,0.09)") + "; }";
	gtk_css_provider_load_from_data(st->bottomCss, css.c_str(), -1, nullptr);
}

void ApplySingleButtonStyle(
		GtkCssProvider *provider, const char *cssClass,
		GtkWidget *btn, GtkWidget *label, GtkWidget *spinner,
		const WebAppButtonState &state, const std::string &fallbackBg, const std::string &fallbackFg) {
	if (!btn || !label || !spinner) return;
	const std::string bg = SanitizeHexColor(state.bgColor, fallbackBg.c_str());
	const std::string fg = SanitizeHexColor(state.textColor, fallbackFg.c_str());
	if (provider) {
		const std::string css = std::string(".") + cssClass
			+ " { background-image: none; background-color: " + bg + "; color: " + fg
			+ "; border: none; border-radius: 10px; padding: 0 14px; min-height: 40px;"
			" font-weight: 600; font-size: 13px; }"
			+ "." + cssClass + ":disabled { opacity: 0.55; }"
			+ "." + cssClass + ":hover { opacity: 0.92; }";
		gtk_css_provider_load_from_data(provider, css.c_str(), -1, nullptr);
	}
	gtk_label_set_text(GTK_LABEL(label), state.text.c_str());
	gtk_widget_set_sensitive(btn, state.active && !state.progress);
	gtk_widget_set_visible(spinner, state.progress);
	state.progress ? gtk_spinner_start(GTK_SPINNER(spinner)) : gtk_spinner_stop(GTK_SPINNER(spinner));
	gtk_widget_set_visible(btn, state.visible);
}

void UpdateBottomButtons(WebAppWindowState *st) {
	if (!st || !st->bottomBar || !st->bottomBox) return;
	const std::string accent = ResolveThemeColor(st, "button_color", "#2ea6ff");
	const std::string accentFg = ResolveThemeColor(st, "button_text_color", "#ffffff");
	const std::string secBg = ResolveThemeColor(st, "secondary_bg_color", st->headerHex.c_str());
	ApplySingleButtonStyle(st->mainBtnCss, "extera-webapp-mainbtn",
		st->mainBtn, st->mainBtnLabel, st->mainBtnSpinner, st->mainButton, accent, accentFg);
	ApplySingleButtonStyle(st->secondaryBtnCss, "extera-webapp-secbtn",
		st->secondaryBtn, st->secondaryBtnLabel, st->secondaryBtnSpinner, st->secondaryButton, secBg, accent);
	const std::string &pos = st->secondaryButton.position;
	const bool vertical = (pos == "top" || pos == "bottom");
	gtk_orientable_set_orientation(GTK_ORIENTABLE(st->bottomBox),
		vertical ? GTK_ORIENTATION_VERTICAL : GTK_ORIENTATION_HORIZONTAL);
	const bool secFirst = (pos == "left" || pos == "top");
	gtk_box_reorder_child(GTK_BOX(st->bottomBox), secFirst ? st->secondaryBtn : st->mainBtn, 0);
	gtk_box_reorder_child(GTK_BOX(st->bottomBox), secFirst ? st->mainBtn : st->secondaryBtn, 1);
	gtk_widget_set_visible(st->bottomBar, st->mainButton.visible || st->secondaryButton.visible);
}

void MinimizeTab(WebAppWindowState *st) {
	if (!st || st->destroying || !st->window) return;
	st->minimized = true;
	gtk_widget_hide(st->window);
	EmitWebAppTabsState();
}

void RestoreTab(WebAppWindowState *st) {
	if (!st || st->destroying || !st->window) return;
	st->minimized = false;
	gtk_widget_show(st->window);
	gtk_window_deiconify(GTK_WINDOW(st->window));
	gtk_window_present(GTK_WINDOW(st->window));
	SendViewportChanged(st, true);
	EmitWebAppTabsState();
}

bool ConfirmCloseTab(WebAppWindowState *st) {
	if (!st || st->destroying || !st->window || st->confirmOpen) return false;
	st->confirmOpen = true;
	GtkWidget *dlg = gtk_message_dialog_new(
		GTK_WINDOW(st->window),
		static_cast<GtkDialogFlags>(GTK_DIALOG_MODAL | GTK_DIALOG_DESTROY_WITH_PARENT),
		GTK_MESSAGE_QUESTION, GTK_BUTTONS_NONE,
		"Close %s?", st->title.empty() ? "Mini App" : st->title.c_str());
	gtk_message_dialog_format_secondary_text(GTK_MESSAGE_DIALOG(dlg), "Changes you made may not be saved.");
	gtk_dialog_add_button(GTK_DIALOG(dlg), "Cancel", GTK_RESPONSE_CANCEL);
	gtk_dialog_add_button(GTK_DIALOG(dlg), "Close", GTK_RESPONSE_ACCEPT);
	const gint resp = gtk_dialog_run(GTK_DIALOG(dlg));
	if (GTK_IS_WIDGET(dlg)) gtk_widget_destroy(dlg);
	// Guard against parent window teardown during nested gtk_dialog_run().
	if (std::find(gWebAppTabs.begin(), gWebAppTabs.end(), st) != gWebAppTabs.end()) {
		st->confirmOpen = false;
		return resp == GTK_RESPONSE_ACCEPT;
	}
	return false;
}

void CloseTabWindow(WebAppWindowState *st, bool force) {
	if (!st || st->destroying || !st->window) return;
	if (!force && st->closingConfirm && !st->allowCloseOnce && !ConfirmCloseTab(st)) return;
	if (std::find(gWebAppTabs.begin(), gWebAppTabs.end(), st) == gWebAppTabs.end() || !st->window) return;
	st->allowCloseOnce = true;
	gtk_widget_destroy(st->window);
}

gboolean OnWindowDeleteEvent(GtkWidget *, GdkEvent *, gpointer userData) {
	auto *st = static_cast<WebAppWindowState*>(userData);
	if (!st || st->destroying) return FALSE;
	if (st->closingConfirm && !st->allowCloseOnce) {
		if (!ConfirmCloseTab(st)) return TRUE;
		if (std::find(gWebAppTabs.begin(), gWebAppTabs.end(), st) == gWebAppTabs.end()) return TRUE;
		st->allowCloseOnce = true;
	}
	return FALSE;
}

gboolean OnHeaderButtonPress(GtkWidget *, GdkEventButton *ev, gpointer userData) {
	auto *st = static_cast<WebAppWindowState*>(userData);
	if (st && st->window && ev && ev->type == GDK_BUTTON_PRESS && ev->button == GDK_BUTTON_PRIMARY) {
		gtk_window_begin_move_drag(GTK_WINDOW(st->window), static_cast<gint>(ev->button),
			static_cast<gint>(ev->x_root), static_cast<gint>(ev->y_root), ev->time);
		return TRUE;
	}
	return FALSE;
}

void OnBackClicked(GtkButton *, gpointer u) { SendTabEvent(static_cast<WebAppWindowState*>(u), "back_button_pressed", "{}"); }
void OnSettingsClicked(GtkButton *, gpointer u) { SendTabEvent(static_cast<WebAppWindowState*>(u), "settings_button_pressed", "{}"); }
void OnMinimizeClicked(GtkButton *, gpointer u) { MinimizeTab(static_cast<WebAppWindowState*>(u)); }
void OnCloseClicked(GtkButton *, gpointer u) { CloseTabWindow(static_cast<WebAppWindowState*>(u), false); }

void OnMainButtonClicked(GtkButton *, gpointer u) {
	auto *st = static_cast<WebAppWindowState*>(u);
	if (st && st->mainButton.active && !st->mainButton.progress) SendTabEvent(st, "main_button_pressed", "{}");
}

void OnSecondaryButtonClicked(GtkButton *, gpointer u) {
	auto *st = static_cast<WebAppWindowState*>(u);
	if (st && st->secondaryButton.active && !st->secondaryButton.progress) SendTabEvent(st, "secondary_button_pressed", "{}");
}

void OnWebViewSizeAllocate(GtkWidget *, GdkRectangle *alloc, gpointer u) {
	auto *st = static_cast<WebAppWindowState*>(u);
	if (!st || st->destroying || !alloc || (alloc->width == st->lastWidth && alloc->height == st->lastHeight)) return;
	st->lastWidth = alloc->width;
	st->lastHeight = alloc->height;
	if (st->webViewReady) SendViewportChanged(st, true);
}

void OnLoadChanged(WebKitWebView *, WebKitLoadEvent event, gpointer u) {
	auto *st = static_cast<WebAppWindowState*>(u);
	if (st && !st->destroying && event == WEBKIT_LOAD_FINISHED) {
		st->webViewReady = true;
		SendThemeChanged(st);
		SendViewportChanged(st, true);
	}
}

gboolean CloseTabIdle(gpointer data) {
	std::unique_ptr<std::string> tabId(static_cast<std::string*>(data));
	if (auto *st = FindTabById(*tabId)) {
		CloseTabWindow(st, true);
	}
	return G_SOURCE_REMOVE;
}

void OnWebProcessTerminated(
		WebKitWebView *,
		WebKitWebProcessTerminationReason reason,
		gpointer u) {
	auto *st = static_cast<WebAppWindowState*>(u);
	const char *reasonStr = "unknown";
	switch (reason) {
	case WEBKIT_WEB_PROCESS_CRASHED:
		reasonStr = "crashed";
		break;
	case WEBKIT_WEB_PROCESS_EXCEEDED_MEMORY_LIMIT:
		reasonStr = "exceeded_memory_limit";
		break;
#if WEBKIT_CHECK_VERSION(2, 34, 0)
	case WEBKIT_WEB_PROCESS_TERMINATED_BY_API:
		reasonStr = "terminated_by_api";
		break;
#endif
	}
	std::fprintf(stderr, "WebKit Mini App web process terminated: %s\n", reasonStr);
	if (!st || st->destroying) {
		return;
	}
	const std::string err = (reason == WEBKIT_WEB_PROCESS_EXCEEDED_MEMORY_LIMIT)
		? "WEB_PROCESS_OOM"
		: "WEB_PROCESS_TERMINATED";
	PostJsonEvent(
		"wave5_action_result",
		"{\"ok\":false,\"action\":\"open_webapp\",\"error\":\"" + err
			+ "\",\"reason\":\"" + reasonStr + "\"}");
	if (st->window && GTK_IS_WIDGET(st->window)) {
		g_idle_add(CloseTabIdle, new std::string(st->tabId));
	}
}

gboolean OnLoadFailed(
		WebKitWebView *,
		WebKitLoadEvent,
		gchar *failingUri,
		GError *error,
		gpointer u) {
	auto *st = static_cast<WebAppWindowState*>(u);
	const char *msg = (error && error->message) ? error->message : "load failed";
	std::fprintf(
		stderr,
		"WebKit Mini App load failed (%s): %s\n",
		failingUri ? failingUri : "",
		msg);
	if (st && !st->destroying) {
		PostJsonEvent(
			"wave5_action_result",
			"{\"ok\":false,\"action\":\"open_webapp\",\"error\":\""
				+ EscapeJsonString(msg) + "\"}");
	}
	return FALSE;
}

gboolean OnDecidePolicy(WebKitWebView *, WebKitPolicyDecision *decision, WebKitPolicyDecisionType type, gpointer) {
	if (type != WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION
			&& type != WEBKIT_POLICY_DECISION_TYPE_NEW_WINDOW_ACTION) return FALSE;
	auto *action = webkit_navigation_policy_decision_get_navigation_action(WEBKIT_NAVIGATION_POLICY_DECISION(decision));
	auto *req = action ? webkit_navigation_action_get_request(action) : nullptr;
	const std::string uri(req && webkit_uri_request_get_uri(req) ? webkit_uri_request_get_uri(req) : "");
	if (uri.empty() || uri == "about:blank") return FALSE;
	if (!IsHttpsUrl(uri)) { webkit_policy_decision_ignore(decision); return TRUE; }
	if (type == WEBKIT_POLICY_DECISION_TYPE_NEW_WINDOW_ACTION) {
		if (action && webkit_navigation_action_is_user_gesture(action)) {
			g_app_info_launch_default_for_uri(uri.c_str(), nullptr, nullptr);
		}
		webkit_policy_decision_ignore(decision);
		return TRUE;
	}
	return FALSE;
}

void ApplyButtonSetup(WebAppButtonState &btn, const std::string &eventData, bool isSecondary) {
	if (HasJsonField(eventData, "text")) btn.text = ExtractJsonStringField(eventData, "text");
	if (HasJsonField(eventData, "color")) btn.bgColor = ExtractJsonStringField(eventData, "color");
	if (HasJsonField(eventData, "text_color")) btn.textColor = ExtractJsonStringField(eventData, "text_color");
	if (HasJsonField(eventData, "is_visible")) btn.visible = ExtractJsonBoolField(eventData, "is_visible", btn.visible);
	if (HasJsonField(eventData, "is_active")) btn.active = ExtractJsonBoolField(eventData, "is_active", btn.active);
	if (HasJsonField(eventData, "is_progress_visible")) btn.progress = ExtractJsonBoolField(eventData, "is_progress_visible", btn.progress);
	if (HasJsonField(eventData, "has_shine_effect")) btn.hasShineEffect = ExtractJsonBoolField(eventData, "has_shine_effect", btn.hasShineEffect);
	if (isSecondary && HasJsonField(eventData, "position")) {
		const std::string p = ExtractJsonStringField(eventData, "position");
		if (p == "left" || p == "right" || p == "top" || p == "bottom") btn.position = p;
	}
}

void OnProxyScriptMessage(WebKitUserContentManager *, WebKitJavascriptResult *jsResult, gpointer u) {
	auto *st = static_cast<WebAppWindowState*>(u);
	if (!st || st->destroying || !jsResult) return;
	JSCValue *val = webkit_javascript_result_get_js_value(jsResult);
	if (!val || !jsc_value_is_string(val)) return;
	char *raw = jsc_value_to_string(val);
	if (!raw) return;
	const std::string payload(raw);
	g_free(raw);

	const std::string ev = ExtractJsonStringField(payload, "eventType");
	const std::string data = ExtractJsonStringField(payload, "eventData");
	if (ev == "web_app_close") {
		CloseTabWindow(st, true);
	} else if (ev == "web_app_ready") {
		st->webViewReady = true;
		if (st->window && !st->minimized) gtk_window_present(GTK_WINDOW(st->window));
		SendViewportChanged(st, true);
	} else if (ev == "web_app_expand" && st->window) {
		if (st->minimized) RestoreTab(st);
		gtk_window_resize(GTK_WINDOW(st->window), 540, 820);
		SendViewportChanged(st, true);
	} else if (ev == "web_app_open_link") {
		const std::string url = ExtractJsonStringField(data, "url");
		if (IsHttpsUrl(url)) g_app_info_launch_default_for_uri(url.c_str(), nullptr, nullptr);
	} else if (ev == "web_app_request_theme") {
		SendThemeChanged(st);
	} else if (ev == "web_app_request_viewport") {
		SendViewportChanged(st, true);
	} else if ((ev == "web_app_request_fullscreen" || ev == "web_app_exit_fullscreen") && st->window) {
		st->fullscreen = (ev == "web_app_request_fullscreen");
		st->fullscreen ? gtk_window_fullscreen(GTK_WINDOW(st->window)) : gtk_window_unfullscreen(GTK_WINDOW(st->window));
		SendTabEvent(st, "fullscreen_changed", std::string("{\"is_fullscreen\":") + (st->fullscreen ? "true}" : "false}"));
		SendViewportChanged(st, true);
		EmitWebAppTabsState();
	} else if (ev == "web_app_set_header_color") {
		std::string color = ExtractJsonStringField(data, "color");
		if (!IsValidHexColor(color)) {
			const std::string key = ExtractJsonStringField(data, "color_key");
			if (!key.empty()) color = ResolveThemeColor(st, key.c_str(), st->headerHex.c_str());
		}
		if (IsValidHexColor(color)) { ApplyHeaderColor(st, color); EmitWebAppTabsState(); }
	} else if (ev == "web_app_set_background_color") {
		const std::string color = ExtractJsonStringField(data, "color");
		if (IsValidHexColor(color)) { ApplyBackgroundColor(st, color); EmitWebAppTabsState(); }
	} else if (ev == "web_app_set_bottom_bar_color") {
		const std::string color = ExtractJsonStringField(data, "color");
		if (IsValidHexColor(color)) ApplyBottomBarColor(st, color);
	} else if (ev == "web_app_setup_closing_behavior") {
		st->closingConfirm = ExtractJsonBoolField(data, "need_confirmation", false);
		EmitWebAppTabsState();
	} else if (ev == "web_app_setup_back_button") {
		st->backButtonVisible = ExtractJsonBoolField(data, "is_visible", false);
		if (st->backBtn) gtk_widget_set_visible(st->backBtn, st->backButtonVisible);
		EmitWebAppTabsState();
	} else if (ev == "web_app_setup_settings_button") {
		st->settingsButtonVisible = ExtractJsonBoolField(data, "is_visible", false);
		if (st->settingsBtn) gtk_widget_set_visible(st->settingsBtn, st->settingsButtonVisible);
		EmitWebAppTabsState();
	} else if (ev == "web_app_setup_main_button" || ev == "web_app_setup_secondary_button") {
		const bool sec = (ev == "web_app_setup_secondary_button");
		ApplyButtonSetup(sec ? st->secondaryButton : st->mainButton, data, sec);
		UpdateBottomButtons(st);
		EmitWebAppTabsState();
	} else if (ev == "web_app_trigger_haptic_feedback") {
		return; // Desktop no-op ack.
	} else if (ev == "web_app_biometry_get_info") {
		SendTabEvent(st, "biometry_info_received",
			"{\"available\":false,\"biometric_type\":\"unknown\",\"access_requested\":false,"
			"\"access_granted\":false,\"device_id\":\"\",\"token_saved\":false}");
	} else if (ev == "web_app_data_send" || ev == "web_app_open_invoice") {
		const std::string json = "{\"tabId\":\"" + EscapeJsonString(st->tabId)
			+ "\",\"eventType\":\"" + EscapeJsonString(ev)
			+ "\",\"eventData\":\"" + EscapeJsonString(data) + "\"}";
		PostJsonEvent("webapp_event", json);
		if (ev == "web_app_open_invoice") {
			const std::string slug = ExtractJsonStringField(data, "slug");
			if (!slug.empty()) DispatchOpenWebAppInvoice(slug);
		}
	}
}

void OnWebAppDestroy(GtkWidget *, gpointer u) {
	auto *st = static_cast<WebAppWindowState*>(u);
	if (!st) return;
	st->destroying = true;
	auto it = std::find(gWebAppTabs.begin(), gWebAppTabs.end(), st);
	if (it != gWebAppTabs.end()) gWebAppTabs.erase(it);
	EmitWebAppTabsState();
	if (st->ucm) {
		if (st->ucmHandlerId != 0) g_signal_handler_disconnect(st->ucm, st->ucmHandlerId);
		g_object_unref(st->ucm);
	}
	if (st->headerCss) g_object_unref(st->headerCss);
	if (st->bgCss) g_object_unref(st->bgCss);
	if (st->bottomCss) g_object_unref(st->bottomCss);
	if (st->mainBtnCss) g_object_unref(st->mainBtnCss);
	if (st->secondaryBtnCss) g_object_unref(st->secondaryBtnCss);
	delete st;
}

GtkWidget *MakeIconButton(const char *iconName, const char *tooltip) {
	GtkWidget *btn = gtk_button_new_from_icon_name(iconName, GTK_ICON_SIZE_BUTTON);
	gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
	gtk_widget_set_valign(btn, GTK_ALIGN_CENTER);
	gtk_widget_set_tooltip_text(btn, tooltip);
	gtk_style_context_add_class(gtk_widget_get_style_context(btn), "extera-webapp-icon");
	return btn;
}

GtkWidget *MakeActionButton(const char *cssClass, GtkCssProvider **outCss, GtkWidget **outLabel, GtkWidget **outSpinner) {
	GtkWidget *btn = gtk_button_new();
	gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
	gtk_style_context_add_class(gtk_widget_get_style_context(btn), cssClass);
	*outCss = gtk_css_provider_new();
	gtk_style_context_add_provider(gtk_widget_get_style_context(btn), GTK_STYLE_PROVIDER(*outCss), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
	GtkWidget *inner = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
	gtk_widget_set_halign(inner, GTK_ALIGN_CENTER);
	GtkWidget *lbl = gtk_label_new("");
	gtk_label_set_ellipsize(GTK_LABEL(lbl), PANGO_ELLIPSIZE_END);
	GtkWidget *sp = gtk_spinner_new();
	gtk_widget_set_no_show_all(sp, TRUE);
	gtk_box_pack_start(GTK_BOX(inner), lbl, FALSE, FALSE, 0);
	gtk_box_pack_start(GTK_BOX(inner), sp, FALSE, FALSE, 0);
	gtk_container_add(GTK_CONTAINER(btn), inner);
	gtk_widget_set_no_show_all(btn, TRUE);
	*outLabel = lbl;
	*outSpinner = sp;
	return btn;
}

} // namespace

void SendWebViewEvent(const std::string &tabId, const std::string &eventType, const std::string &jsonData) {
	if (auto *st = FindTabById(tabId)) SendTabEvent(st, eventType, jsonData);
}

void HostOpenWebAppWindow(
		const std::string &titleUtf8, const std::string &urlUtf8,
		const std::string &headerColorHex, const std::string &bgColorHex) {
	g_setenv("WEBKIT_DISABLE_DMABUF_RENDERER", "1", FALSE);
	g_setenv("WEBKIT_DISABLE_COMPOSITING_MODE", "1", FALSE);
	if (!IsHttpsUrl(urlUtf8)) return;
	auto *st = new WebAppWindowState();
	st->tabId = "webapp_" + std::to_string(gNextTabSeq++);
	st->url = urlUtf8;
	st->headerHex = SanitizeHexColor(headerColorHex, "#17212b");
	st->bgHex = SanitizeHexColor(bgColorHex, "#17212b");
	st->bottomBarHex = st->headerHex;
	st->title = titleUtf8.empty() ? "Mini App" : titleUtf8;

	const gint64 nowUs = g_get_monotonic_time();
	if (gPendingLaunch.timestampUs > 0 && (nowUs - gPendingLaunch.timestampUs) <= 15000000LL) {
		st->botPeerId = gPendingLaunch.botPeerId;
		if (!gPendingLaunch.title.empty() && titleUtf8.empty()) st->title = gPendingLaunch.title;
		if (!gPendingLaunch.themeParamsJson.empty()) st->themeParamsJson = gPendingLaunch.themeParamsJson;
		gPendingLaunch = PendingLaunchMeta{};
	}
	if (st->themeParamsJson.empty()) st->themeParamsJson = BuildDefaultThemeParams(st->headerHex, st->bgHex);

	GtkWidget *win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
	st->window = win;
	gtk_window_set_title(GTK_WINDOW(win), st->title.c_str());
	gtk_window_set_default_size(GTK_WINDOW(win), 460, 720);
	gtk_window_set_decorated(GTK_WINDOW(win), FALSE);
	gtk_window_set_role(GTK_WINDOW(win), "exteragram-miniapp");
	gtk_window_set_icon_name(GTK_WINDOW(win), "com.exteragram.desktop");
	if (GList *toplevels = gtk_window_list_toplevels()) {
		for (GList *it = toplevels; it != nullptr; it = it->next) {
			if (!it->data || !GTK_IS_WINDOW(it->data)) {
				continue;
			}
			auto *candidate = GTK_WINDOW(it->data);
			if (GTK_WIDGET(candidate) == win
					|| g_strcmp0(
						gtk_window_get_role(candidate),
						"exteragram-miniapp") == 0) {
				continue;
			}
			const char *title = gtk_window_get_title(candidate);
			if (g_strcmp0(title, "exteraGram") == 0
					|| g_strcmp0(title, "Telegram") == 0) {
				gtk_window_set_transient_for(GTK_WINDOW(win), candidate);
				if (GdkPixbuf *hostIcon = gtk_window_get_icon(candidate)) {
					gtk_window_set_icon(GTK_WINDOW(win), hostIcon);
				}
				break;
			}
		}
		g_list_free(toplevels);
	}
	gtk_style_context_add_class(gtk_widget_get_style_context(win), "extera-webapp-win");
	st->bgCss = gtk_css_provider_new();
	gtk_style_context_add_provider(gtk_widget_get_style_context(win), GTK_STYLE_PROVIDER(st->bgCss), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

	GtkWidget *vbox = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
	gtk_container_add(GTK_CONTAINER(win), vbox);

	GtkWidget *headerEventBox = gtk_event_box_new();
	gtk_widget_set_size_request(headerEventBox, -1, 44);
	gtk_style_context_add_class(gtk_widget_get_style_context(headerEventBox), "extera-webapp-header");
	st->headerBar = headerEventBox;
	st->headerCss = gtk_css_provider_new();
	gtk_style_context_add_provider(gtk_widget_get_style_context(headerEventBox), GTK_STYLE_PROVIDER(st->headerCss), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

	GtkWidget *headerBox = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
	gtk_widget_set_margin_start(headerBox, 10);
	gtk_widget_set_margin_end(headerBox, 8);
	gtk_container_add(GTK_CONTAINER(headerEventBox), headerBox);

	st->backBtn = MakeIconButton("go-previous-symbolic", "Back");
	gtk_widget_set_no_show_all(st->backBtn, TRUE);
	gtk_box_pack_start(GTK_BOX(headerBox), st->backBtn, FALSE, FALSE, 0);

	st->titleLabel = gtk_label_new(st->title.c_str());
	gtk_label_set_ellipsize(GTK_LABEL(st->titleLabel), PANGO_ELLIPSIZE_END);
	gtk_widget_set_halign(st->titleLabel, GTK_ALIGN_START);
	gtk_widget_set_hexpand(st->titleLabel, TRUE);
	gtk_widget_set_margin_start(st->titleLabel, 4);
	gtk_style_context_add_class(gtk_widget_get_style_context(st->titleLabel), "extera-webapp-title");
	gtk_box_pack_start(GTK_BOX(headerBox), st->titleLabel, TRUE, TRUE, 0);

	st->closeBtn = MakeIconButton("window-close-symbolic", "Close");
	st->minimizeBtn = MakeIconButton("pan-down-symbolic", "Minimize to shelf");
	st->settingsBtn = MakeIconButton("emblem-system-symbolic", "Settings");
	gtk_widget_set_no_show_all(st->settingsBtn, TRUE);
	gtk_box_pack_end(GTK_BOX(headerBox), st->closeBtn, FALSE, FALSE, 0);
	gtk_box_pack_end(GTK_BOX(headerBox), st->minimizeBtn, FALSE, FALSE, 0);
	gtk_box_pack_end(GTK_BOX(headerBox), st->settingsBtn, FALSE, FALSE, 0);
	gtk_box_pack_start(GTK_BOX(vbox), headerEventBox, FALSE, FALSE, 0);

	WebKitUserContentManager *ucm = webkit_user_content_manager_new();
	static constexpr const char *kShimJs =
		"(function(){if(window.TelegramWebviewProxy)return;"
		"window.TelegramWebviewProxy={postEvent:function(eventType,eventData){"
		"try{window.webkit.messageHandlers.tgWebviewProxy.postMessage("
		"JSON.stringify({eventType:String(eventType||''),"
		"eventData:typeof eventData==='string'?eventData:JSON.stringify(eventData||{})}));}catch(_){}}};})();";
	WebKitUserScript *script = webkit_user_script_new(
		kShimJs, WEBKIT_USER_CONTENT_INJECT_TOP_FRAME, WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START, nullptr, nullptr);
	webkit_user_content_manager_add_script(ucm, script);
	webkit_user_script_unref(script);
	webkit_user_content_manager_register_script_message_handler(ucm, "tgWebviewProxy");
	st->ucm = ucm;
	st->ucmHandlerId = g_signal_connect(ucm, "script-message-received::tgWebviewProxy", G_CALLBACK(OnProxyScriptMessage), st);

	const auto cleanupPartial = [&] {
		gtk_widget_destroy(win);
		if (st->ucm) {
			if (st->ucmHandlerId != 0) {
				g_signal_handler_disconnect(st->ucm, st->ucmHandlerId);
				st->ucmHandlerId = 0;
			}
			g_object_unref(st->ucm);
			st->ucm = nullptr;
		}
		if (st->headerCss) { g_object_unref(st->headerCss); st->headerCss = nullptr; }
		if (st->bgCss) { g_object_unref(st->bgCss); st->bgCss = nullptr; }
		if (st->bottomCss) { g_object_unref(st->bottomCss); st->bottomCss = nullptr; }
		if (st->mainBtnCss) { g_object_unref(st->mainBtnCss); st->mainBtnCss = nullptr; }
		if (st->secondaryBtnCss) { g_object_unref(st->secondaryBtnCss); st->secondaryBtnCss = nullptr; }
		delete st;
	};

	WebKitWebContext *ephemeralCtx = webkit_web_context_new_ephemeral();
	if (!ephemeralCtx) {
		std::fprintf(stderr, "WebKit Mini App init failed: null ephemeral context\n");
		PostJsonEvent(
			"wave5_action_result",
			"{\"ok\":false,\"action\":\"open_webapp\",\"error\":\"WEBVIEW_INIT_FAILED\"}");
		cleanupPartial();
		return;
	}
	GtkWidget *webView = GTK_WIDGET(g_object_new(
		WEBKIT_TYPE_WEB_VIEW, "web-context", ephemeralCtx, "user-content-manager", ucm, nullptr));
	g_object_unref(ephemeralCtx);
	if (!webView || !WEBKIT_IS_WEB_VIEW(webView)) {
		std::fprintf(stderr, "WebKit Mini App init failed: null webView\n");
		PostJsonEvent(
			"wave5_action_result",
			"{\"ok\":false,\"action\":\"open_webapp\",\"error\":\"WEBVIEW_INIT_FAILED\"}");
		if (webView && G_IS_OBJECT(webView)) {
			if (g_object_is_floating(webView)) {
				g_object_ref_sink(webView);
			}
			g_object_unref(webView);
		}
		cleanupPartial();
		return;
	}
	st->webView = webView;
	if (WebKitSettings *settings = webkit_web_view_get_settings(WEBKIT_WEB_VIEW(webView))) {
		webkit_settings_set_enable_javascript(settings, TRUE);
		webkit_settings_set_enable_media_stream(settings, FALSE);
	}
	gtk_box_pack_start(GTK_BOX(vbox), webView, TRUE, TRUE, 0);

	st->bottomBar = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
	gtk_style_context_add_class(gtk_widget_get_style_context(st->bottomBar), "extera-webapp-bottom");
	st->bottomCss = gtk_css_provider_new();
	gtk_style_context_add_provider(gtk_widget_get_style_context(st->bottomBar), GTK_STYLE_PROVIDER(st->bottomCss), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
	st->bottomBox = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
	gtk_box_set_homogeneous(GTK_BOX(st->bottomBox), TRUE);
	gtk_widget_set_margin_start(st->bottomBox, 12);
	gtk_widget_set_margin_end(st->bottomBox, 12);
	gtk_widget_set_margin_top(st->bottomBox, 10);
	gtk_widget_set_margin_bottom(st->bottomBox, 10);
	st->secondaryBtn = MakeActionButton("extera-webapp-secbtn", &st->secondaryBtnCss, &st->secondaryBtnLabel, &st->secondaryBtnSpinner);
	st->mainBtn = MakeActionButton("extera-webapp-mainbtn", &st->mainBtnCss, &st->mainBtnLabel, &st->mainBtnSpinner);
	gtk_box_pack_start(GTK_BOX(st->bottomBox), st->secondaryBtn, TRUE, TRUE, 0);
	gtk_box_pack_start(GTK_BOX(st->bottomBox), st->mainBtn, TRUE, TRUE, 0);
	gtk_box_pack_start(GTK_BOX(st->bottomBar), st->bottomBox, FALSE, FALSE, 0);
	gtk_widget_set_no_show_all(st->bottomBar, TRUE);
	gtk_box_pack_start(GTK_BOX(vbox), st->bottomBar, FALSE, FALSE, 0);

	ApplyHeaderColor(st, st->headerHex);
	ApplyBackgroundColor(st, st->bgHex);
	ApplyBottomBarColor(st, st->bottomBarHex);
	UpdateBottomButtons(st);

	g_signal_connect(headerEventBox, "button-press-event", G_CALLBACK(OnHeaderButtonPress), st);
	g_signal_connect(st->backBtn, "clicked", G_CALLBACK(OnBackClicked), st);
	g_signal_connect(st->settingsBtn, "clicked", G_CALLBACK(OnSettingsClicked), st);
	g_signal_connect(st->minimizeBtn, "clicked", G_CALLBACK(OnMinimizeClicked), st);
	g_signal_connect(st->closeBtn, "clicked", G_CALLBACK(OnCloseClicked), st);
	g_signal_connect(st->mainBtn, "clicked", G_CALLBACK(OnMainButtonClicked), st);
	g_signal_connect(st->secondaryBtn, "clicked", G_CALLBACK(OnSecondaryButtonClicked), st);
	g_signal_connect(webView, "decide-policy", G_CALLBACK(OnDecidePolicy), st);
	g_signal_connect(webView, "load-changed", G_CALLBACK(OnLoadChanged), st);
	g_signal_connect(webView, "load-failed", G_CALLBACK(OnLoadFailed), st);
	g_signal_connect(webView, "web-process-terminated", G_CALLBACK(OnWebProcessTerminated), st);
	g_signal_connect(webView, "size-allocate", G_CALLBACK(OnWebViewSizeAllocate), st);
	g_signal_connect(win, "delete-event", G_CALLBACK(OnWindowDeleteEvent), st);
	g_signal_connect(win, "destroy", G_CALLBACK(OnWebAppDestroy), st);

	gWebAppTabs.push_back(st);
	webkit_web_view_load_uri(WEBKIT_WEB_VIEW(webView), urlUtf8.c_str());
	gtk_widget_show_all(win);
	gtk_window_present(GTK_WINDOW(win));
	EmitWebAppTabsState();
}

void HostWebViewControl(const std::string &jsonUtf8) {
	const std::string op = ExtractJsonStringField(jsonUtf8, "op");
	if (op == "prepare_launch") {
		gPendingLaunch.botPeerId = ExtractJsonInt64Field(jsonUtf8, "botPeerId", 0);
		gPendingLaunch.title = ExtractJsonStringField(jsonUtf8, "title");
		const std::string rawTheme = ExtractJsonRawField(jsonUtf8, "themeParams");
		gPendingLaunch.themeParamsJson = (!rawTheme.empty() && rawTheme[0] == '{')
			? rawTheme : ExtractJsonStringField(jsonUtf8, "themeParams");
		gPendingLaunch.timestampUs = g_get_monotonic_time();
	} else if (op == "restore") {
		if (auto *st = FindTabById(ExtractJsonStringField(jsonUtf8, "tabId"))) RestoreTab(st);
	} else if (op == "minimize") {
		if (auto *st = FindTabById(ExtractJsonStringField(jsonUtf8, "tabId"))) MinimizeTab(st);
	} else if (op == "close") {
		if (auto *st = FindTabById(ExtractJsonStringField(jsonUtf8, "tabId"))) {
			CloseTabWindow(st, ExtractJsonBoolField(jsonUtf8, "force", false));
		}
	} else if (op == "close_all") {
		HostCloseAllWebAppWindows();
	} else if (op == "set_theme") {
		const std::string rawTheme = ExtractJsonRawField(jsonUtf8, "themeParams");
		const std::string themeJson = (!rawTheme.empty() && rawTheme[0] == '{')
			? rawTheme : ExtractJsonStringField(jsonUtf8, "themeParams");
		if (themeJson.empty() || themeJson[0] != '{') return;
		for (auto *st : gWebAppTabs) {
			if (!st || st->destroying) continue;
			st->themeParamsJson = themeJson;
			const std::string h = ExtractJsonStringField(themeJson, "header_bg_color");
			const std::string b = ExtractJsonStringField(themeJson, "bg_color");
			const std::string bot = ExtractJsonStringField(themeJson, "bottom_bar_bg_color");
			if (IsValidHexColor(h)) ApplyHeaderColor(st, h);
			if (IsValidHexColor(b)) ApplyBackgroundColor(st, b);
			if (IsValidHexColor(bot)) ApplyBottomBarColor(st, bot);
			UpdateBottomButtons(st);
			SendThemeChanged(st);
		}
		EmitWebAppTabsState();
	} else if (op == "send_event") {
		const std::string tabId = ExtractJsonStringField(jsonUtf8, "tabId");
		const std::string eventType = ExtractJsonStringField(jsonUtf8, "eventType");
		if (!tabId.empty() && !eventType.empty()) {
			SendWebViewEvent(tabId, eventType, ExtractJsonRawField(jsonUtf8, "eventData"));
		}
	} else if (op == "list") {
		EmitWebAppTabsState();
	}
}

void HostCloseAllWebAppWindows() {
	std::vector<GtkWidget*> windows;
	windows.reserve(gWebAppTabs.size());
	for (auto *st : gWebAppTabs) {
		if (st && !st->destroying && st->window && GTK_IS_WIDGET(st->window)) {
			st->allowCloseOnce = true;
			windows.push_back(st->window);
		}
	}
	for (GtkWidget *win : windows) {
		if (GTK_IS_WIDGET(win)) gtk_widget_destroy(win);
	}
	if (gWebAppTabs.empty()) EmitWebAppTabsState();
}

} // namespace FlutterBridge
