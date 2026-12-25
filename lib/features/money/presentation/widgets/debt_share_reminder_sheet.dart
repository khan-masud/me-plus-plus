import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/phone.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../../contacts/presentation/pick_contact.dart';
import '../../data/money_provider.dart';
import '../../../../core/l10n/tr.dart';

enum ReminderTemplate {
  urgent,
  friendly,
  formal,
  short,
  custom,
}

class DebtShareReminderSheet extends ConsumerStatefulWidget {
  final Debt debt;

  const DebtShareReminderSheet({
    super.key,
    required this.debt,
  });

  @override
  ConsumerState<DebtShareReminderSheet> createState() => _DebtShareReminderSheetState();
}

class _DebtShareReminderSheetState extends ConsumerState<DebtShareReminderSheet> {
  late TextEditingController _messageCtrl;
  late TextEditingController _phoneCtrl;
  ReminderTemplate _selectedTemplate = ReminderTemplate.urgent;

  @override
  void initState() {
    super.initState();
    _phoneCtrl = TextEditingController(text: widget.debt.phone ?? '');
    _messageCtrl = TextEditingController(text: _generateMessage(ReminderTemplate.urgent));
  }

  @override
  void dispose() {
    _messageCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }


  String _generateMessage(ReminderTemplate template) {
    final debt = widget.debt;
    final isGiven = debt.type == 'given';
    final remaining = debt.amount - debt.paidAmount;
    final remainingStr = formatMoney(remaining);
    final totalStr = formatMoney(debt.amount);
    final paidStr = formatMoney(debt.paidAmount);
    final dueStr = debt.dueDate != null ? DateFormat('d MMMM yyyy').format(debt.dueDate!) : 'শীঘ্রই';

    switch (template) {
      case ReminderTemplate.urgent:
        return isGiven
            ? 'প্রিয় ${debt.personName}, আপনি আমার থেকে টাকা ধার নিয়েছিলেন $totalStr টাকা, পরিশোধ করেছেন $paidStr টাকা, এখনও বাকি $remainingStr টাকা। বর্তমানে আমি খুবই সমস্যার মধ্যে আছি, আমিসহ বউ-বাচ্চাদের খুবই কষ্ট হচ্ছে। আপনি দয়া করে টাকাটা $dueStr তারিখের মধ্যে দিয়ে আমাকে ও আমার বউ-বাচ্চাকে এই বিপদ থেকে উদ্ধার করবেন নাহলে পরকালে দাবী থাকবে, ধন্যবাদ!'
            : 'প্রিয় ${debt.personName}, আপনার থেকে নেওয়া $totalStr টাকার ঋণের মধ্যে $paidStr টাকা পরিশোধ করা হয়েছে, অবশিষ্ট $remainingStr টাকা ইনশাআল্লাহ্ $dueStr তারিখের মধ্যে পরিশোধ করে নিজেকে দায়মুক্ত করব। আমার জন্য দোয়া করবেন এবং সহযোগিতার জন্য কৃতজ্ঞতা।';
      case ReminderTemplate.friendly:
        return isGiven
            ? 'আসসালামু আলাইকুম ${debt.personName}, আশা করি ভালো আছেন। আপনার কাছে পাওনা অবশিষ্ট $remainingStr টাকার (মোট: $totalStr, পরিশোধ: $paidStr) বিষয়টি মনে করিয়ে দিচ্ছি। আমি বউ-বাচ্চা নিয়ে খুবই অশান্তিতে আছি। আপনি টাকাটা পেলে হয়তো একটু মুক্তির স্বাদ পেতে পারতাম। সম্ভব হলে নির্দিষ্ট সময়ের মধ্যে দিলে খুব উপকৃত হতাম, নির্ধারিত তারিখ: $dueStr, ধন্যবাদ!'
            : 'আসসালামু আলাইকুম ${debt.personName}, আপনার কাছে থাকা ঋণের বকেয়া $remainingStr টাকা (মোট: $totalStr, পরিশোধ: $paidStr) আগামী $dueStr তারিখের মধ্যে পরিশোধ করার বিষয়টি আমার স্মরণে আছে। ধন্যবাদ আপনার সহানুভূতির জন্য!';
      case ReminderTemplate.formal:
        return isGiven
            ? 'হিসাব বিবরণী (Debt Statement):\nপ্রাপক: ${debt.personName}\nমোট পাওনা: $totalStr\nপরিশোধিত: $paidStr\nঅবশিষ্ট বকেয়া: $remainingStr\nনির্ধারিত পরিশোধের তারিখ: $dueStr\n\nঅনুগ্রহপূর্বক নির্ধারিত সময়ের মধ্যে বকেয়া টাকা পরিশোধের বিনীত অনুরোধ করা হলো।'
            : 'ঋণ স্বীকৃতি ও পরিশোধ প্রতিশ্রুতি:\nপ্রাপক: ${debt.personName}\nমোট ঋণ: $totalStr\nপরিশোধিত: $paidStr\nঅবশিষ্ট বকেয়া: $remainingStr\nপরিশোধের শেষ তারিখ: $dueStr\n\nনির্দিষ্ট তারিখের মধ্যে বকেয়া সম্পূর্ণ পরিশোধ করা হবে।';
      case ReminderTemplate.short:
        return isGiven
            ? 'রিমাইন্ডার: ${debt.personName}, বকেয়া $remainingStr (মোট $totalStr, পরিশোধ $paidStr)। শেষ সময়: $dueStr। দয়া করে দ্রুত পরিশোধ করবেন।'
            : 'হিসাব স্বীকারোক্তি: ${debt.personName}, বকেয়া $remainingStr (Due: $dueStr)। ইনশাআল্লাহ্ শীঘ্রই পরিশোধ করা হবে।';
      case ReminderTemplate.custom:
        return _messageCtrl.text;
    }
  }

