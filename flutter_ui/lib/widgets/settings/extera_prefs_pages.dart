import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../bridge/native_bridge.dart';
import '../../kit/extera_kit.dart';
import '../../services/currency_converter_service.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/attheme_codec.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../chat_wallpaper.dart';
import '../extera_m3_controls.dart';
import '../extera_preview_cells.dart';
import '../solar_icon.dart';
import 'extera_prefs_extra_sections.dart';
import 'settings_routes.dart';

part 'extera_prefs_parts/extera_prefs_shared.dart';
part 'extera_prefs_parts/extera_menu_page.dart';
part 'extera_prefs_parts/extera_general_page.dart';
part 'extera_prefs_parts/extera_appearance_page.dart';
part 'extera_prefs_parts/extera_appearance_previews.dart';
part 'extera_prefs_parts/extera_chats_page.dart';
part 'extera_prefs_parts/extera_chats_previews.dart';
part 'extera_prefs_parts/extera_other_page.dart';
part 'extera_prefs_parts/theme_editor_page.dart';
