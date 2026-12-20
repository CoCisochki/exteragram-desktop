import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';

class SpeakersAndCameraPage extends StatefulWidget {
  const SpeakersAndCameraPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<SpeakersAndCameraPage> createState() => _SpeakersAndCameraPageState();
}

class _SpeakersAndCameraPageState extends State<SpeakersAndCameraPage> {
  @override
  void initState() {
    super.initState();
  }

  List<Widget> _buildDeviceRows({
    required String kind,
    required String icon,
    required String activeId,
    required List<MediaDeviceItem> devices,
  }) {
    final p = widget.palette;
    final rows = <Widget>[
      ExteraSettingsRow(
        palette: p,
        fontFamily: widget.fontFamily,
        icon: icon,
        iconColor: activeId.isEmpty ? p.accent : p.textSecondary,
        title: 'Default Device',
        trailing: activeId.isEmpty
            ? SolarIcon('check', size: 18, color: p.accent)
            : null,
        onTap: () => widget.store.setMediaDevice(kind, ''),
      ),
    ];

    for (final dev in devices) {
      final selected = dev.id == activeId;
      rows.add(
        ExteraSettingsRow(
          palette: p,
          fontFamily: widget.fontFamily,
          icon: icon,
          iconColor: selected ? p.accent : p.textSecondary,
          title: dev.name.isNotEmpty ? dev.name : dev.id,
          trailing:
              selected ? SolarIcon('check', size: 18, color: p.accent) : null,
          onTap: () => widget.store.setMediaDevice(kind, dev.id),
        ),
      );
    }

    return rows;
  }

  String _deviceNameFor(List<MediaDeviceItem> list, String id) {
    if (id.isEmpty) {
      return 'Default Device';
    }
    for (final item in list) {
      if (item.id == id && item.name.isNotEmpty) {
        return item.name;
      }
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final media = widget.store.mediaDevices;

    final hasCallOverrides =
        media.callPlaybackId.isNotEmpty || media.callCaptureId.isNotEmpty;
    final overrideStatus = hasCallOverrides
        ? 'Output: ${_deviceNameFor(media.playback, media.callPlaybackId)} · '
            'Input: ${_deviceNameFor(media.capture, media.callCaptureId)}'
        : 'Calls use the general speaker and microphone devices selected above.';

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Audio Output (Speakers)',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: _buildDeviceRows(
            kind: 'playback',
            icon: 'settings_devices',
            activeId: media.playbackId,
            devices: media.playback,
          ),
        ),
        ExteraSectionHeader(
          title: 'Audio Input (Microphone)',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: _buildDeviceRows(
            kind: 'capture',
            icon: 'mic',
            activeId: media.captureId,
            devices: media.capture,
          ),
        ),
        ExteraSectionHeader(
          title: 'Camera',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: _buildDeviceRows(
            kind: 'camera',
            icon: 'video',
            activeId: media.cameraId,
            devices: media.camera,
          ),
        ),
        ExteraSectionHeader(
          title: 'Call Overrides',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'info',
              title: 'Call Audio Routing',
              subtitle: overrideStatus,
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              'Updating your general speaker or microphone device also updates '
              'the active audio devices used in voice and video calls.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
      ],
    );
  }
}
