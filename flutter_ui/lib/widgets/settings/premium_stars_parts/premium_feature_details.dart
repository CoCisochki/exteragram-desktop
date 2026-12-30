part of '../premium_stars_pages.dart';

const List<_PremiumFeatureSpec> _kFeatures = <_PremiumFeatureSpec>[
  (
    icon: 'play',
    badgeText: null,
    title: 'Stories',
    subtitle:
        'Unlimited posting, priority order, stealth mode, permanent view history and more.',
    detail:
        'Post more stories daily, keep them visible in priority order, browse others in stealth mode, and preserve full view history.',
  ),
  (
    icon: 'file',
    badgeText: null,
    title: 'Unlimited Cloud Storage',
    subtitle:
        '4 GB per each document, unlimited storage for your chats and media overall.',
    detail:
        'Send files up to 4 GB each with unlimited cloud storage across all chats, channels, and Saved Messages.',
  ),
  (
    icon: null,
    badgeText: 'X2',
    title: 'Doubled Limits',
    subtitle:
        'Up to 1000 channels, 30 folders, 10 pins, 20 public links, 4 accounts and more.',
    detail:
        'Double nearly every Telegram account limit across channels, folders, pinned chats, links, bios, and saved media.',
  ),
  (
    icon: 'settings_business',
    badgeText: null,
    title: 'Telegram Business',
    subtitle:
        'Upgrade your account with business features such as location, opening hours and quick replies.',
    detail:
        'Add opening hours, location, automated greeting and away messages, quick replies, chat links, chatbots, and folder tags.',
  ),
  (
    icon: 'eye',
    badgeText: null,
    title: 'Last Seen Times',
    subtitle:
        'View the last seen and read times of others even if you hide yours.',
    detail:
        'Check when contacts were last online and when messages were read while keeping your own last seen and read receipts private.',
  ),
  (
    icon: 'mic',
    badgeText: null,
    title: 'Voice-to-Text Conversion',
    subtitle:
        'Ability to read the transcript of any incoming voice message.',
    detail:
        'Transcribe incoming voice and video messages into readable text on demand with no weekly quota.',
  ),
  (
    icon: 'speed',
    badgeText: null,
    title: 'Faster Download Speed',
    subtitle:
        'No more limits on the speed with which media and documents are downloaded.',
    detail:
        'Download large documents, videos, and media archives at the full speed supported by your network connection.',
  ),
  (
    icon: 'translate',
    badgeText: null,
    title: 'Real-Time Chat Translation',
    subtitle:
        'Automatically translate entire chats, groups and channels into other languages.',
    detail:
        'Translate incoming messages across full chats, groups, and channels directly in the timeline without switching apps.',
  ),
  (
    icon: 'emoji',
    badgeText: null,
    title: 'Animated Emoji',
    subtitle:
        'Include animated emoji from different sets in any message you send.',
    detail:
        'Insert animated custom emoji from any pack directly into messages, captions, and replies.',
  ),
  (
    icon: 'emoji_smileys',
    badgeText: null,
    title: 'Emoji Statuses',
    subtitle:
        'Choose from thousands of emoji to display current activity next to your name.',
    detail:
        'Show an animated custom emoji or collectible status badge next to your name across chats and profiles.',
  ),
  (
    icon: 'saved',
    badgeText: null,
    title: 'Tags in Saved Messages',
    subtitle:
        'Organize your Saved Messages with tags for quicker access.',
    detail:
        'Attach emoji tags to notes and forwarded posts inside Saved Messages so you can filter them instantaneously.',
  ),
  (
    icon: 'palette',
    badgeText: null,
    title: 'Name and Profile Colors',
    subtitle:
        'Choose a color and logo for your profile and replies to your messages.',
    detail:
        'Customize the accent color and background icon used for your name, link previews, quotes, and profile header.',
  ),
  (
    icon: 'photo',
    badgeText: null,
    title: 'Wallpaper for Both Sides',
    subtitle:
        'Set custom wallpapers for you and your chat partner.',
    detail:
        'Apply a shared custom chat background visible on both sides of any private conversation.',
  ),
  (
    icon: 'settings_premium',
    badgeText: null,
    title: 'Profile Badge',
    subtitle:
        'An exclusive badge next to your name showing that you subscribe to Telegram Premium.',
    detail:
        'Display the Telegram Premium star badge next to your name in chat lists, groups, and profiles.',
  ),
  (
    icon: 'filter_money',
    badgeText: null,
    title: 'Paid Messages',
    subtitle:
        'Charge a fee for messages from non-contacts or new senders.',
    detail:
        'Require a Telegram Stars fee before unknown senders can reach your inbox, reducing unsolicited spam.',
  ),
  (
    icon: 'incognito',
    badgeText: null,
    title: 'Disable Sharing',
    subtitle:
        'Prevent forwarding, saving and copying content in private chats.',
    detail:
        'Protect sensitive conversations by restricting copying, saving media, and forwarding messages out of private chats.',
  ),
  (
    icon: 'settings_folders',
    badgeText: null,
    title: 'Advanced Chat Management',
    subtitle:
        'Tools to set the default folder, auto-archive and hide new chats from non-contacts.',
    detail:
        'Automatically archive and mute new chats from unknown senders and select your default opening folder.',
  ),
  (
    icon: 'block',
    badgeText: null,
    title: 'No Ads',
    subtitle:
        'Hide sponsored messages that are sometimes shown in public channels.',
    detail:
        'Remove sponsored channel messages across public Telegram channels for an uninterrupted feed.',
  ),
  (
    icon: 'reactions',
    badgeText: null,
    title: 'Unique Reactions',
    subtitle:
        'React to messages with even more emoji, including custom sets.',
    detail:
        'Use exclusive animated reactions and attach up to three reactions per message in supported chats.',
  ),
  (
    icon: 'sticker',
    badgeText: null,
    title: 'Premium Stickers',
    subtitle:
        'Dozens of stickers with impressive full-screen animations, updated monthly.',
    detail:
        'Unlock stickers with large full-screen animations inside chats, refreshed regularly by Telegram artists.',
  ),
  (
    icon: 'emoji_custom',
    badgeText: null,
    title: 'Message Effects',
    subtitle:
        'Send messages with spectacular animated effects in private chats.',
    detail:
        'Attach full-screen animated effects when sending messages in 1-on-1 conversations.',
  ),
  (
    icon: 'camera',
    badgeText: null,
    title: 'Animated Profile Pictures',
    subtitle:
        'Your profile video will animate for everyone in chats and the chat list.',
    detail:
        'Play your animated profile video continuously in chat headers, message timelines, and chat lists.',
  ),
];

