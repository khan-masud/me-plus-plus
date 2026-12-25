import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// How long texts look when they are read: diary entries and previews.
MarkdownStyleSheet readingStyle(BuildContext context) {
  final me = context.me;
  return MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
    p: AppTypography.noteContent.copyWith(color: me.ink),
    listBullet: AppTypography.noteContent.copyWith(color: me.ink),
    a: TextStyle(color: me.accent),
    h1: AppTypography.headingLarge.copyWith(color: me.ink),
    h2: AppTypography.headingMedium.copyWith(color: me.ink),
    h3: AppTypography.headingSmall.copyWith(color: me.ink),
    blockSpacing: 12,
    blockquotePadding: const EdgeInsets.all(14),
    blockquoteDecoration: BoxDecoration(color: me.fill, borderRadius: BorderRadius.circular(12)),
    horizontalRuleDecoration: BoxDecoration(border: Border(top: BorderSide(color: me.line))),
  );
}
