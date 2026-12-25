import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/calculator.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/l10n/tr.dart';

class CalculatorDialog extends StatefulWidget {
  const CalculatorDialog({super.key});

  @override
  State<CalculatorDialog> createState() => _CalculatorDialogState();
}

class _CalculatorDialogState extends State<CalculatorDialog> {
  /// Kept until the app is closed.
  static final List<({String expression, double result})> _history = [];

  static const _rows = [
    ['C', '(', ')', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '-'],
    ['1', '2', '3', '+'],
    ['0', '.', '⌫', '='],
  ];

  String _expression = '';
  bool _finished = false;
  bool _showHistory = false;

  double? get _result => _expression.isEmpty ? 0 : calculate(_expression);

  static String _plain(double v) =>
      v.toStringAsFixed(6).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');

  void _press(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      switch (key) {
        case 'C':
          _expression = '';
        case '⌫':
          if (_expression.isNotEmpty) _expression = _expression.substring(0, _expression.length - 1);
        case '=':
          final result = _result;
          if (result == null || _expression.isEmpty) return;
          _history.insert(0, (expression: _expression, result: result));
          if (_history.length > 30) _history.removeLast();
          _expression = _plain(result);
          _finished = true;
          return;
        default:
          // A digit after "=" starts over, an operator continues.
          if (_finished && RegExp(r'[\d.(]').hasMatch(key)) _expression = '';
          _expression += key;
      }
      _finished = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final result = _result;
    return Dialog(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Text(tr('Calculator'), style: AppTypography.headingSmall)),
                IconButton(
                  icon: Icon(_showHistory ? Icons.calculate_outlined : Icons.history_rounded),
                  tooltip: _showHistory ? tr('Keypad') : tr('History'),
                  onPressed: () => setState(() => _showHistory = !_showHistory),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: tr('Close'),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(_expression.isEmpty ? '0' : _expression, style: AppTypography.bodyLarge.copyWith(color: me.mute)),
                  ),
                  FittedBox(
                    child: Text(result == null ? '…' : formatAmount(result), style: AppTypography.displayMedium),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_showHistory)
              SizedBox(
                height: 260,
                child: _history.isEmpty
                    ? Center(child: Text(tr('Nothing calculated yet')))
                    : ListView(
                        children: [
                          for (final h in _history)
                            ListTile(
                              dense: true,
                              title: Text(h.expression),
                              trailing: Text(formatAmount(h.result), style: AppTypography.labelLarge),
                              onTap: () => setState(() {
                                _expression = _plain(h.result);
                                _finished = true;
                                _showHistory = false;
                              }),
                            ),
                        ],
                      ),
              )
            else
              for (final row in _rows)
                Row(
                  children: [
                    for (final key in row)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: SizedBox(
                            height: 54,
                            child: key == '='
                                ? FilledButton(
                                    style: FilledButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    onPressed: () => _press(key),
                                    child: Text(key, style: const TextStyle(fontSize: 20)),
                                  )
                                : TextButton(
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      backgroundColor: RegExp(r'^[\d.]$').hasMatch(key) ? me.fill : me.soft,
                                      foregroundColor: RegExp(r'^[\d.]$').hasMatch(key) ? me.ink : me.onSoft,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    onPressed: () => _press(key),
                                    child: key == '⌫'
                                        ? Icon(Icons.backspace_outlined, size: 20, semanticLabel: tr('Delete'))
                                        : Text(key, style: const TextStyle(fontSize: 20)),
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
          ],
        ),
      ),
    );
  }
}
