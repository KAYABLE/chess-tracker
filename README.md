# Chess Tracker

Chess Tracker is a Flutter app for chess coaches who want one simple place to record attendance, track student progress, and manage four-class payment cycles through Google Sheets.

## Demo

Screenshots below were captured from the Android app. Student names and account details have been redacted for privacy.

### Attendance

![Attendance screen](docs/screenshots/attendance-demo.png)

Mark students present with one tap. Students left unchecked are saved as absent for that class. Payment reminders and unpaid-month indicators appear beside the relevant student.

### Navigation

![App navigation](docs/screenshots/navigation.png)

The app is organized into Attendance, Manage Students, Leaderboard, and Settings.

### Sheet management

![Sheet management settings](docs/screenshots/settings-demo.png)

Settings includes the fee per four classes and a one-tap sheet formatter that adds the management tabs to an existing Google Sheet.

## Features

- Daily attendance with explicit Present/Absent records
- Scheduled class-day backfilling for missed attendance sessions
- Custom numeric and text performance fields
- Student profiles with attendance history, photos, and growth charts
- Leaderboard based on selected performance criteria
- Monthly payment cycles: four attended classes become one payable month
- Local payment reminder when a student reaches four classes
- Paid button with paid date tracking
- Unpaid and payment-due indicators beside students
- Google Sheets workbook management with:
  - `Students` — student master list
  - `Payments` — source payment ledger
  - `Payment History` — readable payment-history view
  - `Dashboard` — current-month attendance, payment, and income summary
  - `Income` — teacher income and outstanding income by month
  - Individual student tabs — detailed attendance and performance history
- Fee-per-four-classes setting for income calculations
- AMOLED dark mode
- Local student photo storage

## Payment model

Each student has one payment record per month. The monthly record contains:

| Field | Meaning |
| --- | --- |
| Student ID | Stable student identifier |
| Student Name | Student display name |
| Month | `YYYY-MM` payment month |
| Classes Attended | Present classes counted for that month |
| Payment Status | `Unpaid` or `Paid` |
| Fee per 4 Classes | Amount configured in Settings |
| Paid Date | Date the cycle was marked paid |

The app only enables payment after four attended classes. Saving the same day again does not double-count the class.

## Getting started

### Requirements

- Flutter SDK with Android support
- Android Studio or an Android device with USB debugging enabled
- A Google account
- Google Sheets API and Google Drive API access

### Install dependencies

```bash
flutter pub get
```

### Configure Google APIs

1. Create or select a project in [Google Cloud Console](https://console.cloud.google.com).
2. Enable **Google Sheets API** and **Google Drive API**.
3. Configure an OAuth client for the Android application.
4. Add the app package and signing SHA-1 to the OAuth configuration.
5. Add the Google account as a test user if the OAuth app is still in testing.

### Run on Android

```bash
flutter devices
flutter run -d <device-id>
```

### Build a release APK

For a normal 64-bit Android phone build:

```bash
flutter build apk --release --target-platform android-arm64
```

The generated APK is placed at:

```text
build/app/outputs/flutter-apk/app-release.apk
```

The current production build is also available from the [v0.1.0 GitHub release](https://github.com/KAYABLE/chess-tracker/releases/tag/v0.1.0).

## Typical workflow

1. Sign in with Google from Settings.
2. Create a new sheet or link an existing Google Sheet.
3. Set the fee per four classes.
4. Tap **Format / Upgrade Sheet** to add the Dashboard, Payment History, and Income tabs.
5. Add students from Manage Students.
6. Choose class days in Settings.
7. Mark attendance after each class and tap **Save Attendance**.
8. When a student reaches four attended classes, mark the cycle **Paid**.
9. Use the Dashboard and Income tabs to review the month and teacher earnings.

## Project structure

```text
lib/
├── main.dart
├── screens/
│   ├── attendance_screen.dart
│   ├── manage_students_screen.dart
│   ├── manage_fields_screen.dart
│   ├── leaderboard_screen.dart
│   ├── leaderboard_criteria_screen.dart
│   ├── student_profile_screen.dart
│   └── settings_screen.dart
└── services/
    ├── sheets_service.dart
    ├── google_auth_client.dart
    ├── external_links.dart
    └── theme_provider.dart
```

## Tech stack

- Flutter and Dart
- Google Sheets API v4
- Google Drive API
- Provider
- `fl_chart`
- `image_picker`
- `flutter_local_notifications`
- `shared_preferences`

## Current limitations

- Google Sheets access requires an internet connection.
- Student photos are stored locally on the device.
- The fee setting is currently shared across students; per-student fees can be added later if needed.
- The app currently targets Android; iOS setup will require Apple signing and platform-specific OAuth configuration.

## License

MIT License — see `LICENSE` if present.
