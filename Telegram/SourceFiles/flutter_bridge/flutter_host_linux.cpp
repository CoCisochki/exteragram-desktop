#include "flutter_bridge/flutter_host.h"
#include "flutter_bridge/flutter_bridge_internal.h"
#include "flutter_bridge/platform_texture_host.h"

#include <algorithm>
#include <cstring>
#include <utility>
#include <vector>

#include <flutter_linux/flutter_linux.h>
#include <glib/gstdio.h>
#ifdef __GLIBC__
#include <malloc.h>
#endif // __GLIBC__
#include <gtk/gtk.h>

namespace FlutterBridge {

void SetLinuxTextureRegistrar(FlTextureRegistrar *registrar);

namespace {

constexpr double kEdgeThickness = 6.0;
constexpr double kCornerSize = 12.0;

struct LastButtonPress {
	bool valid = false;
	guint button = GDK_BUTTON_PRIMARY;
	gdouble xWidget = 0.0;
	gdouble yWidget = 0.0;
	gdouble xRoot = 0.0;
	gdouble yRoot = 0.0;
	guint32 time = GDK_CURRENT_TIME;
};

GtkWindow *gWindow = nullptr;
FlView *gView = nullptr;
gulong gDestroyHandlerId = 0;
gulong gButtonPressHandlerId = 0;
gulong gDragDropHandlerId = 0;
gulong gDragMotionHandlerId = 0;
gulong gDragLeaveHandlerId = 0;
gulong gActiveNotifyHandlerId = 0;
gulong gKeyPressHandlerId = 0;
gulong gWindowStateHandlerId = 0;
gulong gDeleteEventHandlerId = 0;
bool gDragHoverActive = false;
std::function<void()> gOnWindowClosed;
bool gShuttingDown = false;
LastButtonPress gLastPress;
struct OpenDialogEntry {
	GtkNativeDialog *dialog = nullptr;
	gulong responseHandlerId = 0;
};
std::vector<OpenDialogEntry> gOpenDialogs;

void EraseOpenDialog(GtkNativeDialog *dialog) {
	const auto it = std::find_if(
		gOpenDialogs.begin(),
		gOpenDialogs.end(),
		[dialog](const OpenDialogEntry &entry) {
			return entry.dialog == dialog;
		});
	if (it != gOpenDialogs.end()) {
		gOpenDialogs.erase(it);
	}
}

void DestroyOpenDialogs() {
	auto dialogs = std::move(gOpenDialogs);
	gOpenDialogs.clear();
	for (const auto &entry : dialogs) {
		if (entry.responseHandlerId != 0) {
			g_signal_handler_disconnect(entry.dialog, entry.responseHandlerId);
		}
		gtk_native_dialog_destroy(entry.dialog);
		g_object_unref(entry.dialog);
	}
}

void DestroyReqId(gpointer ptr) {
	delete static_cast<int64_t*>(ptr);
}

std::string EscapeJsonString(const char *src) {
	if (!src) {
		return "";
	}
	std::string out;
	for (const unsigned char *p = reinterpret_cast<const unsigned char*>(src);
			*p;
			++p) {
		const unsigned char c = *p;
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
				g_snprintf(buf, sizeof(buf), "\\u%04x", c);
				out += buf;
			} else {
				out.push_back(static_cast<char>(c));
			}
			break;
		}
	}
	return out;
}

