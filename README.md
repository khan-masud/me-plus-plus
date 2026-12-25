<div align="center">

<img src="assets/logo.png" width="96" alt="">

# Me++

Tasks, routines, money, notes and diary in one Android app. In English and Bangla.

[![Latest release](https://img.shields.io/github/v/release/khan-masud/me-plus-plus?label=Download&color=2563EB)](https://github.com/khan-masud/me-plus-plus/releases/latest)
[![Check](https://github.com/khan-masud/me-plus-plus/actions/workflows/check.yml/badge.svg)](https://github.com/khan-masud/me-plus-plus/actions/workflows/check.yml)
[![Android 7.0+](https://img.shields.io/badge/Android-7.0%2B-34D399?logo=android&logoColor=white)](https://github.com/khan-masud/me-plus-plus/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-F59E0B)](LICENSE)

[Download the APK](https://github.com/khan-masud/me-plus-plus/releases/latest) • [Changelog](CHANGELOG.md) • [Report a problem](https://github.com/khan-masud/me-plus-plus/issues)

</div>

Everything you write is stored on your phone. There is no account and there are no ads.

## Features

**Today**: your week, the plan of the day on one line, the next thing to do, weather with air quality and UV index, a quote, a search across the whole app, and an Android home screen widget with today's tasks.

**Tasks**: due dates, reminders, three priority levels, subtasks, tags, repeating tasks, manual order, grouped by day.

**Routines**: steps with times for chosen days of the week, a player that guides you through them, streaks and a monthly heatmap.

**Habits**: a daily goal or a number of days per week, streaks and reminders.

**Money**: income and expenses, wallets (cash, bank, bKash, Nagad, cards), transfers, monthly and category budgets, repeating entries, what you can still spend each day, receipt photos, your own categories, 16 currencies, CSV export, and a calculator.

**Debts**: money lent and borrowed, part payments, due date reminders, and ready messages for WhatsApp or SMS.

**Notes**: Markdown with tables, checklists, code, colours and photos, folders, the last 10 versions of each note, PDF export.

**Diary**: mood, tags, places, templates, locked entries, and what you wrote on this day in earlier years.

**More**: calendar of everything, links saved from the share menu, Pomodoro timer, stopwatch, birthdays, contacts.

## Privacy

- **App lock**: a 4-digit PIN, with fingerprint or face if you like. A recovery code resets a forgotten PIN. The lock keeps people out of the app; the database file itself is not encrypted.
- **Backups**: one file with all data and photos, which you can protect with a password (AES-256). Me++ also keeps copies on the phone for the last 5 days of use, without photos. There is no cloud sync, but a backup can be sent to Google Drive or any other app.
- **Trash**: deleted items can be restored for 30 days.

These are the only times the app goes online:

| What | Where | When |
|---|---|---|
| Weather | open-meteo.com, with your approximate location | after you allow the location |
| On this day in history | Wikipedia | unless you turn it off |
| Preview of a link | the linked website, and Google for its icon | when you save or show a link |
| Pictures with a web address in your notes | that website | when you open the note |
| Update check | GitHub | once a day, or when you ask |
| Crash and usage reports | Google Firebase | only if you turn them on |

## Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.44.9, Java 17 and the Android SDK.

```bash
git clone https://github.com/khan-masud/me-plus-plus.git
```

```bash
cd me-plus-plus && flutter pub get && flutter run
```

No keys or `.env` file are needed. Your own build is signed with the debug key, so it cannot be installed over the published app.

After changing a table in `lib/core/database/app_database.dart`:

```bash
dart run build_runner build --delete-conflicting-outputs
```

### Tests

```bash
flutter test
```

The tests in `test/layout` open every screen on small phones, in dark mode, with large text and in Bangla, and fail when something is cut off. To look at the screens in `test/layout/shots`:

```bash
flutter test test/layout --dart-define=SHOTS=true --update-goldens
```

### Where things are

```
lib/core        database, reminders, backup, theme, texts, shared widgets
lib/features    one folder per part of the app
lib/providers   settings, app lock, profile
android         home screen widget and other native code
```

It is written with [Riverpod](https://riverpod.dev) for state and [Drift](https://drift.simonbinder.eu) (SQLite) for storage. New texts go through `tr()`, with the Bangla in `lib/core/l10n/bn.dart`.

### Release

1. Set the version in `pubspec.yaml` and describe it in `CHANGELOG.md`.
2. Push a tag with the same version, such as `v2.1.0`. GitHub Actions tests, signs and publishes the APK.

The signing key comes from the repository secrets `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD` and `KEY_ALIAS`. `GOOGLE_SERVICES_JSON` is optional.

## Contributing

Bug reports and pull requests are welcome.

## License

[MIT](LICENSE), by [Abdullah Al Masud](https://github.com/khan-masud). The fonts [Geist](assets/fonts/OFL-Geist.txt) and [Anek Bangla](assets/fonts/OFL-AnekBangla.txt) are under the SIL Open Font License.
