import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/l10n/tr.dart';

const pinLength = 4;

/// Icon, heading, PIN dots and number pad shared by every PIN screen.
class PinPadLayout extends StatefulWidget {
  const PinPadLayout({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.onCompleted,
    this.isError = false,
    this.enabled = true,
    this.onBack,
    this.onBiometric,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool isError;
  final bool enabled;

  /// Called with the full PIN; the dots clear once it finishes.
  final Future<void> Function(String pin) onCompleted;
  final VoidCallback? onBack;
  final VoidCallback? onBiometric;
  final Widget? footer;

  @override
  State<PinPadLayout> createState() => _PinPadLayoutState();
}

class _PinPadLayoutState extends State<PinPadLayout> with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(duration: const Duration(milliseconds: 500), vsync: this);
  String _pin = '';
  bool _busy = false;

  @override
  void didUpdateWidget(PinPadLayout old) {
    super.didUpdateWidget(old);
    if (widget.isError && !old.isError) _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _tap(int digit) async {
    if (!widget.enabled || _busy || _pin.length >= pinLength) return;
    HapticFeedback.lightImpact();
    setState(() => _pin += '$digit');
    if (_pin.length < pinLength) return;
    _busy = true;
    await widget.onCompleted(_pin);
    if (mounted) {
      setState(() {
        _pin = '';
        _busy = false;
      });
    }
  }

  void _delete() {
    if (_pin.isEmpty || _busy) return;
    HapticFeedback.lightImpact();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF090D16), Color(0xFF111827), Color(0xFF090D16)]
                : const [Color(0xFFF8FAFC), Color(0xFFEEF2F7), Color(0xFFF1F5F9)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final keySize = (constraints.maxHeight * 0.1).clamp(48.0, 72.0);
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight, minWidth: constraints.maxWidth),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      if (widget.onBack != null)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: BackButton(onPressed: widget.onBack),
                        ),
                      _header(theme, isDark, keySize),
                      _dots(theme),
                      _pad(theme, keySize),
                      if (widget.footer != null) widget.footer!,
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme, bool isDark, double size) => Column(
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [AppColors.primary, Color(0xFF6366F1)]),
              borderRadius: BorderRadius.circular(size * 0.28),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.25),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Icon(widget.icon, color: Colors.white, size: size * 0.46),
          ),
          const SizedBox(height: 16),
          Text(widget.title, style: AppTypography.headingMedium.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Semantics(
              liveRegion: true,
              child: Text(
                widget.message,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium.copyWith(
                  color: widget.isError ? AppColors.error : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      );

  Widget _dots(ThemeData theme) => Semantics(
        label: tr('{0} of {1} digits entered', [_pin.length, pinLength]),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: AnimatedBuilder(
            animation: _shake,
            builder: (context, child) => Transform.translate(
              offset: Offset(_shake.isAnimating ? sin(_shake.value * 3 * pi) * 12 : 0, 0),
              child: child,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < pinLength; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length
                          ? AppColors.primary
                          : widget.isError
                              ? AppColors.error
                              : null,
                      border: i < _pin.length || widget.isError
                          ? null
                          : Border.all(color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6), width: 1.5),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Widget _pad(ThemeData theme, double size) {
    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: keys),
        );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          children: [
            for (final digits in const [[1, 2, 3], [4, 5, 6], [7, 8, 9]])
              row([for (final d in digits) _digit(theme, d, size)]),
            row([
              if (widget.onBiometric != null)
                _iconKey(Icons.fingerprint_rounded, tr('Use fingerprint or face'), widget.onBiometric, size)
              else
                SizedBox.square(dimension: size),
              _digit(theme, 0, size),
              _iconKey(Icons.backspace_outlined, tr('Delete last digit'), widget.enabled ? _delete : null, size),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _digit(ThemeData theme, int digit, double size) => SizedBox.square(
        dimension: size,
        child: Material(
          color: theme.colorScheme.surface.withValues(alpha: widget.enabled ? 1 : 0.4),
          shape: CircleBorder(side: BorderSide(color: theme.colorScheme.outline)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.enabled ? () => _tap(digit) : null,
            child: Center(
              child: Text(
                '$digit',
                textScaler: TextScaler.noScaling,
                style: AppTypography.displayMedium.copyWith(
                  fontSize: size * 0.38,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: widget.enabled ? 1 : 0.3),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _iconKey(IconData icon, String tooltip, VoidCallback? onTap, double size) => SizedBox.square(
        dimension: size,
        child: IconButton(icon: Icon(icon), iconSize: size * 0.4, tooltip: tooltip, onPressed: onTap),
      );
}