void OnDragDataReceived(
		GtkWidget *,
		GdkDragContext *context,
		gint,
		gint,
		GtkSelectionData *data,
		guint,
		guint time_,
		gpointer) {
	gchar **uris = data ? gtk_selection_data_get_uris(data) : nullptr;
	if (!uris) {
		if (context) {
			gtk_drag_finish(context, FALSE, FALSE, time_);
		}
		return;
	}
	std::string json = "{\"paths\":[";
	bool first = true;
	for (gchar **it = uris; *it; ++it) {
		gchar *path = g_filename_from_uri(*it, nullptr, nullptr);
		if (path) {
			if (!first) {
				json += ",";
			}
			first = false;
			json += "\"";
			json += EscapeJsonString(path);
			json += "\"";
			g_free(path);
		}
	}
	json += "]}";
	g_strfreev(uris);
	if (!first) {
		PostJsonEvent("files_dropped", json);
	}
	if (gDragHoverActive) {
		gDragHoverActive = false;
		PostJsonEvent("drag_hover", "{\"active\":false}");
	}
	if (context) {
		gtk_drag_finish(context, !first ? TRUE : FALSE, FALSE, time_);
	}
}

gboolean OnDragMotion(
		GtkWidget *,
		GdkDragContext *context,
		gint,
		gint,
		guint time_,
		gpointer) {
	if (!gDragHoverActive) {
		gDragHoverActive = true;
		PostJsonEvent("drag_hover", "{\"active\":true}");
	}
	if (context) {
		gdk_drag_status(context, GDK_ACTION_COPY, time_);
	}
	return TRUE;
}

void OnDragLeave(
		GtkWidget *,
		GdkDragContext *,
		guint,
		gpointer) {
	if (gDragHoverActive) {
		gDragHoverActive = false;
		PostJsonEvent("drag_hover", "{\"active\":false}");
	}
}

void OnFileChooserResponse(
		GtkNativeDialog *dialog,
		gint responseId,
		gpointer) {
	auto *reqIdPtr = static_cast<int64_t*>(
		g_object_get_data(G_OBJECT(dialog), "tg_req_id"));
	const int64_t requestId = reqIdPtr ? *reqIdPtr : 0;
	EraseOpenDialog(dialog);

	std::string json = "{\"requestId\":" + std::to_string(requestId)
		+ ",\"paths\":[";
	if (responseId == GTK_RESPONSE_ACCEPT) {
		GSList *files = gtk_file_chooser_get_filenames(GTK_FILE_CHOOSER(dialog));
		bool first = true;
		for (GSList *node = files; node; node = node->next) {
			gchar *path = static_cast<gchar*>(node->data);
			if (path) {
				if (!first) {
					json += ",";
				}
				first = false;
				json += "\"";
				json += EscapeJsonString(path);
				json += "\"";
				g_free(path);
			}
		}
		g_slist_free(files);
	}
	json += "]}";
	g_object_unref(dialog);
	PostJsonEvent("file_picked", json);
}

void OnSaveFileChooserResponse(
		GtkNativeDialog *dialog,
		gint responseId,
		gpointer) {
	auto *reqIdPtr = static_cast<int64_t*>(
		g_object_get_data(G_OBJECT(dialog), "tg_req_id"));
	const int64_t requestId = reqIdPtr ? *reqIdPtr : 0;
	EraseOpenDialog(dialog);

	std::string pathStr;
	if (responseId == GTK_RESPONSE_ACCEPT) {
		gchar *path = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog));
		if (path) {
			pathStr = path;
			g_free(path);
		}
	}
	g_object_unref(dialog);
	PostJsonEvent(
		"save_path_picked",
		"{\"requestId\":" + std::to_string(requestId)
			+ ",\"path\":\"" + EscapeJsonString(pathStr.c_str()) + "\"}");
}

void OnWindowDestroy(GtkWidget *, gpointer) {
	SetHostWindowActive(false);
	ResetBridgePort();
	HostCloseAllWebAppWindows();
	DestroyOpenDialogs();
	// Clear registrar before freeing tracked wrappers: GTK destroys child FlView
	// (and its FlEngine) prior to emitting the window's "destroy" signal.
	SetLinuxTextureRegistrar(nullptr);
	HostDestroyAllRgbaTextures();
	ShutdownCoreBridge();

	const auto callback = std::move(gOnWindowClosed);
	gWindow = nullptr;
	gView = nullptr;
	gDestroyHandlerId = 0;
	gButtonPressHandlerId = 0;
	gDragDropHandlerId = 0;
	gDragMotionHandlerId = 0;
	gDragLeaveHandlerId = 0;
	gActiveNotifyHandlerId = 0;
	gKeyPressHandlerId = 0;
	gWindowStateHandlerId = 0;
	gDeleteEventHandlerId = 0;
	gDragHoverActive = false;
	gOnWindowClosed = nullptr;
	gLastPress = {};
	if (!gShuttingDown && callback) {
		callback();
	}
}

