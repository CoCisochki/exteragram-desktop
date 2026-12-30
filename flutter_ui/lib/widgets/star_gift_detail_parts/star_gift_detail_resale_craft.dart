part of '../star_gift_detail_modal.dart';

extension _StarGiftDetailResaleCraft on _StarGiftDetailDialogState {
  void _openResalePanel(StarGiftItem gift) {
    _dismissOverflowMenu();
    if (widget.store.starGiftCatalog.isEmpty) {
      widget.store.loadStarGiftCatalog();
    }
    _setState(() {
      _errorText = '';
      if (gift.resaleTonOnly) {
        _resaleIsTon = true;
      } else if (gift.resaleNanoTon > 0 && gift.resaleStars <= 0) {
        _resaleIsTon = true;
      } else if (gift.resaleStars > 0) {
        _resaleIsTon = false;
      }
      if (_resaleAmountCtrl.text.trim().isEmpty) {
        if (_resaleIsTon && gift.resaleNanoTon > 0) {
          _resaleAmountCtrl.text = _StarGiftDetailDialogState._formatTon(gift.resaleNanoTon);
        } else if (!_resaleIsTon && gift.resaleStars > 0) {
          _resaleAmountCtrl.text = gift.resaleStars.toString();
        }
      }
      _panel = _DetailPanel.resale;
    });
  }


  void _openCraftPanel(StarGiftItem gift) {
    _dismissOverflowMenu();
    _setState(() {
      _errorText = '';
      _craftSelectedIds.clear();
      if (gift.savedId.isNotEmpty && !gift.burned) {
        _craftSelectedIds.add(gift.savedId);
      }
      _panel = _DetailPanel.craft;
    });
    widget.store.starGiftCraftAction(<String, dynamic>{
      'action': 'load',
      'giftId': gift.id.toString(),
    });
  }


  StarGiftCatalog? _catalogItemFor(ChatStore store, int giftId) {
    final list = store.starGiftCatalog;
    for (final item in list) {
      if (item.id == giftId) {
        return item;
      }
    }
    return null;
  }

  Widget _buildResaleView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final currentlyListed = gift.resaleStars > 0 || gift.resaleNanoTon > 0;
    final catalog = _catalogItemFor(store, gift.id);
    final starsMin = (catalog != null && catalog.resaleStarsMin > 0)
        ? catalog.resaleStarsMin
        : 125;
    final starsMax = (catalog != null && catalog.resaleStarsMax > 0)
        ? catalog.resaleStarsMax
        : 100000;
    final nanoTonMin = (catalog != null && catalog.resaleNanoTonMin > 0)
        ? catalog.resaleNanoTonMin
        : 1000000000;
    final nanoTonMax = (catalog != null && catalog.resaleNanoTonMax > 0)
        ? catalog.resaleNanoTonMax
        : 1000000000000;
    final starsThousandths =
        (catalog != null && catalog.resaleStarsThousandths > 0)
            ? catalog.resaleStarsThousandths
            : 800;
    final nanoTonThousandths =
        (catalog != null && catalog.resaleNanoTonThousandths > 0)
            ? catalog.resaleNanoTonThousandths
            : 900;

    final useTon = gift.resaleTonOnly || _resaleIsTon;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final inCooldown = !currentlyListed && gift.canResellAt > nowSec;
    final rawText = _resaleAmountCtrl.text.trim();
    final parsedAmount = useTon
        ? _StarGiftDetailDialogState._parseTonNano(rawText)
        : int.tryParse(rawText);

