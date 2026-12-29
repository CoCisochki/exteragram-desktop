part of '../chat_view.dart';

class _SearchMatchEntry {
  const _SearchMatchEntry({
    required this.message,
    required this.localIndex,
  });

  final ChatMessage message;
  final int? localIndex;
}

class _TimelineEntry {
  const _TimelineEntry.single(this.message) : album = null;
  const _TimelineEntry.album(List<ChatMessage> this.album) : message = null;

  final ChatMessage? message;
  final List<ChatMessage>? album;

  bool get isAlbum => album != null;
  ChatMessage get first => album != null ? album!.first : message!;
  ChatMessage get last => album != null ? album!.last : message!;
  List<int> get msgIds => album != null
      ? album!.map((m) => m.msgId).toList(growable: false)
      : <int>[message!.msgId];
}

class _TrackedMessageSlot extends StatefulWidget {
  const _TrackedMessageSlot({
    super.key,
    required this.msgIds,
    required this.onMount,
    required this.onUnmount,
    required this.child,
  });

  final List<int> msgIds;
  final void Function(int msgId, BuildContext context) onMount;
  final void Function(int msgId) onUnmount;
  final Widget child;

  @override
  State<_TrackedMessageSlot> createState() => _TrackedMessageSlotState();
}

class _TrackedMessageSlotState extends State<_TrackedMessageSlot> {
  void _register(List<int> ids) {
    for (final id in ids) {
      widget.onMount(id, context);
    }
  }

  void _unregister(List<int> ids) {
    for (final id in ids) {
      widget.onUnmount(id);
    }
  }

  @override
  void initState() {
    super.initState();
    _register(widget.msgIds);
  }

  @override
  void didUpdateWidget(covariant _TrackedMessageSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _unregister(oldWidget.msgIds);
    _register(widget.msgIds);
  }

  @override
  void dispose() {
    _unregister(widget.msgIds);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

class _NewMessageAppear extends StatefulWidget {
  const _NewMessageAppear({
    super.key,
    required this.animate,
    required this.isOut,
    this.onComplete,
    required this.child,
  });

  final bool animate;
  final bool isOut;
  final VoidCallback? onComplete;
  final Widget child;

  @override
  State<_NewMessageAppear> createState() => _NewMessageAppearState();
}

class _NewMessageAppearState extends State<_NewMessageAppear>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curved;
  bool _completedNotified = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: widget.animate ? 0.0 : 1.0,
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutCubic,
    );
    _ctrl.addStatusListener(_handleStatus);
    if (widget.animate) {
      _ctrl.forward();
    }
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_completedNotified) {
      _completedNotified = true;
      widget.onComplete?.call();
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  void didUpdateWidget(covariant _NewMessageAppear oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !oldWidget.animate) {
      _completedNotified = false;
      _ctrl.forward(from: 0.0);
    } else if (!widget.animate && _ctrl.value < 1.0 && !_ctrl.isAnimating) {
      _ctrl.value = 1.0;
    }
  }

  @override
  void dispose() {
    _ctrl.removeStatusListener(_handleStatus);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if ((!widget.animate && _ctrl.value >= 1.0) || _ctrl.isCompleted) {
      return widget.child;
    }
    final alignment =
        widget.isOut ? Alignment.bottomRight : Alignment.bottomLeft;
    return ClipRect(
      child: SizeTransition(
        sizeFactor: _curved,
        axisAlignment: -1.0,
        child: FadeTransition(
          opacity: _curved,
          child: AnimatedBuilder(
            animation: _curved,
            builder: (context, child) {
              final t = _curved.value;
              return Transform.translate(
                offset: Offset(0, (1.0 - t) * 14.0),
                child: Transform.scale(
                  scale: 0.96 + 0.04 * t,
                  alignment: alignment,
                  child: child,
                ),
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
