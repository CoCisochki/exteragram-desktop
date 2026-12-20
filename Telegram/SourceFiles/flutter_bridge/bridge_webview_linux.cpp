#include "flutter_bridge/flutter_bridge_internal.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <string>
#include <vector>

#include <gdk/gdk.h>
#include <gtk/gtk.h>
#include <webkit2/webkit2.h>

namespace FlutterBridge {
namespace {

std::vector<GtkWidget*> gWebAppWindows;

bool IsValidHexColor(const std::string &s) {
	if (s.size() != 7 || s[0] != '#') {
		return false;
	}
	for (size_t i = 1; i < 7; ++i) {
		if (!std::isxdigit(static_cast<unsigned char>(s[i]))) {
			return false;
		}
	}
	return true;
}

std::string SanitizeHexColor(const std::string &s, const char *fallback) {
	return IsValidHexColor(s) ? s : std::string(fallback);
}

bool IsHttpsUrl(const std::string &url) {
	return url.rfind("https://", 0) == 0;
}

double HexLuminance(const std::string &hex) {
	if (!IsValidHexColor(hex)) {
		return 0.0;
	}
	const auto nibble = [](char c) -> int {
		if (c >= '0' && c <= '9') return c - '0';
		if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
		if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
		return 0;
	};
	const int r = (nibble(hex[1]) << 4) | nibble(hex[2]);
	const int g = (nibble(hex[3]) << 4) | nibble(hex[4]);
	const int b = (nibble(hex[5]) << 4) | nibble(hex[6]);
	return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;
}

// Minimal string extractor for trusted local JSON wrapper `{eventType,eventData}`.
std::string ExtractJsonStringField(const std::string &json, const char *key) {
	const std::string needle = std::string("\"") + key + "\"";
	size_t pos = json.find(needle);
	if (pos == std::string::npos) {
		return {};
	}
	pos = json.find(':', pos + needle.size());
	if (pos == std::string::npos) {
		return {};
	}
	pos = json.find('"', pos + 1);
	if (pos == std::string::npos) {
		return {};
	}
	std::string out;
	for (size_t i = pos + 1; i < json.size(); ++i) {
		const char c = json[i];
		if (c == '\\' && i + 1 < json.size()) {
			const char n = json[++i];
			switch (n) {
			case '"': out.push_back('"'); break;
			case '\\': out.push_back('\\'); break;
			case '/': out.push_back('/'); break;
			case 'n': out.push_back('\n'); break;
			case 'r': out.push_back('\r'); break;
			case 't': out.push_back('\t'); break;
			default: out.push_back(n); break;
			}
		} else if (c == '"') {
			return out;
		} else {
			out.push_back(c);
		}
	}
	return {};
}

std::string EscapeJsonString(const std::string &s) {
	std::string out;
	out.reserve(s.size() + 8);
	for (const char c : s) {
		switch (c) {
		case '"': out += "\\\""; break;
		case '\\': out += "\\\\"; break;
		case '\b': out += "\\b"; break;
		case '\f': out += "\\f"; break;
		case '\n': out += "\\n"; break;
		case '\r': out += "\\r"; break;
		case '\t': out += "\\t"; break;
		default:
			if (static_cast<unsigned char>(c) < 0x20) {
				char buf[8];
				std::snprintf(
					buf,
					sizeof(buf),
					"\\u%04x",
					static_cast<unsigned int>(static_cast<unsigned char>(c)));
				out += buf;
			} else {
				out.push_back(c);
			}
			break;
		}
	}
	return out;
}

bool IsForwardedWebAppEvent(const std::string &eventType) {
	return eventType == "web_app_data_send"
		|| eventType == "web_app_open_invoice"
		|| eventType == "web_app_request_theme"
		|| eventType == "web_app_request_viewport"
		|| eventType == "web_app_setup_main_button"
		|| eventType == "web_app_setup_back_button"
		|| eventType == "web_app_setup_closing_behavior"
		|| eventType == "web_app_trigger_haptic_feedback";
}

struct WebAppWindowState {
	GtkWidget *window = nullptr;
	GtkWidget *headerBar = nullptr;
	GtkWidget *webView = nullptr;
	WebKitUserContentManager *ucm = nullptr;
	gulong ucmHandlerId = 0;
	GtkCssProvider *headerCss = nullptr;
	GtkCssProvider *bgCss = nullptr;
	std::string headerHex;
	std::string bgHex;
};

void ApplyHeaderColor(WebAppWindowState *st, const std::string &hex) {
	if (!st || !st->headerCss || !IsValidHexColor(hex)) {
		return;
	}
	st->headerHex = hex;
	const bool lightBg = HexLuminance(hex) > 0.55;
	const std::string titleFg = lightBg ? "#10141b" : "#f2f4f8";
	const std::string closeFg = lightBg ? "#495464" : "#d5dce6";
	const std::string hoverBg = lightBg ? "rgba(0,0,0,0.08)" : "rgba(255,255,255,0.12)";
	const std::string hoverFg = lightBg ? "#000000" : "#ffffff";
	const std::string borderFg = lightBg ? "rgba(0,0,0,0.08)" : "rgba(255,255,255,0.08)";
	const std::string css =
		".extera-webapp-header { background-color: " + hex + "; "
		"border-bottom: 1px solid " + borderFg + "; }"
		".extera-webapp-title { color: " + titleFg + "; font-weight: 600; font-size: 13px; }"
		".extera-webapp-close { color: " + closeFg + "; background: transparent; "
		"border: none; border-radius: 14px; min-width: 28px; min-height: 28px; padding: 0; }"
		".extera-webapp-close:hover { background: " + hoverBg + "; color: " + hoverFg + "; }";
	gtk_css_provider_load_from_data(st->headerCss, css.c_str(), -1, nullptr);
}

void ApplyBackgroundColor(WebAppWindowState *st, const std::string &hex) {
	if (!st || !st->bgCss || !IsValidHexColor(hex)) {
		return;
	}
	st->bgHex = hex;
	const std::string css =
		".extera-webapp-win { background-color: " + hex + "; }";
	gtk_css_provider_load_from_data(st->bgCss, css.c_str(), -1, nullptr);
	GdkRGBA rgba;
	if (st->webView && gdk_rgba_parse(&rgba, hex.c_str())) {
		webkit_web_view_set_background_color(
			WEBKIT_WEB_VIEW(st->webView),
			&rgba);
	}
}

gboolean OnHeaderButtonPress(GtkWidget *widget, GdkEventButton *ev, gpointer userData) {
	auto *st = static_cast<WebAppWindowState*>(userData);
	if (!st || !st->window || !ev) {
		return FALSE;
	}
	if (ev->type == GDK_BUTTON_PRESS && ev->button == GDK_BUTTON_PRIMARY) {
		gtk_window_begin_move_drag(
			GTK_WINDOW(st->window),
			static_cast<gint>(ev->button),
			static_cast<gint>(ev->x_root),
			static_cast<gint>(ev->y_root),
			ev->time);
		return TRUE;
	}
	(void)widget;
	return FALSE;
}

void OnCloseClicked(GtkButton *, gpointer userData) {
	auto *st = static_cast<WebAppWindowState*>(userData);
	if (st && st->window) {
		gtk_window_close(GTK_WINDOW(st->window));
	}
}

gboolean OnDecidePolicy(
		WebKitWebView *,
		WebKitPolicyDecision *decision,
		WebKitPolicyDecisionType type,
		gpointer) {
	if (type == WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION
			|| type == WEBKIT_POLICY_DECISION_TYPE_NEW_WINDOW_ACTION) {
		auto *navDecision = WEBKIT_NAVIGATION_POLICY_DECISION(decision);
		auto *action = webkit_navigation_policy_decision_get_navigation_action(navDecision);
		auto *req = action ? webkit_navigation_action_get_request(action) : nullptr;
		const char *uriC = req ? webkit_uri_request_get_uri(req) : nullptr;
		const std::string uri(uriC ? uriC : "");
		if (uri.empty() || uri == "about:blank") {
			return FALSE;
		}
		if (!IsHttpsUrl(uri)) {
			webkit_policy_decision_ignore(decision);
			return TRUE;
		}
		if (type == WEBKIT_POLICY_DECISION_TYPE_NEW_WINDOW_ACTION) {
			if (action && webkit_navigation_action_is_user_gesture(action)) {
				g_app_info_launch_default_for_uri(uri.c_str(), nullptr, nullptr);
			}
			webkit_policy_decision_ignore(decision);
			return TRUE;
		}
	}
	return FALSE;
}

void OnProxyScriptMessage(
		WebKitUserContentManager *,
		WebKitJavascriptResult *jsResult,
		gpointer userData) {
	auto *st = static_cast<WebAppWindowState*>(userData);
	if (!st || !jsResult) {
		return;
	}
	JSCValue *val = webkit_javascript_result_get_js_value(jsResult);
	if (!val || !jsc_value_is_string(val)) {
		return;
	}
	char *raw = jsc_value_to_string(val);
	if (!raw) {
		return;
	}
	const std::string payload(raw);
	g_free(raw);

	const std::string eventType = ExtractJsonStringField(payload, "eventType");
	const std::string eventData = ExtractJsonStringField(payload, "eventData");
	if (eventType == "web_app_close") {
		if (st->window) {
			gtk_window_close(GTK_WINDOW(st->window));
		}
	} else if (eventType == "web_app_ready") {
		if (st->window) {
			gtk_window_present(GTK_WINDOW(st->window));
		}
	} else if (eventType == "web_app_expand") {
		if (st->window) {
			gtk_window_resize(GTK_WINDOW(st->window), 540, 820);
		}
	} else if (eventType == "web_app_open_link") {
		const std::string url = ExtractJsonStringField(eventData, "url");
		if (IsHttpsUrl(url)) {
			g_app_info_launch_default_for_uri(url.c_str(), nullptr, nullptr);
		}
	} else if (eventType == "web_app_set_header_color") {
		const std::string color = ExtractJsonStringField(eventData, "color");
		if (IsValidHexColor(color)) {
			ApplyHeaderColor(st, color);
		}
	} else if (eventType == "web_app_set_background_color") {
		const std::string color = ExtractJsonStringField(eventData, "color");
		if (IsValidHexColor(color)) {
			ApplyBackgroundColor(st, color);
		}
	} else if (IsForwardedWebAppEvent(eventType)) {
		const std::string json = std::string("{\"eventType\":\"")
			+ EscapeJsonString(eventType)
			+ "\",\"eventData\":\""
			+ EscapeJsonString(eventData)
			+ "\"}";
		PostJsonEvent("webapp_event", json);
		if (eventType == "web_app_open_invoice") {
			const std::string slug = ExtractJsonStringField(eventData, "slug");
			if (!slug.empty()) {
				DispatchOpenWebAppInvoice(slug);
			}
		}
	}
}

void OnWebAppDestroy(GtkWidget *widget, gpointer userData) {
	auto it = std::find(gWebAppWindows.begin(), gWebAppWindows.end(), widget);
	if (it != gWebAppWindows.end()) {
		gWebAppWindows.erase(it);
	}
	auto *st = static_cast<WebAppWindowState*>(userData);
	if (st) {
		if (st->ucm) {
			if (st->ucmHandlerId != 0) {
				g_signal_handler_disconnect(st->ucm, st->ucmHandlerId);
				st->ucmHandlerId = 0;
			}
			g_object_unref(st->ucm);
			st->ucm = nullptr;
		}
		if (st->headerCss) {
			g_object_unref(st->headerCss);
		}
		if (st->bgCss) {
			g_object_unref(st->bgCss);
		}
		delete st;
	}
}

} // namespace

void HostOpenWebAppWindow(
		const std::string &titleUtf8,
		const std::string &urlUtf8,
		const std::string &headerColorHex,
		const std::string &bgColorHex) {
	if (!IsHttpsUrl(urlUtf8)) {
		return;
	}
	auto *st = new WebAppWindowState();
	st->headerHex = SanitizeHexColor(headerColorHex, "#17212b");
	st->bgHex = SanitizeHexColor(bgColorHex, "#17212b");

	GtkWidget *win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
	st->window = win;
	gtk_window_set_title(
		GTK_WINDOW(win),
		titleUtf8.empty() ? "Mini App" : titleUtf8.c_str());
	gtk_window_set_default_size(GTK_WINDOW(win), 460, 720);
	gtk_window_set_decorated(GTK_WINDOW(win), FALSE);
	gtk_style_context_add_class(
		gtk_widget_get_style_context(win),
		"extera-webapp-win");

	st->bgCss = gtk_css_provider_new();
	gtk_style_context_add_provider(
		gtk_widget_get_style_context(win),
		GTK_STYLE_PROVIDER(st->bgCss),
		GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

	GtkWidget *vbox = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
	gtk_container_add(GTK_CONTAINER(win), vbox);

	GtkWidget *headerEventBox = gtk_event_box_new();
	gtk_widget_set_size_request(headerEventBox, -1, 40);
	gtk_style_context_add_class(
		gtk_widget_get_style_context(headerEventBox),
		"extera-webapp-header");
	st->headerBar = headerEventBox;

	st->headerCss = gtk_css_provider_new();
	gtk_style_context_add_provider(
		gtk_widget_get_style_context(headerEventBox),
		GTK_STYLE_PROVIDER(st->headerCss),
		GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

	GtkWidget *headerBox = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
	gtk_widget_set_margin_start(headerBox, 14);
	gtk_widget_set_margin_end(headerBox, 8);
	gtk_container_add(GTK_CONTAINER(headerEventBox), headerBox);

	GtkWidget *titleLabel = gtk_label_new(
		titleUtf8.empty() ? "Mini App" : titleUtf8.c_str());
	gtk_label_set_ellipsize(GTK_LABEL(titleLabel), PANGO_ELLIPSIZE_END);
	gtk_widget_set_halign(titleLabel, GTK_ALIGN_START);
	gtk_widget_set_hexpand(titleLabel, TRUE);
	gtk_style_context_add_class(
		gtk_widget_get_style_context(titleLabel),
		"extera-webapp-title");
	gtk_box_pack_start(GTK_BOX(headerBox), titleLabel, TRUE, TRUE, 0);

	GtkWidget *closeBtn = gtk_button_new_with_label("×");
	gtk_button_set_relief(GTK_BUTTON(closeBtn), GTK_RELIEF_NONE);
	gtk_widget_set_valign(closeBtn, GTK_ALIGN_CENTER);
	gtk_style_context_add_class(
		gtk_widget_get_style_context(closeBtn),
		"extera-webapp-close");
	gtk_box_pack_end(GTK_BOX(headerBox), closeBtn, FALSE, FALSE, 0);

	gtk_box_pack_start(GTK_BOX(vbox), headerEventBox, FALSE, FALSE, 0);

	WebKitUserContentManager *ucm = webkit_user_content_manager_new();
	static constexpr const char *kShimJs =
		"(function(){"
		"if(window.TelegramWebviewProxy)return;"
		"window.TelegramWebviewProxy={"
		"postEvent:function(eventType,eventData){"
		"try{window.webkit.messageHandlers.tgWebviewProxy.postMessage("
		"JSON.stringify({eventType:String(eventType||''),"
		"eventData:typeof eventData==='string'?eventData:JSON.stringify(eventData||{})}));}"
		"catch(_){}"
		"}"
		"};"
		"})();";
	WebKitUserScript *script = webkit_user_script_new(
		kShimJs,
		WEBKIT_USER_CONTENT_INJECT_TOP_FRAME,
		WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START,
		nullptr,
		nullptr);
	webkit_user_content_manager_add_script(ucm, script);
	webkit_user_script_unref(script);
	webkit_user_content_manager_register_script_message_handler(
		ucm,
		"tgWebviewProxy");

	st->ucm = ucm;
	st->ucmHandlerId = g_signal_connect(
		ucm,
		"script-message-received::tgWebviewProxy",
		G_CALLBACK(OnProxyScriptMessage),
		st);
	WebKitWebContext *ephemeralCtx = webkit_web_context_new_ephemeral();
	GtkWidget *webView = GTK_WIDGET(g_object_new(
		WEBKIT_TYPE_WEB_VIEW,
		"web-context",
		ephemeralCtx,
		"user-content-manager",
		ucm,
		nullptr));
	g_object_unref(ephemeralCtx);
	st->webView = webView;
	WebKitSettings *settings = webkit_web_view_get_settings(WEBKIT_WEB_VIEW(webView));
	webkit_settings_set_enable_javascript(settings, TRUE);
	webkit_settings_set_enable_media_stream(settings, FALSE);

	ApplyHeaderColor(st, st->headerHex);
	ApplyBackgroundColor(st, st->bgHex);

	gtk_box_pack_start(GTK_BOX(vbox), webView, TRUE, TRUE, 0);

	g_signal_connect(headerEventBox, "button-press-event", G_CALLBACK(OnHeaderButtonPress), st);
	g_signal_connect(closeBtn, "clicked", G_CALLBACK(OnCloseClicked), st);
	g_signal_connect(webView, "decide-policy", G_CALLBACK(OnDecidePolicy), st);
	g_signal_connect(win, "destroy", G_CALLBACK(OnWebAppDestroy), st);

	gWebAppWindows.push_back(win);
	webkit_web_view_load_uri(WEBKIT_WEB_VIEW(webView), urlUtf8.c_str());
	gtk_widget_show_all(win);
	gtk_window_present(GTK_WINDOW(win));
}

void HostCloseAllWebAppWindows() {
	auto copy = gWebAppWindows;
	gWebAppWindows.clear();
	for (GtkWidget *win : copy) {
		if (win && GTK_IS_WIDGET(win)) {
			gtk_widget_destroy(win);
		}
	}
}

} // namespace FlutterBridge
