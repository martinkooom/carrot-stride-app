# Carrot Stride

Carrot Stride is a Flutter walking RPG. Train Umas with real steps, browse daily totals in the monthly step calendar, earn permanent career trophies and stepping milestones, grow food in your garden, and enter offline or online invite races.

[Download the latest signed Android APK from GitHub Releases](https://github.com/martinkooom/carrot-stride-app/releases/latest).

## Build Android

Install Flutter with Dart 3.12 or later and Android SDK 36. Run:

~~~sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release --dart-define=CARROT_SERVER=https://carrot-stride.carrot-stride-races-257b32.workers.dev
~~~

For updates to an existing installation, sign with the same Android key. The repository has no production signing keys. The signed APK is attached to each Android release on GitHub.

## Build iPhone

With Flutter and Xcode on a Mac, run flutter pub get, open ios/Runner.xcworkspace, and configure the Runner signing team. The project includes the HealthKit entitlement and targets iOS 15 or later. In Xcode, select your Apple signing team and a unique bundle identifier if needed. Build a signed archive with flutter build ipa and test HealthKit on a physical iPhone. Android and iPhone players use the same live server and can exchange invite codes once both have an installed build. An iPhone release has yet to be signed and tested.

## Run the cloud server

See [cloud/README.md](cloud/README.md) for invite races and APK hosting on Cloudflare Workers and D1. The repository includes database migrations and test fixtures. APK assets and deployment IDs are configured separately.
