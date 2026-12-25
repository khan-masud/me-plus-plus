import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/money.dart';
import '../../../../core/l10n/tr.dart';

class AmountField extends StatelessWidget {
  const AmountField({super.key, required this.controller, this.autofocus = false, this.signed = false});

  final TextEditingController controller;
  final bool autofocus;
  final bool signed;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: TextInputType.numberWithOptions(decimal: true, signed: signed),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(signed ? r'[-\d.,০-৯]' : r'[\d.,০-৯]'))],
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: '0',
          labelText: tr('Amount'),
          prefixText: '$currencySymbol ',
          prefixStyle: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        ),
      );
}
