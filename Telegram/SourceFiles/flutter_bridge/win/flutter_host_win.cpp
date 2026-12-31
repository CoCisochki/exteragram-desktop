#include "flutter_bridge/flutter_host.h"
#include "flutter_bridge/flutter_bridge_internal.h"
#include "flutter_bridge/platform_texture_host.h"
#include "flutter_bridge/win/flutter_win_internal.h"

#include <algorithm>
#include <atomic>
#include <cderr.h>
#include <commdlg.h>
#include <cstring>
#include <cwchar>
#include <dwmapi.h>
#include <flutter_windows.h>
#include <ole2.h>
#include <shellapi.h>
#include <string>
#include <vector>
#include <windowsx.h>

namespace FlutterBridge {
namespace {

constexpr wchar_t kWindowClassName[] = L"ExteraGramFlutterHost";
constexpr int kDefaultWidth = 1280;
constexpr int kDefaultHeight = 800;
constexpr int kMinWidthLogical = 360;
constexpr int kMinHeightLogical = 480;
constexpr int kResizeBorderLogical = 6;
constexpr int kResizeCornerLogical = 12;

constexpr DWORD kDwmwaUseImmersiveDarkMode = 20;
constexpr DWORD kDwmwaWindowCornerPreference = 33;
constexpr DWORD kDwmwcpRound = 2;

const GUID kIidUnknown = {
	0x00000000, 0x0000, 0x0000, { 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46 }
};
const GUID kIidDropTarget = {
	0x00000122, 0x0000, 0x0000, { 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46 }
};

HWND gHwnd = nullptr;
HWND gViewHwnd = nullptr;
HWND gDropTargetHwnd = nullptr;
HWND gDropFallbackHwnd = nullptr;
WNDPROC gOrigViewWndProc = nullptr;
FlutterDesktopViewControllerRef gViewController = nullptr;
FlutterDesktopEngineRef gEngine = nullptr;
HICON gIconBig = nullptr;
HICON gIconSmall = nullptr;
bool gClassRegistered = false;
bool gOleInitialized = false;
bool gShuttingDown = false;
bool gTornDown = false;
bool gDragHoverActive = false;
bool gLastMaximized = false;
bool gLastMinimized = false;
std::function<void()> gOnWindowClosed;

void CleanupOldClipboardPngs() {
	std::wstring dir(MAX_PATH + 1, L'\0');
	const DWORD len = GetTempPathW(static_cast<DWORD>(dir.size()), dir.data());
	if (len == 0 || len >= dir.size()) return;
	dir.resize(len);
	if (!dir.empty() && dir.back() != L'\\' && dir.back() != L'/') {
		dir.push_back(L'\\');
	}

	FILETIME nowFt{};
	GetSystemTimeAsFileTime(&nowFt);
	ULARGE_INTEGER nowUl{};
	nowUl.LowPart = nowFt.dwLowDateTime;
	nowUl.HighPart = nowFt.dwHighDateTime;
	constexpr uint64_t kTenMinTicks = 600ULL * 10000000ULL;

	WIN32_FIND_DATAW fd{};
	HANDLE hFind = FindFirstFileW((dir + L"exteragram_clip_*.png").c_str(), &fd);
	if (hFind == INVALID_HANDLE_VALUE) return;
	do {
		if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) continue;
		ULARGE_INTEGER fileUl{};
		fileUl.LowPart = fd.ftLastWriteTime.dwLowDateTime;
		fileUl.HighPart = fd.ftLastWriteTime.dwHighDateTime;
		if (nowUl.QuadPart > fileUl.QuadPart
				&& (nowUl.QuadPart - fileUl.QuadPart) > kTenMinTicks) {
			DeleteFileW((dir + fd.cFileName).c_str());
		}
	} while (FindNextFileW(hFind, &fd));
	FindClose(hFind);
}

std::string BuildPathsJsonArray(const std::vector<std::string> &paths) {
	std::string out = "[";
	for (size_t i = 0; i < paths.size(); ++i) {
		if (i > 0) out.push_back(',');
		out.push_back('"');
		out += EscapeJsonString(paths[i]);
		out.push_back('"');
	}
	out.push_back(']');
	return out;
}

std::vector<std::string> ExtractDropPaths(HDROP hDrop, bool filterExisting) {
	std::vector<std::string> paths;
	if (!hDrop) return paths;
	const UINT count = DragQueryFileW(hDrop, 0xFFFFFFFFU, nullptr, 0);
	paths.reserve(count);
	for (UINT i = 0; i < count; ++i) {
		const UINT len = DragQueryFileW(hDrop, i, nullptr, 0);
		if (len == 0) continue;
		std::wstring buf(static_cast<size_t>(len) + 1, L'\0');
		if (DragQueryFileW(hDrop, i, buf.data(), len + 1) == 0) continue;
		buf.resize(len);
		if (filterExisting && GetFileAttributesW(buf.c_str()) == INVALID_FILE_ATTRIBUTES) {
			continue;
		}
		const std::string utf8 = WideToUtf8(buf);
		if (!utf8.empty()) paths.push_back(utf8);
	}
	return paths;
}

void EmitDropHover(bool active) {
	if (gDragHoverActive == active) return;
	gDragHoverActive = active;
	PostJsonEvent("drag_hover", active ? "{\"active\":true}" : "{\"active\":false}");
}

class HostDropTarget final : public IDropTarget {
public:
	HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **ppv) override {
		if (!ppv) return E_POINTER;
		if (std::memcmp(&riid, &kIidUnknown, sizeof(GUID)) == 0
				|| std::memcmp(&riid, &kIidDropTarget, sizeof(GUID)) == 0) {
			*ppv = static_cast<IDropTarget*>(this);
			AddRef();
			return S_OK;
		}
		*ppv = nullptr;
		return E_NOINTERFACE;
	}
	ULONG STDMETHODCALLTYPE AddRef() override {
		return static_cast<ULONG>(refCount_.fetch_add(1, std::memory_order_relaxed) + 1);
	}
	ULONG STDMETHODCALLTYPE Release() override {
		const LONG next = refCount_.fetch_sub(1, std::memory_order_acq_rel) - 1;
		if (next == 0) delete this;
		return static_cast<ULONG>(next);
	}
	HRESULT STDMETHODCALLTYPE DragEnter(IDataObject *dataObj, DWORD, POINTL, DWORD *effect) override {
		hasFiles_ = HasHdrop(dataObj);
		if (effect) *effect = hasFiles_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
		if (hasFiles_) EmitDropHover(true);
		return S_OK;
	}
	HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL, DWORD *effect) override {
		if (effect) *effect = hasFiles_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
		return S_OK;
	}
	HRESULT STDMETHODCALLTYPE DragLeave() override {
		hasFiles_ = false;
		EmitDropHover(false);
		return S_OK;
	}
	HRESULT STDMETHODCALLTYPE Drop(IDataObject *dataObj, DWORD, POINTL, DWORD *effect) override {
		hasFiles_ = false;
		bool dropped = false;
		if (dataObj) {
			FORMATETC fmt{ CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL };
			STGMEDIUM med{};
			if (SUCCEEDED(dataObj->GetData(&fmt, &med))) {
				if (med.tymed == TYMED_HGLOBAL && med.hGlobal) {
					const auto paths = ExtractDropPaths(static_cast<HDROP>(med.hGlobal), false);
					if (!paths.empty()) {
						PostJsonEvent("files_dropped", "{\"paths\":" + BuildPathsJsonArray(paths) + "}");
						dropped = true;
					}
				}
				ReleaseStgMedium(&med);
			}
		}
		if (effect) *effect = dropped ? DROPEFFECT_COPY : DROPEFFECT_NONE;
		EmitDropHover(false);
		return S_OK;
	}

