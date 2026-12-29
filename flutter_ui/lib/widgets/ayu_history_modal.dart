import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../state/chat_store.dart';
import '../state/controllers/ayu_history_controller.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'solar_icon.dart';

Future<void> showAyuHistoryModal(
  BuildContext context,
  ChatStore store, {
  int initialPeerId = 0,
  String initialPeerTitle = '',
  String? fontFamily,
}) {
  return showExteraDialog<void>(
    context: context,
    builder: (_) => _AyuHistoryModal(
      store: store,
      initialPeerId: initialPeerId,
      initialPeerTitle: initialPeerTitle,
      fontFamily: fontFamily ?? ExteraTypography.fontFamily(store.config.fontMode),
    ),
  );
}

class _AyuHistoryModal extends StatefulWidget {
  const _AyuHistoryModal({
    required this.store,
    required this.initialPeerId,
    required this.initialPeerTitle,
    required this.fontFamily,
  });

  final ChatStore store;
  final int initialPeerId;
  final String initialPeerTitle;
  final String? fontFamily;

  @override
  State<_AyuHistoryModal> createState() => _AyuHistoryModalState();
}

class _AyuHistoryModalState extends State<_AyuHistoryModal> {
  late final AyuHistoryController _ctrl;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _ctrl = AyuHistoryController(
      store: widget.store,
      initialPeerId: widget.initialPeerId,
      initialPeerTitle: widget.initialPeerTitle,
    );
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.maxScrollExtent - pos.pixels < 240) _ctrl.loadMore();
  }

  String _formatTs(int unixSec) {
    if (unixSec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  String _peerTitle(AyuHistoryEntry row) {
    if (row.peerTitle.trim().isNotEmpty) return row.peerTitle.trim();
    for (final d in widget.store.dialogs) {
      if (d.peerId == row.dialogId && d.title.trim().isNotEmpty) return d.title.trim();
    }
    return 'Chat ${row.dialogId}';
  }

  String _mediaIcon(String mediaType, String mimeType) {
    if (mediaType.startsWith('sticker_')) return 'sticker';
    if (mediaType == 'photo' || mimeType.startsWith('image/')) return 'photo';
    if (mediaType == 'gif') return 'gif';
    if (mediaType == 'voice' || mimeType.startsWith('audio/')) return 'voice';
    if (mediaType == 'video' || mediaType == 'video_note' || mimeType.startsWith('video/')) {
      return 'video';
    }
    return 'file';
  }

  String _basename(String path) {
    final norm = path.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx >= 0 && idx + 1 < norm.length ? norm.substring(idx + 1) : path;
  }

  TextStyle _ts(Color color, double size, {FontWeight weight = FontWeight.w400, String? family}) =>
      TextStyle(
        color: color,
        fontSize: size,
        fontWeight: weight,
        fontFamily: family ?? widget.fontFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = widget.fontFamily;

    return ListenableBuilder(
      listenable: _ctrl,
      builder: (context, _) {
        final rows = _ctrl.rows;
        final filterLabel = _ctrl.peerTitleFilter.trim().isNotEmpty
            ? _ctrl.peerTitleFilter.trim()
            : 'Chat ${_ctrl.peerIdFilter}';

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Deleted & Edited Archive',
          fontFamily: ff,
          width: 680,
          maxHeight: 680,
          headerActions: <Widget>[
            IconButton(
              tooltip: 'Refresh',
              onPressed: _ctrl.isLoading ? null : _ctrl.refresh,
              icon: SolarIcon('history', size: 18, color: p.iconSecondary),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ExteraSlidingPillBar<String>(
                      items: const <ExteraPillTabItem<String>>[
                        ExteraPillTabItem<String>(value: 'all', label: 'All'),
                        ExteraPillTabItem<String>(value: 'deleted', label: 'Deleted'),
                        ExteraPillTabItem<String>(value: 'edited', label: 'Edited'),
                      ],
                      selected: _ctrl.kind,
                      onSelected: _ctrl.setKind,
                      pillColor: p.accent,
                      backgroundColor: p.searchBg,
                      activeTextColor: p.onAccent,
                      inactiveTextColor: p.textSecondary,
                      fontFamily: ff,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: ExteraSearchBar(
                            controller: _searchCtrl,
                            palette: p,
                            fontFamily: ff,
                            hintText: 'Search text, sender, or media label',
                            onChanged: _ctrl.setQuery,
                            onClear: () {
                              _searchCtrl.clear();
                              _ctrl.setQuery('');
                            },
                          ),
                        ),
                        if (_ctrl.peerIdFilter != 0) ...<Widget>[
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: filterLabel,
                            palette: p,
                            style: _ts(p.accent, 12.4, weight: FontWeight.w500),
                            onClear: _ctrl.clearPeerFilter,
                          ),
                        ],
                      ],
                    ),
                    if (_ctrl.error != null || _ctrl.statusMessage != null)
                      _StatusStrip(
                        text: _ctrl.error ?? _ctrl.statusMessage!,
                        isError: _ctrl.error != null,
                        palette: p,
                        style: _ts(
                          _ctrl.error != null ? p.danger : p.accent,
                          12.2,
                        ),
                      ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 0.75, color: p.divider),
              Flexible(child: _buildBody(p, ff, rows)),
              Divider(height: 1, thickness: 0.75, color: p.divider),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: Row(
                  children: <Widget>[
                    Text(
                      rows.isEmpty
                          ? '0 entries'
                          : '${rows.length}${_ctrl.hasMore ? '+' : ''} loaded',
                      style: _ts(p.textSecondary, 12.2),
                    ),
                    const Spacer(),
                    for (final fmt in const <String>['json', 'html', 'txt']) ...<Widget>[
                      if (fmt != 'json') const SizedBox(width: 8),
                      ExteraTonalButton(
                        palette: p,
                        fontFamily: ff,
                        label: 'Export ${fmt.toUpperCase()}',
                        icon: 'download',
                        height: 36,
                        expanded: false,
                        onTap: _ctrl.isExporting ? null : () => _ctrl.pickAndExport(fmt),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(ExteraPalette p, String? ff, List<AyuHistoryEntry> rows) {
    if (_ctrl.isLoading && rows.isEmpty) {
      return Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.2, color: p.accent),
        ),
      );
    }
    if (rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('history', size: 32, color: p.textMuted),
              const SizedBox(height: 10),
              Text(
                _ctrl.query.isNotEmpty
                    ? 'No matching archive entries.'
                    : 'No archived messages found.',
                style: _ts(p.textSecondary, 13.8),
              ),
            ],
          ),
        ),
      );
    }

    final showTail = _ctrl.hasMore || _ctrl.isLoadingMore;
    return ListView.builder(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      itemCount: rows.length + (showTail ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= rows.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: _ctrl.isLoadingMore
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.0, color: p.accent),
                    )
                  : ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Load more',
                      height: 34,
                      expanded: false,
                      onTap: _ctrl.loadMore,
                    ),
            ),
          );
        }
        final row = rows[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _AyuHistoryRowCard(
            row: row,
            peerTitle: _peerTitle(row),
            formattedTime: _formatTs(row.eventTime),
            mediaIconName: _mediaIcon(row.mediaType, row.mimeType),
            mediaFileName: row.localPath.isNotEmpty ? _basename(row.localPath) : row.mediaLabel,
            palette: p,
            titleStyle: _ts(p.textPrimary, 13.0, weight: FontWeight.w600),
            bodyStyle: _ts(p.textPrimary, 13.3).copyWith(height: 1.38),
            metaStyle: _ts(p.textMuted, 11.5),
            tagStyle: _ts(row.isDeleted ? p.danger : p.accent, 11.2, weight: FontWeight.w600),
            mediaStyle: _ts(p.textSecondary, 11.8, family: ExteraTypography.monoFamily),
            onCopyText: row.text.isEmpty
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: row.text));
                    widget.store.showToast('Copied message text');
                  },
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.palette,
    required this.style,
    required this.onClear,
  });

  final String label;
  final ExteraPalette palette;
  final TextStyle style;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      constraints: const BoxConstraints(maxWidth: 190),
      padding: const EdgeInsets.only(left: 11, right: 6),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon('filter', size: 14, color: palette.accent),
          const SizedBox(width: 6),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
          const SizedBox(width: 4),
          InkWell(
            onTap: onClear,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: SolarIcon('close', size: 13, color: palette.accent),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({
    required this.text,
    required this.isError,
    required this.palette,
    required this.style,
  });

  final String text;
  final bool isError;
  final ExteraPalette palette;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final fg = isError ? palette.danger : palette.accent;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: <Widget>[
          SolarIcon(isError ? 'info' : 'check_circle', size: 14, color: fg),
          const SizedBox(width: 7),
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
        ],
      ),
    );
  }
}

