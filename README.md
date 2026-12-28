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