private:
	static bool HasHdrop(IDataObject *dataObj) {
		if (!dataObj) return false;
		FORMATETC fmt{ CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL };
		return dataObj->QueryGetData(&fmt) == S_OK;
	}
	std::atomic<LONG> refCount_{1};
	bool hasFiles_ = false;
};

LRESULT CALLBACK ViewDropSubclassProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
	WNDPROC orig = gOrigViewWndProc;
	if (msg == WM_DROPFILES) {
		if (gHwnd && IsWindow(gHwnd)) {
			return SendMessageW(gHwnd, msg, wParam, lParam);
		}
		DragFinish(reinterpret_cast<HDROP>(wParam));
		return 0;
	}
	if (msg == WM_NCDESTROY) {
		if (orig) {
			SetWindowLongPtrW(hwnd, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(orig));
		}
		if (gDropFallbackHwnd == hwnd) {
			gDropFallbackHwnd = nullptr;
			gOrigViewWndProc = nullptr;
		}
	}
	return orig
		? CallWindowProcW(orig, hwnd, msg, wParam, lParam)
		: DefWindowProcW(hwnd, msg, wParam, lParam);
}

void RestoreViewDropSubclass() {
	if (!gDropFallbackHwnd) return;
	DragAcceptFiles(gDropFallbackHwnd, FALSE);
	if (gOrigViewWndProc && IsWindow(gDropFallbackHwnd)
			&& reinterpret_cast<WNDPROC>(
				GetWindowLongPtrW(gDropFallbackHwnd, GWLP_WNDPROC))
				== ViewDropSubclassProc) {
		SetWindowLongPtrW(
			gDropFallbackHwnd,
			GWLP_WNDPROC,
			reinterpret_cast<LONG_PTR>(gOrigViewWndProc));
	}
	gDropFallbackHwnd = nullptr;
	gOrigViewWndProc = nullptr;
}

