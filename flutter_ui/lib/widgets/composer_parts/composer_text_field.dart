part of '../composer_bar.dart';

class _ComposerTextField extends StatefulWidget {
  const _ComposerTextField({
    required this.palette,
    required this.config,
    required this.controller,
    required this.focusNode,
    required this.replyingTo,
    required this.editingMessage,
    required this.onCancelReply,
    required this.onCancelEdit,
    required this.onSend,
    required this.onPasteImage,
    this.onTyping,
    this.onFormatWrap,
    this.onFormatCodeBlock,
    this.onFormatQuote,
    this.onFormatCollapsedQuote,
    this.onFormatLink,
    this.onClearFormat,
    this.onEditLastMessage,
    this.onAutocompleteKeyEvent,
    required this.sendWithCtrlEnter,
    required this.verticalPadding,
    this.hintPlaceholder = '',
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ChatMessage? replyingTo;
  final ChatMessage? editingMessage;
  final VoidCallback onCancelReply;
  final VoidCallback? onCancelEdit;
  final VoidCallback onSend;
  final VoidCallback? onPasteImage;
  final VoidCallback? onTyping;
  final void Function(String prefix, String suffix)? onFormatWrap;
  final VoidCallback? onFormatCodeBlock;
  final VoidCallback? onFormatQuote;
  final VoidCallback? onFormatCollapsedQuote;
  final VoidCallback? onFormatLink;
  final VoidCallback? onClearFormat;
  final VoidCallback? onEditLastMessage;
  final KeyEventResult Function(KeyEvent)? onAutocompleteKeyEvent;
  final bool sendWithCtrlEnter;
  final double verticalPadding;
  final String hintPlaceholder;

  @override
  State<_ComposerTextField> createState() => _ComposerTextFieldState();
}

class _ComposerTextFieldState extends State<_ComposerTextField> {
  FocusNode? _hookedFocusNode;
  FocusOnKeyEventCallback? _chainedOnKeyEvent;
  EditableTextState? _toolbarEditableState;
  bool _contextMenuOpen = false;

  @override
  void initState() {
    super.initState();
    _attachFocusNode(widget.focusNode);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void didUpdateWidget(_ComposerTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.focusNode, widget.focusNode)) {
      _attachFocusNode(widget.focusNode);
    }
  }

  @override
  void dispose() {
    _detachFocusNode();
    _toolbarEditableState = null;
    _contextMenuOpen = false;
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    super.dispose();
  }

  void _attachFocusNode(FocusNode node) {
    if (identical(_hookedFocusNode, node) &&
        identical(node.onKeyEvent, _handleFocusNodeKeyEvent)) {
      return;
    }
    _detachFocusNode();
    _hookedFocusNode = node;
    final prev = node.onKeyEvent;
    _chainedOnKeyEvent = identical(prev, _handleFocusNodeKeyEvent) ? null : prev;
    node.onKeyEvent = _handleFocusNodeKeyEvent;
  }

  void _detachFocusNode() {
    final node = _hookedFocusNode;
    if (node != null && identical(node.onKeyEvent, _handleFocusNodeKeyEvent)) {
      node.onKeyEvent = _chainedOnKeyEvent;
    }
    _hookedFocusNode = null;
    _chainedOnKeyEvent = null;
  }

  // Handle Escape (context menu / edit / reply) and empty-composer ArrowUp
  // directly on focusNode before EditableText's internal Actions consume them.
  KeyEventResult _handleFocusNodeKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.physicalKey == PhysicalKeyboardKey.escape &&
        _contextMenuOpen) {
      _toolbarEditableState?.hideToolbar();
      ContextMenuController.removeAny();
      _toolbarEditableState = null;
      _contextMenuOpen = false;
      return KeyEventResult.handled;
    }
    if (widget.onAutocompleteKeyEvent != null) {
      final acRes = widget.onAutocompleteKeyEvent!(event);
      if (acRes == KeyEventResult.handled) {
        return KeyEventResult.handled;
      }
    }
    if (event is KeyDownEvent) {
      final pk = event.physicalKey;
      final hw = HardwareKeyboard.instance;
      final ctrlOrMeta = hw.isControlPressed || hw.isMetaPressed;
      if (pk == PhysicalKeyboardKey.escape) {
        if (widget.editingMessage != null) {
          widget.onCancelEdit?.call();
          return KeyEventResult.handled;
        }
        if (widget.replyingTo != null) {
          widget.onCancelReply();
          return KeyEventResult.handled;
        }
      }
      if (pk == PhysicalKeyboardKey.arrowUp &&
          !ctrlOrMeta &&
          !hw.isAltPressed &&
          !hw.isShiftPressed &&
          widget.controller.text.isEmpty &&
          widget.editingMessage == null &&
          widget.onEditLastMessage != null) {
        widget.onEditLastMessage!();
        return KeyEventResult.handled;
      }
    }
    if (_chainedOnKeyEvent != null) {
      return _chainedOnKeyEvent!(node, event);
    }
    return KeyEventResult.ignored;
  }

  // HardwareKeyboard runs before TextField's PasteTextIntent consumes Ctrl+V,
  // allowing clipboard image/file paste even when text/plain carries a path.
  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted ||
        widget.onPasteImage == null ||
        !widget.focusNode.hasFocus ||
        event is! KeyDownEvent) {
      return false;
    }
    final hw = HardwareKeyboard.instance;
    final ctrlOrMeta = hw.isControlPressed || hw.isMetaPressed;
    if (ctrlOrMeta && event.physicalKey == PhysicalKeyboardKey.keyV) {
      widget.onPasteImage?.call();
    }
    return false;
  }

  static bool _looksLikeFilePathText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);
    if (lines.isEmpty) {
      return false;
    }
    for (final line in lines) {
      if (line.startsWith('file://')) {
        continue;
      }
      if (line.startsWith('/') || RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(line)) {
        try {
          if (FileSystemEntity.typeSync(line) !=
              FileSystemEntityType.notFound) {
            continue;
          }
        } catch (_) {}
      }
      return false;
    }
    return true;
  }

  Future<void> _handleToolbarPaste(EditableTextState editableTextState) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final plain = data?.text ?? '';
    final pathLike = _looksLikeFilePathText(plain);
    if (plain.isEmpty || pathLike) {
      if (widget.onPasteImage != null) {
        widget.onPasteImage!.call();
        return;
      }
    }
    if (editableTextState.mounted) {
      editableTextState.pasteText(SelectionChangedCause.toolbar);
    }
    widget.onPasteImage?.call();
  }

  Widget _buildContextMenu(
    BuildContext menuContext,
    EditableTextState editableTextState,
  ) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final anchor = editableTextState.contextMenuAnchors.primaryAnchor;
    final hasSelection = !widget.controller.selection.isCollapsed;
    final hasText = widget.controller.text.isNotEmpty;
    final canFormat = widget.onFormatWrap != null;

    void closeMenu() => editableTextState.hideToolbar();

    final items = <_ComposerContextMenuItem>[
      if (hasSelection)
        _ComposerContextMenuItem(
          icon: 'edit',
          label: 'Cut',
          shortcut: 'Ctrl+X',
          onTap: () {
            editableTextState.cutSelection(SelectionChangedCause.toolbar);
          },
        ),
      if (hasSelection)
        _ComposerContextMenuItem(
          icon: 'copy',
          label: 'Copy',
          shortcut: 'Ctrl+C',
          onTap: () {
            editableTextState.copySelection(SelectionChangedCause.toolbar);
          },
        ),
      _ComposerContextMenuItem(
        icon: 'attach',
        label: 'Paste',
        shortcut: 'Ctrl+V',
        onTap: () {
          closeMenu();
          unawaited(_handleToolbarPaste(editableTextState));
        },
      ),
      if (hasText)
        _ComposerContextMenuItem(
          icon: 'check_circle',
          label: 'Select All',
          shortcut: 'Ctrl+A',
          onTap: () {
            editableTextState.selectAll(SelectionChangedCause.toolbar);
          },
        ),
    ];

    final formatItems = <_ComposerContextMenuItem>[
      if (canFormat) ...<_ComposerContextMenuItem>[
        _ComposerContextMenuItem(
          glyph: 'B',
          glyphWeight: FontWeight.w800,
          label: 'Bold',
          shortcut: 'Ctrl+B',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('**', '**');
          },
        ),
        _ComposerContextMenuItem(
          glyph: 'I',
          glyphWeight: FontWeight.w600,
          glyphItalic: true,
          label: 'Italic',
          shortcut: 'Ctrl+I',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('__', '__');
          },
        ),
        _ComposerContextMenuItem(
          glyph: 'U',
          glyphWeight: FontWeight.w600,
          glyphUnderline: true,
          label: 'Underline',
          shortcut: 'Ctrl+U',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('<u>', '</u>');
          },
        ),
        _ComposerContextMenuItem(
          glyph: 'S',
          glyphWeight: FontWeight.w600,
          glyphStrike: true,
          label: 'Strikethrough',
          shortcut: 'Ctrl+Shift+X',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('~~', '~~');
          },
        ),
        _ComposerContextMenuItem(
          icon: 'code',
          label: 'Monospace',
          shortcut: 'Ctrl+Shift+M',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('`', '`');
          },
        ),
        if (widget.onFormatCodeBlock != null)
          _ComposerContextMenuItem(
            glyph: '{}',
            glyphWeight: FontWeight.w700,
            glyphMono: true,
            label: 'Code Block',
            shortcut: 'Ctrl+Shift+C',
            onTap: () {
              closeMenu();
              widget.onFormatCodeBlock!();
            },
          ),
        _ComposerContextMenuItem(
          icon: 'eye_off',
          label: 'Spoiler',
          shortcut: 'Ctrl+Shift+P',
          onTap: () {
            closeMenu();
            widget.onFormatWrap!('||', '||');
          },
        ),
        if (widget.onFormatQuote != null)
          _ComposerContextMenuItem(
            icon: 'mini_quote',
            label: 'Quote',
            shortcut: 'Ctrl+Shift+.',
            onTap: () {
              closeMenu();
              widget.onFormatQuote!();
            },
          ),
        if (widget.onFormatCollapsedQuote != null)
          _ComposerContextMenuItem(
            icon: 'mini_quote',
            subIcon: 'arrow_down',
            label: 'Expandable Quote',
            onTap: () {
              closeMenu();
              widget.onFormatCollapsedQuote!();
            },
          ),
        if (widget.onFormatLink != null)
          _ComposerContextMenuItem(
            icon: 'link',
            label: 'Create Link',
            shortcut: 'Ctrl+K',
            onTap: () {
              closeMenu();
              widget.onFormatLink!();
            },
          ),
        if (widget.onClearFormat != null)
          _ComposerContextMenuItem(
            icon: 'clear',
            label: 'Clear Formatting',
            shortcut: 'Ctrl+Shift+N',
            onTap: () {
              closeMenu();
              widget.onClearFormat!();
            },
          ),
      ],
    ];

    final effectiveSurface = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;

    return _ToolbarLifecycleHost(
      onMount: () {
        _toolbarEditableState = editableTextState;
        _contextMenuOpen = true;
        DesktopShortcutController.setActiveTransientMenuDismiss(closeMenu);
      },
      onUnmount: () {
        if (identical(_toolbarEditableState, editableTextState)) {
          _toolbarEditableState = null;
          _contextMenuOpen = false;
          DesktopShortcutController.setActiveTransientMenuDismiss(null);
        }
      },
      child: TextSelectionToolbar(
        anchorAbove: anchor,
        anchorBelow: anchor,
        toolbarBuilder: (ctx, child) {
          final maxMenuH = (MediaQuery.sizeOf(ctx).height * 0.72)
              .clamp(200.0, 440.0)
              .toDouble();
          return Material(
            type: MaterialType.transparency,
            child: DefaultTextStyle(
              style: TextStyle(
                decoration: TextDecoration.none,
                color: p.textPrimary,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              child: GlassSurface(
                palette: p,
                baseColor: p.elevatedBg,
                surfaceStyle: effectiveSurface,
                outlineStyle:
                    config.glassOutlineStyle == GlassOutlineStyle.hidden
                        ? GlassOutlineStyle.glare
                        : config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(18),
                width: 236,
                padding: const EdgeInsets.symmetric(vertical: 6),
                shadows: <BoxShadow>[
                  BoxShadow(
                    color: p.isDark
                        ? const Color(0x46000000)
                        : const Color(0x26000000),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxMenuH),
                  child: Scrollbar(
                    thickness: 3.0,
                    radius: const Radius.circular(99),
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (final item in items)
                            _ComposerMenuRow(
                              palette: p,
                              fontFamily: fontFamily,
                              item: item,
                            ),
                          if (items.isNotEmpty && formatItems.isNotEmpty)
                            Container(
                              height: 0.75,
                              margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                              color: p.divider.withValues(
                                alpha: p.isDark ? 0.42 : 0.72,
                              ),
                            ),
                          for (final item in formatItems)
                            _ComposerMenuRow(
                              palette: p,
                              fontFamily: fontFamily,
                              item: item,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        children: const <Widget>[SizedBox.shrink()],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: widget.verticalPadding),
      child: Focus(
        onKeyEvent: (_, event) {
          if (widget.onAutocompleteKeyEvent != null) {
            final acRes = widget.onAutocompleteKeyEvent!(event);
            if (acRes == KeyEventResult.handled) {
              return KeyEventResult.handled;
            }
          }
          if (event is KeyDownEvent) {
            final pk = event.physicalKey;
            final hw = HardwareKeyboard.instance;
            final ctrlOrMeta = hw.isControlPressed || hw.isMetaPressed;

            if (pk == PhysicalKeyboardKey.escape) {
              if (widget.editingMessage != null) {
                widget.onCancelEdit?.call();
                return KeyEventResult.handled;
              }
              if (widget.replyingTo != null) {
                widget.onCancelReply();
                return KeyEventResult.handled;
              }
            }
            if (pk == PhysicalKeyboardKey.arrowUp &&
                !ctrlOrMeta &&
                !hw.isAltPressed &&
                !hw.isShiftPressed &&
                widget.controller.text.isEmpty &&
                widget.editingMessage == null &&
                widget.onEditLastMessage != null) {
              widget.onEditLastMessage!();
              return KeyEventResult.handled;
            }
            if (pk == PhysicalKeyboardKey.enter ||
                pk == PhysicalKeyboardKey.numpadEnter) {
              final shouldSend =
                  widget.sendWithCtrlEnter ? ctrlOrMeta : !hw.isShiftPressed;
              if (shouldSend) {
                widget.onSend();
                return KeyEventResult.handled;
              }
            }
            if (widget.onFormatWrap != null && ctrlOrMeta && !hw.isAltPressed) {
              final shift = hw.isShiftPressed;
              if (!shift && pk == PhysicalKeyboardKey.keyB) {
                widget.onFormatWrap!('**', '**');
                return KeyEventResult.handled;
              }
              if (!shift && pk == PhysicalKeyboardKey.keyI) {
                widget.onFormatWrap!('__', '__');
                return KeyEventResult.handled;
              }
              if (!shift && pk == PhysicalKeyboardKey.keyU) {
                widget.onFormatWrap!('<u>', '</u>');
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyX) {
                widget.onFormatWrap!('~~', '~~');
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyM) {
                widget.onFormatWrap!('`', '`');
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyC) {
                widget.onFormatCodeBlock?.call();
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyP) {
                widget.onFormatWrap!('||', '||');
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.period) {
                widget.onFormatQuote?.call();
                return KeyEventResult.handled;
              }
              if (!shift && pk == PhysicalKeyboardKey.keyK) {
                widget.onFormatLink?.call();
                return KeyEventResult.handled;
              }
              if (shift && pk == PhysicalKeyboardKey.keyN) {
                widget.onClearFormat?.call();
                return KeyEventResult.handled;
              }
            }
            if (ctrlOrMeta &&
                hw.isAltPressed &&
                hw.isShiftPressed &&
                pk == PhysicalKeyboardKey.period) {
              widget.onFormatCollapsedQuote?.call();
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: TextField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          onChanged: (_) => widget.onTyping?.call(),
          contextMenuBuilder: _buildContextMenu,
          minLines: 1,
          maxLines: 5,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 14,
            height: 1.35,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
          cursorColor: p.accent,
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            hintText: widget.editingMessage != null
                ? 'Edit message'
                : (widget.hintPlaceholder.isNotEmpty
                    ? widget.hintPlaceholder
                    : 'Message'),
            hintStyle: TextStyle(
              color: p.textSecondary,
              fontSize: 14,
              height: 1.35,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}
