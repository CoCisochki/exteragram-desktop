import 'package:flutter/foundation.dart';

class TextureSlot {
  const TextureSlot({
    required this.key,
    required this.textureId,
    required this.width,
    required this.height,
  });

  final String key;
  final int textureId;
  final int width;
  final int height;
}

class TextureRegistry {
  TextureRegistry._();

  static final TextureRegistry instance = TextureRegistry._();

  final Map<String, ValueNotifier<TextureSlot?>> _slots =
      <String, ValueNotifier<TextureSlot?>>{};

  ValueNotifier<TextureSlot?> slotFor(String key) {
    return _slots.putIfAbsent(key, () => ValueNotifier<TextureSlot?>(null));
  }

  TextureSlot? current(String key) => _slots[key]?.value;

  void onTextureFrame(Map<String, dynamic> payload) {
    final key = payload['key'] as String? ?? '';
    final textureId = (payload['textureId'] as num?)?.toInt() ?? 0;
    final width = (payload['width'] as num?)?.toInt() ?? 0;
    final height = (payload['height'] as num?)?.toInt() ?? 0;
    if (key.isEmpty || textureId <= 0 || width <= 0 || height <= 0) {
      return;
    }
    final notifier = slotFor(key);
    final prev = notifier.value;
    if (prev != null &&
        prev.textureId == textureId &&
        prev.width == width &&
        prev.height == height) {
      return;
    }
    notifier.value = TextureSlot(
      key: key,
      textureId: textureId,
      width: width,
      height: height,
    );
  }

  void onTextureDestroy(Map<String, dynamic> payload) {
    final key = payload['key'] as String? ?? '';
    final textureId = (payload['textureId'] as num?)?.toInt() ?? 0;
    final notifier = _slots[key];
    if (notifier == null) {
      return;
    }
    final cur = notifier.value;
    if (cur != null && (textureId == 0 || cur.textureId == textureId)) {
      notifier.value = null;
    }
    if (notifier.value == null && !notifier.hasListeners) {
      _slots.remove(key)?.dispose();
    }
  }

  void clear() {
    final staleKeys = <String>[];
    _slots.forEach((key, notifier) {
      notifier.value = null;
      if (!notifier.hasListeners) {
        staleKeys.add(key);
      }
    });
    for (final key in staleKeys) {
      _slots.remove(key)?.dispose();
    }
  }
}