void RevokeHostDropTarget() {
	RestoreViewDropSubclass();
	if (gDropTargetHwnd) {
		RevokeDragDrop(gDropTargetHwnd);
		gDropTargetHwnd = nullptr;
	}
	if (gOleInitialized) {
		OleUninitialize();
		gOleInitialized = false;
	}
}

void RegisterHostDropTarget(HWND targetHwnd) {
	if (!targetHwnd) return;
	if (SUCCEEDED(OleInitialize(nullptr))) {
		gOleInitialized = true;
		auto *dropTarget = new HostDropTarget();
		if (SUCCEEDED(RegisterDragDrop(targetHwnd, dropTarget))) {
			gDropTargetHwnd = targetHwnd;
			dropTarget->Release();
			return;
		}
		dropTarget->Release();
		OleUninitialize();
		gOleInitialized = false;
	}
	HWND fallbackHwnd = gViewHwnd ? gViewHwnd : gHwnd;
	if (fallbackHwnd) {
		DragAcceptFiles(fallbackHwnd, TRUE);
		gDropFallbackHwnd = fallbackHwnd;
		if (fallbackHwnd == gViewHwnd && fallbackHwnd != gHwnd) {
			SetLastError(0);
			const LONG_PTR prev = SetWindowLongPtrW(
				fallbackHwnd,
				GWLP_WNDPROC,
				reinterpret_cast<LONG_PTR>(ViewDropSubclassProc));
			if (prev != 0) {
				gOrigViewWndProc = reinterpret_cast<WNDPROC>(prev);
			}
		}
	}
}

struct EnumIconCtx {
	bool found = false;
	bool isIntResource = false;
	LPCWSTR intRes = nullptr;
	std::wstring name;
};

BOOL CALLBACK EnumGroupIconProc(HMODULE, LPCWSTR, LPWSTR name, LONG_PTR lParam) {
	auto *ctx = reinterpret_cast<EnumIconCtx*>(lParam);
	if (!ctx) return FALSE;
	ctx->found = true;
	ctx->isIntResource = IS_INTRESOURCE(name);
	if (ctx->isIntResource) ctx->intRes = name;
	else ctx->name = name;
	return FALSE;
}

void LoadHostIcons(HWND hwnd) {
	const std::wstring exeDir = GetWinExeDir();
	const int cxBig = GetSystemMetrics(SM_CXICON);
	const int cyBig = GetSystemMetrics(SM_CYICON);
	const int cxSmall = GetSystemMetrics(SM_CXSMICON);
	const int cySmall = GetSystemMetrics(SM_CYSMICON);
	if (!exeDir.empty()) {
		const std::wstring icoPath = exeDir + L"\\icon.ico";
		gIconBig = static_cast<HICON>(LoadImageW(
			nullptr, icoPath.c_str(), IMAGE_ICON, cxBig, cyBig, LR_LOADFROMFILE));
		gIconSmall = static_cast<HICON>(LoadImageW(
			nullptr, icoPath.c_str(), IMAGE_ICON, cxSmall, cySmall, LR_LOADFROMFILE));
	}
	if (!gIconBig && !gIconSmall) {
		HMODULE hMod = GetModuleHandleW(nullptr);
		EnumIconCtx ctx{};
		EnumResourceNamesW(hMod, RT_GROUP_ICON, EnumGroupIconProc, reinterpret_cast<LONG_PTR>(&ctx));
		if (ctx.found) {
			LPCWSTR resName = ctx.isIntResource ? ctx.intRes : ctx.name.c_str();
			gIconBig = static_cast<HICON>(LoadImageW(hMod, resName, IMAGE_ICON, cxBig, cyBig, 0));
			gIconSmall = static_cast<HICON>(LoadImageW(hMod, resName, IMAGE_ICON, cxSmall, cySmall, 0));
		}
	}
	if (gIconBig) SendMessageW(hwnd, WM_SETICON, ICON_BIG, reinterpret_cast<LPARAM>(gIconBig));
	if (gIconSmall) SendMessageW(hwnd, WM_SETICON, ICON_SMALL, reinterpret_cast<LPARAM>(gIconSmall));
}

void DestroyHostIcons() {
	if (gIconBig) { DestroyIcon(gIconBig); gIconBig = nullptr; }
	if (gIconSmall) { DestroyIcon(gIconSmall); gIconSmall = nullptr; }
}

void ResizeFlutterChild(HWND parent) {
	RECT rc{};
	if (parent && gViewHwnd && GetClientRect(parent, &rc)) {
		MoveWindow(gViewHwnd, 0, 0, rc.right - rc.left, rc.bottom - rc.top, TRUE);
	}
}

UINT QueryWindowDpi(HWND hwnd) {
	const UINT dpi = FlutterDesktopGetDpiForHWND(hwnd);
	return (dpi > 0) ? dpi : 96U;
}

