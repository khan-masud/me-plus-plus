import 'dart:async';

import 'package:flutter/material.dart';

OverlayEntry? _shown;
Timer? _hide;

/// A short message above everything, including open sheets and dialogs, where a
/// SnackBar would stay hidden behind them.
void showNotice(BuildContext context, String message, {bool error = true}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _dismiss();
  final scheme = Theme.of(context).colorScheme;
  _shown = OverlayEntry(
    builder: (context) => Positioned(
      left: 16,
      right: 16,
      top: MediaQuery.paddingOf(context).top + 12,
      child: Semantics(
        liveRegion: true,
        child: Material(
          color: error ? scheme.error : scheme.inverseSurface,
          elevation: 6,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: _dismiss,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text(
                message,
                style: TextStyle(color: error ? scheme.onError : scheme.onInverseSurface, fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(_shown!);
  _hide = Timer(const Duration(seconds: 3), _dismiss);
}

void _dismiss() {
  _hide?.cancel();
  final entry = _shown;
  _shown = null;
  if (entry != null && entry.mounted) entry.remove();
}
