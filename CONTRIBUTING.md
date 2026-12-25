# Contributing to Me++

Bug reports, ideas and pull requests are welcome, in English or Bangla.

- **Something is broken, or you miss something**: [open an issue](https://github.com/khan-masud/me-plus-plus/issues/new/choose).
- **You want to change the code**: for anything larger than a small fix, open an issue first. `flutter analyze` and `flutter test` must pass, and GitHub checks both on every pull request.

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

## Tests

```bash
flutter test
```

The tests in `test/layout` open every screen on small phones, in dark mode, with large text and in Bangla, and fail when something is cut off. To look at the screens in `test/layout/shots`:

```bash
flutter test test/layout --dart-define=SHOTS=true --update-goldens
```

## Where things are

```
lib/core        database, reminders, backup, theme, texts, shared widgets
lib/features    one folder per part of the app
lib/providers   settings, app lock, profile
android         home screen widget and other native code
```

It is written with [Riverpod](https://riverpod.dev) for state and [Drift](https://drift.simonbinder.eu) (SQLite) for storage. New texts go through `tr()`, with the Bangla in `lib/core/l10n/bn.dart`.

## Screenshots of the README

They are made from made-up data, in `docs/screenshots`:

```bash
flutter test test/readme_shots_test.dart --dart-define=SHOTS=true --update-goldens
```

## Release

1. Set the version in `pubspec.yaml` and describe it in `CHANGELOG.md`.
2. Push a tag with the same version, such as `v2.1.0`. GitHub Actions tests, signs and publishes the APK.

The signing key comes from the repository secrets `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD` and `KEY_ALIAS`. `GOOGLE_SERVICES_JSON` is optional.