int MapResizeEdgeToHitTest(int32_t edge) {
	switch (edge) {
	case 0: return HTTOPLEFT;
	case 1: return HTTOP;
	case 2: return HTTOPRIGHT;
	case 3: return HTLEFT;
	case 4: return HTRIGHT;
	case 5: return HTBOTTOMLEFT;
	case 6: return HTBOTTOM;
	case 7: return HTBOTTOMRIGHT;
	default: return HTBOTTOMRIGHT;
	}
}

void SyncWindowStateEvents(HWND hwnd) {
	const bool maximized = (IsZoomed(hwnd) != FALSE);
	const bool minimized = (IsIconic(hwnd) != FALSE);
	if (maximized != gLastMaximized) {
		gLastMaximized = maximized;
		PostJsonEvent("window_state", maximized ? "{\"maximized\":true}" : "{\"maximized\":false}");
	}
	if (minimized != gLastMinimized) {
		gLastMinimized = minimized;
		PostJsonEvent("window_state", minimized ? "{\"minimized\":true}" : "{\"minimized\":false}");
	}
}

void CleanupStartFailure(HWND hwnd) {
	// Suppress WM_DESTROY side effects so failed startup never fires onWindowClosed.
	gTornDown = true;
	gOnWindowClosed = nullptr;
	if (gViewController) {
		FlutterDesktopViewControllerDestroy(gViewController);
		gViewController = nullptr;
	}
	gEngine = nullptr;
	gViewHwnd = nullptr;
	DestroyHostIcons();
	if (hwnd && IsWindow(hwnd)) DestroyWindow(hwnd);
	gHwnd = nullptr;
}

void TeardownHostResources(bool invokeCloseCallback) {
	if (gTornDown) return;
	gTornDown = true;

	SetHostWindowActive(false);
	ResetBridgePort();
	HostCloseAllWebAppWindows();
	RevokeHostDropTarget();
	// Unregister textures before destroying the controller/engine registrar.
	HostDestroyAllRgbaTextures();
	SetWinTextureRegistrar(nullptr);
	if (gViewController) {
		FlutterDesktopViewControllerDestroy(gViewController);
		gViewController = nullptr;
	}
	gEngine = nullptr;
	gViewHwnd = nullptr;
	ShutdownCoreBridge();
	DestroyHostIcons();

	gDragHoverActive = false;
	gLastMaximized = false;
	gLastMinimized = false;
	const auto callback = std::move(gOnWindowClosed);
	gOnWindowClosed = nullptr;
	gHwnd = nullptr;

	if (invokeCloseCallback && !gShuttingDown && callback) callback();
}

