import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/extera_badges_service.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'animated_media_frame.dart';
import 'solar_icon.dart';

part 'gift_visual_parts/gift_pattern_overlays.dart';
part 'gift_visual_parts/gift_badges_and_thumbs.dart';
part 'gift_visual_parts/gift_star_rating_modal.dart';
part 'gift_visual_parts/gift_star_rating_widgets.dart';
part 'gift_visual_parts/gift_extera_badge_modal.dart';
part 'gift_visual_parts/gift_icons_and_effects.dart';
