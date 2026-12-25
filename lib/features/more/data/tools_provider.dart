import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/tr.dart';

class ToolItem {
  final String id;
  final String _label;
  final String _description;
  final IconData icon;
  final String route;
  final List<String> searchKeywords;

  const ToolItem({
    required this.id,
    required String label,
    required String description,
    required this.icon,
    required this.route,
    required this.searchKeywords,
  })  : _label = label,
        _description = description;

  String get label => tr(_label);
  String get description => tr(_description);

  /// Finds the tool by its English name as well.
  bool matches(String query) => [label, description, _label, _description, ...searchKeywords]
      .any((text) => text.toLowerCase().contains(query));
}

const allAppTools = <ToolItem>[
  ToolItem(
    id: 'diary',
    label: 'Diary',
    description: 'What happened, and how it felt',
    icon: Icons.menu_book_rounded,
    route: '/diary',
    searchKeywords: ['diary', 'daily', 'notes', 'journal', 'writing', 'reflection', 'memories'],
  ),
  ToolItem(
    id: 'notes',
    label: 'Notes',
    description: 'With folders, older versions and PDF',
    icon: Icons.note_alt_outlined,
    route: '/notes',
    searchKeywords: ['notes', 'docs', 'text', 'markdown', 'draft', 'writing'],
  ),
  ToolItem(
    id: 'links',
    label: 'Links',
    description: 'Pages to read or keep',
    icon: Icons.link_rounded,
    route: '/links',
    searchKeywords: ['links', 'bookmarks', 'urls', 'web', 'save', 'reading'],
  ),
  ToolItem(
    id: 'calendar',
    label: 'Calendar',
    description: 'Tasks, money, habits and diary by day',
    icon: Icons.calendar_month_rounded,
    route: '/calendar',
    searchKeywords: ['calendar', 'events', 'schedule', 'agenda', 'month', 'date'],
  ),
  ToolItem(
    id: 'routines',
    label: 'Routines',
    description: 'Things you do in the same order every day',
    icon: Icons.repeat_rounded,
    route: '/routines',
    searchKeywords: ['routine', 'morning', 'evening', 'steps', 'daily'],
  ),
  ToolItem(
    id: 'habits',
    label: 'Habits',
    description: 'Things to do again and again',
    icon: Icons.trending_up_rounded,
    route: '/habits',
    searchKeywords: ['habits', 'streak', 'tracker', 'daily', 'routine', 'goals'],
  ),
  ToolItem(
    id: 'debts',
    label: 'Debts',
    description: 'Who owes whom, and reminders',
    icon: Icons.handshake_outlined,
    route: '/debts',
    searchKeywords: ['debts', 'money', 'loans', 'borrow', 'lend', 'settle', 'khata'],
  ),
  ToolItem(
    id: 'pomodoro',
    label: 'Pomodoro',
    description: 'Work and breaks on a timer',
    icon: Icons.hourglass_bottom_rounded,
    route: '/pomodoro',
    searchKeywords: ['pomodoro', 'focus', 'work', 'session', 'timer', 'break'],
  ),
  ToolItem(
    id: 'stopwatch',
    label: 'Stopwatch',
    description: 'With laps',
    icon: Icons.timer_outlined,
    route: '/stopwatch',
    searchKeywords: ['stopwatch', 'timer', 'lap', 'clock', 'time', 'split'],
  ),
  ToolItem(
    id: 'birthdays',
    label: 'Birthdays',
    description: 'Reminders and wishes on WhatsApp',
    icon: Icons.cake_outlined,
    route: '/birthdays',
    searchKeywords: ['birthdays', 'bday', 'anniversary', 'special', 'wish', 'cake'],
  ),
  ToolItem(
    id: 'contacts',
    label: 'Contacts',
    description: 'People in your debts and birthdays',
    icon: Icons.contact_phone_outlined,
    route: '/contacts',
    searchKeywords: ['contacts', 'people', 'phone', 'friends', 'directory', 'phonebook'],
  ),
  ToolItem(
    id: 'settings',
    label: 'Settings',
    description: 'Lock, language, backup, reminders',
    icon: Icons.settings_outlined,
    route: '/settings',
    searchKeywords: ['settings', 'config', 'preferences', 'backup', 'lock', 'theme'],
  ),
  ToolItem(
    id: 'report_issue',
    label: 'Report a problem',
    description: 'Tell us on GitHub',
    icon: Icons.bug_report_outlined,
    route: 'https://github.com/khan-masud/me-plus-plus/issues/new',
    searchKeywords: ['bug', 'report', 'issue', 'feature', 'request', 'github', 'suggest', 'feedback'],
  ),
];

/// Ids of the tools that stand first in More.
final pinnedToolsProvider = NotifierProvider<PinnedTools, Set<String>>(PinnedTools.new);

class PinnedTools extends Notifier<Set<String>> {
  static const _key = 'user_pinned_tools';

  @override
  Set<String> build() {
    SharedPreferences.getInstance().then((prefs) => state = {...?prefs.getStringList(_key)});
    return const {};
  }

  Future<void> toggle(String id) async {
    state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};
    await (await SharedPreferences.getInstance()).setStringList(_key, state.toList());
  }
}