LRESULT CALLBACK HostWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
	const bool skipPreForward =
		msg == WM_NCCALCSIZE || msg == WM_GETMINMAXINFO
		|| msg == WM_NCHITTEST || msg == WM_CLOSE || msg == WM_DESTROY;
	if (gViewController && !skipPreForward) {
		LRESULT childResult = 0;
		const bool handled = FlutterDesktopViewControllerHandleTopLevelWindowProc(
			gViewController, hwnd, msg, wParam, lParam, &childResult);
		if (handled && msg != WM_SIZE && msg != WM_ACTIVATE && msg != WM_DPICHANGED) {
			return childResult;
		}
	}

	switch (msg) {
	case WM_NCCALCSIZE:
		if (wParam == TRUE) {
			if (IsZoomed(hwnd)) {
				auto *params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lParam);
				HMONITOR mon = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
				MONITORINFO mi{};
				mi.cbSize = sizeof(mi);
				if (mon && GetMonitorInfoW(mon, &mi)) {
					params->rgrc[0] = mi.rcWork;
					if (EqualRect(&mi.rcWork, &mi.rcMonitor)) {
						APPBARDATA abd{};
						abd.cbSize = sizeof(abd);
						if ((SHAppBarMessage(ABM_GETSTATE, &abd) & ABS_AUTOHIDE) != 0) {
							APPBARDATA posAbd{};
							posAbd.cbSize = sizeof(posAbd);
							if (SHAppBarMessage(ABM_GETTASKBARPOS, &posAbd)) {
								HMONITOR tbMon = MonitorFromRect(
									&posAbd.rc, MONITOR_DEFAULTTONEAREST);
								if (tbMon == mon) {
									switch (posAbd.uEdge) {
									case ABE_BOTTOM: --params->rgrc[0].bottom; break;
									case ABE_TOP: ++params->rgrc[0].top; break;
									case ABE_LEFT: ++params->rgrc[0].left; break;
									case ABE_RIGHT: --params->rgrc[0].right; break;
									default: break;
									}
								}
							}
						}
					}
				}
			}
			return 0;
		}
		break;

	case WM_GETMINMAXINFO: {
		auto *mmi = reinterpret_cast<MINMAXINFO*>(lParam);
		const int dpi = static_cast<int>(QueryWindowDpi(hwnd));
		mmi->ptMinTrackSize.x = MulDiv(kMinWidthLogical, dpi, 96);
		mmi->ptMinTrackSize.y = MulDiv(kMinHeightLogical, dpi, 96);
		return 0;
	}

	case WM_DPICHANGED: {
		if (const auto *suggested = reinterpret_cast<const RECT*>(lParam)) {
			SetWindowPos(
				hwnd, nullptr, suggested->left, suggested->top,
				suggested->right - suggested->left, suggested->bottom - suggested->top,
				SWP_NOZORDER | SWP_NOACTIVATE);
		}
		ResizeFlutterChild(hwnd);
		return 0;
	}

	case WM_SIZE:
		if (wParam != SIZE_MINIMIZED) ResizeFlutterChild(hwnd);
		SyncWindowStateEvents(hwnd);
		return 0;

	case WM_ACTIVATE: {
		const bool active = (LOWORD(wParam) != WA_INACTIVE) && (HIWORD(wParam) == 0);
		SetHostWindowActive(active);
		PostJsonEvent("window_active", active ? "{\"active\":true}" : "{\"active\":false}");
		if (active) DispatchNotifyUserActivity();
		return 0;
	}

	case WM_NCHITTEST:
		if (!IsZoomed(hwnd)) {
			POINT pt{ GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam) };
			ScreenToClient(hwnd, &pt);
			RECT rc{};
			GetClientRect(hwnd, &rc);
			const int dpi = static_cast<int>(QueryWindowDpi(hwnd));
			const int border = MulDiv(kResizeBorderLogical, dpi, 96);
			const int corner = MulDiv(kResizeCornerLogical, dpi, 96);
			const bool left = pt.x < border, right = pt.x >= (rc.right - border);
			const bool top = pt.y < border, bottom = pt.y >= (rc.bottom - border);
			const bool cLeft = pt.x < corner, cRight = pt.x >= (rc.right - corner);
			const bool cTop = pt.y < corner, cBottom = pt.y >= (rc.bottom - corner);
			if ((top && cLeft) || (left && cTop)) return HTTOPLEFT;
			if ((top && cRight) || (right && cTop)) return HTTOPRIGHT;
			if ((bottom && cLeft) || (left && cBottom)) return HTBOTTOMLEFT;
			if ((bottom && cRight) || (right && cBottom)) return HTBOTTOMRIGHT;
			if (top) return HTTOP;
			if (bottom) return HTBOTTOM;
			if (left) return HTLEFT;
			if (right) return HTRIGHT;
		}
		return HTCLIENT;

	case WM_DROPFILES: {
		HDROP hDrop = reinterpret_cast<HDROP>(wParam);
		const auto paths = ExtractDropPaths(hDrop, false);
		DragFinish(hDrop);
		if (!paths.empty()) {
			PostJsonEvent("files_dropped", "{\"paths\":" + BuildPathsJsonArray(paths) + "}");
		}
		EmitDropHover(false);
		return 0;
	}

	case WM_KEYDOWN:
	case WM_SYSKEYDOWN:
		DispatchNotifyUserActivity();
		break;

	case WM_CLOSE:
		if (ShouldHideHostOnClose()) { HostHide(); return 0; }
		DestroyWindow(hwnd);
		return 0;

	case WM_DESTROY:
		TeardownHostResources(true);
		return 0;

	default:
		break;
	}
	return DefWindowProcW(hwnd, msg, wParam, lParam);
}

bool TrySaveClipboardDibToTempPng(std::string &outPathUtf8) {
	outPathUtf8.clear();
	for (UINT fmt : { CF_DIBV5, CF_DIB }) {
		if (!IsClipboardFormatAvailable(fmt)) continue;
		HANDLE hMem = GetClipboardData(fmt);
		if (!hMem) continue;
		const size_t size = GlobalSize(hMem);
		const void *ptr = GlobalLock(hMem);
		bool saved = false;
		if (ptr && size > 0) {
			CleanupOldClipboardPngs();
			const std::wstring tempPath = GetWinTempFilePath(L"exteragram_clip", L".png");
			saved = WriteDibToPngFile(tempPath, ptr, size);
			if (saved) outPathUtf8 = WideToUtf8(tempPath);
		}
		if (ptr) GlobalUnlock(hMem);
		if (saved && !outPathUtf8.empty()) return true;
	}
	return false;
}

} // namespace

HWND GetWinMainHwnd() { return gHwnd; }
FlutterDesktopEngineRef GetWinFlutterEngine() { return gEngine; }

