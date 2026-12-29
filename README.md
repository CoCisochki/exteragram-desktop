# exteraGram Desktop

**English** | [Русский](README.ru.md)

Fork of [`tdesktop`](https://github.com/telegramdesktop/tdesktop) replacing its legacy `QWidget`/`QPainter` UI with an in-process **Flutter Desktop** interface. Brings [**exteraGram**](https://github.com/exteraSquad/exteraGram) design and features and [**AyuGram**](https://github.com/AyuGram/AyuGramDesktop) anti-delete/edit history and Ghost Mode to desktop.

> **Platform status:** Linux (`flutter_linux_gtk`) is actively working. Windows (`flutter_windows`) is planned on the roadmap below.

## What's Different from Upstream `tdesktop`

### Flutter Desktop UI & Bridge
- In-process C-ABI / `dart:ffi` bridge (`crl::on_main` and `Dart_PostCObject_DL`, no background daemon).
- External pixel/GPU texture pipeline (`FlPixelBufferTexture` on Linux, abstracted for Windows) with viewport gating and bounded LRU caches.
- Borderless CSD chrome, 120Hz spring transitions, vector SVG icon packs, and Apple/custom emoji rendering.
- Tiered performance presets (`Ultra` / `Balanced` / `Potato Mode`) with hardware auto-detection, adaptive atlas resolution, blur/ticker gating, and auto-pause on minimize/unfocus.

### exteraGram
- Mobile-inspired layout, themes, and extended customization preferences.
- Built-in inline converter (currencies, units, time zones, math).
- Redesigned profile, Telegram Stars, collectible NFT Gifts, and Gram/TON Wallet views.
- Multi-tab in-app WebKitGTK Mini Apps with a minimized bottom shelf and JS bridge.
- Forum enhancements (unread-topic counters, recent-topic strips, topic-aware in-app vs OS notifications).

### AyuGram
- Pre-delete and pre-edit capture hooks into a local WAL SQLite database (`ayu_store.db`).
- Deleted/edited message markers merged directly into the Flutter chat timeline.
- Local deleted/edited archive browser with JSON, HTML, and TXT export.
- Ghost Mode controls, including `Read on Server`.

## Repository Layout

```text
Telegram/SourceFiles/
  flutter_bridge/         # C-ABI / dart:ffi bridge, textures, WebView host, ayu_store
    secret_chats/         # MTProto E2E engine + encrypted SQLite persistence
  core/, window/, ...     # Guarded upstream tdesktop hooks (-new-ui mode)
flutter_ui/lib/
  bridge/                 # FFI bindings + background JSON worker isolate
  models/, state/, theme/ # Typed models, ChatStore/controllers, palettes, spring motion
  widgets/                # Modular Flutter views, editors, pickers, and modals
```

## Building

Full setup, dependencies, and launch flags are maintained in **[BUILDING.md](BUILDING.md)**.

- **Linux:** supported (`flutter_linux_gtk` + `webkit2gtk-4.1`).
- **Windows:** not ready yet (stub host layer exists; `flutter_windows` integration pending).

## TODO

### Windows
- Native Win32 host (`flutter_host_windows.cpp`: CSD chrome, tray, DPI scaling, `tg://` protocol).
- External textures (`flutter_textures_windows.cpp`), WebView2 Mini Apps, and Windows Toast notifications.

### Features
- Video note (round video) webcam recording.
- WebAuthn Passkeys support on Linux GTK and Windows.
- Secret Chats CDN media downloads.
- Optional SQLCipher passphrase encryption for local databases.

### Maintenance
- Split remaining oversized Dart/C++ modules into smaller domain files.
- Move remaining direct `ChatStore` listeners to scoped `ValueNotifier`s.
- Remove legacy Qt widget fallback once `-new-ui` covers every edge case.

## Credits & License

- Built on [`tdesktop`](https://github.com/telegramdesktop/tdesktop).
- Visual and feature inspiration from [**exteraGram**](https://github.com/exteraSquad/exteraGram) and [**AyuGram**](https://github.com/AyuGram/AyuGramDesktop).
- Licensed under **GNU GPLv3** with the **OpenSSL exception**. See [LICENSE](LICENSE) and [LEGAL](LEGAL).
