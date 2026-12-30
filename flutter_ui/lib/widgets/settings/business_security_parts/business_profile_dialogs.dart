part of '../business_security_extra_pages.dart';

extension _BusinessProfileDialogs on _BusinessSettingsPageState {
  Future<void> _editLocation(BusinessStateData b) async {
    await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _BusinessLocationDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        data: b,
      ),
    );
  }

  Future<void> _editIntro(BusinessStateData b) async {
    await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _BusinessIntroDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        data: b,
      ),
    );
  }

  String _shortcutLabelById(BusinessStateData b, int id) {
    if (id == 0) {
      return 'None';
    }
    for (final qr in b.quickReplies) {
      final qid = (qr['id'] as num?)?.toInt() ?? 0;
      if (qid == id) {
        final name =
            (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
        return name.isNotEmpty ? '/$name' : 'Shortcut #$id';
      }
    }
    return 'Shortcut #$id';
  }

  Future<void> _editGreeting(BusinessStateData b) async {
    var enabled = b.greetingEnabled;
    var days = b.greetingNoActivityDays > 0 ? b.greetingNoActivityDays : 7;
    var shortcutId = b.greetingShortcutId;
    if (shortcutId == 0 && b.quickReplies.isNotEmpty) {
      shortcutId = (b.quickReplies.first['id'] as num?)?.toInt() ?? 0;
    }
    final shortcutOptions = b.quickReplies
        .map((qr) {
          final id = (qr['id'] as num?)?.toInt() ?? 0;
          final name =
              (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
          return (value: id, label: name.isNotEmpty ? '/$name' : '#$id');
        })
        .where((e) => e.value != 0)
        .toList(growable: false);

    final res = await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: widget.palette,
          config: widget.config,
          title: 'Greeting Messages',
          fontFamily: widget.fontFamily,
          width: 420,
          maxHeight: 430,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  title: 'Send Greeting Message',
                  switchValue: enabled,
                  md3Controls: widget.config.md3Controls,
                  transitionMode: widget.config.transitionMode,
                  padding: EdgeInsets.zero,
                  onSwitchChanged: (v) => setModalState(() => enabled = v),
                ),
                const SizedBox(height: 10),
                if (shortcutOptions.isNotEmpty) ...<Widget>[
                  Text(
                    'Quick Reply Shortcut',
                    style: TextStyle(
                      color: widget.palette.textSecondary,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ExteraPillSelector<int>(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    value: shortcutOptions.any((e) => e.value == shortcutId)
                        ? shortcutId
                        : shortcutOptions.first.value,
                    options: shortcutOptions,
                    onChanged: (v) => setModalState(() => shortcutId = v),
                  ),
                  const SizedBox(height: 12),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Create a Quick Reply shortcut first to attach a greeting message.',
                      style: TextStyle(
                        color: widget.palette.textSecondary,
                        fontSize: 12.4,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ExteraPillSelector<int>(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  value: days,
                  options: const <({int value, String label})>[
                    (value: 7, label: '7d'),
                    (value: 14, label: '14d'),
                    (value: 21, label: '21d'),
                    (value: 28, label: '28d'),
                  ],
                  onChanged: (v) => setModalState(() => days = v),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Cancel',
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Save',
                        onTap: () {
                          if (enabled && shortcutId == 0) {
                            widget.store.showToast(
                              'Select a Quick Reply shortcut first',
                            );
                            return;
                          }
                          Navigator.of(ctx).pop(true);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (res == true && mounted) {
      if (enabled && shortcutId == 0) {
        widget.store.showToast('Select a Quick Reply shortcut first');
        return;
      }
      widget.store.businessAction(<String, dynamic>{
        'action': 'save_greeting',
        'enabled': enabled,
        'noActivityDays': days,
        'shortcutId': shortcutId,
        'recipients': b.greetingRecipients,
      });
    }
  }

  Future<void> _editAway(BusinessStateData b) async {
    var enabled = b.awayEnabled;
    var offlineOnly = b.awayOfflineOnly;
    var mode = (b.awayScheduleMode.isNotEmpty && b.awayScheduleMode != 'never')
        ? b.awayScheduleMode
        : 'always';
    var shortcutId = b.awayShortcutId;
    if (shortcutId == 0 && b.quickReplies.isNotEmpty) {
      shortcutId = (b.quickReplies.first['id'] as num?)?.toInt() ?? 0;
    }
    final shortcutOptions = b.quickReplies
        .map((qr) {
          final id = (qr['id'] as num?)?.toInt() ?? 0;
          final name =
              (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
          return (value: id, label: name.isNotEmpty ? '/$name' : '#$id');
        })
        .where((e) => e.value != 0)
        .toList(growable: false);

    final res = await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: widget.palette,
          config: widget.config,
          title: 'Away Messages',
          fontFamily: widget.fontFamily,
          width: 420,
          maxHeight: 470,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  title: 'Send Away Message',
                  switchValue: enabled,
                  md3Controls: widget.config.md3Controls,
                  transitionMode: widget.config.transitionMode,
                  padding: EdgeInsets.zero,
                  onSwitchChanged: (v) => setModalState(() => enabled = v),
                ),
                ExteraSettingsRow(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  title: 'Only When Offline',
                  switchValue: offlineOnly,
                  md3Controls: widget.config.md3Controls,
                  transitionMode: widget.config.transitionMode,
                  padding: EdgeInsets.zero,
                  onSwitchChanged: (v) => setModalState(() => offlineOnly = v),
                ),
                const SizedBox(height: 10),
                if (shortcutOptions.isNotEmpty) ...<Widget>[
                  Text(
                    'Quick Reply Shortcut',
                    style: TextStyle(
                      color: widget.palette.textSecondary,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ExteraPillSelector<int>(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    value: shortcutOptions.any((e) => e.value == shortcutId)
                        ? shortcutId
                        : shortcutOptions.first.value,
                    options: shortcutOptions,
                    onChanged: (v) => setModalState(() => shortcutId = v),
                  ),
                  const SizedBox(height: 12),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Create a Quick Reply shortcut first to attach an away message.',
                      style: TextStyle(
                        color: widget.palette.textSecondary,
                        fontSize: 12.4,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ExteraPillSelector<String>(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  value: mode,
                  options: const <({String value, String label})>[
                    (value: 'always', label: 'Always'),
                    (value: 'outside_hours', label: 'Outside Hours'),
                    (value: 'custom', label: 'Custom'),
                  ],
                  onChanged: (v) => setModalState(() => mode = v),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Cancel',
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Save',
                        onTap: () {
                          if (enabled && shortcutId == 0) {
                            widget.store.showToast(
                              'Select a Quick Reply shortcut first',
                            );
                            return;
                          }
                          Navigator.of(ctx).pop(true);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (res == true && mounted) {
      if (enabled && shortcutId == 0) {
        widget.store.showToast('Select a Quick Reply shortcut first');
        return;
      }
      final scheduleType = !enabled
          ? 0
          : switch (mode) {
              'outside_hours' => 2,
              'custom' => 3,
              _ => 1,
            };
      widget.store.businessAction(<String, dynamic>{
        'action': 'save_away',
        'enabled': enabled,
        'scheduleType': scheduleType,
        'customStart': b.awayStartDate,
        'customEnd': b.awayEndDate,
        'shortcutId': shortcutId,
        'offlineOnly': offlineOnly,
        'recipients': b.awayRecipients,
      });
    }
  }
}

class _BusinessLocationDialog extends StatefulWidget {
  const _BusinessLocationDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.data,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final BusinessStateData data;

  @override
  State<_BusinessLocationDialog> createState() =>
      _BusinessLocationDialogState();
}

class _BusinessLocationDialogState extends State<_BusinessLocationDialog> {
  late final TextEditingController _addrCtrl;
  late final TextEditingController _latCtrl;
  late final TextEditingController _lonCtrl;

  @override
  void initState() {
    super.initState();
    final b = widget.data;
    _addrCtrl = TextEditingController(text: b.locationAddress);
    _latCtrl = TextEditingController(
      text: b.locationHasPoint ? b.locationLat.toString() : '',
    );
    _lonCtrl = TextEditingController(
      text: b.locationHasPoint ? b.locationLon.toString() : '',
    );
  }

  @override
  void dispose() {
    _addrCtrl.dispose();
    _latCtrl.dispose();
    _lonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExteraDialogShell(
      palette: widget.palette,
      config: widget.config,
      title: 'Location',
      fontFamily: widget.fontFamily,
      width: 410,
      maxHeight: 400,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _addrCtrl,
              palette: widget.palette,
              fontFamily: widget.fontFamily,
              labelText: 'Address',
              hintText: '123 Main St, City',
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTextField(
                    controller: _latCtrl,
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    labelText: 'Latitude',
                    hintText: '0.0',
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraTextField(
                    controller: _lonCtrl,
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    labelText: 'Longitude',
                    hintText: '0.0',
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraDangerButton(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    label: 'Clear',
                    onTap: () {
                      widget.store.businessAction(const <String, dynamic>{
                        'action': 'save_location',
                        'address': '',
                        'hasPoint': false,
                      });
                      Navigator.of(context).pop(false);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    label: 'Save',
                    onTap: () {
                      final addr = _addrCtrl.text.trim();
                      final latRaw = _latCtrl.text.trim();
                      final lonRaw = _lonCtrl.text.trim();
                      final anyCoord = latRaw.isNotEmpty || lonRaw.isNotEmpty;
                      double? lat;
                      double? lon;
                      if (anyCoord) {
                        lat = double.tryParse(latRaw);
                        lon = double.tryParse(lonRaw);
                        final validLat =
                            lat != null && lat.isFinite && lat >= -90 && lat <= 90;
                        final validLon = lon != null &&
                            lon.isFinite &&
                            lon >= -180 &&
                            lon <= 180;
                        if (!validLat || !validLon) {
                          widget.store.showToast(
                            'Enter valid latitude (-90 to 90) and longitude (-180 to 180)',
                          );
                          return;
                        }
                      }
                      final hasPoint = anyCoord && lat != null && lon != null;
                      widget.store.businessAction(<String, dynamic>{
                        'action': 'save_location',
                        'address': addr,
                        'hasPoint': hasPoint,
                        if (hasPoint) 'lat': lat,
                        if (hasPoint) 'lon': lon,
                      });
                      Navigator.of(context).pop(true);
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

class _BusinessIntroDialog extends StatefulWidget {
  const _BusinessIntroDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.data,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final BusinessStateData data;

  @override
  State<_BusinessIntroDialog> createState() => _BusinessIntroDialogState();
}

class _BusinessIntroDialogState extends State<_BusinessIntroDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.data.introTitle);
    _descCtrl = TextEditingController(text: widget.data.introDescription);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExteraDialogShell(
      palette: widget.palette,
      config: widget.config,
      title: 'Start Page',
      fontFamily: widget.fontFamily,
      width: 410,
      maxHeight: 380,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _titleCtrl,
              palette: widget.palette,
              fontFamily: widget.fontFamily,
              labelText: 'Title',
              hintText: 'Welcome to our business',
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _descCtrl,
              palette: widget.palette,
              fontFamily: widget.fontFamily,
              labelText: 'Description',
              hintText: 'How can we help you today?',
              maxLines: 3,
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraDangerButton(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    label: 'Clear',
                    onTap: () {
                      widget.store.businessAction(const <String, dynamic>{
                        'action': 'save_intro',
                        'title': '',
                        'description': '',
                        'stickerDocId': '0',
                      });
                      Navigator.of(context).pop(false);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    label: 'Save',
                    onTap: () {
                      widget.store.businessAction(<String, dynamic>{
                        'action': 'save_intro',
                        'title': _titleCtrl.text.trim(),
                        'description': _descCtrl.text.trim(),
                        'stickerDocId': '${widget.data.introStickerDocId}',
                      });
                      Navigator.of(context).pop(true);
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
