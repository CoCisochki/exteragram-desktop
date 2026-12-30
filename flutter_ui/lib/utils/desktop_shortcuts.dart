import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';

/// Layout-independent global desktop hotkey controller (uses [PhysicalKeyboardKey]
/// so EN and RU/Cyrillic layouts work identically).
class DesktopShortcutController {
  DesktopShortcutController({
    required this.store,
    required this.navKey,
  });

  final ChatStore store;
  final GlobalKey<NavigatorState> navKey;

  static VoidCallback? _activeTransientMenuDismiss;

  static void setActiveTransientMenuDismiss(VoidCallback? dismiss) {
    _activeTransientMenuDismiss = dismiss;
  }

  final ValueNotifier<({List<DialogItem> items, int index})?> mruOverlay =
      ValueNotifier<({List<DialogItem> items, int index})?>(null);

  static const List<PhysicalKeyboardKey> _digitSlots = <PhysicalKeyboardKey>[
    PhysicalKeyboardKey.digit1,
    PhysicalKeyboardKey.digit2,
    PhysicalKeyboardKey.digit3,
    PhysicalKeyboardKey.digit4,
    PhysicalKeyboardKey.digit5,
    PhysicalKeyboardKey.digit6,
    PhysicalKeyboardKey.digit7,
    PhysicalKeyboardKey.digit8,
    PhysicalKeyboardKey.digit9,
  ];

  void dispose() {
    mruOverlay.dispose();
  }

  bool handleHardwareKey(KeyEvent event) =>
      handleKeyEvent(event) == KeyEventResult.handled;

