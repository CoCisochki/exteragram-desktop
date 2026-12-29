import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/controllers/performance_controller.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../../utils/url_launcher.dart';
import '../animated_custom_emoji.dart';
import '../apple_emoji_atlas.dart';
import '../extera_m3_controls.dart';
import '../forum_topics_pane.dart';
import '../invoice_checkout_modal.dart';
import '../media_viewer_dialog.dart';
import '../paid_reaction_sheet.dart';
import '../peer_avatar.dart';
import '../profile_modal.dart';
import '../solar_icon.dart';
import '../story_viewer_dialog.dart';
import 'inline_meta_layout.dart';

part 'rich_card_parts/rich_card_quotes_and_code.dart';
part 'rich_card_parts/rich_card_webpage_and_translation.dart';
part 'rich_card_parts/rich_card_contact_todo_factcheck.dart';
part 'rich_card_parts/rich_card_paid_and_location.dart';
part 'rich_card_parts/rich_card_call_and_story.dart';
part 'rich_card_parts/rich_card_commerce_and_rewards.dart';
