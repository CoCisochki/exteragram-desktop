part of '../profile_modal.dart';

Future<void> showAnchoredGlassPopup(
  BuildContext context,
  ChatStore store, {
  GlobalKey? anchorKey,
  Offset? anchorGlobal,
  double width = 216.0,
  bool alignLeft = false,
  required List<
      ({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })> items,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final box = anchorKey?.currentContext?.findRenderObject() as RenderBox?;
  final resolvedAnchor = anchorGlobal ??
      (box != null
          ? box.localToGlobal(
              Offset(alignLeft ? 0.0 : box.size.width, box.size.height + 6.0),
            )
          : const Offset(280, 180));
  final effectiveStyle = cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
      ? GlassSurfaceStyle.frosted
      : cfg.glassSurfaceStyle;

  final enabledMotion = ExteraMotion.animationsEnabled(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close popup',
    barrierColor: Colors.transparent,
    transitionDuration:
        enabledMotion ? const Duration(milliseconds: 170) : Duration.zero,
    pageBuilder: (dlgCtx, anim, _) {
      final screen = MediaQuery.sizeOf(dlgCtx);
      final estH = items.length * 40.0 + 16.0;
      final rawLeft =
          alignLeft ? resolvedAnchor.dx : (resolvedAnchor.dx - width);
      final left = rawLeft
          .clamp(12.0, math.max(12.0, screen.width - width - 12.0))
          .toDouble();
      final top = resolvedAnchor.dy
          .clamp(12.0, math.max(12.0, screen.height - estH - 12.0))
          .toDouble();
      final isClosing = anim.status == AnimationStatus.reverse;

      return Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dlgCtx).pop(),
                onSecondaryTap: () => Navigator.of(dlgCtx).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: width,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1.0).animate(
                  CurvedAnimation(
                    parent: anim,
                    curve: isClosing ? Curves.easeIn : ExteraMotion.curve(dlgCtx),
                  ),
                ),
                alignment: alignLeft ? Alignment.topLeft : Alignment.topRight,
                child: GlassSurface(
                  palette: p,
                  baseColor: p.elevatedBg,
                  surfaceStyle: effectiveStyle,
                  outlineStyle: cfg.glassOutlineStyle,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final item in items)
                        _AnchoredPopupRow(
                          palette: p,
                          fontFamily: ff,
                          icon: item.icon,
                          label: item.label,
                          destructive: item.destructive,
                          trailingChevron: item.trailingChevron,
                          onTap: () {
                            Navigator.of(dlgCtx).pop();
                            item.onTap();
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
    transitionBuilder: (dlgCtx, anim, _, child) => IgnorePointer(
      ignoring: anim.status == AnimationStatus.reverse,
      child: FadeTransition(
        opacity: CurvedAnimation(
          parent: anim,
          curve: anim.status == AnimationStatus.reverse
              ? Curves.easeIn
              : ExteraMotion.curve(dlgCtx, smooth: true),
        ),
        child: child,
      ),
    ),
  );
}

class _AnchoredPopupRow extends StatefulWidget {
  const _AnchoredPopupRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.destructive,
    required this.trailingChevron,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final bool destructive;
  final bool trailingChevron;
  final VoidCallback onTap;

  @override
  State<_AnchoredPopupRow> createState() => _AnchoredPopupRowState();
}

class _AnchoredPopupRowState extends State<_AnchoredPopupRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.destructive ? const Color(0xFFEF4444) : p.textPrimary;
    final iconCol =
        widget.destructive ? const Color(0xFFEF4444) : p.iconPrimary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(widget.icon, size: 17, color: iconCol),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (widget.trailingChevron) ...<Widget>[
                const SizedBox(width: 6),
                SolarIcon('chevron_right', size: 14, color: p.iconSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showPeerCustomSoundDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  int currentSoundId = 0,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _PeerCustomSoundDialog(
      store: store,
      peerId: peerId,
      currentSoundId: currentSoundId,
    ),
  );
}

Future<void> showAnchoredMutePopup(
  BuildContext context,
  ChatStore store, {
  required GlobalKey anchorKey,
  required int peerId,
  required String peerTitle,
  required bool isMuted,
  required int muteUntil,
  required bool silentPosts,
  required int soundId,
}) {
  final box = anchorKey.currentContext?.findRenderObject() as RenderBox?;
  final anchor = box != null
      ? box.localToGlobal(Offset(box.size.width * 0.5 + 96.0, box.size.height + 6.0))
      : null;
  return showAnchoredGlassPopup(
    context,
    store,
    anchorKey: anchorKey,
    anchorGlobal: anchor,
    width: 196,
    items: <({
      String icon,
      String label,
      bool destructive,
      bool trailingChevron,
      VoidCallback onTap,
    })>[
      (
        icon: 'settings_sounds',
        label: 'Disable sound',
        destructive: false,
        trailingChevron: false,
        onTap: () {
          store.setPeerCustomSound(peerId, soundType: 'none');
          store.showToast('Sound disabled');
        },
      ),
      (
        icon: 'history',
        label: 'Mute for...',
        destructive: false,
        trailingChevron: false,
        onTap: () => showPeerMuteDurationDialog(
          context,
          store,
          peerId: peerId,
          peerTitle: peerTitle,
          isMuted: isMuted,
          muteUntil: muteUntil,
          silentPosts: silentPosts,
          soundId: soundId,
        ),
      ),
      (
        icon: 'notifications',
        label: 'Customize',
        destructive: false,
        trailingChevron: false,
        onTap: () => showPeerCustomSoundDialog(
          context,
          store,
          peerId: peerId,
          currentSoundId: soundId,
        ),
      ),
      (
        icon: 'mute',
        label: 'Mute Forever',
        destructive: true,
        trailingChevron: false,
        onTap: () {
          store.setPeerMuteDuration(peerId, mode: 'forever');
          store.showToast('Muted forever');
        },
      ),
    ],
  );
}

Future<void> showAnchoredBioPopup(
  BuildContext context,
  ChatStore store, {
  required GlobalKey anchorKey,
  required String bio,
  required bool isSelf,
  required VoidCallback onCopy,
}) {
  return showAnchoredGlassPopup(
    context,
    store,
    anchorKey: anchorKey,
    alignLeft: true,
    width: 176,
    items: <({
      String icon,
      String label,
      bool destructive,
      bool trailingChevron,
      VoidCallback onTap,
    })>[
      (
        icon: 'copy',
        label: 'Copy',
        destructive: false,
        trailingChevron: false,
        onTap: onCopy,
      ),
      if (isSelf)
        (
          icon: 'edit',
          label: 'Edit bio',
          destructive: false,
          trailingChevron: false,
          onTap: () => showEditBioDialog(context, store, currentBio: bio),
        ),
    ],
  );
}

Future<void> showEditBioDialog(
  BuildContext context,
  ChatStore store, {
  required String currentBio,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _EditBioDialog(
      store: store,
      currentBio: currentBio,
    ),
  );
}

class _EditBioDialog extends StatefulWidget {
  const _EditBioDialog({
    required this.store,
    required this.currentBio,
  });

  final ChatStore store;
  final String currentBio;

  @override
  State<_EditBioDialog> createState() => _EditBioDialogState();
}

class _EditBioDialogState extends State<_EditBioDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.currentBio);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Edit Bio',
      width: 390,
      maxHeight: 320,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _ctrl,
              palette: p,
              fontFamily: ff,
              labelText: 'Bio',
              hintText: 'Add a few words about yourself',
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'check',
                    label: 'Save',
                    onTap: () {
                      final s = store.session;
                      final firstName = s.selfFirstName.isNotEmpty
                          ? s.selfFirstName
                          : s.selfName;
                      final username =
                          s.selfUsername.replaceFirst(RegExp(r'^@+'), '');
                      store.updateProfile(
                        firstName: firstName,
                        lastName: s.selfLastName,
                        bio: _ctrl.text.trim(),
                        username: username,
                      );
                      store.showToast('Bio updated');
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

Future<void> showAnchoredPhonePopup(
  BuildContext context,
  ChatStore store, {
  required GlobalKey anchorKey,
  required String phone,
  required bool isSelf,
  required VoidCallback onCopy,
}) {
  return showAnchoredGlassPopup(
    context,
    store,
    anchorKey: anchorKey,
    alignLeft: true,
    width: 192,
    items: <({
      String icon,
      String label,
      bool destructive,
      bool trailingChevron,
      VoidCallback onTap,
    })>[
      (
        icon: 'copy',
        label: 'Copy',
        destructive: false,
        trailingChevron: false,
        onTap: onCopy,
      ),
      if (isSelf)
        (
          icon: 'calls',
          label: 'Replace number',
          destructive: false,
          trailingChevron: false,
          onTap: () => showReplacePhoneDialog(context, store, currentPhone: phone),
        ),
    ],
  );
}

Future<void> showReplacePhoneDialog(
  BuildContext context,
  ChatStore store, {
  required String currentPhone,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ReplacePhoneDialog(
      store: store,
      currentPhone: currentPhone,
    ),
  );
}

class _ReplacePhoneDialog extends StatefulWidget {
  const _ReplacePhoneDialog({
    required this.store,
    required this.currentPhone,
  });

  final ChatStore store;
  final String currentPhone;

  @override
  State<_ReplacePhoneDialog> createState() => _ReplacePhoneDialogState();
}

class _ReplacePhoneDialogState extends State<_ReplacePhoneDialog> {
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  bool _codeRequested = false;
  bool _confirmSubmitted = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final state = widget.store.changePhoneState;
    if (_confirmSubmitted &&
        state.error.isEmpty &&
        (state.step == 'done' || state.step == 'idle')) {
      widget.store.showToast('Phone number updated');
      Navigator.of(context).pop();
      return;
    }
    if (state.error.isNotEmpty) {
      _confirmSubmitted = false;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final state = widget.store.changePhoneState;
    final showCodeStep =
        _codeRequested && state.step == 'code' && state.phoneCodeHash.isNotEmpty;
    final err = _localError ?? (state.error.isNotEmpty ? state.error : null);

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Replace Number',
      width: 390,
      maxHeight: 380,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              showCodeStep
                  ? 'Enter the verification code sent to ${state.phone}.'
                  : 'Current number: ${widget.currentPhone}',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.6,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 12),
            if (!showCodeStep)
              ExteraTextField(
                controller: _phoneCtrl,
                palette: p,
                fontFamily: ff,
                labelText: 'New Phone Number',
                hintText: '+1234567890',
                prefixIcon: 'calls',
              )
            else
              ExteraTextField(
                controller: _codeCtrl,
                palette: p,
                fontFamily: ff,
                labelText: 'Verification Code',
                hintText: '12345',
                prefixIcon: 'check_circle',
              ),
            if (err != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                err,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.2,
                  fontFamily: ff,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'check',
                    label: showCodeStep ? 'Confirm' : 'Send Code',
                    onTap: () {
                      if (!showCodeStep) {
                        final phone = _phoneCtrl.text.trim();
                        if (phone.isEmpty) {
                          setState(() => _localError =
                              'Enter a valid phone number with country code.');
                          return;
                        }
                        setState(() {
                          _localError = null;
                          _codeRequested = true;
                        });
                        widget.store.sendChangePhoneCode(phone);
                      } else {
                        final code = _codeCtrl.text.trim();
                        if (code.isEmpty) {
                          setState(() =>
                              _localError = 'Enter the verification code.');
                          return;
                        }
                        setState(() {
                          _localError = null;
                          _confirmSubmitted = true;
                        });
                        widget.store.confirmChangePhone(
                          code,
                          phoneCodeHash: state.phoneCodeHash,
                          phone: state.phone.isNotEmpty
                              ? state.phone
                              : _phoneCtrl.text.trim(),
                        );
                      }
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
