part of '../wallet_modal.dart';

extension _WalletModalOnboardingLockViews on _WalletModalState {
  // ---------------------------------------------------------------------------
  // 1. Native Onboarding
  // ---------------------------------------------------------------------------

  Widget _buildOnboardingView(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    final suggestions = widget.store.walletWordSuggestions;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _kActionBlue.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const _TonDiamondIcon(size: 24, color: _kActionBlue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Set Up TON Wallet',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Create a self-custodial wallet, import a 24-word phrase, or restore from Telegram Cloud.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        height: 1.35,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ExteraPillSelector<_OnboardingMode>(
          palette: p,
          fontFamily: fontFamily,
          value: _onboardingMode,
          options: const <({_OnboardingMode value, String label})>[
            (value: _OnboardingMode.create, label: 'Create New'),
            (value: _OnboardingMode.importSeed, label: '24-Word Seed'),
            (value: _OnboardingMode.restoreBackup, label: 'Cloud Backup'),
          ],
          onChanged: (next) {
            if (_onboardingMode != next) {
              _cloudPwdCtrl.clear();
            }
            _setState(() {
              _onboardingMode = next;
              _formError = '';
            });
          },
        ),
        const SizedBox(height: 14),
        if (_onboardingMode == _OnboardingMode.create) ...<Widget>[
          ExteraTextField(
            controller: _cloudPwdCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: 'Cloud Password (optional)',
            hintText: 'For encrypted Telegram Cloud backup',
            obscureText: true,
            prefixIcon: 'two_step',
          ),
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'add',
            label: _actionBusy ? 'Creating Wallet...' : 'Create New Wallet',
            onTap: _actionBusy
                ? null
                : () => _dispatchAction(<String, dynamic>{
                      'action': 'create_new',
                      'cloudPassword': _cloudPwdCtrl.text,
                    }),
          ),
        ] else if (_onboardingMode == _OnboardingMode.importSeed) ...<Widget>[
          Row(
            children: <Widget>[
              Text(
                'Words (${_seedWords.length}/24)',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              if (_seedWords.isNotEmpty)
                GestureDetector(
                  onTap: () => _setState(() => _seedWords.clear()),
                  child: Text(
                    'Clear all',
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
            ],
          ),
          if (_seedWords.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List<Widget>.generate(_seedWords.length, (idx) {
                return GestureDetector(
                  onTap: () => _setState(() => _seedWords.removeAt(idx)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '${idx + 1}. ${_seedWords[idx]}',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(width: 4),
                        SolarIcon('close', size: 11, color: p.iconSecondary),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
          const SizedBox(height: 10),
          ExteraTextField(
            controller: _seedWordCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText:
                'Word #${(_seedWords.length + 1).clamp(1, 24)} (or paste 24 words)',
            hintText: 'Type word prefix...',
            onChanged: (val) {
              if (val.contains(' ') || val.contains('\n')) {
                _addSeedWord(val);
              } else {
                widget.store.walletAction(<String, dynamic>{
                  'action': 'wordlist_suggest',
                  'prefix': val.trim().toLowerCase(),
                });
              }
            },
            onSubmitted: _addSeedWord,
            trailing: GestureDetector(
              onTap: () => _addSeedWord(_seedWordCtrl.text),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Add',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ),
          ),
          if (suggestions.isNotEmpty &&
              _seedWordCtrl.text.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: suggestions.take(8).map((word) {
                return GestureDetector(
                  onTap: () => _addSeedWord(word),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      word,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
          ],
          const SizedBox(height: 10),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'two_step',
                title: 'Restore existing custody only',
                subtitle: 'Skip creating a new backup entry',
                switchValue: _importUseRestorePhrase,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                onSwitchChanged: (v) =>
                    _setState(() => _importUseRestorePhrase = v),
              ),
            ],
          ),
          if (!_importUseRestorePhrase) ...<Widget>[
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _cloudPwdCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: 'Cloud Password (optional)',
              hintText: 'Encrypt cloud backup with 2FA password',
              obscureText: true,
              prefixIcon: 'two_step',
            ),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'check',
            label: _actionBusy ? 'Importing...' : 'Import Wallet',
            onTap: _actionBusy || _seedWords.length != 24
                ? null
                : () {
                    if (_importUseRestorePhrase) {
                      _dispatchAction(<String, dynamic>{
                        'action': 'restore_phrase',
                        'words': List<String>.from(_seedWords),
                      });
                    } else {
                      _dispatchAction(<String, dynamic>{
                        'action': 'import_seed',
                        'words': List<String>.from(_seedWords),
                        'cloudPassword': _cloudPwdCtrl.text,
                      });
                    }
                  },
          ),
        ] else ...<Widget>[
          ExteraTextField(
            controller: _cloudPwdCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: 'Cloud Password',
            hintText: 'Telegram 2FA password (if set)',
            obscureText: true,
            prefixIcon: 'two_step',
          ),
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'download',
            label: _actionBusy ? 'Restoring...' : 'Restore from Cloud Backup',
            onTap: _actionBusy
                ? null
                : () => _dispatchAction(<String, dynamic>{
                      'action': 'restore_backup',
                      'cloudPassword': _cloudPwdCtrl.text,
                    }),
          ),
        ],
        if (_formError.isNotEmpty || state.error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError.isNotEmpty ? _formError : state.error,
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Locked Vault View
  // ---------------------------------------------------------------------------

  Widget _buildLockedVaultView(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      children: <Widget>[
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const SolarIcon(
              'two_step',
              size: 30,
              color: Color(0xFFF59E0B),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Wallet Vault Locked',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 17.0,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Enter your local wallet passcode to unlock signing and transfers.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.8,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 18),
        ExteraTextField(
          controller: _unlockPasscodeCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Wallet Passcode',
          hintText: 'Enter passcode',
          obscureText: true,
          autofocus: true,
          prefixIcon: 'privacy',
          onSubmitted: (_) {
            if (_actionBusy) {
              return;
            }
            _dispatchAction(<String, dynamic>{
              'action': 'unlock_vault',
              'passcode': _unlockPasscodeCtrl.text,
            });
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
        const SizedBox(height: 14),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'two_step',
          label: _actionBusy ? 'Unlocking...' : 'Unlock Vault',
          onTap: _actionBusy
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'unlock_vault',
                    'passcode': _unlockPasscodeCtrl.text,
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
      ],
    );
  }
}
