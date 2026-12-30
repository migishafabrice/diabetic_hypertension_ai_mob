# healthapp

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Test builds

A release build needs the server address, otherwise it only shows an error screen:

```bash
flutter build apk --release --dart-define=BACKEND_API_URL=https://your-test-server
```

Use an `https://` address: the app sends passwords and health data. The `.env` file is not read by the app.

## Signing key

Without your own key, release builds are signed with this computer's debug key. Create a key before
giving the app to testers, because a phone only accepts updates signed with the same key:

```bash
cd android
keytool -genkeypair -v -keystore diacare-release.jks -alias diacare -keyalg RSA -keysize 2048 -validity 10000
```

Then create `android/key.properties`:

```properties
storeFile=diacare-release.jks
storePassword=your-password
keyAlias=diacare
keyPassword=your-password
```

Git ignores both files. Keep a backup somewhere safe: a lost key cannot be replaced.

## Data on the phone

Health records are stored in an encrypted database (SQLCipher), and its key is kept in the phone's
secure storage. To test this on a phone or emulator:

```bash
flutter test integration_test/encrypted_database_test.dart
```

The desktop builds are for development only and do not encrypt.