gboolean OnWindowStateEvent(
		GtkWidget *,
		GdkEventWindowState *event,
		gpointer) {
	if (event && (event->changed_mask & GDK_WINDOW_STATE_MAXIMIZED) != 0) {
		const bool maximized =
			(event->new_window_state & GDK_WINDOW_STATE_MAXIMIZED) != 0;
		PostJsonEvent(
			"window_state",
			maximized ? "{\"maximized\":true}" : "{\"maximized\":false}");
	}
	if (event && (event->changed_mask & GDK_WINDOW_STATE_ICONIFIED) != 0) {
		const bool minimized =
			(event->new_window_state & GDK_WINDOW_STATE_ICONIFIED) != 0;
		PostJsonEvent(
			"window_state",
			minimized ? "{\"minimized\":true}" : "{\"minimized\":false}");
	}
	return FALSE;
}

gboolean OnWindowDeleteEvent(GtkWidget *, GdkEvent *, gpointer) {
	if (ShouldHideHostOnClose()) {
		HostHide();
		return TRUE;
	}
	return FALSE;
}

void OnWindowActiveNotify(GObject *obj, GParamSpec *, gpointer) {
	if (!obj) {
		return;
	}
	const gboolean active = gtk_window_is_active(GTK_WINDOW(obj));
	SetHostWindowActive(active != FALSE);
	PostJsonEvent(
		"window_active",
		active ? "{\"active\":true}" : "{\"active\":false}");
	if (active) {
		DispatchNotifyUserActivity();
	} else {
#ifdef __GLIBC__
		malloc_trim(0);
#endif // __GLIBC__
	}
}

gboolean OnWindowKeyPress(GtkWidget *, GdkEventKey *, gpointer) {
	DispatchNotifyUserActivity();
	return FALSE;
}

void CleanupOldClipboardPngs(const char *cacheDir) {
	if (!cacheDir) {
		return;
	}
	GDir *dir = g_dir_open(cacheDir, 0, nullptr);
	if (!dir) {
		return;
	}
	const gint64 nowUs = g_get_real_time();
	const char *name = nullptr;
	while ((name = g_dir_read_name(dir)) != nullptr) {
		if (g_str_has_prefix(name, "exteragram_clip_")
				&& g_str_has_suffix(name, ".png")) {
			gchar *fullPath = g_build_filename(cacheDir, name, nullptr);
			GStatBuf st{};
			if (g_stat(fullPath, &st) == 0) {
				const gint64 ageSec = (nowUs / 1000000) - st.st_mtime;
				if (ageSec > 600) {
					g_unlink(fullPath);
				}
			}
			g_free(fullPath);
		}
	}
	g_dir_close(dir);
}

GdkWindowEdge MapResizeEdge(int32_t edge) {
	switch (edge) {
	case 0: return GDK_WINDOW_EDGE_NORTH_WEST;
	case 1: return GDK_WINDOW_EDGE_NORTH;
	case 2: return GDK_WINDOW_EDGE_NORTH_EAST;
	case 3: return GDK_WINDOW_EDGE_WEST;
	case 4: return GDK_WINDOW_EDGE_EAST;
	case 5: return GDK_WINDOW_EDGE_SOUTH_WEST;
	case 6: return GDK_WINDOW_EDGE_SOUTH;
	case 7: return GDK_WINDOW_EDGE_SOUTH_EAST;
	default: return GDK_WINDOW_EDGE_SOUTH_EAST;
	}
}

