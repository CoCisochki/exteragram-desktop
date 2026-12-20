# exteraGram Desktop

Desktop Telegram client built on `tdesktop` with an in-process Flutter Desktop UI (`flutter_linux_gtk` on Linux Wayland), vector SVG iconography, and local SQLite message/edit persistence.

## Layout

- `Telegram/` — `tdesktop` core (`QtCore`, MTProto, `tdata`, `rlottie`, `ffmpeg`, `tgcalls`) and `Telegram/SourceFiles/flutter_bridge/` (C-ABI / `dart:ffi` bridge + `ayu_store`).
- `flutter_ui/` — Flutter Desktop client UI, custom shaders, theme presets, Apple emoji atlas, and SVG icon packs.

## Building

Build the Flutter bundle (`flutter_ui/`) and configure CMake with `-DTDESKTOP_ENABLE_FLUTTER=ON`, `-DFLUTTER_EPHEMERAL_DIR=...`, and `-DFLUTTER_DART_SDK_INCLUDE=...`, then build target `Telegram`.

## Upstream Sync

```bash
git fetch upstream
git merge upstream/dev
```