bool StartHost(std::function<void()> onWindowClosed) {
	if (gHwnd) return ActivateHost();

	gShuttingDown = false;
	gTornDown = false;
	gDragHoverActive = false;
	gLastMaximized = false;
	gLastMinimized = false;
	gOnWindowClosed = std::move(onWindowClosed);

	HINSTANCE hInst = GetModuleHandleW(nullptr);
	if (!gClassRegistered) {
		WNDCLASSEXW wc{};
		wc.cbSize = sizeof(wc);
		wc.style = CS_HREDRAW | CS_VREDRAW;
		wc.lpfnWndProc = HostWndProc;
		wc.hInstance = hInst;
		wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
		wc.lpszClassName = kWindowClassName;
		if (!RegisterClassExW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
			gOnWindowClosed = nullptr;
			return false;
		}
		gClassRegistered = true;
	}

	HWND hwnd = CreateWindowExW(
		WS_EX_APPWINDOW, kWindowClassName, L"exteraGram",
		WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU | WS_CLIPCHILDREN,
		CW_USEDEFAULT, CW_USEDEFAULT, kDefaultWidth, kDefaultHeight,
		nullptr, nullptr, hInst, nullptr);
	if (!hwnd) {
		gOnWindowClosed = nullptr;
		return false;
	}
	gHwnd = hwnd;

	const MARGINS shadowMargins{ 0, 0, 0, 1 };
	DwmExtendFrameIntoClientArea(hwnd, &shadowMargins);
	const BOOL darkMode = TRUE;
	DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkMode, &darkMode, sizeof(darkMode));
	const DWORD cornerPref = kDwmwcpRound;
	DwmSetWindowAttribute(hwnd, kDwmwaWindowCornerPreference, &cornerPref, sizeof(cornerPref));
	LoadHostIcons(hwnd);

	RECT rc{};
	GetClientRect(hwnd, &rc);
	const int clientW = (rc.right - rc.left) > 0 ? (rc.right - rc.left) : kDefaultWidth;
	const int clientH = (rc.bottom - rc.top) > 0 ? (rc.bottom - rc.top) : kDefaultHeight;

	const std::wstring exeDir = GetWinExeDir();
	const std::wstring baseDir = exeDir.empty() ? L"." : exeDir;
	const std::wstring assetsPath = baseDir + L"\\data\\flutter_assets";
	const std::wstring icuPath = baseDir + L"\\data\\icudtl.dat";
	const std::wstring aotPath = baseDir + L"\\data\\app.so";

	FlutterDesktopEngineProperties props{};
	props.assets_path = assetsPath.c_str();
	props.icu_data_path = icuPath.c_str();
	if (GetFileAttributesW(aotPath.c_str()) != INVALID_FILE_ATTRIBUTES) {
		props.aot_library_path = aotPath.c_str();
	}

	FlutterDesktopEngineRef engine = FlutterDesktopEngineCreate(&props);
	if (!engine) { CleanupStartFailure(hwnd); return false; }

	// ViewControllerCreate takes ownership of engine even on failure.
	FlutterDesktopViewControllerRef vc = FlutterDesktopViewControllerCreate(clientW, clientH, engine);
	if (!vc) { CleanupStartFailure(hwnd); return false; }

	gViewController = vc;
	gEngine = FlutterDesktopViewControllerGetEngine(vc);
	FlutterDesktopViewRef view = FlutterDesktopViewControllerGetView(vc);
	gViewHwnd = view ? FlutterDesktopViewGetHWND(view) : nullptr;
	if (!gEngine || !gViewHwnd) { CleanupStartFailure(hwnd); return false; }

	SetParent(gViewHwnd, hwnd);
	LONG_PTR style = GetWindowLongPtrW(gViewHwnd, GWL_STYLE);
	style = (style & ~static_cast<LONG_PTR>(WS_POPUP)) | WS_CHILD | WS_VISIBLE;
	SetWindowLongPtrW(gViewHwnd, GWL_STYLE, style);
	SetWindowPos(
		gViewHwnd, nullptr, 0, 0, 0, 0,
		SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
	MoveWindow(gViewHwnd, 0, 0, clientW, clientH, TRUE);

	SetWinTextureRegistrar(FlutterDesktopEngineGetTextureRegistrar(gEngine));
	RegisterHostDropTarget(gViewHwnd);

	ShowWindow(hwnd, SW_SHOW);
	UpdateWindow(hwnd);
	SetFocus(gViewHwnd);
	SetHostWindowActive(GetForegroundWindow() == hwnd);
	return true;
}

bool ActivateHost() {
	if (!gHwnd) return false;
	ShowWindow(gHwnd, IsIconic(gHwnd) ? SW_RESTORE : SW_SHOW);
	SetForegroundWindow(gHwnd);
	if (gViewHwnd) SetFocus(gViewHwnd);
	return true;
}

void HideHost() { HostHide(); }
bool IsHostWindowVisible() { return gHwnd && (IsWindowVisible(gHwnd) != FALSE); }

