# Building Windows Flutter Client

Builds the x64 `Telegram.exe` binary with the embedded Flutter Desktop host (`TDESKTOP_ENABLE_FLUTTER=ON`). For the upstream Qt-only Windows build, see [building-win.md](building-win.md).

## Prerequisites

- Visual Studio 2026 (x64 tools, toolset `14.44`, Windows SDK `10.0.26100.0`)
- Python 3.10+ and Git on `PATH`
- Flutter SDK `3.50.4` (stable channel) with Windows desktop support enabled
- SQLite3 headers and static/import library matching tdesktop's CRT (`/MT` for Release, `/MTd` for Debug)
- Telegram `api_id` and `api_hash` (see [api_credentials.md](api_credentials.md)), or `-DTDESKTOP_API_TEST=ON` for test servers

## 1. Build Flutter Windows Artifacts

From an x64 Native Tools Command Prompt (`vcvars64.bat -vcvars_ver=14.44`):

```cmd
cd flutter_ui
if not exist windows flutter create --platforms=windows .
flutter pub get
flutter build windows --release
```

Record these paths:

- `FLUTTER_EPHEMERAL_DIR`: `<repo>\flutter_ui\windows\flutter\ephemeral`
- `FLUTTER_DART_SDK_INCLUDE`: `<FLUTTER_ROOT>\bin\cache\dart-sdk\include`
- `FLUTTER_RUNNER_OUT`: `<repo>\flutter_ui\build\windows\x64\runner\Release`

Required files checked by `Telegram/cmake/flutter_bridge.cmake`:

- `FLUTTER_EPHEMERAL_DIR`: `flutter_windows.h`, `flutter_texture_registrar.h`, `flutter_windows.dll.lib`
- `FLUTTER_DART_SDK_INCLUDE`: `dart_api_dl.h`, `dart_api_dl.c`

## 2. Prepare SQLite3

`flutter_bridge.cmake` resolves SQLite3 in order:

1. `find_package(unofficial-sqlite3 CONFIG QUIET)` (`unofficial::sqlite3::sqlite3`)
2. `find_package(SQLite3 QUIET)` (`SQLite::SQLite3`)
3. `-DSQLITE3_INCLUDE_DIR=<dir>` and `-DSQLITE3_LIBRARY=<path\to\sqlite3.lib>`

When building the amalgamation directly for Release:

```cmd
cl /nologo /c /O2 /MT /DSQLITE_THREADSAFE=1 /DSQLITE_ENABLE_FTS5 /DSQLITE_ENABLE_JSON1 sqlite3.c
lib /nologo /OUT:sqlite3.lib sqlite3.obj
```

Use `/Od /MTd` for Debug builds to match tdesktop's `MultiThreadedDebug` runtime library.

## 3. Prepare tdesktop Dependencies and Configure

Follow [building-win.md](building-win.md) to lay out `BuildPath\Libraries` and `BuildPath\ThirdParty`, then run:

```cmd
Telegram\build\prepare\win.bat skip-release silent
cd Telegram
configure.bat x64 ^
  -D TDESKTOP_API_ID=YOUR_API_ID ^
  -D TDESKTOP_API_HASH=YOUR_API_HASH ^
  -D CMAKE_CONFIGURATION_TYPES=Release ^
  -D TDESKTOP_ENABLE_FLUTTER=ON ^
  -D "FLUTTER_EPHEMERAL_DIR=<repo>\flutter_ui\windows\flutter\ephemeral" ^
  -D "FLUTTER_DART_SDK_INCLUDE=<FLUTTER_ROOT>\bin\cache\dart-sdk\include" ^
  -D "SQLITE3_INCLUDE_DIR=<sqlite3-dir>" ^
  -D "SQLITE3_LIBRARY=<sqlite3-dir>\sqlite3.lib"
cmake --build ..\out --config Release --target Telegram --parallel
```

## 4. Runtime Staging

Post-build steps copy `flutter_windows.dll` (when present beside `flutter_windows.dll.lib`), `icon.ico`, `icon.png`, and `icon.svg` into `out\Release`. Copy the Flutter bundle directory next to `Telegram.exe` before launching:

```text
Telegram.exe
flutter_windows.dll
data\                 (from flutter_ui\build\windows\x64\runner\Release\data)
icon.ico
icon.png
icon.svg
```

## WebView2 Runtime

Embedded Microsoft Edge WebView2 (`<WebView2.h>`) is not yet wired into the Windows build. Currently, Mini App launches validate the URL (`http`/`https`), open it in the default browser via `ShellExecuteW`, and emit a `wave5_action_result` event with reason `webview2_unavailable` (when `WebView2Loader.dll` or its entry point is absent) or `webview2_sdk_missing` (when the loader DLL is present without SDK embedding compiled in).

## Manual CI Trigger

`.github/workflows/windows-flutter.yml` triggers exclusively on `workflow_dispatch` (input: `build_type`, default `Release`). Trigger it from the GitHub Actions tab or via GitHub CLI:

```sh
gh workflow run windows-flutter.yml -f build_type=Release
```

Optional repository secrets `TDESKTOP_API_ID` and `TDESKTOP_API_HASH` supply API credentials; when unset, CI configures with `-DTDESKTOP_API_TEST=ON`.