    final int? validAmount;
    final String helperText;
    final bool helperIsError;
    if (rawText.isEmpty) {
      validAmount = null;
      helperIsError = false;
      final thousandths = useTon ? nanoTonThousandths : starsThousandths;
      final pct = (thousandths / 10.0);
      final pctStr = pct == pct.roundToDouble()
          ? '${pct.toInt()}%'
          : '${pct.toStringAsFixed(1)}%';
      helperText = useTon
          ? 'Min ${_StarGiftDetailDialogState._formatTon(nanoTonMin)} TON · You receive $pctStr after fee.'
          : 'Min ${formatGroupedInt(starsMin)} Stars · You receive $pctStr after fee.';
    } else if (parsedAmount == null || parsedAmount <= 0) {
      validAmount = null;
      helperIsError = true;
      helperText = 'Enter a valid positive price';
    } else if (useTon) {
      if (parsedAmount < nanoTonMin) {
        validAmount = null;
        helperIsError = true;
        helperText = 'Minimum price is ${_StarGiftDetailDialogState._formatTon(nanoTonMin)} TON';
      } else if (parsedAmount > nanoTonMax) {
        validAmount = null;
        helperIsError = true;
        helperText = 'Maximum price is ${_StarGiftDetailDialogState._formatTon(nanoTonMax)} TON';
      } else {
        validAmount = parsedAmount;
        helperIsError = false;
        final receiveNano = (parsedAmount * nanoTonThousandths) ~/ 1000;
        helperText = 'You will receive ~${_StarGiftDetailDialogState._formatTon(receiveNano)} TON';
      }
    } else {
      if (parsedAmount < starsMin) {
        validAmount = null;
        helperIsError = true;
        helperText = 'Minimum price is ${formatGroupedInt(starsMin)} Stars';
      } else if (parsedAmount > starsMax) {
        validAmount = null;
        helperIsError = true;
        helperText = 'Maximum price is ${formatGroupedInt(starsMax)} Stars';
      } else {
        validAmount = parsedAmount;
        helperIsError = false;
        final receiveStars = (parsedAmount * starsThousandths) ~/ 1000;
        helperText =
            'You will receive ~${formatGroupedInt(receiveStars)} Stars';
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (inCooldown) ...<Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: _kStarGold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  const SolarIcon('history', size: 16, color: _kStarGold),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Resale available ${_StarGiftDetailDialogState._formatExportCountdown(gift.canResellAt).toLowerCase()} (${_StarGiftDetailDialogState._formatDateTime(gift.canResellAt)}).',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (gift.resaleTonOnly)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: _kTonBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  const TonDiamondIcon(size: 15, color: _kTonBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'TON only · This collectible can only be listed for TON.',
                      style: TextStyle(
                        color: _kTonBlue,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ExteraPillSelector<bool>(
              palette: p,
              fontFamily: fontFamily,
              value: useTon,
              options: const <({bool value, String label})>[
                (value: false, label: 'Price in Stars'),
                (value: true, label: 'Price in TON'),
              ],
              onChanged: (v) {
                if (v == _resaleIsTon) return;
                _resaleAmountCtrl.clear();
                _setState(() {
                  _resaleIsTon = v;
                  _errorText = '';
                });
              },
            ),
          const SizedBox(height: 12),
          ExteraTextField(
            controller: _resaleAmountCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: useTon ? 'Resale Price (TON)' : 'Resale Price (Stars)',
            hintText: useTon
                ? _StarGiftDetailDialogState._formatTon(nanoTonMin)
                : starsMin.toString(),
            prefixIcon: useTon ? 'filter_money' : 'star',
            keyboardType: TextInputType.numberWithOptions(decimal: useTon),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              helperText,
              style: TextStyle(
                color: helperIsError ? p.danger : p.textSecondary,
                fontSize: 12.2,
                fontWeight: helperIsError ? FontWeight.w500 : FontWeight.w400,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'check',
            label: _busy
                ? 'Updating Listing...'
                : (currentlyListed
                    ? 'Update Resale Price'
                    : (useTon ? 'Sell for TON' : 'Sell for Stars')),
            onTap: _busy || inCooldown || validAmount == null
                ? null
                : () {
                    _setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.updateStarGiftPrice(
                      gift.savedId,
                      validAmount!,
                      isTon: useTon,
                    );
                  },
          ),
          if (currentlyListed) ...<Widget>[
            const SizedBox(height: 8),
            ExteraDangerButton(
              palette: p,
              fontFamily: fontFamily,
              icon: 'close',
              label: 'Remove from Sale',
              onTap: _busy
                  ? null
                  : () {
                      _setState(() {
                        _busy = true;
                        _errorText = '';
                      });
                      store.updateStarGiftPrice(gift.savedId, 0, isTon: false);
                    },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCraftView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final animateStickers =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.stickersPanel);
    final rawEligible = store.craftEligibleGifts;
    final hasCurrent = gift.savedId.isNotEmpty &&
        rawEligible.any((g) => g.savedId == gift.savedId);
    final eligible = <StarGiftItem>[
      if (!hasCurrent && gift.savedId.isNotEmpty && !gift.burned) gift,
      ...rawEligible,
    ];
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final inCooldown = gift.canCraftAt > nowSec;
    var combinedChance = 0;
    for (final g in eligible) {
      if (_craftSelectedIds.contains(g.savedId)) {
        combinedChance += g.craftChancePermille;
      }
    }
    combinedChance = combinedChance.clamp(0, 1000);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.settingsCard,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: <Widget>[
                SolarIcon('settings_gift', size: 18, color: p.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    inCooldown
                        ? 'Craft available ${_StarGiftDetailDialogState._formatExportCountdown(gift.canCraftAt).toLowerCase()}.'
                        : 'Select gifts to combine in the forge. Higher chance increases craft odds.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.2,
                      height: 1.32,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                if (combinedChance > 0) ...<Widget>[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _kStarGold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${(combinedChance / 10.0).toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: _kStarGold,
                        fontSize: 11.4,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: eligible.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('settings_gift', size: 32, color: p.textMuted),
                      const SizedBox(height: 10),
                      Text(
                        'No eligible gifts available for crafting',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.0,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 0.80,
                  ),
                  itemCount: eligible.length,
                  itemBuilder: (_, idx) {
                    final g = eligible[idx];
                    final selected = g.savedId.isNotEmpty &&
                        _craftSelectedIds.contains(g.savedId);
                    final cooldown = g.canCraftAt > nowSec;
                    return _CraftGiftGridTile(
                      store: store,
                      palette: p,
                      gift: g,
                      selected: selected,
                      disabled: g.savedId.isEmpty || cooldown,
                      animate: animateStickers,
                      fontFamily: fontFamily,
                      onTap: () {
                        _setState(() {
                          if (selected) {
                            _craftSelectedIds.remove(g.savedId);
                          } else {
                            _craftSelectedIds.add(g.savedId);
                          }
                        });
                      },
                    );
                  },
                ),
        ),
        if (_errorText.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: _ErrorBanner(
              palette: p,
              fontFamily: fontFamily,
              text: _errorText,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'settings_gift',
            label: _busy
                ? 'Crafting...'
                : (_craftSelectedIds.isEmpty
                    ? 'Select Gifts to Craft'
                    : 'Craft (${_craftSelectedIds.length} selected'
                        '${combinedChance > 0 ? ' · ${(combinedChance / 10.0).toStringAsFixed(1)}%' : ''})'),
            onTap: _busy || inCooldown || _craftSelectedIds.isEmpty
                ? null
                : () {
                    _setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.starGiftCraftAction(<String, dynamic>{
                      'action': 'craft',
                      'savedIds': _craftSelectedIds.toList(growable: false),
                    });
                  },
          ),
        ),
      ],
    );
  }
}