bool HitTestResizeEdge(
		double x,
		double y,
		double width,
		double height,
		GdkWindowEdge *outEdge) {
	const bool left = x < kEdgeThickness;
	const bool right = x >= (width - kEdgeThickness);
	const bool top = y < kEdgeThickness;
	const bool bottom = y >= (height - kEdgeThickness);

	const bool cornerLeft = x < kCornerSize;
	const bool cornerRight = x >= (width - kCornerSize);
	const bool cornerTop = y < kCornerSize;
	const bool cornerBottom = y >= (height - kCornerSize);

	if ((top && cornerLeft) || (left && cornerTop)) {
		*outEdge = GDK_WINDOW_EDGE_NORTH_WEST;
		return true;
	}
	if ((top && cornerRight) || (right && cornerTop)) {
		*outEdge = GDK_WINDOW_EDGE_NORTH_EAST;
		return true;
	}
	if ((bottom && cornerLeft) || (left && cornerBottom)) {
		*outEdge = GDK_WINDOW_EDGE_SOUTH_WEST;
		return true;
	}
	if ((bottom && cornerRight) || (right && cornerBottom)) {
		*outEdge = GDK_WINDOW_EDGE_SOUTH_EAST;
		return true;
	}
	if (top) {
		*outEdge = GDK_WINDOW_EDGE_NORTH;
		return true;
	}
	if (bottom) {
		*outEdge = GDK_WINDOW_EDGE_SOUTH;
		return true;
	}
	if (left) {
		*outEdge = GDK_WINDOW_EDGE_WEST;
		return true;
	}
	if (right) {
		*outEdge = GDK_WINDOW_EDGE_EAST;
		return true;
	}
	return false;
}

gboolean OnViewButtonPress(GtkWidget *widget, GdkEventButton *event, gpointer) {
	if (!event || event->button != GDK_BUTTON_PRIMARY) {
		return FALSE;
	}

	gLastPress.valid = true;
	gLastPress.button = event->button;
	gLastPress.xWidget = event->x;
	gLastPress.yWidget = event->y;
	gLastPress.xRoot = event->x_root;
	gLastPress.yRoot = event->y_root;
	gLastPress.time = event->time;

	if (!gWindow) {
		return FALSE;
	}

	const double width = static_cast<double>(gtk_widget_get_allocated_width(widget));
	const double height = static_cast<double>(gtk_widget_get_allocated_height(widget));
	GdkWindowEdge edge = GDK_WINDOW_EDGE_SOUTH_EAST;
	if (HitTestResizeEdge(event->x, event->y, width, height, &edge)) {
		// Handle edge/corner resize synchronously on the live GdkEventButton so
		// Wayland receives a fresh grab serial and FlView never gets stuck in a
		// pressed state when compositor wl_pointer.leave swallows release.
		gtk_window_begin_resize_drag(
			gWindow,
			edge,
			static_cast<gint>(event->button),
			static_cast<gint>(event->x_root),
			static_cast<gint>(event->y_root),
			event->time);
		return TRUE;
	}

	return FALSE;
}

void SynthesizePrimaryReleaseToView() {
	if (!gView || !gLastPress.valid) {
		return;
	}
	GtkWidget *viewWidget = GTK_WIDGET(gView);
	GdkWindow *gdkWindow = gtk_widget_get_window(viewWidget);
	if (!gdkWindow) {
		return;
	}

	GdkEvent *ev = gdk_event_new(GDK_BUTTON_RELEASE);
	ev->button.window = GDK_WINDOW(g_object_ref(gdkWindow));
	ev->button.send_event = TRUE;
	ev->button.time = gLastPress.time;
	ev->button.x = gLastPress.xWidget;
	ev->button.y = gLastPress.yWidget;
	ev->button.x_root = gLastPress.xRoot;
	ev->button.y_root = gLastPress.yRoot;
	ev->button.button = gLastPress.button;
	ev->button.state = GDK_BUTTON1_MASK;

	if (GdkDisplay *display = gtk_widget_get_display(viewWidget)) {
		if (GdkSeat *seat = gdk_display_get_default_seat(display)) {
			if (GdkDevice *pointer = gdk_seat_get_pointer(seat)) {
				gdk_event_set_device(ev, pointer);
			}
		}
	}

	gtk_widget_event(viewWidget, ev);
	gdk_event_free(ev);
}

} // namespace

