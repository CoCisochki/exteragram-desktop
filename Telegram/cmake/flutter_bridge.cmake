# In-process Flutter Desktop host and C-ABI / dart:ffi bridge.
# Targets for Dart DL, GTK3 host, and C-ABI entrypoints are compiled without Qt's
# stdafx.h PCH so GTK3/GLib macros (`signals`, `slots`, `emit`) never collide with Qt.
# Core bridge logic (flutter_bridge_core.cpp) is added to Telegram directly so it
# inherits stdafx.h PCH and full tdesktop core access without GTK/Dart headers.

option(TDESKTOP_ENABLE_FLUTTER "Enable embedded Flutter Desktop UI host." ON)
set(FLUTTER_EPHEMERAL_DIR "" CACHE PATH "Path to flutter_ui/linux/flutter/ephemeral.")
set(FLUTTER_DART_SDK_INCLUDE "" CACHE PATH "Path to Dart SDK include directory (contains dart_api_dl.h).")

if (TDESKTOP_ENABLE_FLUTTER AND LINUX)
    foreach(_required_file
        "${FLUTTER_EPHEMERAL_DIR}/flutter_linux/flutter_linux.h"
        "${FLUTTER_EPHEMERAL_DIR}/libflutter_linux_gtk.so"
        "${FLUTTER_DART_SDK_INCLUDE}/dart_api_dl.h"
        "${FLUTTER_DART_SDK_INCLUDE}/dart_api_dl.c")
        if (NOT EXISTS "${_required_file}")
            message(FATAL_ERROR "TDESKTOP_ENABLE_FLUTTER=ON requires missing file: ${_required_file}")
        endif()
    endforeach()

    find_package(PkgConfig REQUIRED)
    pkg_check_modules(GTK3 REQUIRED IMPORTED_TARGET gtk+-3.0)
    pkg_check_modules(WEBKIT2GTK REQUIRED IMPORTED_TARGET webkit2gtk-4.1)
    # Link raw .so paths to Telegram to avoid injecting webkit include dirs into PCH flags.
    find_library(WEBKIT2GTK_LIBRARY webkit2gtk-4.1 REQUIRED)
    find_library(JSC_LIBRARY javascriptcoregtk-4.1 REQUIRED)

    # 1. Dart DL runtime stubs (pure C).
    add_library(tdesktop_flutter_dart_dl OBJECT
        "${FLUTTER_DART_SDK_INCLUDE}/dart_api_dl.c"
    )
    target_include_directories(tdesktop_flutter_dart_dl PRIVATE
        "${FLUTTER_DART_SDK_INCLUDE}"
    )
    set_target_properties(tdesktop_flutter_dart_dl PROPERTIES
        POSITION_INDEPENDENT_CODE ON
        DISABLE_PRECOMPILE_HEADERS ON
    )

    # 2. GTK3 + flutter_linux_gtk + WebKit2GTK host (zero Qt headers).
    add_library(tdesktop_flutter_host_gtk OBJECT
        "${src_loc}/flutter_bridge/flutter_host_linux.cpp"
        "${src_loc}/flutter_bridge/flutter_textures_linux.cpp"
        "${src_loc}/flutter_bridge/bridge_webview_linux.cpp"
    )
    target_include_directories(tdesktop_flutter_host_gtk PRIVATE
        "${src_loc}"
        "${FLUTTER_EPHEMERAL_DIR}"
    )
    target_link_libraries(tdesktop_flutter_host_gtk PRIVATE
        PkgConfig::GTK3
        PkgConfig::WEBKIT2GTK
    )
    set_target_properties(tdesktop_flutter_host_gtk PROPERTIES
        CXX_STANDARD 20
        CXX_STANDARD_REQUIRED ON
        POSITION_INDEPENDENT_CODE ON
        AUTOMOC OFF
        DISABLE_PRECOMPILE_HEADERS ON
    )

    # 3. Pure C-ABI / Dart_PostCObject_DL layer (zero Qt, zero GTK3 headers).
    add_library(tdesktop_flutter_bridge OBJECT
        "${src_loc}/flutter_bridge/flutter_bridge_api.cpp"
    )
    target_include_directories(tdesktop_flutter_bridge PRIVATE
        "${src_loc}"
        "${FLUTTER_DART_SDK_INCLUDE}"
    )
    set_target_properties(tdesktop_flutter_bridge PROPERTIES
        CXX_STANDARD 20
        CXX_STANDARD_REQUIRED ON
        POSITION_INDEPENDENT_CODE ON
        AUTOMOC OFF
        DISABLE_PRECOMPILE_HEADERS ON
    )

    # 4. Standalone SQLite3 AyuGram store (no Qt headers, no PCH).
    find_library(SQLITE3_LIBRARY sqlite3 REQUIRED)
    add_library(tdesktop_ayu_store OBJECT
        "${src_loc}/flutter_bridge/ayu_store.cpp"
    )
    target_include_directories(tdesktop_ayu_store PRIVATE
        "${src_loc}"
    )
    set_target_properties(tdesktop_ayu_store PROPERTIES
        CXX_STANDARD 20
        CXX_STANDARD_REQUIRED ON
        POSITION_INDEPENDENT_CODE ON
        AUTOMOC OFF
        DISABLE_PRECOMPILE_HEADERS ON
    )

    # Attach OBJECT libs directly and compile flutter_bridge_core.cpp with Telegram PCH.
    target_sources(Telegram PRIVATE
        $<TARGET_OBJECTS:tdesktop_flutter_dart_dl>
        $<TARGET_OBJECTS:tdesktop_flutter_host_gtk>
        $<TARGET_OBJECTS:tdesktop_flutter_bridge>
        $<TARGET_OBJECTS:tdesktop_ayu_store>
    )
    nice_target_sources(Telegram ${src_loc}
    PRIVATE
        flutter_bridge/bridge_controller.h
        flutter_bridge/bridge_core_lifecycle.cpp
        flutter_bridge/bridge_dialogs_folders.cpp
        flutter_bridge/bridge_messages_actions.cpp
        flutter_bridge/bridge_media_voice.cpp
        flutter_bridge/bridge_settings_privacy.cpp
        flutter_bridge/bridge_auth_privacy.cpp
        flutter_bridge/bridge_wave4_comm.cpp
        flutter_bridge/bridge_wave5_ecosystem.cpp
        flutter_bridge/bridge_calls_stories_webview.cpp
        flutter_bridge/bridge_ayu_hooks.cpp
        flutter_bridge/secret_chats/secret_crypto.h
        flutter_bridge/secret_chats/secret_crypto.cpp
        flutter_bridge/secret_chats/secret_tl.h
        flutter_bridge/secret_chats/secret_tl.cpp
        flutter_bridge/secret_chats/secret_store.h
        flutter_bridge/secret_chats/secret_store.cpp
        flutter_bridge/secret_chats/secret_chats_bridge.h
        flutter_bridge/secret_chats/secret_chats_bridge.cpp
        flutter_bridge/secret_chats/secret_chats_media.cpp
    )
    target_link_libraries(Telegram PRIVATE
        "${FLUTTER_EPHEMERAL_DIR}/libflutter_linux_gtk.so"
        PkgConfig::GTK3
        "${WEBKIT2GTK_LIBRARY}"
        "${JSC_LIBRARY}"
        "${SQLITE3_LIBRARY}"
    )
    target_compile_definitions(Telegram PRIVATE TDESKTOP_WITH_FLUTTER=1)
    # Export only tg_bridge_* symbols into .dynsym instead of ENABLE_EXPORTS ON.
    target_link_options(Telegram PRIVATE
        "-Wl,--dynamic-list=${CMAKE_CURRENT_LIST_DIR}/flutter_bridge_exports.list"
    )
    set_target_properties(Telegram PROPERTIES
        BUILD_WITH_INSTALL_RPATH ON
        BUILD_RPATH "\$ORIGIN/lib"
        INSTALL_RPATH "\$ORIGIN/lib"
    )
else()
    add_library(tdesktop_flutter_host_stub OBJECT
        "${src_loc}/flutter_bridge/flutter_host_stub.cpp"
        "${src_loc}/flutter_bridge/flutter_textures_stub.cpp"
    )
    target_include_directories(tdesktop_flutter_host_stub PRIVATE
        "${src_loc}"
    )
    set_target_properties(tdesktop_flutter_host_stub PROPERTIES
        CXX_STANDARD 20
        CXX_STANDARD_REQUIRED ON
        POSITION_INDEPENDENT_CODE ON
        AUTOMOC OFF
        DISABLE_PRECOMPILE_HEADERS ON
    )
    target_sources(Telegram PRIVATE
        $<TARGET_OBJECTS:tdesktop_flutter_host_stub>
    )
endif()
