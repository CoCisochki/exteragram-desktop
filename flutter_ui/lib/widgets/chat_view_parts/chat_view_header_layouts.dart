part of '../chat_view.dart';

extension _ChatHeaderChromeLayouts on _ChatHeaderChrome {
  Widget _buildActionIcons({required bool roundButtons}) {
    final p = palette;
    final isSaved = _isSavedPeer(peerInfo);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (isSaved && onToggleSavedSublists != null) ...<Widget>[
          _HeaderIconButton(
            tooltip: savedSublistsOpen ? 'View as Messages' : 'View as Chats',
            icon: 'contacts',
            active: savedSublistsOpen,
            round: roundButtons,
            palette: p,
            onTap: onToggleSavedSublists!,
          ),
          const SizedBox(width: 2),
        ],
        _HeaderIconButton(
          tooltip: 'Search messages',
          icon: 'search',
          active: store.inChatSearchOpen,
          round: roundButtons,
          palette: p,
          onTap: store.toggleInChatSearch,
        ),
        const SizedBox(width: 2),
        _HeaderIconButton(
          tooltip: 'Chat info',
          icon: 'sidebar',
          active: store.infoPanelOpen,
          round: roundButtons,
          palette: p,
          onTap: store.toggleInfoPanel,
        ),
        const SizedBox(width: 2),
        Builder(
          builder: (btnCtx) => _HeaderIconButton(
            tooltip: 'More options',
            icon: 'more',
            active: false,
            round: roundButtons,
            palette: p,
            onTap: () => _openHeaderMenu(btnCtx),
          ),
        ),
        if (_showCaptionControls) ...<Widget>[
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            color: p.divider.withValues(alpha: p.isDark ? 0.5 : 0.8),
          ),
          WindowCaptionControls(
            bridge: store.bridge,
            palette: p,
            visible: true,
            isMaximized: store.isWindowMaximized,
          ),
        ],
      ],
    );
  }

  Widget _buildFloatingPillsHeader(BuildContext context) {
    final p = palette;
    final info = peerInfo;
    final hasPin = pinnedMessage != null;
    final showBack =
        store.activeTopicRootId != 0 || store.activeSavedSublistPeerId != 0;
    final fadeHeight = 100.0 +
        (hasPin ? 56.0 : 0.0) +
        (translationBar != null ? 42.0 : 0.0) +
        (store.inChatSearchOpen ? 50.0 : 0.0);

    return Stack(
      children: <Widget>[
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: GlassProgressiveFade(
            palette: p,
            height: fadeHeight,
            isBottom: false,
            surfaceStyle: config.glassSurfaceStyle,
          ),
        ),
        Positioned.fill(
          child: WindowDragArea(
            bridge: store.bridge,
            child: const SizedBox.expand(),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: info == null
                        ? const SizedBox(height: ExteraTokens.floatingPillHeight)
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: GlassSurface(
                              palette: p,
                              baseColor: p.headerBg,
                              surfaceStyle: config.glassSurfaceStyle,
                              outlineStyle: config.glassOutlineStyle,
                              borderRadius: BorderRadius.circular(23),
                              height: ExteraTokens.floatingPillHeight,
                              skipBackdropBlur: true,
                              padding: EdgeInsets.only(
                                left: showBack
                                    ? 4
                                    : ((config.showChatHeaderAvatar &&
                                            !(info.isForum &&
                                                store.activeTopicRootId > 0))
                                        ? 7
                                        : 16),
                                right: 16,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (showBack) ...<Widget>[
                                    _HeaderIconButton(
                                      tooltip: 'Back',
                                      icon: 'back',
                                      active: false,
                                      round: true,
                                      palette: p,
                                      onTap: () {
                                        if (store.activeSavedSublistPeerId !=
                                            0) {
                                          store.clearSavedSublistFilter();
                                          store.openSavedMessages();
                                        } else {
                                          store.navigateBack();
                                        }
                                      },
                                    ),
                                    const SizedBox(width: 2),
                                  ],
                                  Flexible(
                                    child: _buildPeerIdentity(
                                      context,
                                      info: info,
                                      avatarSize: 32,
                                      compact: false,
                                      onTapAvatar: () => _onHeaderIdentityTap(
                                        context,
                                        info.peerId,
                                      ),
                                      onTapTitle: () => _onHeaderIdentityTap(
                                        context,
                                        info.peerId,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  GlassSurface(
                    palette: p,
                    baseColor: p.headerBg,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: config.glassOutlineStyle,
                    borderRadius: BorderRadius.circular(23),
                    height: ExteraTokens.floatingPillHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    skipBackdropBlur: true,
                    child: _buildActionIcons(roundButtons: true),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.smoothDuration,
              ),
              curve: ExteraSprings.smooth,
              alignment: Alignment.topCenter,
              child: ClipRect(
                child: AnimatedSwitcher(
                  duration: ExteraMotion.duration(
                    context,
                    ExteraSprings.smoothDuration,
                  ),
                  reverseDuration: ExteraMotion.duration(
                    context,
                    ExteraSprings.dismissDuration,
                  ),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, animation) {
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, -0.15),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: pinnedMessage != null
                      ? Padding(
                          key: const ValueKey<String>('pinned_floating'),
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: _PinnedMessageBar(
                            store: store,
                            palette: p,
                            config: config,
                            message: pinnedMessage!,
                            activeIndex: pinnedIndex,
                            totalCount: pinnedTotal,
                            thumbBytes: pinnedThumb,
                            floating: true,
                            borderless: false,
                            skipBackdropBlur: true,
                            onTap: onTapPinned,
                            onOpenSheet: onOpenPinnedSheet,
                          ),
                        )
                      : const SizedBox(
                          key: ValueKey<String>('pinned_floating_empty'),
                          width: double.infinity,
                          height: 0,
                        ),
                ),
              ),
            ),
            if (translationBar != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: translationBar!,
              ),
            if (store.inChatSearchOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: _InChatSearchBar(
                  palette: p,
                  config: config,
                  controller: searchController,
                  focusNode: searchFocus,
                  matchCount: matchCount,
                  serverOnlyCount: serverOnlyCount,
                  activeMatchIndex: activeMatchIndex,
                  jumpListOpen: jumpListOpen,
                  floating: true,
                  borderless: false,
                  skipBackdropBlur: true,
                  onToggleJumpList: onToggleJumpList,
                  onChanged: onSearchChanged,
                  onClear: onClearSearch,
                  onPrevious: onSearchPrevious,
                  onNext: onSearchNext,
                  onClose: store.toggleInChatSearch,
                  fromName: searchFromName,
                  dateLabel: searchDateLabel,
                  onPickSender: onPickSearchSender,
                  onClearSender: onClearSearchSender,
                  onPickDate: onPickSearchDate,
                  onClearDate: onClearSearchDate,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildM3MinimalHeader(BuildContext context) {
    final p = palette;
    final info = peerInfo;
    final hasPin = pinnedMessage != null;
    final showBack =
        store.activeTopicRootId != 0 || store.activeSavedSublistPeerId != 0;
    final fadeHeight = 100.0 +
        (hasPin ? 56.0 : 0.0) +
        (translationBar != null ? 42.0 : 0.0) +
        (store.inChatSearchOpen ? 50.0 : 0.0);

    return Stack(
      children: <Widget>[
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: GlassProgressiveFade(
            palette: p,
            height: fadeHeight,
            isBottom: false,
            surfaceStyle: config.glassSurfaceStyle,
          ),
        ),
        Positioned.fill(
          child: WindowDragArea(
            bridge: store.bridge,
            child: const SizedBox.expand(),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: info == null
                        ? const SizedBox(height: 44)
                        : Center(
                            child: GlassSurface(
                              palette: p,
                              baseColor: p.headerBg,
                              surfaceStyle: config.glassSurfaceStyle,
                              outlineStyle: GlassOutlineStyle.hidden,
                              shadows: const <BoxShadow>[],
                              borderRadius: BorderRadius.circular(22),
                              height: 44,
                              skipBackdropBlur: true,
                              padding: EdgeInsets.only(
                                left: showBack
                                    ? 4
                                    : ((config.showChatHeaderAvatar &&
                                            !(info.isForum &&
                                                store.activeTopicRootId > 0))
                                        ? 7
                                        : 16),
                                right: 16,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (showBack) ...<Widget>[
                                    _HeaderIconButton(
                                      tooltip: 'Back',
                                      icon: 'back',
                                      active: false,
                                      round: true,
                                      palette: p,
                                      onTap: () {
                                        if (store.activeSavedSublistPeerId !=
                                            0) {
                                          store.clearSavedSublistFilter();
                                          store.openSavedMessages();
                                        } else {
                                          store.navigateBack();
                                        }
                                      },
                                    ),
                                    const SizedBox(width: 2),
                                  ],
                                  Flexible(
                                    child: _buildPeerIdentity(
                                      context,
                                      info: info,
                                      avatarSize: 30,
                                      compact: true,
                                      onTapAvatar: () => _onHeaderIdentityTap(
                                        context,
                                        info.peerId,
                                      ),
                                      onTapTitle: () => _onHeaderIdentityTap(
                                        context,
                                        info.peerId,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  GlassSurface(
                    palette: p,
                    baseColor: p.headerBg,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: GlassOutlineStyle.hidden,
                    shadows: const <BoxShadow>[],
                    borderRadius: BorderRadius.circular(22),
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    skipBackdropBlur: true,
                    child: _buildActionIcons(roundButtons: true),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.smoothDuration,
              ),
              curve: ExteraSprings.smooth,
              alignment: Alignment.topCenter,
              child: ClipRect(
                child: AnimatedSwitcher(
                  duration: ExteraMotion.duration(
                    context,
                    ExteraSprings.smoothDuration,
                  ),
                  reverseDuration: ExteraMotion.duration(
                    context,
                    ExteraSprings.dismissDuration,
                  ),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, animation) {
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, -0.15),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: pinnedMessage != null
                      ? Padding(
                          key: const ValueKey<String>('pinned_m3'),
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: _PinnedMessageBar(
                            store: store,
                            palette: p,
                            config: config,
                            message: pinnedMessage!,
                            activeIndex: pinnedIndex,
                            totalCount: pinnedTotal,
                            thumbBytes: pinnedThumb,
                            floating: true,
                            borderless: true,
                            skipBackdropBlur: true,
                            onTap: onTapPinned,
                            onOpenSheet: onOpenPinnedSheet,
                          ),
                        )
                      : const SizedBox(
                          key: ValueKey<String>('pinned_m3_empty'),
                          width: double.infinity,
                          height: 0,
                        ),
                ),
              ),
            ),
            if (translationBar != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: translationBar!,
              ),
            if (store.inChatSearchOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: _InChatSearchBar(
                  palette: p,
                  config: config,
                  controller: searchController,
                  focusNode: searchFocus,
                  matchCount: matchCount,
                  serverOnlyCount: serverOnlyCount,
                  activeMatchIndex: activeMatchIndex,
                  jumpListOpen: jumpListOpen,
                  floating: true,
                  borderless: true,
                  skipBackdropBlur: true,
                  onToggleJumpList: onToggleJumpList,
                  onChanged: onSearchChanged,
                  onClear: onClearSearch,
                  onPrevious: onSearchPrevious,
                  onNext: onSearchNext,
                  onClose: store.toggleInChatSearch,
                  fromName: searchFromName,
                  dateLabel: searchDateLabel,
                  onPickSender: onPickSearchSender,
                  onClearSender: onClearSearchSender,
                  onPickDate: onPickSearchDate,
                  onClearDate: onClearSearchDate,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildClassicBarHeader(BuildContext context) {
    final p = palette;
    final info = peerInfo;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final showBack =
        store.activeTopicRootId != 0 || store.activeSavedSublistPeerId != 0;

    final rowContent = WindowDragArea(
      bridge: store.bridge,
      child: Padding(
        padding: EdgeInsets.only(
          left: showBack ? 8 : 17,
          right: 12,
        ),
        child: Row(
          children: <Widget>[
            if (showBack) ...<Widget>[
              _HeaderIconButton(
                tooltip: 'Back',
                icon: 'back',
                active: false,
                round: false,
                palette: p,
                onTap: () {
                  if (store.activeSavedSublistPeerId != 0) {
                    store.clearSavedSublistFilter();
                    store.openSavedMessages();
                  } else {
                    store.navigateBack();
                  }
                },
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: info == null
                  ? const SizedBox.expand()
                  : Row(
                      children: <Widget>[
                        if (config.showChatHeaderAvatar &&
                            !(info.isForum &&
                                store.activeTopicRootId > 0)) ...<Widget>[
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _onHeaderIdentityTap(
                                context,
                                info.peerId,
                              ),
                              child: _buildHeaderAvatar(info, 36),
                            ),
                          ),
                          const SizedBox(width: 11),
                        ],
                        Expanded(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _onHeaderIdentityTap(
                                context,
                                info.peerId,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: config.centerTitle
                                    ? CrossAxisAlignment.center
                                    : CrossAxisAlignment.start,
                                children: <Widget>[
                                  _buildHeaderTitleRow(
                                    context,
                                    info,
                                    TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                    isMuted,
                                    centerRow: config.centerTitle,
                                  ),
                                  ValueListenableBuilder<String>(
                                    valueListenable:
                                        store.typingNotifier(info.peerId),
                                    builder: (context, _, __) {
                                      return ValueListenableBuilder<
                                          ({bool isOnline, String onlineText})>(
                                        valueListenable:
                                            store.onlineNotifier(info.peerId),
                                        builder: (context, _, __) {
                                          final sub = _resolveSubtitle(info);
                                          if (sub.text.isEmpty) {
                                            return const SizedBox.shrink();
                                          }
                                          return Padding(
                                            padding:
                                                const EdgeInsets.only(top: 1),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                if (sub.isTyping) ...<Widget>[
                                                  ExteraTypingDots(
                                                    color: p.accent,
                                                    size: 3.6,
                                                    spacing: 2.2,
                                                  ),
                                                  const SizedBox(width: 5),
                                                ],
                                                Flexible(
                                                  child: Text(
                                                    sub.text,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: sub.isAccent
                                                          ? p.accent
                                                          : p.textSecondary,
                                                      fontSize: 12,
                                                      fontFamily: fontFamily,
                                                      fontFamilyFallback:
                                                          ExteraTypography
                                                              .fallbackChain,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            _buildActionIcons(roundButtons: false),
          ],
        ),
      ),
    );

    final isSolid = config.headerBlurStyle == HeaderBlurStyle.solid ||
        config.glassSurfaceStyle == GlassSurfaceStyle.solid;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        isSolid
            ? Container(
                height: ExteraTokens.topBarHeight,
                decoration: BoxDecoration(
                  color: p.headerBg,
                  border: config.dividerStyle == DividerStyle.line
                      ? Border(
                          bottom: BorderSide(color: p.divider, width: 1.0),
                        )
                      : null,
                ),
                child: rowContent,
              )
            : ProgressiveBlurBar(
                palette: p,
                height: ExteraTokens.topBarHeight,
                style: config.headerBlurStyle,
                outlineStyle: GlassOutlineStyle.hidden,
                dividerStyle: config.dividerStyle,
                child: rowContent,
              ),
        AnimatedSize(
          duration: ExteraMotion.duration(
            context,
            ExteraSprings.smoothDuration,
          ),
          curve: ExteraSprings.smooth,
          alignment: Alignment.topCenter,
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.smoothDuration,
              ),
              reverseDuration: ExteraMotion.duration(
                context,
                ExteraSprings.dismissDuration,
              ),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeOutCubic,
              transitionBuilder: (child, animation) {
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, -0.15),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: pinnedMessage != null
                  ? _PinnedMessageBar(
                      key: const ValueKey<String>('pinned_classic'),
                      store: store,
                      palette: p,
                      config: config,
                      message: pinnedMessage!,
                      activeIndex: pinnedIndex,
                      totalCount: pinnedTotal,
                      thumbBytes: pinnedThumb,
                      floating: false,
                      borderless: false,
                      onTap: onTapPinned,
                      onOpenSheet: onOpenPinnedSheet,
                    )
                  : const SizedBox(
                      key: ValueKey<String>('pinned_classic_empty'),
                      width: double.infinity,
                      height: 0,
                    ),
            ),
          ),
        ),
        if (translationBar != null) translationBar!,
        if (store.inChatSearchOpen)
          _InChatSearchBar(
            palette: p,
            config: config,
            controller: searchController,
            focusNode: searchFocus,
            matchCount: matchCount,
            serverOnlyCount: serverOnlyCount,
            activeMatchIndex: activeMatchIndex,
            jumpListOpen: jumpListOpen,
            floating: false,
            borderless: false,
            onToggleJumpList: onToggleJumpList,
            onChanged: onSearchChanged,
            onClear: onClearSearch,
            onPrevious: onSearchPrevious,
            onNext: onSearchNext,
            onClose: store.toggleInChatSearch,
            fromName: searchFromName,
            dateLabel: searchDateLabel,
            onPickSender: onPickSearchSender,
            onClearSender: onClearSearchSender,
            onPickDate: onPickSearchDate,
            onClearDate: onClearSearchDate,
          ),
      ],
    );
  }
}