void ShutdownHost() {
	if (!gHwnd && !gViewController) { TeardownHostResources(false); return; }
	gShuttingDown = true;
	HWND hwnd = gHwnd;
	TeardownHostResources(false);
	if (hwnd && IsWindow(hwnd)) DestroyWindow(hwnd);
	gShuttingDown = false;
}

void HostStartDrag() {
	POINT pt{};
	if (!gHwnd || !GetCursorPos(&pt)) return;
	ReleaseCapture();
	SendMessageW(gHwnd, WM_NCLBUTTONDOWN, HTCAPTION, MAKELPARAM(pt.x, pt.y));
}

void HostStartResize(int32_t edge) {
	POINT pt{};
	if (!gHwnd || IsZoomed(gHwnd) || !GetCursorPos(&pt)) return;
	ReleaseCapture();
	SendMessageW(
		gHwnd, WM_NCLBUTTONDOWN,
		static_cast<WPARAM>(MapResizeEdgeToHitTest(edge)),
		MAKELPARAM(pt.x, pt.y));
}

void HostMinimize() { if (gHwnd) ShowWindow(gHwnd, SW_MINIMIZE); }
void HostToggleMaximize() {
	if (gHwnd) ShowWindow(gHwnd, IsZoomed(gHwnd) ? SW_RESTORE : SW_MAXIMIZE);
}

void HostHide() {
	if (!gHwnd) return;
	SetHostWindowActive(false);
	ShowWindow(gHwnd, SW_HIDE);
	PostJsonEvent("window_active", "{\"active\":false}");
}

void HostClose() {
	if (!gHwnd) return;
	if (ShouldHideHostOnClose()) { HostHide(); return; }
	PostMessageW(gHwnd, WM_CLOSE, 0, 0);
}

void HostPickFile(int64_t requestId, bool mediaOnly) {
	std::vector<std::string> paths;
	if (gHwnd) {
		std::vector<wchar_t> buf;
		auto tryOpen = [&](size_t cap) -> bool {
			buf.assign(cap, L'\0');
			OPENFILENAMEW ofn{};
			ofn.lStructSize = sizeof(ofn);
			ofn.hwndOwner = gHwnd;
			ofn.lpstrFilter = mediaOnly
				? L"Media files\0*.png;*.jpg;*.jpeg;*.webp;*.gif;*.bmp;*.mp4;*.mkv;*.mov;*.webm;*.avi\0All files\0*.*\0\0"
				: L"All files\0*.*\0\0";
			ofn.lpstrFile = buf.data();
			ofn.nMaxFile = static_cast<DWORD>(buf.size());
			ofn.lpstrTitle = mediaOnly ? L"Choose Photo or Video" : L"Choose File";
			ofn.Flags = OFN_ALLOWMULTISELECT | OFN_EXPLORER | OFN_FILEMUSTEXIST
				| OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
			return GetOpenFileNameW(&ofn) != FALSE;
		};
		bool ok = tryOpen(65536);
		if (!ok && CommDlgExtendedError() == FNERR_BUFFERTOOSMALL) {
			ok = tryOpen(262144);
		}
		if (ok) {
			// Ensure double-NUL termination within buffer bounds before walking.
			buf[buf.size() - 2] = L'\0';
			buf[buf.size() - 1] = L'\0';
			const wchar_t *p = buf.data();
			const wchar_t *const end = buf.data() + buf.size();
			const size_t firstRem = static_cast<size_t>(end - p);
			const wchar_t *firstEnd = std::wmemchr(p, L'\0', firstRem);
			const size_t firstLen = firstEnd ? static_cast<size_t>(firstEnd - p) : firstRem;
			const std::wstring first(p, firstLen);
			if (firstRem <= firstLen + 1) {
				const std::string utf8 = WideToUtf8(first);
				if (!utf8.empty()) paths.push_back(utf8);
			} else {
				p += firstLen + 1;
				if (*p == L'\0') {
					const std::string utf8 = WideToUtf8(first);
					if (!utf8.empty()) paths.push_back(utf8);
				} else {
					const std::wstring sep =
						(!first.empty() && (first.back() == L'\\' || first.back() == L'/'))
						? L"" : L"\\";
					while (p < end && *p != L'\0') {
						const size_t rem = static_cast<size_t>(end - p);
						const wchar_t *nameEnd = std::wmemchr(p, L'\0', rem);
						const size_t nameLen = nameEnd ? static_cast<size_t>(nameEnd - p) : rem;
						const std::wstring name(p, nameLen);
						const std::string utf8 = WideToUtf8(first + sep + name);
						if (!utf8.empty()) paths.push_back(utf8);
						if (rem <= nameLen + 1) break;
						p += nameLen + 1;
					}
				}
			}
		}
	}
	PostJsonEvent(
		"file_picked",
		"{\"requestId\":" + std::to_string(requestId)
			+ ",\"paths\":" + BuildPathsJsonArray(paths) + "}");
}