class _AyuHistoryRowCard extends StatelessWidget {
  const _AyuHistoryRowCard({
    required this.row,
    required this.peerTitle,
    required this.formattedTime,
    required this.mediaIconName,
    required this.mediaFileName,
    required this.palette,
    required this.titleStyle,
    required this.bodyStyle,
    required this.metaStyle,
    required this.tagStyle,
    required this.mediaStyle,
    this.onCopyText,
  });

  final AyuHistoryEntry row;
  final String peerTitle;
  final String formattedTime;
  final String mediaIconName;
  final String mediaFileName;
  final ExteraPalette palette;
  final TextStyle titleStyle;
  final TextStyle bodyStyle;
  final TextStyle metaStyle;
  final TextStyle tagStyle;
  final TextStyle mediaStyle;
  final VoidCallback? onCopyText;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final tagColor = row.isDeleted ? p.danger : p.accent;
    final sender = row.senderName.trim();
    final header = sender.isNotEmpty && sender != peerTitle
        ? '$peerTitle · $sender · #${row.messageId}'
        : '$peerTitle · #${row.messageId}';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.divider.withValues(alpha: 0.7), width: 0.75),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: tagColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SolarIcon(row.isDeleted ? 'deleted' : 'edit', size: 12, color: tagColor),
                    const SizedBox(width: 4),
                    Text(row.isDeleted ? 'Deleted' : 'Edited', style: tagStyle),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(header, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle)),
              const SizedBox(width: 8),
              Text(formattedTime, style: metaStyle),
              if (onCopyText != null) ...<Widget>[
                const SizedBox(width: 4),
                InkWell(
                  onTap: onCopyText,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: SolarIcon('copy', size: 13.5, color: p.iconSecondary),
                  ),
                ),
              ],
            ],
          ),
          if (row.text.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(row.text, style: bodyStyle),
          ],
          if (row.hasMedia) ...<Widget>[
            const SizedBox(height: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: p.searchBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SolarIcon(mediaIconName, size: 13.5, color: p.textSecondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      row.mimeType.isNotEmpty ? '$mediaFileName (${row.mimeType})' : mediaFileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mediaStyle,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