bool StartHost(std::function<void()> onWindowClosed) {
	if (gWindow) {
		return ActivateHost();
	}

	// Never call gtk_main(): Qt's QEventDispatcherGlib already pumps the
	// default GLib GMainContext.
	if (!gtk_init_check(nullptr, nullptr)) {
		g_warning("FlutterBridge: gtk_init_check failed.");
		return false;
	}

	gShuttingDown = false;
	gLastPress = {};
	gOnWindowClosed = std::move(onWindowClosed);

	GtkWidget *windowWidget = gtk_window_new(GTK_WINDOW_TOPLEVEL);
	GtkWindow *window = GTK_WINDOW(windowWidget);
	gtk_window_set_title(window, "exteraGram");
	gtk_window_set_default_icon_name("com.exteragram.desktop");
	if (gchar *exePath = g_file_read_link("/proc/self/exe", nullptr)) {
		gchar *exeDir = g_path_get_dirname(exePath);
		gchar *iconPath = g_build_filename(exeDir, "icon.png", nullptr);
		GdkPixbuf *pixbuf = gdk_pixbuf_new_from_file(iconPath, nullptr);
		if (!pixbuf) {
			gchar *altIconPath = g_build_filename(
				exeDir,
				"com.exteragram.desktop.png",
				nullptr);
			pixbuf = gdk_pixbuf_new_from_file(altIconPath, nullptr);
			g_free(altIconPath);
		}
		if (pixbuf) {
			gtk_window_set_icon(window, pixbuf);
			gtk_window_set_default_icon(pixbuf);
			g_object_unref(pixbuf);
		}
		g_free(iconPath);
		g_free(exeDir);
		g_free(exePath);
	}
	gtk_window_set_default_size(window, 1280, 800);
	gtk_window_set_decorated(window, FALSE);

	GdkGeometry minGeometry{};
	minGeometry.min_width = 760;
	minGeometry.min_height = 540;
	gtk_window_set_geometry_hints(window, nullptr, &minGeometry, GDK_HINT_MIN_SIZE);

	g_autoptr(FlDartProject) project = fl_dart_project_new();
	FlView *view = fl_view_new(project);
	if (!view) {
		gtk_widget_destroy(windowWidget);
		gOnWindowClosed = nullptr;
		return false;
	}
	if (FlEngine *engine = fl_view_get_engine(view)) {
		SetLinuxTextureRegistrar(fl_engine_get_texture_registrar(engine));
	}
	gtk_widget_add_events(GTK_WIDGET(view), GDK_BUTTON_PRESS_MASK);
	gButtonPressHandlerId = g_signal_connect(
		GTK_WIDGET(view),
		"button-press-event",
		G_CALLBACK(OnViewButtonPress),
		nullptr);
	static const GtkTargetEntry kDropTargets[] = {
		{ const_cast<char*>("text/uri-list"), 0, 1 },
	};
	gtk_drag_dest_set(
		GTK_WIDGET(view),
		GTK_DEST_DEFAULT_ALL,
		kDropTargets,
		1,
		GDK_ACTION_COPY);
	gDragDropHandlerId = g_signal_connect(
		GTK_WIDGET(view),
		"drag-data-received",
		G_CALLBACK(OnDragDataReceived),
		nullptr);
	gDragMotionHandlerId = g_signal_connect(
		GTK_WIDGET(view),
		"drag-motion",
		G_CALLBACK(OnDragMotion),
		nullptr);
	gDragLeaveHandlerId = g_signal_connect(
		GTK_WIDGET(view),
		"drag-leave",
		G_CALLBACK(OnDragLeave),
		nullptr);

	gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
	gtk_widget_show(GTK_WIDGET(view));
	gtk_widget_show(windowWidget);
	gtk_widget_grab_focus(GTK_WIDGET(view));

	gWindow = window;
	gView = view;
	SetHostWindowActive(gtk_window_is_active(window) != FALSE);
	gActiveNotifyHandlerId = g_signal_connect(
		windowWidget,
		"notify::is-active",
		G_CALLBACK(OnWindowActiveNotify),
		nullptr);
	gKeyPressHandlerId = g_signal_connect(
		GTK_WIDGET(view),
		"key-press-event",
		G_CALLBACK(OnWindowKeyPress),
		nullptr);
	gWindowStateHandlerId = g_signal_connect(
		windowWidget,
		"window-state-event",
		G_CALLBACK(OnWindowStateEvent),
		nullptr);
	gDeleteEventHandlerId = g_signal_connect(
		windowWidget,
		"delete-event",
		G_CALLBACK(OnWindowDeleteEvent),
		nullptr);
	gDestroyHandlerId = g_signal_connect(
		windowWidget,
		"destroy",
		G_CALLBACK(OnWindowDestroy),
		nullptr);
	return true;
}

