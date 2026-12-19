import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';

enum AppToastTone { info, success, error }

OverlayEntry? _currentToast;

/// 全 App 统一的底部通知坞：普通提示只显示图标和文案，操作提示按需带按钮与倒计时线。
void showAppToast(
  BuildContext context,
  String message, {
  AppToastTone tone = AppToastTone.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  _currentToast?.remove();
  _currentToast = null;

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _AppToast(
      message: message,
      tone: tone,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      onFinished: () {
        if (entry.mounted) entry.remove();
        if (identical(_currentToast, entry)) _currentToast = null;
      },
    ),
  );
  _currentToast = entry;
  overlay.insert(entry);
}

class _AppToast extends StatefulWidget {
  const _AppToast({
    required this.message,
    required this.tone,
    required this.actionLabel,
    required this.onAction,
    required this.duration,
    required this.onFinished,
  });

  final String message;
  final AppToastTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration? duration;
  final VoidCallback onFinished;

  @override
  State<_AppToast> createState() => _AppToastState();
}

class _AppToastState extends State<_AppToast>
    with SingleTickerProviderStateMixin {
  bool _visible = false;
  bool _hidden = false;
  bool _notified = false;
  Timer? _hold;
  AnimationController? _countdown;

  bool get _hasAction => widget.actionLabel != null;

  Duration get _effectiveDuration =>
      widget.duration ??
      (_hasAction
          ? const Duration(seconds: 5)
          : widget.tone == AppToastTone.error
          ? const Duration(seconds: 3)
          : const Duration(seconds: 2));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _visible = true);
      if (_hasAction) {
        final countdown = AnimationController(
          vsync: this,
          duration: _effectiveDuration,
        )..addStatusListener((status) {
            if (status == AnimationStatus.completed) _hide();
          });
        _countdown = countdown;
        countdown.forward();
      } else {
        _hold = Timer(_effectiveDuration, _hide);
      }
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    _countdown?.dispose();
    super.dispose();
  }

  void _hide() {
    if (_hidden) return;
    _hidden = true;
    _hold?.cancel();
    _countdown?.stop();
    if (mounted) setState(() => _visible = false);
  }

  void _handleAction() {
    widget.onAction?.call();
    _hide();
  }

  void _finish() {
    if (_notified || !_hidden || !mounted) return;
    _notified = true;
    widget.onFinished();
  }

  IconData _icon() {
    if (_hasAction) return Icons.undo_rounded;
    return switch (widget.tone) {
      AppToastTone.success => Icons.check_rounded,
      AppToastTone.error => Icons.priority_high_rounded,
      AppToastTone.info => Icons.info_outline_rounded,
    };
  }

  Color _iconColor(ColorScheme scheme) {
    if (_hasAction) return scheme.onSurfaceVariant;
    return switch (widget.tone) {
      AppToastTone.success => todoDoneColor(Theme.of(context).brightness),
      AppToastTone.error => scheme.error,
      AppToastTone.info => scheme.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final countdown = _countdown;

    return Positioned(
      left: 12,
      right: 12,
      bottom: MediaQuery.viewPaddingOf(context).bottom + 84,
      child: IgnorePointer(
        ignoring: !_visible || !_hasAction,
        child: AnimatedSlide(
          offset: _visible ? Offset.zero : const Offset(0, 0.24),
          duration: _visible
              ? const Duration(milliseconds: 240)
              : const Duration(milliseconds: 180),
          curve: _visible
              ? const Cubic(0.22, 1, 0.36, 1)
              : Curves.easeInCubic,
          child: AnimatedScale(
            scale: _visible ? 1 : 0.98,
            duration: _visible
                ? const Duration(milliseconds: 240)
                : const Duration(milliseconds: 180),
            curve: _visible
                ? const Cubic(0.22, 1, 0.36, 1)
                : Curves.easeInCubic,
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: _visible
                  ? const Duration(milliseconds: 200)
                  : const Duration(milliseconds: 180),
              curve: _visible ? Curves.easeOut : Curves.easeIn,
              onEnd: _finish,
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: scheme.outline),
                    boxShadow: theme.brightness == Brightness.dark
                        ? AppShadows.softDark
                        : const [
                            BoxShadow(
                              color: Color(0x1A000000),
                              blurRadius: 24,
                              offset: Offset(0, 8),
                            ),
                          ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                        child: Row(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: scheme.outlineVariant,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _icon(),
                                size: 15,
                                color: _iconColor(scheme),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.message,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                            if (_hasAction) ...[
                              const SizedBox(width: 8),
                              Material(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(10),
                                child: InkWell(
                                  key: const Key('app_toast_action'),
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: _handleAction,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    child: Text(
                                      widget.actionLabel!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: scheme.secondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_hasAction)
                        SizedBox(
                          key: const Key('app_toast_countdown'),
                          width: double.infinity,
                          height: 2,
                          child: countdown == null
                              ? ColoredBox(color: scheme.secondary)
                              : AnimatedBuilder(
                                  animation: countdown,
                                  builder: (context, _) => Transform.scale(
                                    scaleX: 1 - countdown.value,
                                    alignment: Alignment.centerLeft,
                                    child: ColoredBox(
                                      color: scheme.secondary,
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
