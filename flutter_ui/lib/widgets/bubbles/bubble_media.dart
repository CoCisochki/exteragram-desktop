import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/controllers/performance_controller.dart';
import '../../state/controllers/texture_registry.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../animated_custom_emoji.dart';
import '../animated_media_frame.dart';
import '../apple_emoji_atlas.dart';
import '../extera_m3_controls.dart';
import '../media_viewer_dialog.dart';
import '../solar_icon.dart';
import 'bubble_meta.dart';
import 'inline_meta_layout.dart';

part 'media_parts/media_helpers_and_visual.dart';
part 'media_parts/media_video_note_and_voice.dart';
part 'media_parts/media_audio_document_chip.dart';
part 'media_parts/media_dice_sticker.dart';
part 'media_parts/media_reactions_and_overlays.dart';