bool ActivateHost() {
	if (!gWindow) {
		return false;
	}
	gtk_widget_show(GTK_WIDGET(gWindow));
	gtk_window_deiconify(gWindow);
	gtk_window_present(gWindow);
	if (gView) {
		gtk_widget_grab_focus(GTK_WIDGET(gView));
	}
	return true;
}

void HideHost() {
	HostHide();
}

bool IsHostWindowVisible() {
	return gWindow && gtk_widget_get_visible(GTK_WIDGET(gWindow));
}

void ShutdownHost() {
	SetHostWindowActive(false);
	ResetBridgePort();
	HostCloseAllWebAppWindows();
	ShutdownCoreBridge();
	HostDestroyAllRgbaTextures();

	if (!gWindow) {
		gOnWindowClosed = nullptr;
		return;
	}
	gShuttingDown = true;
	GtkWindow *window = gWindow;
	FlView *view = gView;
	gWindow = nullptr;
	gView = nullptr;
	if (view && gButtonPressHandlerId != 0) {
		g_signal_handler_disconnect(GTK_WIDGET(view), gButtonPressHandlerId);
		gButtonPressHandlerId = 0;
	}
	if (view && gDragDropHandlerId != 0) {
		g_signal_handler_disconnect(GTK_WIDGET(view), gDragDropHandlerId);
		gDragDropHandlerId = 0;
	}
	if (view && gDragMotionHandlerId != 0) {
		g_signal_handler_disconnect(GTK_WIDGET(view), gDragMotionHandlerId);
		gDragMotionHandlerId = 0;
	}
	if (view && gDragLeaveHandlerId != 0) {
		g_signal_handler_disconnect(GTK_WIDGET(view), gDragLeaveHandlerId);
		gDragLeaveHandlerId = 0;
	}
	gDragHoverActive = false;
	if (view && gKeyPressHandlerId != 0) {
		g_signal_handler_disconnect(GTK_WIDGET(view), gKeyPressHandlerId);
		gKeyPressHandlerId = 0;
	}
	if (gActiveNotifyHandlerId != 0) {
		g_signal_handler_disconnect(window, gActiveNotifyHandlerId);
		gActiveNotifyHandlerId = 0;
	}
	if (gWindowStateHandlerId != 0) {
		g_signal_handler_disconnect(window, gWindowStateHandlerId);
		gWindowStateHandlerId = 0;
	}
	if (gDeleteEventHandlerId != 0) {
		g_signal_handler_disconnect(window, gDeleteEventHandlerId);
		gDeleteEventHandlerId = 0;
	}
	if (gDestroyHandlerId != 0) {
		g_signal_handler_disconnect(window, gDestroyHandlerId);
		gDestroyHandlerId = 0;
	}
	gOnWindowClosed = nullptr;
	gLastPress = {};
	DestroyOpenDialogs();
	gtk_widget_destroy(GTK_WIDGET(window));
	gShuttingDown = false;
}