void HostPickSavePath(int64_t requestId, const std::string &suggestedNameUtf8) {
	std::string outPath;
	if (gHwnd) {
		std::vector<wchar_t> buf(4096, L'\0');
		std::wstring norm = Utf8ToWide(suggestedNameUtf8);
		std::replace(norm.begin(), norm.end(), L'/', L'\\');
		const size_t slash = norm.find_last_of(L'\\');
		const std::wstring rawName = (slash == std::wstring::npos) ? norm : norm.substr(slash + 1);
		std::wstring fileName;
		fileName.reserve(rawName.size());
		for (wchar_t ch : rawName) {
			if (ch < 0x20 || ch == L'<' || ch == L'>' || ch == L':'
					|| ch == L'"' || ch == L'/' || ch == L'\\'
					|| ch == L'|' || ch == L'?' || ch == L'*') {
				continue;
			}
			fileName.push_back(ch);
		}
		std::wstring defExt;
		const size_t dot = fileName.rfind(L'.');
		if (dot != std::wstring::npos && dot > 0 && dot + 1 < fileName.size()) {
			const size_t extLen = fileName.size() - (dot + 1);
			if (extLen <= 16) defExt = fileName.substr(dot + 1);
		}
		const size_t maxLen = std::min<size_t>(MAX_PATH - 1, buf.size() - 1);
		if (fileName.size() > maxLen) {
			if (!defExt.empty() && maxLen > defExt.size() + 1) {
				size_t stemMax = maxLen - (defExt.size() + 1);
				if (stemMax > 0 && fileName[stemMax - 1] >= 0xD800
						&& fileName[stemMax - 1] <= 0xDBFF) {
					--stemMax;
				}
				if (stemMax > 0) {
					fileName = fileName.substr(0, stemMax) + L"." + defExt;
				} else {
					fileName.resize(maxLen);
					defExt.clear();
				}
			} else {
				size_t cut = maxLen;
				if (cut > 0 && fileName[cut - 1] >= 0xD800
						&& fileName[cut - 1] <= 0xDBFF) {
					--cut;
				}
				fileName.resize(cut);
				defExt.clear();
			}
		}
		if (!fileName.empty()) {
			const size_t copyLen = std::min(fileName.size(), maxLen);
			std::memcpy(buf.data(), fileName.data(), copyLen * sizeof(wchar_t));
		}
		OPENFILENAMEW ofn{};
		ofn.lStructSize = sizeof(ofn);
		ofn.hwndOwner = gHwnd;
		ofn.lpstrFilter = L"All files\0*.*\0\0";
		ofn.lpstrFile = buf.data();
		ofn.nMaxFile = static_cast<DWORD>(buf.size());
		ofn.lpstrDefExt = defExt.empty() ? nullptr : defExt.c_str();
		ofn.lpstrTitle = L"Save File";
		ofn.Flags = OFN_EXPLORER | OFN_OVERWRITEPROMPT | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
		if (GetSaveFileNameW(&ofn)) outPath = WideToUtf8(buf.data());
	}
	PostJsonEvent(
		"save_path_picked",
		"{\"requestId\":" + std::to_string(requestId)
			+ ",\"path\":\"" + EscapeJsonString(outPath) + "\"}");
}

void HostPasteClipboardImage(int64_t requestId) {
	std::string outPath;
	if (OpenClipboard(gHwnd)) {
		TrySaveClipboardDibToTempPng(outPath);
		CloseClipboard();
	}
	PostJsonEvent(
		"clipboard_image",
		"{\"requestId\":" + std::to_string(requestId)
			+ ",\"path\":\"" + EscapeJsonString(outPath) + "\"}");
}

void HostPasteClipboardRich() {
	if (OpenClipboard(gHwnd)) {
		if (IsClipboardFormatAvailable(CF_HDROP)) {
			if (HANDLE hDrop = GetClipboardData(CF_HDROP)) {
				const auto paths = ExtractDropPaths(static_cast<HDROP>(hDrop), true);
				if (!paths.empty()) {
					CloseClipboard();
					PostJsonEvent(
						"clipboard_paste_result",
						"{\"kind\":\"files\",\"paths\":" + BuildPathsJsonArray(paths) + "}");
					return;
				}
			}
		}
		std::string imgPath;
		if (TrySaveClipboardDibToTempPng(imgPath)) {
			CloseClipboard();
			PostJsonEvent(
				"clipboard_paste_result",
				"{\"kind\":\"image\",\"paths\":[\"" + EscapeJsonString(imgPath) + "\"]}");
			return;
		}
		CloseClipboard();
	}
	PostJsonEvent("clipboard_paste_result", "{\"kind\":\"none\",\"paths\":[]}");
}

} // namespace FlutterBridge
