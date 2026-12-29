# Building

## Linux

### Requirements

- `cmake`, `ninja`, C++20 compiler (`gcc` / `clang`), `pkg-config`, `ccache` (optional)
- Flutter SDK (stable)
- System libraries: `qt6-base`, `gtk3`, `webkit2gtk-4.1`, `sqlite3`, `ffmpeg`, `openal`, `libwebp`, `opus`, and standard `tdesktop` dependencies
- Telegram API credentials from [my.telegram.org](https://my.telegram.org) (`TDESKTOP_API_ID`, `TDESKTOP_API_HASH`)

### Build

```bash
git clone --recursive <repo-url>
cd exteragram-desktop

cd flutter_ui
flutter pub get
flutter build linux --release
cd ..

cmake -B out -G Ninja \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DTDESKTOP_API_ID="$TDESKTOP_API_ID" \
  -DTDESKTOP_API_HASH="$TDESKTOP_API_HASH" \
  -DTDESKTOP_ENABLE_FLUTTER=ON \
  -DFLUTTER_EPHEMERAL_DIR="$(pwd)/flutter_ui/linux/flutter/ephemeral" \
  -DFLUTTER_DART_SDK_INCLUDE="$(pwd)/flutter_ui/linux/flutter/ephemeral/cpp_client_wrapper/include"

cmake --build out --target Telegram -j"$(nproc)"
```

### Run

```bash
./out/bin/Telegram -new-ui -workdir "$HOME/.local/share/exteragram-desktop"
```

Use an isolated `-workdir` when running alongside an existing Telegram Desktop session.

### Notes

- On NVIDIA + Wayland, `WEBKIT_DISABLE_DMABUF_RENDERER=1` and `WEBKIT_DISABLE_COMPOSITING_MODE=1` are set automatically before WebKitGTK initialization (unless already defined in the environment).
- Never commit `TDESKTOP_API_ID`, `TDESKTOP_API_HASH`, `tdata`, or local databases.

## Windows

Not documented yet (`flutter_windows` port is in progress).