void HostStartDrag() {
	if (!gWindow || !gLastPress.valid) {
		return;
	}
	SynthesizePrimaryReleaseToView();
	gtk_window_begin_move_drag(
		gWindow,
		static_cast<gint>(gLastPress.button),
		static_cast<gint>(gLastPress.xRoot),
		static_cast<gint>(gLastPress.yRoot),
		gLastPress.time);
	gLastPress.valid = false;
}

void HostStartResize(int32_t edge) {
	if (!gWindow || !gLastPress.valid) {
		return;
	}
	SynthesizePrimaryReleaseToView();
	gtk_window_begin_resize_drag(
		gWindow,
		MapResizeEdge(edge),
		static_cast<gint>(gLastPress.button),
		static_cast<gint>(gLastPress.xRoot),
		static_cast<gint>(gLastPress.yRoot),
		gLastPress.time);
	gLastPress.valid = false;
}

void HostMinimize() {
	if (gWindow) {
		gtk_window_iconify(gWindow);
	}
}

void HostToggleMaximize() {
	if (!gWindow) {
		return;
	}
	if (gtk_window_is_maximized(gWindow)) {
		gtk_window_unmaximize(gWindow);
	} else {
		gtk_window_maximize(gWindow);
	}
}

void HostHide() {
	if (gWindow) {
		SetHostWindowActive(false);
		gtk_widget_hide(GTK_WIDGET(gWindow));
		PostJsonEvent("window_active", "{\"active\":false}");
	}
}

void HostClose() {
	if (!gWindow) {
		return;
	}
	if (ShouldHideHostOnClose()) {
		HostHide();
		return;
	}
	gtk_window_close(gWindow);
}

void HostPickFile(int64_t requestId, bool mediaOnly) {
	if (!gWindow) {
		return;
	}
	GtkFileChooserNative *chooser = gtk_file_chooser_native_new(
		mediaOnly ? "Choose Photo or Video" : "Choose File",
		gWindow,
		GTK_FILE_CHOOSER_ACTION_OPEN,
		"Send",
		"Cancel");
	gtk_file_chooser_set_select_multiple(GTK_FILE_CHOOSER(chooser), TRUE);
	if (mediaOnly) {
		GtkFileFilter *filter = gtk_file_filter_new();
		gtk_file_filter_set_name(filter, "Media files");
		gtk_file_filter_add_mime_type(filter, "image/*");
		gtk_file_filter_add_mime_type(filter, "video/*");
		gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(chooser), filter);
	}
	g_object_set_data_full(
		G_OBJECT(chooser),
		"tg_req_id",
		new int64_t(requestId),
		DestroyReqId);
	const gulong handlerId = g_signal_connect(
		chooser,
		"response",
		G_CALLBACK(OnFileChooserResponse),
		nullptr);
	gOpenDialogs.push_back({ GTK_NATIVE_DIALOG(chooser), handlerId });
	gtk_native_dialog_show(GTK_NATIVE_DIALOG(chooser));
}

