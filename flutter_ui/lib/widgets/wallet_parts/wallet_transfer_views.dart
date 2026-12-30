part of '../wallet_modal.dart';

extension _WalletModalTransferViews on _WalletModalState {
  // ---------------------------------------------------------------------------
  // 4. Send, Buy, Staking, Security, Customize Card, Collectible Detail
  // ---------------------------------------------------------------------------

  Widget _buildSendView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final feeEst = widget.store.walletFeeEstimate;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: <Widget>[
              Text(
                'Available:',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.8,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${_WalletModalState._formatTon(state.balanceNano, maxDecimals: 6)} TON',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              if (state.balanceNano > 0) ...<Widget>[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    final reserve =
                        (feeEst != null && feeEst.ok && feeEst.feeNano > 0)
                            ? feeEst.feeNano
                            : 0;
                    final maxSend = state.balanceNano - reserve;
                    if (maxSend <= 0) {
                      _setState(
                        () => _formError =
                            'Insufficient balance to cover the estimated fee',
                      );
                      return;
                    }
                    _setState(() => _formError = '');
                    _amountCtrl.text = _WalletModalState._formatTon(
                      maxSend,
                      maxDecimals: 9,
                    );
                  },
                  child: Text(
                    'Max',
                    style: TextStyle(
                      color: _kActionBlue,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        ExteraTextField(
          controller: _destCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Recipient',
          hintText: 'TON address or .ton domain',
          prefixIcon: 'profile',
          autofocus: true,
        ),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _amountCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Amount (TON)',
          hintText: '0.0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefixIcon: 'filter_money',
        ),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _commentCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Comment (optional)',
          hintText: 'Public memo or tag',
          prefixIcon: 'mini_quote',
        ),
        const SizedBox(height: 12),
        if (feeEst != null && feeEst.ok)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _kActionBlue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                const SolarIcon('info', size: 15, color: _kActionBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Estimated fee: ~${_WalletModalState._formatTon(feeEst.feeNano, maxDecimals: 6)} TON',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _kActionBlue,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_formError.isNotEmpty) ...<Widget>[
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: <Widget>[
            Expanded(
              child: ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: _estimatingFee ? 'Estimating...' : 'Estimate Fee',
                onTap: _estimatingFee || _sending ? null : _estimateFee,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                icon: _sending ? null : 'send',
                label: _sending ? 'Sending...' : 'Send TON',
                onTap: _sending ? null : _submitSend,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBuyTonView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final url = widget.store.walletOnrampUrl;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'qr',
              title: 'Receive TON via QR Code',
              subtitle: 'Show your wallet QR & copy friendly address',
              onTap: () => _openReceiveQr(state),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Or select your payment currency to generate a verified TON on-ramp link.',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.8,
            height: 1.4,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 12),
        ExteraPillSelector<String>(
          palette: p,
          fontFamily: fontFamily,
          value: _onrampCurrency,
          options: const <({String value, String label})>[
            (value: 'USD', label: 'USD'),
            (value: 'EUR', label: 'EUR'),
            (value: 'RUB', label: 'RUB'),
          ],
          onChanged: (code) {
            _setState(() => _onrampCurrency = code);
            _dispatchAction(<String, dynamic>{
              'action': 'request_onramp',
              'currency': code,
            });
          },
        ),
        const SizedBox(height: 14),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'filter_money',
          label: _actionBusy ? 'Requesting Link...' : 'Refresh On-Ramp Link',
          onTap: _actionBusy
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'request_onramp',
                    'currency': _onrampCurrency,
                  }),
        ),
        if (url.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'external',
                title: 'Checkout Link Ready',
                subtitle: url,
                onTap: () => openExternalUrl(url),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'copy',
                  label: 'Copy URL',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: url));
                    widget.store.showToast('On-ramp URL copied');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'external',
                  label: 'Open Browser',
                  onTap: () => openExternalUrl(url),
                ),
              ),
            ],
          ),
        ],
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
      ],
    );
  }

  Widget _buildStakingView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
  }) {
    final staking = widget.store.walletStakingInfo;
    if (staking == null) {
      if (_stakingFailed || !_stakingLoading) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SolarIcon('info', size: 32, color: p.danger),
                const SizedBox(height: 12),
                Text(
                  _stakingError.isNotEmpty
                      ? _stakingError
                      : 'Failed to load staking info',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.5,
                    height: 1.35,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 16),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Retry',
                  height: 40,
                  onTap: _requestStaking,
                ),
              ],
            ),
          ),
        );
      }
      return Center(
        child: ExteraM3Loader(
          color: _kActionBlue,
          size: 30,
          enabled: config.newLoadingStyle,
        ),
      );
    }
    final maxNano =
        _stakingDeposit ? staking.availableNano : staking.stakedNano;
    final aprPct = staking.apr <= 1.0 ? staking.apr * 100.0 : staking.apr;
    final aprText =
        '${aprPct.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%';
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
              title: 'Estimated APR',
              trailingText: aprText,
              minHeight: 42,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Staked',
              trailingText: '${_WalletModalState._formatTon(staking.stakedNano)} TON',
              minHeight: 42,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Available',
              trailingText: '${_WalletModalState._formatTon(staking.availableNano)} TON',
              minHeight: 42,
            ),
            if (staking.pendingNano > 0)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: 'Pending',
                trailingText: '${_WalletModalState._formatTon(staking.pendingNano)} TON',
                minHeight: 42,
              ),
            if (staking.yearlyNano > 0)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: 'Est. Yearly Reward',
                trailingText: '${_WalletModalState._formatTon(staking.yearlyNano)} TON',
                minHeight: 42,
              ),
          ],
        ),
        const SizedBox(height: 12),
        ExteraPillSelector<bool>(
          palette: p,
          fontFamily: fontFamily,
          value: _stakingDeposit,
          options: const <({bool value, String label})>[
            (value: true, label: 'Stake'),
            (value: false, label: 'Unstake'),
          ],
          onChanged: (v) => _setState(() {
            _stakingDeposit = v;
            _stakingAll = false;
            _stakeAmountCtrl.clear();
          }),
        ),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _stakeAmountCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: _stakingDeposit
              ? 'Amount to Stake (TON)'
              : 'Amount to Unstake (TON)',
          hintText: '0.0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) {
            if (_stakingAll) {
              _setState(() => _stakingAll = false);
            }
          },
          trailing: maxNano > 0
              ? GestureDetector(
                  onTap: () => _setState(() {
                    _stakingAll = true;
                    _stakeAmountCtrl.text =
                        _WalletModalState._formatTon(maxNano, maxDecimals: 9);
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _kActionBlue.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Max',
                      style: TextStyle(
                        color: _kActionBlue,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                )
              : null,
        ),
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
        const SizedBox(height: 12),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'filter_money',
          label: _actionBusy
              ? 'Submitting...'
              : (_stakingDeposit ? 'Stake TON' : 'Unstake TON'),
          onTap: _actionBusy ||
                  (_stakingDeposit &&
                      (staking.halted || staking.depositsClosed))
              ? null
              : () {
                  if (_stakingAll) {
                    if (maxNano <= 0) {
                      _setState(() => _formError = 'Insufficient balance');
                      return;
                    }
                    _dispatchAction(<String, dynamic>{
                      'action': _stakingDeposit ? 'stake' : 'unstake',
                      'amountNano': maxNano,
                      'all': true,
                    });
                    return;
                  }
                  final nano =
                      _WalletModalState._parseTonToNano(_stakeAmountCtrl.text);
                  if (nano == null || nano <= 0) {
                    _setState(() => _formError = 'Enter a valid TON amount');
                    return;
                  }
                  if (nano > maxNano) {
                    _setState(
                      () => _formError = 'Amount exceeds available balance',
                    );
                    return;
                  }
                  _dispatchAction(<String, dynamic>{
                    'action': _stakingDeposit ? 'stake' : 'unstake',
                    'amountNano': nano,
                    'all': false,
                  });
                },
        ),
      ],
    );
  }
}
