import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../models/chat_models.dart';

typedef StartupSnapshotData = ({SessionState session, List<FolderItem> folders, List<DialogItem> dialogs});

/// Persists non-secret display metadata (self id/name, folder counts, top 35
/// dialog summaries) alongside `ui_prefs.json` for instant first-frame boot.
class StartupSnapshot {
  StartupSnapshot._();

  static const int schemaVersion = 1;
  static const int maxDialogs = 35;
  static const int maxFolders = 64;
  static const int _maxPreviewUnits = 200;
  static const Duration _saveDebounce = Duration(seconds: 2);

  static Timer? _saveTimer;
  static int _writeGen = 0;

  static File? _snapshotFile() {
    try {
      final env = Platform.environment;
      if (Platform.isWindows) {
        final sep = Platform.pathSeparator;
        final appData = env['APPDATA'];
        final localAppData = env['LOCALAPPDATA'];
        final userProfile = env['USERPROFILE'];
        final base = (appData != null && appData.isNotEmpty)
            ? appData
            : (localAppData != null && localAppData.isNotEmpty)
                ? localAppData
                : (userProfile != null && userProfile.isNotEmpty)
                    ? '$userProfile${sep}AppData${sep}Roaming'
                    : null;
        return base == null ? null : File('$base${sep}exteragram${sep}startup_snapshot.json');
      }
      final xdg = env['XDG_CONFIG_HOME'];
      final home = env['HOME'];
      final base = (xdg != null && xdg.isNotEmpty) ? xdg : (home != null && home.isNotEmpty ? '$home/.config' : null);
      return base == null ? null : File('$base/exteragram/startup_snapshot.json');
    } catch (_) {
      return null;
    }
  }

  static StartupSnapshotData? loadSync() {
    try {
      final file = _snapshotFile();
      if (file == null || !file.existsSync()) return null;
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is! Map<String, dynamic> || raw['v'] != schemaVersion) return null;
      final selfMap = raw['self'];
      if (selfMap is! Map<String, dynamic>) return null;
      final selfId = parseUint64Id(selfMap['id']);
      if (selfId == 0) return null;

      final folders = raw['folders'] is List
          ? (raw['folders'] as List)
              .whereType<Map<String, dynamic>>()
              .take(maxFolders)
              .map(FolderItem.fromJson)
              .toList(growable: false)
          : const <FolderItem>[];
      final dialogs = raw['dialogs'] is List
          ? (raw['dialogs'] as List)
              .whereType<Map<String, dynamic>>()
              .map(DialogItem.fromJson)
              .where((d) => d.peerId != 0)
              .take(maxDialogs)
              .toList(growable: false)
          : const <DialogItem>[];
      if (folders.isEmpty && dialogs.isEmpty) return null;

      final color = selfMap['colorIndex'];
      return (
        session: SessionState(
          authorized: true,
          connectionState: 'connecting',
          selfId: selfId,
          selfName: selfMap['name'] is String ? selfMap['name'] as String : '',
          selfUsername: '',
          selfPhone: '',
          selfColorIndex: color is int ? color : (color is num ? color.toInt() : 0),
        ),
        folders: List<FolderItem>.unmodifiable(folders),
        dialogs: List<DialogItem>.unmodifiable(dialogs),
      );
    } catch (_) {
      return null;
    }
  }

  static void scheduleSave({required SessionState session, required List<FolderItem> folders, required List<DialogItem> dialogs}) {
    if (!session.authorized || session.selfId == 0) return;
    if (folders.isEmpty && dialogs.isEmpty) {
      clear();
      return;
    }
    _saveTimer?.cancel();
    final gen = _writeGen;
    _saveTimer = Timer(_saveDebounce, () {
      _saveTimer = null;
      unawaited(_writeAsync(gen, session, folders, dialogs));
    });
  }

  static void cancelPendingSave() {
    _saveTimer?.cancel();
    _saveTimer = null;
  }

  static void clear() {
    // Bump generation so any in-flight write cannot resurrect deleted data.
    _writeGen++;
    cancelPendingSave();
    try {
      final file = _snapshotFile();
      if (file == null) return;
      if (file.existsSync()) file.deleteSync();
      final tmp = File('${file.path}.tmp');
      if (tmp.existsSync()) tmp.deleteSync();
    } catch (_) {}
  }

  static Future<void> _writeAsync(int gen, SessionState session, List<FolderItem> folders, List<DialogItem> dialogs) async {
    if (gen != _writeGen) return;
    File? tmp;
    try {
      final file = _snapshotFile();
      if (file == null) return;
      final encoded = jsonEncode(<String, dynamic>{
        'v': schemaVersion,
        'self': <String, dynamic>{'id': formatUint64Id(session.selfId), 'name': session.selfName, 'colorIndex': session.selfColorIndex},
        'folders': folders.take(maxFolders).map(_folderJson).toList(growable: false),
        'dialogs': dialogs.where((d) => d.peerId != 0).take(maxDialogs).map(_dialogJson).toList(growable: false),
      });
      if (gen != _writeGen) return;
      await file.parent.create(recursive: true);
      tmp = File('${file.path}.tmp');
      await tmp.writeAsString(encoded, flush: true);
      if (gen != _writeGen) {
        if (await tmp.exists()) await tmp.delete();
        return;
      }
      await tmp.rename(file.path);
    } catch (_) {
      try {
        if (tmp != null && await tmp.exists()) await tmp.delete();
      } catch (_) {}
    }
  }

  static Map<String, dynamic> _folderJson(FolderItem f) => <String, dynamic>{
        'kind': f.kind, 'filterId': f.filterId, 'title': f.title, 'icon': f.icon,
        'unreadCount': f.unreadCount, 'unmutedUnreadCount': f.unmutedUnreadCount,
        'mutedUnreadCount': f.mutedUnreadCount, 'colorIndex': f.colorIndex,
      };

  static Map<String, dynamic> _dialogJson(DialogItem d) => <String, dynamic>{
        'peerId': formatUint64Id(d.peerId), 'title': d.title, 'peerKind': d.peerKind,
        'colorIndex': d.colorIndex, 'initials': d.initials, 'isPinned': d.isPinned,
        'isMuted': d.isMuted, 'unreadCount': d.unreadCount,
        'unreadMentions': d.unreadMentions, 'lastDate': d.lastDate,
        'lastOut': d.lastOut, 'lastRead': d.lastRead,
        'lastPreview': _truncate(d.lastPreview), 'isForum': d.isForum, 'isSelf': d.isSelf,
      };

  static String _truncate(String input) {
    if (input.length <= _maxPreviewUnits) return input;
    var end = _maxPreviewUnits;
    final code = input.codeUnitAt(end - 1);
    if (code >= 0xD800 && code <= 0xDBFF) end--;
    return input.substring(0, end);
  }
}