void HostPasteClipboardImage(int64_t requestId) {
	GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
	GdkPixbuf *pixbuf = cb ? gtk_clipboard_wait_for_image(cb) : nullptr;
	if (!pixbuf) {
		PostJsonEvent(
			"clipboard_image",
			"{\"requestId\":" + std::to_string(requestId) + ",\"path\":\"\"}");
		return;
	}
	const char *cacheDir = g_get_user_cache_dir();
	const char *resolvedDir = cacheDir ? cacheDir : "/tmp";
	CleanupOldClipboardPngs(resolvedDir);
	std::string outPath = std::string(resolvedDir)
		+ "/exteragram_clip_"
		+ std::to_string(g_get_real_time())
		+ ".png";
	GError *err = nullptr;
	const gboolean saved = gdk_pixbuf_save(
		pixbuf,
		outPath.c_str(),
		"png",
		&err,
		nullptr);
	if (err) {
		g_error_free(err);
	}
	g_object_unref(pixbuf);
	if (!saved) {
		outPath.clear();
	}
	PostJsonEvent(
		"clipboard_image",
		"{\"requestId\":" + std::to_string(requestId)
			+ ",\"path\":\"" + EscapeJsonString(outPath.c_str()) + "\"}");
}

void HostPasteClipboardRich() {
	GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
	if (cb) {
		if (gchar **uris = gtk_clipboard_wait_for_uris(cb)) {
			std::string json = "{\"kind\":\"files\",\"paths\":[";
			bool first = true;
			for (gchar **it = uris; *it; ++it) {
				gchar *path = g_filename_from_uri(*it, nullptr, nullptr);
				if (path) {
					if (g_file_test(path, G_FILE_TEST_EXISTS)) {
						if (!first) {
							json += ",";
						}
						first = false;
						json += "\"";
						json += EscapeJsonString(path);
						json += "\"";
					}
					g_free(path);
				}
			}
			json += "]}";
			g_strfreev(uris);
			if (!first) {
				PostJsonEvent("clipboard_paste_result", json);
				return;
			}
		}
		if (GdkPixbuf *pixbuf = gtk_clipboard_wait_for_image(cb)) {
			const char *cacheDir = g_get_user_cache_dir();
			const char *resolvedDir = cacheDir ? cacheDir : "/tmp";
			CleanupOldClipboardPngs(resolvedDir);
			std::string outPath = std::string(resolvedDir)
				+ "/exteragram_clip_"
				+ std::to_string(g_get_real_time())
				+ ".png";
			GError *err = nullptr;
			const gboolean saved = gdk_pixbuf_save(
				pixbuf,
				outPath.c_str(),
				"png",
				&err,
				nullptr);
			if (err) {
				g_error_free(err);
			}
			g_object_unref(pixbuf);
			if (saved && !outPath.empty()) {
				PostJsonEvent(
					"clipboard_paste_result",
					"{\"kind\":\"image\",\"paths\":[\""
						+ EscapeJsonString(outPath.c_str()) + "\"]}");
				return;
			}
		}
	}
	PostJsonEvent(
		"clipboard_paste_result",
		"{\"kind\":\"none\",\"paths\":[]}");
}

void HostPickSavePath(
		int64_t requestId,
		const std::string &suggestedNameUtf8) {
	if (!gWindow) {
		PostJsonEvent(
			"save_path_picked",
			"{\"requestId\":" + std::to_string(requestId) + ",\"path\":\"\"}");
		return;
	}
	GtkFileChooserNative *chooser = gtk_file_chooser_native_new(
		"Save File",
		gWindow,
		GTK_FILE_CHOOSER_ACTION_SAVE,
		"Save",
		"Cancel");
	gtk_file_chooser_set_do_overwrite_confirmation(
		GTK_FILE_CHOOSER(chooser),
		TRUE);
	if (!suggestedNameUtf8.empty()) {
		gtk_file_chooser_set_current_name(
			GTK_FILE_CHOOSER(chooser),
			suggestedNameUtf8.c_str());
	}
	g_object_set_data_full(
		G_OBJECT(chooser),
		"tg_req_id",
		new int64_t(requestId),
		DestroyReqId);
	const gulong handlerId = g_signal_connect(
		chooser,
		"response",
		G_CALLBACK(OnSaveFileChooserResponse),
		nullptr);
	gOpenDialogs.push_back({ GTK_NATIVE_DIALOG(chooser), handlerId });
	gtk_native_dialog_show(GTK_NATIVE_DIALOG(chooser));
}

} // namespace FlutterBridge
