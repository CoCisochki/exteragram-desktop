part of '../wallet_modal.dart';

extension _WalletModalActions on _WalletModalState {
  void _requestStaking({bool notify = true}) {
    _stakingTimeoutTimer?.cancel();
    final reqSeq = ++_stakingReqSeq;
    _stakingStartActionSeq =
        (widget.store.walletActionResultNotifier.value?['seq'] as num?)
                ?.toInt() ??
            0;
    void begin() {
      _stakingLoading = true;
      _stakingFailed = false;
      _stakingError = '';
    }

    if (notify) {
      _setState(begin);
    } else {
      begin();
    }
    widget.store.walletAction(const <String, dynamic>{'action': 'load_staking'});
    _stakingTimeoutTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && reqSeq == _stakingReqSeq && _stakingLoading) {
        _setState(() {
          _stakingLoading = false;
          _stakingFailed = true;
          _stakingError = 'Timed out loading staking info';
        });
      }
    });
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    _pruneTcPasscodeCtrls(
      widget.store.walletState.pendingTonConnectList.map((r) => r.id),
    );
    final curBal = widget.store.walletState.balanceNano;
    if (_lastKnownBalanceNano == null) {
      _lastKnownBalanceNano = curBal;
    } else if (curBal != _lastKnownBalanceNano) {
      _lastKnownBalanceNano = curBal;
      _setState(() => _balancePulseTick++);
    }
    if (widget.store.walletStakingInfo != null &&
        (_stakingLoading || _stakingFailed)) {
      _stakingTimeoutTimer?.cancel();
      _setState(() {
        _stakingLoading = false;
        _stakingFailed = false;
        _stakingError = '';
      });
    }
    final fee = widget.store.walletFeeEstimate;
    if (fee != null && fee.seq > _lastSeenFeeSeq) {
      _lastSeenFeeSeq = fee.seq;
      if (_estimatingFee) {
        _setState(() {
          _estimatingFee = false;
          if (!fee.ok && fee.error.isNotEmpty) {
            _formError = fee.error;
          }
        });
      }
    }
    final send = widget.store.walletSendResult;
    if (send != null && send.seq > _lastSeenSendSeq) {
      _lastSeenSendSeq = send.seq;
      if (_sending) {
        _setState(() {
          _sending = false;
          if (send.ok) {
            _formError = '';
            _navForward = false;
            _subView = _WalletSubView.none;
            _balancePulseTick++;
            _destCtrl.clear();
            _amountCtrl.clear();
            _commentCtrl.clear();
          } else if (send.error.isNotEmpty) {
            _formError = send.error;
          }
        });
      }
    }
  }

  void _onWalletActionResult() {
    final res = widget.store.walletActionResultNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastActionSeq) {
      return;
    }
    _lastActionSeq = seq;
    _actionTimeoutTimer?.cancel();
    final ok = res['ok'] as bool? ?? false;
    final err = res['error'] as String? ?? '';
    final action = res['action'] as String? ?? '';
    var reloadStaking = false;
    _setState(() {
      _actionBusy = false;
      if (ok) {
        _formError = '';
        _confirmingReset = false;
        if (action == 'unlock_vault') {
          _unlockPasscodeCtrl.clear();
        } else if (action == 'change_passcode') {
          _curPasscodeCtrl.clear();
          _newPasscodeCtrl.clear();
          widget.store.showToast('Passcode updated');
        } else if (action == 'save_card') {
          _navForward = false;
          _subView = _WalletSubView.none;
          widget.store.showToast('Wallet card updated');
        } else if (action == 'send_nft' || action == 'move_gift_to_telegram') {
          _navForward = false;
          _subView = _WalletSubView.none;
          _balancePulseTick++;
          _activeCollectible = null;
          _nftDestCtrl.clear();
          _nftCommentCtrl.clear();
        } else if (action == 'tonconnect_connect') {
          _tcLinkCtrl.clear();
        } else if (action == 'refresh') {
          _balancePulseTick++;
        } else if (action == 'stake' || action == 'unstake') {
          _balancePulseTick++;
          _stakeAmountCtrl.clear();
          _stakingAll = false;
          reloadStaking = true;
        } else if (action == 'load_staking' && seq > _stakingStartActionSeq) {
          _stakingTimeoutTimer?.cancel();
          _stakingLoading = false;
          _stakingFailed = false;
          _stakingError = '';
        }
      } else if (action == 'load_staking') {
        if (seq > _stakingStartActionSeq) {
          _stakingTimeoutTimer?.cancel();
          _stakingLoading = false;
          _stakingFailed = true;
          _stakingError =
              err.isNotEmpty ? err : 'Failed to load staking info';
        }
      } else if (err.isNotEmpty) {
        _formError = err;
      }
    });
    if (reloadStaking) {
      _requestStaking();
    }
  }

  void _dispatchAction(Map<String, dynamic> payload) {
    _actionTimeoutTimer?.cancel();
    _setState(() {
      _actionBusy = true;
      _formError = '';
    });
    widget.store.walletAction(payload);
    _actionTimeoutTimer = Timer(const Duration(seconds: 15), () {
      if (mounted && _actionBusy) {
        _setState(() {
          _actionBusy = false;
          _formError = 'Request timed out. Please try again.';
        });
      }
    });
  }

  String _resolveSelfCardName() {
    final s = widget.store.session;
    final joined = '${s.selfFirstName} ${s.selfLastName}'.trim();
    final raw = s.selfName.trim().isNotEmpty
        ? s.selfName.trim()
        : (joined.isNotEmpty ? joined : s.selfUsername.trim());
    if (raw.isEmpty) {
      return 'TON WALLET';
    }
    return raw.toUpperCase();
  }

  DialogItem? _findPeerByName(String name) {
    final target = name.trim().toLowerCase();
    if (target.isEmpty) {
      return null;
    }
    for (final d in widget.store.dialogs) {
      if (d.peerId != 0 && d.title.trim().toLowerCase() == target) {
        return d;
      }
    }
    return null;
  }

  void _copyAddress(String address) {
    if (address.isEmpty) {
      return;
    }
    Clipboard.setData(ClipboardData(text: address));
    widget.store.showToast('TON address copied');
  }

  void _openReceiveQr(WalletStateInfo state) {
    final rawAddr =
        state.addressFriendly.isNotEmpty ? state.addressFriendly : state.address;
    final addr = _WalletModalState._toFriendlyTonAddress(rawAddr);
    if (addr.isEmpty) {
      return;
    }
    showProfileQrModal(
      context,
      widget.store,
      title: 'Receive TON',
      url: addr,
      subtitle: _WalletModalState._shortAddress(addr),
      peerId: widget.store.session.selfId,
      colorIndex: widget.store.session.selfColorIndex,
      isTonAddress: true,
    );
  }

  void _estimateFee() {
    if (_estimatingFee || _sending) {
      return;
    }
    final dest = _destCtrl.text.trim();
    if (dest.isEmpty) {
      _setState(() => _formError = 'Enter a recipient TON address or domain');
      return;
    }
    final nano = _WalletModalState._parseTonToNano(_amountCtrl.text);
    if (nano == null || nano <= 0) {
      _setState(() => _formError = 'Enter a valid TON amount');
      return;
    }
    if (nano > widget.store.walletState.balanceNano) {
      _setState(() => _formError = 'Amount exceeds available balance');
      return;
    }
    _setState(() {
      _formError = '';
      _estimatingFee = true;
    });
    widget.store.walletEstimateFee(
      dest,
      nano,
      comment: _commentCtrl.text.trim(),
    );
  }

  void _submitSend() {
    if (_sending || _estimatingFee) {
      return;
    }
    final dest = _destCtrl.text.trim();
    if (dest.isEmpty) {
      _setState(() => _formError = 'Enter a recipient TON address or domain');
      return;
    }
    final nano = _WalletModalState._parseTonToNano(_amountCtrl.text);
    if (nano == null || nano <= 0) {
      _setState(() => _formError = 'Enter a valid TON amount');
      return;
    }
    if (nano > widget.store.walletState.balanceNano) {
      _setState(() => _formError = 'Amount exceeds available balance');
      return;
    }
    _setState(() {
      _formError = '';
      _sending = true;
    });
    widget.store.walletSend(
      dest,
      nano,
      comment: _commentCtrl.text.trim(),
    );
  }

  void _addSeedWord(String raw) {
    final parts = raw
        .trim()
        .toLowerCase()
        .split(RegExp(r'[\s,;]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return;
    }
    _setState(() {
      for (final w in parts) {
        if (_seedWords.length < 24) {
          _seedWords.add(w);
        }
      }
      _seedWordCtrl.clear();
    });
  }

  void _openCustomizeCard(WalletStateInfo state) {
    final card = state.ownCard;
    _setState(() {
      _menuOpen = false;
      _draftCardBg = card?.backgroundAddress ?? '';
      _draftCardStickers
        ..clear()
        ..addAll(card?.stickerAddresses ?? const <String>[]);
      _formError = '';
      _navForward = true;
      _subView = _WalletSubView.customizeCard;
    });
  }

  void _setSubView(_WalletSubView next) {
    if (_subView == next) {
      return;
    }
    _cloudPwdCtrl.clear();
    _navForward = next != _WalletSubView.none;
    _setState(() {
      _subView = next;
      _formError = '';
      _confirmingReset = false;
    });
  }

  void _showTransactionDetailsModal(
    WalletTransferItem tx, {
    required DialogItem? matchedPeer,
    required String friendlyCounterparty,
    required String amountText,
    required String dateLabel,
  }) {
    final hasHash = tx.hash.trim().isNotEmpty;
    final statusLabel = tx.failed
        ? 'Failed'
        : (tx.pending ? 'Pending' : 'Completed');
    final explorerUrl = hasHash
        ? 'https://tonviewer.com/transaction/${tx.hash.trim()}'
        : (friendlyCounterparty.isNotEmpty
            ? 'https://tonviewer.com/$friendlyCounterparty'
            : '');
    final counterpartyLabel = tx.counterpartyName.trim().isNotEmpty
        ? tx.counterpartyName.trim()
        : (friendlyCounterparty.isNotEmpty
            ? friendlyCounterparty
            : (tx.incoming ? 'Unknown sender' : 'Unknown recipient'));
    final cleanComment = tx.comment.trim();

    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close transaction details',
      barrierColor: Colors.black.withValues(alpha: 0.56),
      builder: (dialogCtx) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final statusColor = tx.failed
            ? p.danger
            : (tx.pending ? const Color(0xFFF5A623) : _kIncomeGreen);
        final amountColor = tx.failed
            ? p.danger
            : (tx.incoming ? _kIncomeGreen : p.textPrimary);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Transaction Details',
          fontFamily: fontFamily,
          width: 420,
          maxHeight: 620,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  showDividers: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  children: <Widget>[
                    Center(
                      child: matchedPeer != null
                          ? PeerAvatar(
                              size: 52,
                              colorIndex: matchedPeer.colorIndex,
                              initials: matchedPeer.initials,
                              store: widget.store,
                              peerId: matchedPeer.peerId,
                              hasAvatar: matchedPeer.hasAvatar,
                              avatarCorners: 26.0,
                            )
                          : Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: tx.failed ? p.danger : _kRowIconBlue,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: CustomPaint(
                                size: const Size(52, 52),
                                painter: _TransferDirectionPainter(
                                  incoming: tx.incoming,
                                  accentColor:
                                      tx.failed ? p.danger : _kRowIconBlue,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          amountText,
                          style: TextStyle(
                            color: amountColor,
                            fontSize: 24.0,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(width: 7),
                        const _TonDiamondIcon(
                          size: 19,
                          color: Color(0xFF2395F7),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  dividerIndent: 16,
                  children: <Widget>[
                    _TxDetailRow(
                      palette: p,
                      fontFamily: fontFamily,
                      label: tx.incoming ? 'From' : 'To',
                      value: counterpartyLabel,
                      useEmoji: tx.counterpartyName.trim().isNotEmpty,
                      monospace: tx.counterpartyName.trim().isEmpty &&
                          friendlyCounterparty.isNotEmpty,
                      onCopy: friendlyCounterparty.isNotEmpty
                          ? () {
                              Clipboard.setData(
                                ClipboardData(text: friendlyCounterparty),
                              );
                              widget.store.showToast('Address copied');
                            }
                          : null,
                    ),
                    if (dateLabel.isNotEmpty)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Date',
                        value: dateLabel,
                      ),
                    _TxDetailRow(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Network Fee',
                      value: '${_WalletModalState._formatTon(tx.feeNano, maxDecimals: 6)} TON',
                    ),
                    if (tx.stakingKind.trim().isNotEmpty)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Staking',
                        value: tx.stakingKind.trim(),
                      ),
                    if (tx.nftName.trim().isNotEmpty)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Collectible',
                        value: tx.nftName.trim(),
                        useEmoji: true,
                      ),
                    if (cleanComment.isNotEmpty)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Comment',
                        value: cleanComment,
                        useEmoji: true,
                      ),
                    if (hasHash)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Hash',
                        value: tx.hash.trim(),
                        monospace: true,
                        maxLines: 2,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'copy',
                        label: hasHash ? 'Copy Hash' : 'Copy Address',
                        onTap: (hasHash || friendlyCounterparty.isNotEmpty)
                            ? () {
                                Clipboard.setData(
                                  ClipboardData(
                                    text: hasHash
                                        ? tx.hash.trim()
                                        : friendlyCounterparty,
                                  ),
                                );
                                widget.store.showToast(
                                  hasHash ? 'Hash copied' : 'Address copied',
                                );
                              }
                            : null,
                      ),
                    ),
                    if (explorerUrl.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'external',
                        label: 'Open in Tonviewer',
                        expanded: false,
                        onTap: () => unawaited(openExternalUrl(explorerUrl)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