  bool _isEditableFocused() {
    final focusCtx = FocusManager.instance.primaryFocus?.context;
    if (focusCtx == null) {
      return false;
    }
    if (focusCtx.widget is EditableText) {
      return true;
    }
    return focusCtx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _isPrimaryCtrl(HardwareKeyboard hw) =>
      (hw.isControlPressed || hw.isMetaPressed) && !hw.isAltPressed;

  bool _isCtrlPhysical(PhysicalKeyboardKey k) =>
      k == PhysicalKeyboardKey.controlLeft ||
      k == PhysicalKeyboardKey.controlRight ||
      k == PhysicalKeyboardKey.metaLeft ||
      k == PhysicalKeyboardKey.metaRight;

  void _stepMru(bool reverse) {
    final active = mruOverlay.value;
    if (active == null) {
      final byId = <int, DialogItem>{
        for (final d in store.dialogs) d.peerId: d,
      };
      final items = <DialogItem>[];
      for (final pid in store.mruPeers) {
        final d = byId[pid];
        if (d != null) {
          items.add(d);
        }
      }
      for (final d in store.dialogs) {
        if (!items.any((x) => x.peerId == d.peerId)) {
          items.add(d);
        }
        if (items.length >= 8) {
          break;
        }
      }
      if (items.length < 2) {
        return;
      }
      final nextIdx = reverse ? items.length - 1 : 1;
      mruOverlay.value = (items: items, index: nextIdx);
      return;
    }
    final len = active.items.length;
    if (len < 2) {
      return;
    }
    final nextIdx = (active.index + (reverse ? -1 : 1)) % len;
    mruOverlay.value = (
      items: active.items,
      index: nextIdx < 0 ? len - 1 : nextIdx,
    );
  }

  void _commitMru() {
    final active = mruOverlay.value;
    mruOverlay.value = null;
    if (active == null ||
        active.index < 0 ||
        active.index >= active.items.length) {
      return;
    }
    final target = active.items[active.index];
    if (target.isForum) {
      store.openForumPane(target.peerId);
    } else {
      store.openChat(target.peerId);
    }
  }

  KeyEventResult handleKeyEvent(KeyEvent event) {
    final hw = HardwareKeyboard.instance;

    if (event is KeyUpEvent &&
        mruOverlay.value != null &&
        _isCtrlPhysical(event.physicalKey) &&
        !hw.isControlPressed &&
        !hw.isMetaPressed) {
      _commitMru();
      return KeyEventResult.handled;
    }

    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    if (!store.session.authorized || store.passcodeState.locked) {
      return KeyEventResult.ignored;
    }

    final pk = event.physicalKey;

    if (pk == PhysicalKeyboardKey.f11 && event is KeyDownEvent) {
      store.bridge.toggleMaximizeWindow();
      return KeyEventResult.handled;
    }

    final modalOpen = navKey.currentState?.canPop() == true;

    // Alt + Up/Down: switch adjacent dialog
    if (hw.isAltPressed && !hw.isControlPressed && !hw.isMetaPressed) {
      if (pk == PhysicalKeyboardKey.arrowUp) {
        if (modalOpen) {
          return KeyEventResult.ignored;
        }
        store.switchRelativeDialog(-1);
        return KeyEventResult.handled;
      }
      if (pk == PhysicalKeyboardKey.arrowDown) {
        if (modalOpen) {
          return KeyEventResult.ignored;
        }
        store.switchRelativeDialog(1);
        return KeyEventResult.handled;
      }
    }

    // Ctrl + Tab / Ctrl + Shift + Tab: MRU chat switcher
    if (_isPrimaryCtrl(hw) && pk == PhysicalKeyboardKey.tab) {
      if (modalOpen) {
        return KeyEventResult.ignored;
      }
      _stepMru(hw.isShiftPressed);
      return KeyEventResult.handled;
    }

    if (event is KeyDownEvent && _isPrimaryCtrl(hw)) {
      if (pk == PhysicalKeyboardKey.keyQ) {
        store.bridge.closeWindow();
        return KeyEventResult.handled;
      }
      if (pk == PhysicalKeyboardKey.keyW && !hw.isShiftPressed) {
        final nav = navKey.currentState;
        if (nav != null && nav.canPop()) {
          nav.maybePop();
          return KeyEventResult.handled;
        }
        if (store.activePeerId != 0) {
          store.closeActiveChat();
          return KeyEventResult.handled;
        }
        if (store.activeForumPeerId != 0) {
          store.closeForumPane();
          return KeyEventResult.handled;
        }
        return KeyEventResult.handled;
      }
      if (pk == PhysicalKeyboardKey.keyM && !hw.isShiftPressed) {
        store.bridge.minimizeWindow();
        return KeyEventResult.handled;
      }
      if (pk == PhysicalKeyboardKey.keyL && !hw.isShiftPressed) {
        if (modalOpen) {
          return KeyEventResult.ignored;
        }
        if (store.passcodeState.hasPasscode) {
          store.lockPasscode();
        } else {
          store.showToast('Set a local passcode in Settings -> Privacy & Security');
        }
        return KeyEventResult.handled;
      }
      if (pk == PhysicalKeyboardKey.keyF && !hw.isShiftPressed) {
        if (modalOpen) {
          return KeyEventResult.ignored;
        }
        if (store.activePeerId != 0) {
          store.openInChatSearch();
        } else {
          store.requestFocusDialogsSearch();
        }
        return KeyEventResult.handled;
      }
      if (pk == PhysicalKeyboardKey.keyK && !hw.isShiftPressed) {
        if (_isEditableFocused()) {
          return KeyEventResult.ignored;
        }
        store.requestFocusDialogsSearch();
        return KeyEventResult.handled;
      }
      if (pk == PhysicalKeyboardKey.digit0 && !hw.isShiftPressed) {
        if (modalOpen) {
          return KeyEventResult.ignored;
        }
        store.openSavedMessages();
        return KeyEventResult.handled;
      }
      for (var i = 0; i < _digitSlots.length; i++) {
        if (pk == _digitSlots[i] && !hw.isShiftPressed) {
          if (modalOpen) {
            return KeyEventResult.ignored;
          }
          store.switchFolderBySlot(i);
          return KeyEventResult.handled;
        }
      }
    }

    // Layered Escape when no modal dialog is capturing keys above the shell
    if (event is KeyDownEvent && pk == PhysicalKeyboardKey.escape) {
      if (_activeTransientMenuDismiss != null) {
        final dismiss = _activeTransientMenuDismiss!;
        _activeTransientMenuDismiss = null;
        dismiss();
        return KeyEventResult.handled;
      }
      if (mruOverlay.value != null) {
        mruOverlay.value = null;
        return KeyEventResult.handled;
      }
      final nav = navKey.currentState;
      if (nav != null && nav.canPop()) {
        return KeyEventResult.ignored;
      }
      if (store.editingMessage != null || store.replyingTo != null) {
        if (store.editingMessage != null) {
          store.setEditingMessage(null);
        } else {
          store.setReplyingTo(null);
        }
        return KeyEventResult.handled;
      }
      if (store.emojiPickerOpenNotifier.value) {
        store.requestCloseEmojiPicker();
        return KeyEventResult.handled;
      }
      if (store.drawerOpen) {
        store.closeDrawer();
        return KeyEventResult.handled;
      }
      if (store.inChatSearchOpen) {
        store.closeInChatSearch();
        return KeyEventResult.handled;
      }
      if (store.dialogSearch.isNotEmpty) {
        store.requestClearDialogSearch();
        return KeyEventResult.handled;
      }
      if (store.infoPanelOpen) {
        store.toggleInfoPanel();
        return KeyEventResult.handled;
      }
      if (store.activePeerId != 0) {
        store.closeActiveChat();
        return KeyEventResult.handled;
      }
      if (store.activeForumPeerId != 0) {
        store.closeForumPane();
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }
}
