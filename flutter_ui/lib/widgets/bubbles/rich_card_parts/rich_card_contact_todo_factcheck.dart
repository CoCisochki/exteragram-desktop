part of '../bubble_rich_cards.dart';

class BubbleContactCard extends StatelessWidget {
  const BubbleContactCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(RegExp(r'\s+'));
    final first = String.fromCharCode(parts.first.runes.first);
    if (parts.length >= 2 && parts[1].isNotEmpty) {
      final second = String.fromCharCode(parts[1].runes.first);
      return '$first$second'.toUpperCase();
    }
    return first.toUpperCase();
  }

  String _formatPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains(' ') || trimmed.contains('-')) return trimmed;
    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7) return trimmed;
    final prefix = hasPlus ? '+' : '+';
    if (digits.length == 11) {
      return '$prefix${digits[0]} (${digits.substring(1, 4)}) ${digits.substring(4, 7)}-${digits.substring(7, 9)}-${digits.substring(9)}';
    }
    if (digits.length == 10) {
      return '(${digits.substring(0, 3)}) ${digits.substring(3, 6)}-${digits.substring(6)}';
    }
    final buf = StringBuffer(hasPlus ? '+' : '');
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0 && i < digits.length - 1) {
        buf.write(' ');
      }
      buf.write(digits[i]);
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final name = message.contactName.isNotEmpty
        ? message.contactName
        : (message.mediaLabel.isNotEmpty ? message.mediaLabel : 'Contact');
    final phone = message.contactPhone;
    final formattedPhone = _formatPhone(phone);
    final subColor = isOut
        ? textColor.withValues(alpha: 0.78)
        : palette.textSecondary;
    final accentBg = isOut
        ? Colors.white.withValues(alpha: 0.18)
        : palette.accent.withValues(alpha: 0.14);
    final iconColor = isOut ? Colors.white : palette.accent;
    final pillBg = isOut
        ? Colors.white.withValues(alpha: 0.18)
        : palette.accentSoft;
    final pillFg = isOut ? Colors.white : palette.accent;

    int resolveContactPeerId() {
      if (message.contactUserId != 0) {
        return message.contactUserId;
      }
      final lower = name.trim().toLowerCase();
      if (lower.isEmpty) {
        return 0;
      }
      for (final c in store.contacts) {
        if (c.peerId != 0 && c.name.trim().toLowerCase() == lower) {
          return c.peerId;
        }
      }
      for (final d in store.dialogs) {
        if (d.peerId != 0 &&
            d.peerKind == 'user' &&
            d.title.trim().toLowerCase() == lower) {
          return d.peerId;
        }
      }
      return 0;
    }

    final contactPeerId = resolveContactPeerId();
    final canInteract =
        !forPreview && (contactPeerId != 0 || phone.isNotEmpty || name.isNotEmpty);

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 210, maxWidth: 276),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MouseRegion(
              cursor: canInteract ? SystemMouseCursors.click : MouseCursor.defer,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: canInteract
                    ? (details) async {
                        if (contactPeerId != 0) {
                          await showPeerProfileModal(
                            context,
                            store,
                            peerId: contactPeerId,
                          );
                          return;
                        }
                        if (phone.isEmpty) {
                          return;
                        }
                        final choice = await showExteraGlassMenu<String>(
                          context: context,
                          anchorGlobal: Offset(
                            details.globalPosition.dx + 100,
                            details.globalPosition.dy,
                          ),
                          palette: palette,
                          surfaceStyle: config.glassSurfaceStyle,
                          outlineStyle: config.glassOutlineStyle,
                          menuStyle: config.messageMenuStyle,
                          fontFamily: fontFamily,
                          width: 210.0,
                          options: const <({
                            String value,
                            String label,
                            bool selected,
                            String? icon
                          })>[
                            (
                              value: 'copy',
                              label: 'Copy Phone Number',
                              selected: false,
                              icon: 'copy',
                            ),
                            (
                              value: 'add',
                              label: 'Add to Contacts',
                              selected: false,
                              icon: 'contacts',
                            ),
                          ],
                        );
                        if (choice == 'copy') {
                          await Clipboard.setData(ClipboardData(text: phone));
                          store.showToast('Phone number copied');
                        } else if (choice == 'add') {
                          final parts = name.trim().split(RegExp(r'\s+'));
                          final first = parts.isNotEmpty ? parts.first : phone;
                          final last =
                              parts.length > 1 ? parts.sublist(1).join(' ') : '';
                          store.addContact(
                            phone: phone,
                            firstName: first,
                            lastName: last,
                          );
                          store.showToast('Added $first to contacts');
                        }
                      }
                    : null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (contactPeerId != 0)
                      PeerAvatar(
                        size: 42,
                        colorIndex: (contactPeerId & 0x7FFFFFFF) % 7,
                        initials: _initialsFor(name),
                        avatarCorners: config.avatarCorners,
                        store: store,
                        peerId: contactPeerId,
                        hasAvatar: true,
                      )
                    else
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: accentBg,
                          shape: BoxShape.circle,
                        ),
                        child: SolarIcon('contacts', size: 19, color: iconColor),
                      ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                          if (formattedPhone.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 1.5),
                            Text(
                              formattedPhone,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: subColor,
                                fontSize: 12,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!forPreview && contactPeerId != 0) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraSpringTap(
                      pressScale: 0.96,
                      onTap: () => store.openChat(contactPeerId),
                      child: Container(
                        height: 29,
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Message',
                          style: TextStyle(
                            color: pillFg,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ExteraSpringTap(
                      pressScale: 0.96,
                      onTap: () => showPeerProfileModal(
                        context,
                        store,
                        peerId: contactPeerId,
                      ),
                      child: Container(
                        height: 29,
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Profile',
                          style: TextStyle(
                            color: pillFg,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class BubbleTodoListCard extends StatelessWidget {
  const BubbleTodoListCard({
    super.key,
    required this.message,
    required this.todoList,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final TodoListData todoList;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accent = isOut ? Colors.white : p.accent;
    final doneCount = todoList.items.where((i) => i.completed).length;

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                SolarIcon('check_circle', size: 15, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    todoList.title.isNotEmpty ? todoList.title : 'Checklist',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$doneCount/${todoList.items.length}',
                  style: TextStyle(
                    color: textColor.withValues(alpha: 0.72),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
            if (todoList.items.isNotEmpty) const SizedBox(height: 8),
            for (var i = 0; i < todoList.items.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 5),
              _TodoItemRow(
                item: todoList.items[i],
                accent: accent,
                textColor: textColor,
                isOut: isOut,
                bubbleBg: p.outBubble,
                onAccent: p.onAccent,
                fontFamily: fontFamily,
                enabled: !forPreview &&
                    (message.isOut || todoList.othersCanComplete),
                onToggle: () => store.toggleTodoItem(
                  message.peerId,
                  message.msgId,
                  todoList.items[i].id,
                  !todoList.items[i].completed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TodoItemRow extends StatefulWidget {
  const _TodoItemRow({
    required this.item,
    required this.accent,
    required this.textColor,
    required this.isOut,
    required this.bubbleBg,
    required this.onAccent,
    required this.fontFamily,
    required this.enabled,
    required this.onToggle,
  });

  final TodoItemData item;
  final Color accent;
  final Color textColor;
  final bool isOut;
  final Color bubbleBg;
  final Color onAccent;
  final String? fontFamily;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  State<_TodoItemRow> createState() => _TodoItemRowState();
}

class _TodoItemRowState extends State<_TodoItemRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final done = widget.item.completed;
    return MouseRegion(
      cursor:
          widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: widget.enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: widget.enabled ? (_) => setState(() => _hovered = false) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onToggle : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.textColor.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    color: done ? widget.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: done
                          ? widget.accent
                          : widget.textColor.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                  ),
                  child: done
                      ? Center(
                          child: SolarIcon(
                            'check',
                            size: 11,
                            color: widget.isOut
                                ? widget.bubbleBg
                                : widget.onAccent,
                          ),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.item.title,
                  style: TextStyle(
                    color: done
                        ? widget.textColor.withValues(alpha: 0.55)
                        : widget.textColor,
                    fontSize: 13.4,
                    height: 1.28,
                    decoration:
                        done ? TextDecoration.lineThrough : TextDecoration.none,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BubbleFactcheckCard extends StatelessWidget {
  const BubbleFactcheckCard({
    super.key,
    required this.text,
    required this.country,
    required this.palette,
    required this.config,
    required this.textColor,
    required this.isOut,
  });

  final String text;
  final String country;
  final ExteraPalette palette;
  final ExteraConfig config;
  final Color textColor;
  final bool isOut;

  static const Color _kAmber = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final bgColor = _kAmber.withValues(alpha: isOut ? 0.18 : 0.12);
    final labelColor =
        isOut ? const Color(0xFFFDE68A) : const Color(0xFFD97706);

    return SelectionContainer.disabled(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ColoredBox(
          color: bgColor,
          child: Stack(
            children: <Widget>[
              const Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3,
                child: ColoredBox(color: _kAmber),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(11, 7, 10, 7),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon('info', size: 12.5, color: labelColor),
                        const SizedBox(width: 5),
                        Text(
                          country.isNotEmpty
                              ? 'Fact-check · ${country.toUpperCase()}'
                              : 'Fact-check',
                          style: TextStyle(
                            color: labelColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      text,
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.92),
                        fontSize: 12.6,
                        height: 1.32,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
