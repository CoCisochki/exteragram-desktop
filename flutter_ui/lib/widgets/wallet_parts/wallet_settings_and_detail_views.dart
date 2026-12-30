part of '../wallet_modal.dart';

extension _WalletModalSettingsAndDetailViews on _WalletModalState {
  Widget _buildSecurityView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final phrase = widget.store.walletRevealedPhrase;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          showDividers: config.dividerStyle == DividerStyle.line,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'two_step',
              title: 'Custody Mode',
              trailingText: state.custodyMode.isNotEmpty
                  ? state.custodyMode
                  : 'Local Vault',
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'saved',
              title: 'Cloud Backup',
              trailingText: state.backupEnabled ? 'Enabled' : 'Disabled',
            ),
          ],
        ),
        const SizedBox(height: 12),
        ExteraSectionHeader(
          title: 'Recovery Phrase',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraTextField(
          controller: _cloudPwdCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Cloud Password (if required)',
          hintText: '2FA password',
          obscureText: true,
          prefixIcon: 'privacy',
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                icon: 'eye',
                label: _actionBusy ? 'Loading...' : 'Reveal 24 Words',
                onTap: _actionBusy
                    ? null
                    : () => _dispatchAction(<String, dynamic>{
                          'action': 'reveal_phrase',
                          'cloudPassword': _cloudPwdCtrl.text,
                        }),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: state.backupEnabled
                  ? ExteraDangerButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'close',
                      label: 'Disable Backup',
                      onTap: _actionBusy
                          ? null
                          : () => _dispatchAction(<String, dynamic>{
                                'action': 'disable_backup',
                                'cloudPassword': _cloudPwdCtrl.text,
                              }),
                    )
                  : ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'saved',
                      label: 'Enable Backup',
                      onTap: _actionBusy
                          ? null
                          : () => _dispatchAction(
                                const <String, dynamic>{
                                  'action': 'enable_backup',
                                },
                              ),
                    ),
            ),
          ],
        ),
        if (phrase.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.settingsCard,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: <Widget>[
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 6,
                    mainAxisSpacing: 6,
                    childAspectRatio: 2.8,
                  ),
                  itemCount: phrase.length,
                  itemBuilder: (_, idx) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.045),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${idx + 1}. ${phrase[idx]}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          fontFamily: 'RobotoMono',
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'copy',
                  label: 'Copy 24-Word Phrase',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: phrase.join(' ')));
                    widget.store.showToast('Recovery phrase copied');
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        ExteraSectionHeader(
          title: 'Vault Passcode',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraTextField(
          controller: _curPasscodeCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Current Passcode (if set)',
          obscureText: true,
        ),
        const SizedBox(height: 8),
        ExteraTextField(
          controller: _newPasscodeCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'New Passcode',
          obscureText: true,
          onChanged: (_) => _setState(() {}),
        ),
        const SizedBox(height: 10),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'privacy',
          label: _actionBusy ? 'Updating...' : 'Change Passcode',
          onTap: _actionBusy || _newPasscodeCtrl.text.isEmpty
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'change_passcode',
                    'oldPasscode': _curPasscodeCtrl.text,
                    'newPasscode': _newPasscodeCtrl.text,
                  }),
        ),
        const SizedBox(height: 10),
        ExteraDangerButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'delete',
          label: _confirmingReset
              ? 'Confirm Reset Device Custody'
              : 'Reset Device Custody',
          onTap: _actionBusy
              ? null
              : () {
                  if (!_confirmingReset) {
                    _setState(() => _confirmingReset = true);
                    return;
                  }
                  _dispatchAction(
                    const <String, dynamic>{'action': 'reset_custody'},
                  );
                },
        ),
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
      ],
    );
  }

  Widget _buildCustomizeCardView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final items = state.collectibles;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Card Background',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          showDividers: config.dividerStyle == DividerStyle.line,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'palette',
              title: 'Default TON Card',
              trailing: SolarIcon(
                _draftCardBg.isEmpty ? 'check_circle' : 'add',
                size: 18,
                color: _draftCardBg.isEmpty ? p.accent : p.iconSecondary,
              ),
              onTap: () => _setState(() => _draftCardBg = ''),
            ),
            for (final c in items)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'gift',
                title: c.title.isNotEmpty ? c.title : 'Collectible',
                subtitle: c.collectionTitle,
                trailing: SolarIcon(
                  _draftCardBg == c.address ? 'check_circle' : 'add',
                  size: 18,
                  color:
                      _draftCardBg == c.address ? p.accent : p.iconSecondary,
                ),
                onTap: () => _setState(() => _draftCardBg = c.address),
              ),
          ],
        ),
        if (items.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          ExteraSectionHeader(
            title: 'Card Stickers (${_draftCardStickers.length} selected)',
            palette: p,
            fontFamily: fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            showDividers: config.dividerStyle == DividerStyle.line,
            children: items.map((c) {
              final checked = _draftCardStickers.contains(c.address);
              return ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'sticker',
                title: c.title.isNotEmpty ? c.title : 'Collectible',
                trailing: SolarIcon(
                  checked ? 'check_circle' : 'add',
                  size: 18,
                  color: checked ? p.accent : p.iconSecondary,
                ),
                onTap: () {
                  _setState(() {
                    if (checked) {
                      _draftCardStickers.remove(c.address);
                    } else {
                      _draftCardStickers.add(c.address);
                    }
                  });
                },
              );
            }).toList(growable: false),
          ),
        ],
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
        const SizedBox(height: 14),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'check',
          label: _actionBusy ? 'Saving Card...' : 'Save Wallet Card',
          onTap: _actionBusy
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'save_card',
                    'background': _draftCardBg,
                    'stickers': _draftCardStickers.toList(growable: false),
                  }),
        ),
      ],
    );
  }

  Widget _buildCollectibleDetailView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
  }) {
    final c = _activeCollectible;
    if (c == null) {
      return const SizedBox.shrink();
    }
    final isGiftNft =
        c.isGift || c.giftId != 0 || c.kind.toLowerCase().contains('gift');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        Center(
          child: SizedBox(
            width: 110,
            height: 110,
            child: _CollectiblePreview(
              store: widget.store,
              item: c,
              size: 104,
              animate: widget.store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.stickersPanel),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          c.title.isNotEmpty ? c.title : 'Collectible',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 16.5,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
        if (c.collectionTitle.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            c.collectionTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.5,
              fontFamily: fontFamily,
            ),
          ),
        ],
        const SizedBox(height: 12),
        ExteraSectionHeader(
          title: 'Send NFT',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraTextField(
          controller: _nftDestCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Recipient Address or .ton',
          hintText: 'UQ... or user.ton',
          prefixIcon: 'profile',
          onChanged: (_) => _setState(() {}),
        ),
        const SizedBox(height: 8),
        ExteraTextField(
          controller: _nftCommentCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Comment (optional)',
          prefixIcon: 'mini_quote',
        ),
        const SizedBox(height: 10),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'send',
          label: _actionBusy ? 'Sending NFT...' : 'Send NFT',
          onTap: _actionBusy || _nftDestCtrl.text.trim().isEmpty
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'send_nft',
                    'address': c.address,
                    'destination': _nftDestCtrl.text.trim(),
                    'comment': _nftCommentCtrl.text.trim(),
                  }),
        ),
        if (isGiftNft) ...<Widget>[
          const SizedBox(height: 14),
          ExteraSectionHeader(
            title: 'Move Gift to Telegram',
            palette: p,
            fontFamily: fontFamily,
          ),
          ExteraTextField(
            controller: _nftMaxFeeCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: 'Max Fee (TON)',
            hintText: '0.5',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 8),
          ExteraTonalButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'gift',
            label: 'Move Gift to Telegram',
            onTap: _actionBusy
                ? null
                : () {
                    final maxFeeNano =
                        _WalletModalState._parseTonToNano(_nftMaxFeeCtrl.text);
                    if (maxFeeNano == null) {
                      _setState(
                        () => _formError = 'Enter a positive max fee in TON',
                      );
                      return;
                    }
                    _dispatchAction(<String, dynamic>{
                      'action': 'move_gift_to_telegram',
                      'address': c.address,
                      'maxFeeNano': maxFeeNano,
                    });
                  },
          ),
        ],
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
      ],
    );
  }

  Widget _buildTonConnectSection(
    ExteraPalette p,
    String fontFamily,
    WalletStateInfo state,
  ) {
    final pending = state.pendingTonConnectList;
    final sessions = state.tonConnectSessions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExteraTextField(
          controller: _tcLinkCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Paste tc:// TON Connect link...',
          prefixIcon: 'link',
          trailing: GestureDetector(
            onTap: _actionBusy
                ? null
                : () {
                    final link = _tcLinkCtrl.text.trim();
                    if (link.isEmpty) {
                      return;
                    }
                    _dispatchAction(<String, dynamic>{
                      'action': 'tonconnect_connect',
                      'link': link,
                    });
                  },
            child: Opacity(
              opacity: _actionBusy ? 0.5 : 1.0,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _kActionBlue.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Connect',
                  style: TextStyle(
                    color: _kActionBlue,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (pending.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          ExteraSectionHeader(
            title: 'Pending Requests (${pending.length})',
            palette: p,
            fontFamily: fontFamily,
          ),
          for (final req in pending)
            Builder(
              builder: (_) {
                final passcodeCtrl = _tcPasscodeCtrlFor(req.id);
                return _TonConnectPendingCard(
                  req: req,
                  palette: p,
                  fontFamily: fontFamily,
                  passcodeCtrl: passcodeCtrl,
                  busy: _actionBusy,
                  onApprove: () => _dispatchAction(<String, dynamic>{
                    'action': 'tonconnect_approve',
                    'id': req.id,
                    if (passcodeCtrl.text.isNotEmpty)
                      'passcode': passcodeCtrl.text,
                  }),
                  onReject: () => _dispatchAction(<String, dynamic>{
                    'action': 'tonconnect_reject',
                    'id': req.id,
                  }),
                );
              },
            ),
        ],
        const SizedBox(height: 12),
        if (sessions.isEmpty && pending.isEmpty)
          _EmptyWalletCard(
            icon: 'link',
            title: 'No Connected Apps',
            subtitle: 'Paste a tc:// link above to connect a dApp.',
            palette: p,
            fontFamily: fontFamily,
          )
        else ...<Widget>[
          if (sessions.isNotEmpty)
            ExteraSectionHeader(
              title: 'Connected Apps (${sessions.length})',
              palette: p,
              fontFamily: fontFamily,
            ),
          Container(
            decoration: BoxDecoration(
              color: p.settingsCard,
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: <Widget>[
                for (final session in sessions)
                  _TonConnectRow(
                    session: session,
                    palette: p,
                    fontFamily: fontFamily,
                    dateLabel: _WalletModalState._formatDate12h(session.connectedAt),
                    onDisconnect: () => _dispatchAction(<String, dynamic>{
                      'action': 'tonconnect_disconnect',
                      'sessionId': session.id,
                    }),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
