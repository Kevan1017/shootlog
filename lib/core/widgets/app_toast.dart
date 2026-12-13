import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';

OverlayEntry? _currentToast;

/// 底部轻提示，替代系统 SnackBar；同时只保留一条。
void showAppToast(BuildContext context, String message) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  _currentToast?.remove();
  _currentToast = null;

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _AppToast(
      message: message,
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
  const _AppToast({required this.message, required this.onFinished});

  final String message;
  final VoidCallback onFinished;

  @override
  State<_AppToast> createState() => _AppToastState();
}

class _AppToastState extends State<_AppToast> {
  bool _visible = false;
  Timer? _hold;
  Timer? _fadeOut;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _visible = true);
      _hold = Timer(const Duration(milliseconds: 1800), () {
        if (!mounted) return;
        setState(() => _visible = false);
        _fadeOut = Timer(const Duration(milliseconds: 200), widget.onFinished);
      });
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    _fadeOut?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Positioned(
      left: 20,
      right: 20,
      bottom: MediaQuery.viewPaddingOf(context).bottom + 92,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _visible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.inverseSurface,
              borderRadius: BorderRadius.circular(AppRadius.field),
              boxShadow: AppShadows.soft,
            ),
            child: Text(
              widget.message,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: scheme.onInverseSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
