part of '../../dialogs_column.dart';

Future<void> _showRenameLocallyDialog(
  BuildContext context,
  ChatStore store,
  int peerId,
  String currentTitle,
  ExteraPalette p,
  ExteraConfig c,
  String ff,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _RenameLocallyDialog(
      store: store,
      peerId: peerId,
      currentTitle: currentTitle,
      palette: p,
      config: c,
      fontFamily: ff,
    ),
  );
}

class _RenameLocallyDialog extends StatefulWidget {
  const _RenameLocallyDialog({
    required this.store,
    required this.peerId,
    required this.currentTitle,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final int peerId;
  final String currentTitle;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;

  @override
  State<_RenameLocallyDialog> createState() => _RenameLocallyDialogState();
}

class _RenameLocallyDialogState extends State<_RenameLocallyDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Rename Locally',
      fontFamily: ff,
      width: 380,
      maxHeight: 260,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _controller,
              palette: p,
              hintText: 'Local custom name',
              autofocus: true,
              fontFamily: ff,
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Reset',
                    onTap: () {
                      widget.store.ayuDbAction(<String, dynamic>{
                        'action': 'set_peer_override',
                        'peerId': '${widget.peerId}',
                        'customTitle': '',
                        'hidden': false,
                      });
                      Navigator.of(context).pop();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Save',
                    onTap: () {
                      final next = _controller.text.trim();
                      widget.store.ayuDbAction(<String, dynamic>{
                        'action': 'set_peer_override',
                        'peerId': '${widget.peerId}',
                        'customTitle': next,
                        'hidden': false,
                      });
                      Navigator.of(context).pop();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogMenuAction {
  const _DialogMenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
}

Future<void> _showDialogContextMenu({
  required BuildContext context,
  required Offset anchorGlobal,
  required ExteraPalette palette,
  required ExteraConfig config,
  required String fontFamily,
  required List<_DialogMenuAction> actions,
}) {
  const double menuWidth = 228.0;
  const double itemHeight = 36.0;
  final effectiveStyle = switch (config.messageMenuStyle) {
    MessageMenuStyle.defaultSolid => GlassSurfaceStyle.solid,
    MessageMenuStyle.frosted => GlassSurfaceStyle.frosted,
    MessageMenuStyle.glass => config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle,
  };
  final isGlass = config.messageMenuStyle == MessageMenuStyle.glass;
  final radius = isGlass ? 20.0 : 14.0;
  final outlineStyle = isGlass
      ? config.glassOutlineStyle
      : GlassOutlineStyle.hidden;

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss dialog menu',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 165),
    pageBuilder: (ctx, anim, __) {
      final screen = MediaQuery.sizeOf(ctx);
      final menuHeight = actions.length * itemHeight + 12.0;
      final openLeft = anchorGlobal.dx + menuWidth + 12.0 > screen.width;
      final openUp = anchorGlobal.dy + menuHeight + 12.0 > screen.height;
      final rawLeft =
          openLeft ? anchorGlobal.dx - menuWidth : anchorGlobal.dx;
      final rawTop = openUp ? anchorGlobal.dy - menuHeight : anchorGlobal.dy;
      final left = rawLeft
          .clamp(12.0, math.max(12.0, screen.width - menuWidth - 12.0))
          .toDouble();
      final top = rawTop
          .clamp(12.0, math.max(12.0, screen.height - menuHeight - 12.0))
          .toDouble();
      final scaleOrigin = Alignment(openLeft ? 1.0 : -1.0, openUp ? 1.0 : -1.0);
      final isClosing = anim.status == AnimationStatus.reverse;

      return Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(ctx).pop(),
                onSecondaryTap: () => Navigator.of(ctx).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.93, end: 1.0).animate(
                  CurvedAnimation(
                    parent: anim,
                    curve: isClosing
                        ? Curves.easeIn
                        : Material3Tokens.curveFor(config.transitionMode),
                  ),
                ),
                alignment: scaleOrigin,
                child: GlassSurface(
                  palette: palette,
                  baseColor: palette.elevatedBg,
                  surfaceStyle: effectiveStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(radius),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: math.max(120.0, screen.height - 24.0),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (final action in actions)
                            _DialogContextMenuRow(
                              palette: palette,
                              fontFamily: fontFamily,
                              icon: action.icon,
                              label: action.label,
                              isPillHover: isGlass,
                              destructive: action.destructive,
                              onTap: () {
                                Navigator.of(ctx).pop();
                                action.onTap();
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      return IgnorePointer(
        ignoring: anim.status == AnimationStatus.reverse,
        child: FadeTransition(
          opacity: CurvedAnimation(
            parent: anim,
            curve: anim.status == AnimationStatus.reverse
                ? Curves.easeIn
                : Curves.easeOutCubic,
          ),
          child: child,
        ),
      );
    },
  );
}

class _DialogContextMenuRow extends StatefulWidget {
  const _DialogContextMenuRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.isPillHover,
    required this.onTap,
    this.destructive = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final bool isPillHover;
  final VoidCallback onTap;
  final bool destructive;

  @override
  State<_DialogContextMenuRow> createState() => _DialogContextMenuRowState();
}

class _DialogContextMenuRowState extends State<_DialogContextMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius:
                BorderRadius.circular(widget.isPillHover ? 100.0 : 10.0),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(
                widget.icon,
                size: 16.5,
                color: widget.destructive
                    ? p.danger
                    : (_hovered ? p.textPrimary : p.textSecondary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.destructive ? p.danger : p.textPrimary,
                    fontSize: 13.3,
                    fontWeight: FontWeight.w500,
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

Future<void> _showAddToFolderDialog(
  BuildContext context,
  ChatStore store,
  DialogItem dialog,
) {
  store.loadFoldersDetail();
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _AddToFolderDialogBody(
      dialogCtx: dialogCtx,
      store: store,
      dialog: dialog,
      palette: p,
      config: cfg,
      fontFamily: ff,
    ),
  );
}

class _AddToFolderDialogBody extends StatefulWidget {
  const _AddToFolderDialogBody({
    required this.dialogCtx,
    required this.store,
    required this.dialog,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final BuildContext dialogCtx;
  final ChatStore store;
  final DialogItem dialog;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;

  @override
  State<_AddToFolderDialogBody> createState() => _AddToFolderDialogBodyState();
}

class _AddToFolderDialogBodyState extends State<_AddToFolderDialogBody> {
  final ValueNotifier<int> _foldersDetailTick = ValueNotifier<int>(0);
  late List<ChatFolderDetail> _lastFoldersDetail;

  void _onStoreChange() {
    final next = widget.store.foldersDetail;
    if (!identical(next, _lastFoldersDetail)) {
      _lastFoldersDetail = next;
      _foldersDetailTick.value++;
    }
  }

  @override
  void initState() {
    super.initState();
    _lastFoldersDetail = widget.store.foldersDetail;
    widget.store.addListener(_onStoreChange);
  }

  @override
  void didUpdateWidget(covariant _AddToFolderDialogBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChange);
      _lastFoldersDetail = widget.store.foldersDetail;
      widget.store.addListener(_onStoreChange);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChange);
    _foldersDetailTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final dialogCtx = widget.dialogCtx;
    final dialog = widget.dialog;
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        store.dialogsTick,
        store.shellTick,
        _foldersDetailTick,
      ]),
      builder: (context, _) {
        final folders = store.foldersDetail;
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            fontFamily: ff,
            title: 'Add to Folder',
            width: 360,
            maxHeight: 460,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    dialog.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (folders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SolarIcon('folder', size: 32, color: p.iconSecondary),
                          const SizedBox(height: 8),
                          Text(
                            'No custom folders yet',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.0,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ExteraTonalButton(
                            palette: p,
                            fontFamily: ff,
                            label: 'Manage Folders',
                            onTap: () {
                              Navigator.of(dialogCtx).pop();
                              showExteraSettingsModal(
                                context,
                                store,
                                initialPage: 'folders',
                              );
                            },
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: SingleChildScrollView(
                        child: ExteraSectionCard(
                          palette: p,
                          radius: cfg.sectionRadius,
                          dividerIndent: 48.0,
                          children: <Widget>[
                            for (final f in folders)
                              Builder(
                                builder: (_) {
                                  final included =
                                      f.includePeerIds.contains(dialog.peerId);
                                  return ExteraSettingsRow(
                                    palette: p,
                                    fontFamily: ff,
                                    icon: f.icon.startsWith('filter_')
                                        ? f.icon
                                        : 'folder',
                                    iconColor:
                                        included ? p.accent : p.iconSecondary,
                                    title: f.title,
                                    trailing: SolarIcon(
                                      included ? 'check_circle' : 'add',
                                      size: 18,
                                      color:
                                          included ? p.accent : p.iconSecondary,
                                    ),
                                    onTap: () {
                                      final nextInc =
                                          List<int>.from(f.includePeerIds);
                                      final nextExc =
                                          List<int>.from(f.excludePeerIds);
                                      if (included) {
                                        nextInc.remove(dialog.peerId);
                                      } else {
                                        if (!nextInc.contains(dialog.peerId)) {
                                          nextInc.add(dialog.peerId);
                                        }
                                        nextExc.remove(dialog.peerId);
                                      }
                                      store.bridge.saveFolder(<String, dynamic>{
                                        'id': f.id,
                                        'title': f.title,
                                        'icon': f.iconEmoji.isNotEmpty
                                            ? f.iconEmoji
                                            : f.icon,
                                        'contacts': f.contacts,
                                        'nonContacts': f.nonContacts,
                                        'groups': f.groups,
                                        'channels': f.channels,
                                        'bots': f.bots,
                                        'excludeMuted': f.excludeMuted,
                                        'excludeRead': f.excludeRead,
                                        'excludeArchived': f.excludeArchived,
                                        'includePeerIds': nextInc
                                            .map((id) => '$id')
                                            .toList(growable: false),
                                        'excludePeerIds': nextExc
                                            .map((id) => '$id')
                                            .toList(growable: false),
                                      });
                                      store.loadFoldersDetail();
                                      store.showToast(
                                        included
                                            ? 'Removed from "${f.title}"'
                                            : 'Added to "${f.title}"',
                                      );
                                    },
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Done',
                    onTap: () => Navigator.of(dialogCtx).pop(),
                  ),
                ],
              ),
            ),
          );
        },
      );
  }
}