  void _onTemplateChanged(ReminderTemplate template) {
    setState(() {
      _selectedTemplate = template;
      if (template != ReminderTemplate.custom) {
        _messageCtrl.text = _generateMessage(template);
      }
    });
  }

  String _cleanPhoneNumber(String phone) {
    return phone.replaceAll(RegExp(r'[^\d+]'), '');
  }

  Future<void> _sendWhatsApp() async {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty) return;

    // Without a usable number WhatsApp asks whom to send it to.
    final uri = Uri.parse('https://wa.me/${whatsAppNumber(_phoneCtrl.text) ?? ''}?text=${Uri.encodeComponent(text)}');

    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await Share.share(text, subject: tr('Payment Reminder — {0}', [widget.debt.personName]));
      }
    } catch (_) {
      await Share.share(text, subject: tr('Payment Reminder — {0}', [widget.debt.personName]));
    }
  }

  Future<void> _sendSMS() async {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty) return;

    final cleanPhone = _cleanPhoneNumber(_phoneCtrl.text.trim());
    final uri = Uri(
      scheme: 'sms',
      path: cleanPhone,
      queryParameters: {'body': text},
    );

    try {
      final launched = await launchUrl(uri);
      if (!launched) {
        await Share.share(text, subject: tr('Payment Reminder — {0}', [widget.debt.personName]));
      }
    } catch (_) {
      await Share.share(text, subject: tr('Payment Reminder — {0}', [widget.debt.personName]));
    }
  }

  Future<void> _shareAny() async {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty) return;
    await Share.share(text, subject: tr('Payment Reminder — {0}', [widget.debt.personName]));
  }

  void _copyToClipboard() {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    showNotice(context, tr('Message copied to clipboard'), error: false);
  }

  Future<void> _pickContact() async {
    final contact = await pickContact(context, ref);
    if (contact != null && mounted) setState(() => _phoneCtrl.text = contact.phone);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final debt = widget.debt;
    return FormSheet(
      title: debt.type == 'given' ? tr('Payment reminder') : tr('Payment acknowledgement'),
      subtitle: tr('{0}, {1} left', [debt.personName, formatMoney(debt.amount - debt.paidAmount)]),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final (template, label) in [
              (ReminderTemplate.urgent, tr('Urgent')),
              (ReminderTemplate.friendly, tr('Friendly')),
              (ReminderTemplate.formal, tr('Statement')),
              (ReminderTemplate.short, tr('Quick')),
              (ReminderTemplate.custom, tr('Custom')),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _selectedTemplate == template,
                onSelected: (_) => _onTemplateChanged(template),
              ),
          ],
        ),
        SheetLabel(
          tr('Message'),
          trailing: TextButton(onPressed: _copyToClipboard, child: Text(tr('Copy'))),
        ),
        TextField(
          controller: _messageCtrl,
          minLines: 4,
          maxLines: 9,
          style: AppTypography.bodyLarge.copyWith(color: me.ink),
          decoration: InputDecoration(hintText: tr('Type reminder message...')),
          onChanged: (_) {
            if (_selectedTemplate != ReminderTemplate.custom) {
              setState(() => _selectedTemplate = ReminderTemplate.custom);
            }
          },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            hintText: tr('Phone (optional)'),
            suffixIcon: IconButton(
              icon: const Icon(Icons.contacts_outlined),
              tooltip: tr('Pick from contacts'),
              onPressed: _pickContact,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: FilledButton(onPressed: _sendWhatsApp, child: const FittedBox(child: Text('WhatsApp')))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton(onPressed: _sendSMS, child: const Text('SMS'))),
            const SizedBox(width: 10),
            RoundButton(icon: Icons.share_outlined, label: tr('Share via other apps'), onTap: _shareAny),
          ],
        ),
      ],
    );
  }
}
