# Carrot Stride

Carrot Stride is a Flutter walking RPG. Train Umas with real steps, recruit one through each 25,000-step gate, grow food in your garden, and enter offline daily races or online invite races.

[Download the signed Android APK](https://carrot-stride.carrot-stride-races-257b32.workers.dev/).

## Build Android

Install Flutter with Dart 3.12 or later and Android SDK 36. Run:

~~~sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release --dart-define=CARROT_SERVER=https://carrot-stride.carrot-stride-races-257b32.workers.dev
~~~

For updates to an existing installation, sign with the same Android key. The repository has no production signing keys. The signed release is hosted separately at the download link above.

## Build iPhone

With Flutter and Xcode on a Mac, run flutter pub get, open ios/Runner.xcworkspace, and configure the Runner signing team. The project includes the HealthKit entitlement and targets iOS 15 or later. A signed build and an iPhone test are still required.

## Run the cloud server

See [cloud/README.md](cloud/README.md) for invite races and APK hosting on Cloudflare Workers and D1. The repository includes database migrations and test fixtures. APK assets and deployment IDs are configured separately.
