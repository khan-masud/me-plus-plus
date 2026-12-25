import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers/today_provider.dart';
import '../../../core/l10n/tr.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/dashboard_preferences_provider.dart';

class DailyInfo {
  const DailyInfo({required this.quote, required this.author, this.historicalEvent});

  final String quote;
  final String author;

  /// Null when it could not be loaded.
  final String? historicalEvent;
}

/// Kept in the app, so the quote works offline and nothing has to be asked.
const _quotes = [
  ('Well begun is half done.', 'Aristotle'),
  ('The journey of a thousand miles begins with a single step.', 'Lao Tzu'),
  ('He who has a why to live can bear almost any how.', 'Friedrich Nietzsche'),
  ('Do what you can, with what you have, where you are.', 'Theodore Roosevelt'),
  ('Fall seven times, stand up eight.', 'Japanese proverb'),
  ('You cannot cross the sea merely by standing and staring at the water.', 'Rabindranath Tagore'),
  ('Little strokes fell great oaks.', 'Benjamin Franklin'),
  ('Lost time is never found again.', 'Benjamin Franklin'),
  ('The best time to plant a tree was twenty years ago. The second best time is now.', 'Proverb'),
  ('Luck is what happens when preparation meets opportunity.', 'Seneca'),
  ('We suffer more often in imagination than in reality.', 'Seneca'),
  ('Whether you think you can or you think you cannot, you are right.', 'Henry Ford'),
  ('If there is no struggle, there is no progress.', 'Frederick Douglass'),
  ('Nothing in life is to be feared, it is only to be understood.', 'Marie Curie'),
  ('No act of kindness, no matter how small, is ever wasted.', 'Aesop'),
  ('Slow and steady wins the race.', 'Aesop'),
  ('Raise your words, not your voice.', 'Rumi'),
  ('Simplicity is the ultimate sophistication.', 'Proverb'),
  ('An early morning walk is a blessing for the whole day.', 'Henry David Thoreau'),
  ('Our life is frittered away by detail. Simplify, simplify.', 'Henry David Thoreau'),
  ('Opportunities multiply as they are seized.', 'Sun Tzu'),
  ('Genius is one percent inspiration and ninety-nine percent perspiration.', 'Thomas Edison'),
  ('A smooth sea never made a skilled sailor.', 'Proverb'),
  ('Small deeds done are better than great deeds planned.', 'Peter Marshall'),
];

/// For people who use the app in Bangla.
const _banglaQuotes = [
  ('যদি তোর ডাক শুনে কেউ না আসে, তবে একলা চলো রে।', 'রবীন্দ্রনাথ ঠাকুর'),
  ('চিত্ত যেথা ভয়শূন্য, উচ্চ যেথা শির।', 'রবীন্দ্রনাথ ঠাকুর'),
  ('সবার উপরে মানুষ সত্য, তাহার উপরে নাই।', 'চণ্ডীদাস'),
  ('একবার না পারিলে দেখ শতবার।', 'কালীপ্রসন্ন ঘোষ'),
  ('সকলের তরে সকলে আমরা, প্রত্যেকে আমরা পরের তরে।', 'কামিনী রায়'),
  ('কাঁটা হেরি ক্ষান্ত কেন কমল তুলিতে, দুঃখ বিনা সুখ লাভ হয় কি মহীতে?', 'কৃষ্ণচন্দ্র মজুমদার'),
  ('বিশ্বজোড়া পাঠশালা মোর, সবার আমি ছাত্র।', 'সুনির্মল বসু'),
  ('পরিশ্রম সৌভাগ্যের প্রসূতি।', 'প্রবাদ'),
  ('দশের লাঠি একের বোঝা।', 'প্রবাদ'),
  ('সময় ও স্রোত কারো জন্য অপেক্ষা করে না।', 'প্রবাদ'),
  ('সময়ের এক ফোঁড়, অসময়ের দশ ফোঁড়।', 'প্রবাদ'),
  ('সবুরে মেওয়া ফলে।', 'প্রবাদ'),
  ('ভাবিয়া করিও কাজ, করিয়া ভাবিও না।', 'প্রবাদ'),
  ('বিন্দু বিন্দু জলে সিন্ধু হয়।', 'প্রবাদ'),
  ('ইচ্ছা থাকলে উপায় হয়।', 'প্রবাদ'),
  ('কষ্ট না করলে কেষ্ট মেলে না।', 'প্রবাদ'),
];

(String, String) quoteFor(DateTime day) {
  final quotes = currentLanguage == AppLanguage.bangla ? _banglaQuotes : _quotes;
  return quotes[DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(2024)).inDays % quotes.length];
}

/// The same quote and event all day.
final dailyInfoProvider = FutureProvider<DailyInfo>((ref) async {
  final today = ref.watch(todayProvider);
  final showEvents = ref.watch(dashboardPreferencesProvider.select((p) => p.showDailyEvents));
  ref.watch(languageProvider);
  final (quote, author) = quoteFor(today);
  return DailyInfo(quote: quote, author: author, historicalEvent: showEvents ? await _eventFor(today) : null);
});

const _cacheKey = 'on_this_day_cache';

Future<String?> _eventFor(DateTime day) async {
  final prefs = await SharedPreferences.getInstance();
  final stamp = '${day.year}-${day.month}-${day.day}\n';
  final cached = prefs.getString(_cacheKey);
  if (cached != null && cached.startsWith(stamp)) return cached.substring(stamp.length);
  try {
    final month = day.month.toString().padLeft(2, '0');
    final date = day.day.toString().padLeft(2, '0');
    final response = await http
        .get(
          Uri.https('en.wikipedia.org', '/api/rest_v1/feed/onthisday/selected/$month/$date'),
          headers: {'User-Agent': 'MePlusPlus/2 (https://github.com/khan-masud/me-plus-plus)'},
        )
        .timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) return null;
    final text = pickEvent(jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>, day.year);
    if (text != null) await prefs.setString(_cacheKey, '$stamp$text');
    return text;
  } catch (_) {
    return null;
  }
}

/// One of the shorter events, a different one each year.
String? pickEvent(Map<String, dynamic> feed, int year) {
  final events = [
    for (final e in feed['selected'] as List? ?? const [])
      if (e['text'] is String && e['year'] != null) 'In ${e['year']}, ${e['text']}',
  ];
  if (events.isEmpty) return null;
  final short = events.where((e) => e.length < 180).toList();
  final from = short.isEmpty ? events : short;
  return from[year % from.length];
}
