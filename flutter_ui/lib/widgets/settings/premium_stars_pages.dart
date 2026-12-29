import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../../utils/url_launcher.dart';
import '../extera_m3_controls.dart';
import '../invoice_checkout_modal.dart';
import '../peer_avatar.dart';
import '../solar_icon.dart';
import 'premium_3d_hero.dart';

part 'premium_stars_parts/premium_stars_shared.dart';
part 'premium_stars_parts/premium_page.dart';
part 'premium_stars_parts/premium_feature_details.dart';
part 'premium_stars_parts/premium_gift_dialogs.dart';
part 'premium_stars_parts/peer_star_gifts.dart';
part 'premium_stars_parts/stars_page.dart';
part 'premium_stars_parts/stars_page_sections.dart';
part 'premium_stars_parts/stars_transaction_row.dart';
part 'premium_stars_parts/stars_dialogs.dart';
part 'premium_stars_parts/stars_revenue_withdraw.dart';
part 'premium_stars_parts/stars_shared_widgets.dart';
