part of 'story_composer_modal.dart';

extension _StoryComposerPreview on _StoryComposerModalState {
  Widget _buildPreviewBox(ExteraPalette p, ExteraConfig cfg, String fontFamily) {
    final path = _selectedPath;
    if (path == null) {
      return Center(
        child: SizedBox(
          width: 176,
          child: AspectRatio(
            aspectRatio: 9 / 16,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickMedia,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.black.withValues(alpha: 0.035),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: p.accent.withValues(alpha: 0.35),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon('photo', size: 23, color: p.accent),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Select Media',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '9:16 photo or MP4/MOV/WebM',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.4,
                          height: 1.3,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Center(
      child: SizedBox(
        width: 176,
        child: AspectRatio(
          aspectRatio: 9 / 16,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0D1117),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: p.divider.withValues(alpha: 0.45),
                width: 1.0,
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (_isVideo) ...<Widget>[
                  if (_videoThumbBytes != null)
                    Image.memory(
                      _videoThumbBytes!,
                      cacheWidth: 960,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    )
                  else
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (_extractingThumb)
                              ExteraM3Loader(
                                color: p.accent,
                                size: 30,
                                enabled: cfg.newLoadingStyle,
                              )
                            else
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.2),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: SolarIcon(
                                  'video',
                                  size: 22,
                                  color: p.accent,
                                ),
                              ),
                            const SizedBox(height: 10),
                            Text(
                              _basename(path),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.8,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_videoThumbBytes != null)
                    Center(
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: const Color(0x9906080D),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const SolarIcon(
                          'play',
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ] else
                  ColorFiltered(
                    colorFilter: ColorFilter.matrix(
                      buildPhotoColorMatrix(
                        _photoEdit?.adjustments ?? const PhotoAdjustments(),
                      ),
                    ),
                    child: Transform.scale(
                      scaleX: (_photoEdit?.flipH ?? false) ? -1.0 : 1.0,
                      scaleY: (_photoEdit?.flipV ?? false) ? -1.0 : 1.0,
                      child: RotatedBox(
                        quarterTurns: _photoEdit?.quarterTurns ?? 0,
                        child: Image.file(
                          File(path),
                          fit: BoxFit.cover,
                          cacheWidth: 352,
                          errorBuilder: (_, __, ___) => Center(
                            child: SolarIcon(
                              'photo',
                              size: 32,
                              color: p.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(9, 20, 9, 8),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: <Color>[
                          Color(0xD906080D),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _basename(path),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (_fileBytes > 0)
                          Text(
                            _isVideo
                                ? (_videoTrim != null && !_videoTrim!.isIdentity
                                    ? '${_formatBytes(_fileBytes)} · ${_videoTrim!.summaryLabel}'
                                    : 'Video · ${_formatBytes(_fileBytes)}')
                                : (_photoEdit != null && !_photoEdit!.isIdentity
                                    ? '${_formatBytes(_fileBytes)} · ${_photoEdit!.summaryLabel}'
                                    : _formatBytes(_fileBytes)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 10.4,
                              fontFamily: fontFamily,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  right: 8,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      GestureDetector(
                        onTap: _submitting
                            ? null
                            : (_isVideo ? _openVideoTrim : _openPhotoEditor),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: (_isVideo
                                      ? (_videoTrim != null &&
                                          !_videoTrim!.isIdentity)
                                      : (_photoEdit != null &&
                                          !_photoEdit!.isIdentity))
                                  ? p.accent
                                  : const Color(0xB3080B10),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                SolarIcon(
                                  _isVideo ? 'video' : 'palette',
                                  size: 12,
                                  color: (_isVideo
                                          ? (_videoTrim != null &&
                                              !_videoTrim!.isIdentity)
                                          : (_photoEdit != null &&
                                              !_photoEdit!.isIdentity))
                                      ? p.onAccent
                                      : Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _isVideo ? 'Trim' : 'Edit',
                                  style: TextStyle(
                                    color: (_isVideo
                                            ? (_videoTrim != null &&
                                                !_videoTrim!.isIdentity)
                                            : (_photoEdit != null &&
                                                !_photoEdit!.isIdentity))
                                        ? p.onAccent
                                        : Colors.white,
                                    fontSize: 11.0,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _submitting ? null : _pickMedia,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xB3080B10),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const SolarIcon(
                                  'edit',
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Change',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.0,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