const List<({String feature, String freeVal, String premVal})>
    _kComparisonLimits =
    <({String feature, String freeVal, String premVal})>[
  (feature: 'Channels & Supergroups', freeVal: '500', premVal: '1,000'),
  (feature: 'Chat Folders', freeVal: '10', premVal: '30'),
  (feature: 'Pinned Chats', freeVal: '5', premVal: '10'),
  (feature: 'Public Links', freeVal: '10', premVal: '20'),
  (feature: 'Accounts', freeVal: '3', premVal: '4'),
  (feature: 'File Upload Limit', freeVal: '2 GB', premVal: '4 GB'),
  (feature: 'Download Speed', freeVal: 'Standard', premVal: 'Unlimited'),
  (feature: 'Bio Length', freeVal: '70 chars', premVal: '140 chars'),
  (feature: 'Media Captions', freeVal: '1,024 chars', premVal: '2,048 chars'),
  (feature: 'Saved GIFs', freeVal: '200', premVal: '400'),
  (feature: 'Voice-to-Text', freeVal: '2 / week', premVal: 'Unlimited'),
  (feature: 'Channel Ads', freeVal: 'Shown', premVal: 'Hidden'),
];

class _PremiumFeatureDetailDialog extends StatefulWidget {
  const _PremiumFeatureDetailDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.features,
    required this.initialIndex,
    required this.isPremium,
    required this.subscribeLabel,
    required this.comparisonTable,
    required this.onSubscribe,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final List<_PremiumFeatureSpec> features;
  final int initialIndex;
  final bool isPremium;
  final String subscribeLabel;
  final Widget comparisonTable;
  final VoidCallback onSubscribe;

  @override
  State<_PremiumFeatureDetailDialog> createState() =>
      _PremiumFeatureDetailDialogState();
}

class _PremiumFeatureDetailDialogState
    extends State<_PremiumFeatureDetailDialog> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.features.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.features.length - 1);
  }

  void _step(int delta) {
    final len = widget.features.length;
    if (len <= 1) {
      return;
    }
    setState(() {
      _index = (_index + delta + len) % len;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.features.isEmpty) {
      return const SizedBox.shrink();
    }
    final p = widget.palette;
    final cfg = widget.config;
    final feat = widget.features[_index];
    final badgeColor = _spectrumColor(_index, widget.features.length);
    final switchDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 180),
    );

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: feat.title,
      fontFamily: widget.fontFamily,
      width: 428,
      maxHeight: 590,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: AnimatedSwitcher(
                duration: switchDuration,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeOutCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topCenter,
                  children: <Widget>[
                    for (final prev in previousChildren)
                      IgnorePointer(child: prev),
                    if (currentChild != null) currentChild,
                  ],
                ),
                child: Column(
                  key: ValueKey<int>(_index),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Center(
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              Color.lerp(badgeColor, Colors.white, 0.16) ??
                                  badgeColor,
                              badgeColor,
                            ],
                          ),
                        ),
                        child: Center(
                          child: feat.badgeText != null
                              ? Text(
                                  feat.badgeText!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                )
                              : SolarIcon(
                                  feat.icon!,
                                  size: 28,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      feat.detail,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        height: 1.4,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (feat.title == 'Doubled Limits') ...<Widget>[
                      const SizedBox(height: 14),
                      widget.comparisonTable,
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraSpringTap(
                        pressScale: 0.95,
                        onTap: () => _step(-1),
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: p.settingsCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: p.divider.withValues(alpha: 0.45),
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              SolarIcon(
                                'chevron_left',
                                size: 16,
                                color: p.iconPrimary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Previous',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        '${_index + 1} / ${widget.features.length}',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: ExteraSpringTap(
                        pressScale: 0.95,
                        onTap: () => _step(1),
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: p.settingsCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: p.divider.withValues(alpha: 0.45),
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                'Next',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(width: 4),
                              SolarIcon(
                                'chevron_right',
                                size: 16,
                                color: p.iconPrimary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (!widget.isPremium)
                  ExteraSpringTap(
                    pressScale: 0.97,
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onSubscribe();
                    },
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: <Color>[
                            Color(0xFF4D94FF),
                            Color(0xFF8B5CF6),
                            Color(0xFFB55CE8),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SolarIcon(
                            'settings_premium',
                            size: 17,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            widget.subscribeLabel,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14.0,
                              fontWeight: FontWeight.w700,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Done',
                    onTap: () => Navigator.of(context).pop(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
