import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../state/chat_store.dart';
import '../theme/extera_theme.dart';

class PeerAvatar extends StatelessWidget {
  const PeerAvatar({
    super.key,
    required this.size,
    required this.colorIndex,
    required this.initials,
    this.imageBytes,
    this.avatarCorners = 28.0,
    this.store,
    this.peerId = 0,
    this.hasAvatar = true,
    this.isForum = false,
    this.squareForumAvatars = true,
  });

  final double size;
  final int colorIndex;
  final String initials;
  final Uint8List? imageBytes;
  final double avatarCorners;
  final ChatStore? store;
  final int peerId;
  final bool hasAvatar;
  final bool isForum;
  final bool squareForumAvatars;

  Widget _buildContent(BuildContext context, Uint8List? bytes) {
    final baseRadius = (avatarCorners >= 28.0)
        ? size / 2.0
        : (avatarCorners.clamp(0.0, 28.0) * size / 56.0);
    final radius = (isForum && squareForumAvatars)
        ? math.min(baseRadius, size * 0.28)
        : baseRadius;
    final peerBg = ExteraTokens.peerColor(colorIndex);
    final displayInitials = initials.isNotEmpty ? initials : '?';
    final fontSize = size <= 20.0 ? size * 0.44 : size * 0.38;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = math.max(16, (size * dpr).round());

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: bytes != null
            ? Image.memory(
                bytes,
                width: size,
                height: size,
                cacheWidth: cachePx,
                cacheHeight: cachePx,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color.lerp(peerBg, Colors.white, 0.14)!,
                      Color.lerp(peerBg, Colors.black, 0.12)!,
                    ],
                  ),
                ),
                child: Center(
                  child: Text(
                    displayInitials,
                    maxLines: 1,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                      height: 1.0,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (imageBytes != null || store == null || peerId == 0) {
      return _buildContent(context, imageBytes);
    }
    return ValueListenableBuilder<int>(
      valueListenable: store!.avatarNotifier(peerId),
      builder: (context, _, __) {
        final bytes = store!.avatarFor(peerId, hasAvatar: hasAvatar);
        return _buildContent(context, bytes);
      },
    );
  }
}
