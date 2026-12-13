import 'package:flutter/material.dart';

import '../theme.dart';

/// 浮在页面底部的撤销提示条，带倒计时，倒数结束后自动消失。
class UndoToast extends StatefulWidget {
  const UndoToast({
    super.key,
    required this.message,
    required this.onUndo,
    required this.onDismissed,
    this.duration = const Duration(seconds: 5),
  });

  final String message;
  final VoidCallback onUndo;
  final VoidCallback onDismissed;
  final Duration duration;

  @override
  State<UndoToast> createState() => _UndoToastState();
}

class _UndoToastState extends State<UndoToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _countdown =
      AnimationController(vsync: this, duration: widget.duration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            _hide();
          }
        })
        ..forward();

  bool _visible = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _visible = true);
      }
    });
  }

  @override
  void dispose() {
    _countdown.dispose();
    super.dispose();
  }

  void _hide() {
    if (_hidden) {
      return;
    }
    _hidden = true;
    _countdown.stop();
    if (mounted) {
      setState(() => _visible = false);
    }
  }

  void _handleUndo() {
    widget.onUndo();
    _hide();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = scheme.onInverseSurface;

    return AnimatedSlide(
      offset: _visible ? Offset.zero : const Offset(0, 0.4),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: _visible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        onEnd: () {
          if (_hidden) {
            widget.onDismissed();
          }
        },
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: scheme.inverseSurface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            boxShadow: AppShadows.soft,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.message,
                        style: TextStyle(
                          fontSize: AppType.body,
                          color: foreground,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedBuilder(
                      animation: _countdown,
                      builder: (context, _) {
                        final remaining =
                            (widget.duration.inMilliseconds *
                                    (1 - _countdown.value) /
                                    1000)
                                .ceil()
                                .clamp(1, widget.duration.inSeconds);
                        return Text(
                          '${remaining}s',
                          style: TextStyle(
                            fontSize: AppType.label,
                            color: foreground.withValues(alpha: 0.55),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: foreground.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _handleUndo,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Text(
                            '撤销',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: foreground,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedBuilder(
                animation: _countdown,
                builder: (context, _) => SizedBox(
                  width: double.infinity,
                  height: 2,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: 1 - _countdown.value,
                      child: ColoredBox(color: scheme.tertiary),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
