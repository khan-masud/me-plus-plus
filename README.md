<div align="center">

# Me++

[![Me++: tasks, habits, routines, money, notes and diary in one free Android app](docs/social-preview.png)](https://github.com/khan-masud/me-plus-plus/releases/latest)

[![Latest release](https://img.shields.io/github/v/release/khan-masud/me-plus-plus?label=Download&color=1D63ED)](https://github.com/khan-masud/me-plus-plus/releases/latest)
[![Check](https://github.com/khan-masud/me-plus-plus/actions/workflows/check.yml/badge.svg)](https://github.com/khan-masud/me-plus-plus/actions/workflows/check.yml)
[![Android 7.0+](https://img.shields.io/badge/Android-7.0%2B-1D63ED?logo=android&logoColor=white)](https://github.com/khan-masud/me-plus-plus/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-1D63ED)](LICENSE)

[Download the APK](https://github.com/khan-masud/me-plus-plus/releases/latest) | [বাংলা](README.bn.md) | [Questions](#questions) | [Changelog](CHANGELOG.md)

</div>

**Me++ is a free, open source life management app for Android.** It puts a to-do list, habit tracker, daily routines, expense tracker, notes and a diary in one app that works offline. There is no account and there are no ads, and everything you write is stored on your phone. It is in English and Bangla.

## Screenshots

| Today | Tasks | Money |
|:---:|:---:|:---:|
| <img src="docs/screenshots/today.png" width="250" alt="Today screen of Me++ with the week, the plan of the day and the next routine step"> | <img src="docs/screenshots/tasks.png" width="250" alt="To-do list in Me++ grouped by today, tomorrow and the next 7 days"> | <img src="docs/screenshots/money.png" width="250" alt="Expense tracker in Me++ with wallets, spending this week and a safe amount per day"> |
| **Habits** | **Diary** | **Calendar** |
| <img src="docs/screenshots/habits.png" width="250" alt="Habit tracker in Me++ with the last seven days and streaks"> | <img src="docs/screenshots/diary.png" width="250" alt="Diary in Me++ with a mood chart of two weeks"> | <img src="docs/screenshots/calendar.png" width="250" alt="Calendar in Me++ with tasks, money and habits of each day"> |

The names and amounts are made up.

## Features

### Today

A day planner that shows your week, the plan of the day on one line and the next thing to do, which you finish with a slide. With weather, air quality and UV index, one search for the whole app, and a home screen widget.

### Tasks and to-do lists

Due dates, reminders, priorities, subtasks, tags and repeating tasks, grouped by day.

### Money and budgets

An expense tracker with wallets for cash, bank, bKash, Nagad and cards. It shows what you can still spend each day, with monthly and category budgets, transfers, repeating entries, receipt photos, 16 currencies and CSV export.

### Habits and routines

Daily habits, or a number of days a week, with streaks and reminders. Forgot to tick yesterday? You still can. Routines are steps with times, and a player guides you through them.

### Diary

One entry a day with mood, place, tags and templates, entries locked with your PIN, and what you wrote on this day in earlier years.

### Debts

Money lent and borrowed, part payments, reminders before the due date, and ready messages for WhatsApp or SMS.

### Notes

Markdown with tables, checklists, code, colours and photos, folders, the last 10 versions of each note, and PDF export.

### Calendar

Tasks, money, habits, diary, debts and birthdays of a day in one place.

### And also

A Pomodoro timer, a stopwatch, links saved from the share menu, birthdays, contacts and a calculator.

## Install

1. Download `app-release.apk` from the [latest release](https://github.com/khan-masud/me-plus-plus/releases/latest) on your phone.
2. Open the file. Android asks once to allow installs from your browser or file manager.

You need Android 7.0 or newer. Updates install over the version you have and keep your data.

## Privacy

- **App lock**: a 4-digit PIN, with fingerprint or face if you like. A recovery code resets a forgotten PIN. The lock keeps people out of the app; the database file itself is not encrypted.
- **Backups**: one file with all data and photos, which you can protect with a password (AES-256). Me++ also keeps copies on the phone for the last 5 days of use, without photos.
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

## Questions

### Is Me++ free?

Yes. Me++ is free and open source under the MIT license. It has no ads, no subscription and no account.

### Does Me++ work without internet?

Yes. Tasks, habits, routines, money, notes and diary are stored on the phone and work offline. Only the weather, history events, link previews, web pictures in notes and the update check need a connection.

### Which phones does it run on?

Android 7.0 or newer. There is no iPhone version.

### How do I install it?

Download `app-release.apk` from the latest release on GitHub and open it on your phone. Android asks once to allow installs from your browser or file manager.

### Can I use Me++ in Bangla?

Yes, from version 2.1.0. The whole app is in English and Bangla (বাংলা), and you choose the language in Settings.

### Does it connect to my bank, bKash or Nagad account?

No. You make a wallet for each of them and write down what comes in and goes out. Me++ never asks for a bank or mobile banking login.

### Where is my data, and how do I move it to a new phone?

In a database on your phone. Make a backup in Settings, send the file to the new phone or to Google Drive, and restore it there. The backup holds your data and photos and can have a password.

### Does Me++ sync between devices?

No. There is no cloud sync. A backup file is the way to move your data.

## Contributing

Bug reports, ideas and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) shows how to build the app, run the tests and find your way in the code. Me++ is written in [Flutter](https://flutter.dev) with [Riverpod](https://riverpod.dev) and [Drift](https://drift.simonbinder.eu) (SQLite).

## License

[MIT](LICENSE), by [Abdullah Al Masud](https://github.com/khan-masud). The fonts [Geist](assets/fonts/OFL-Geist.txt) and [Anek Bangla](assets/fonts/OFL-AnekBangla.txt) are under the SIL Open Font License.
