# Chess Tracker

A Flutter mobile app for chess coaches to track student attendance, performance metrics, payment cycles, and growth trends via Google Sheets integration.

## Features

- **Attendance Tracking** — Mark students present/absent per session with a single tap
- **Custom Performance Metrics** — Define and track any scoring parameters (e.g., arrangement accuracy /10, attention /5, remarks)
- **Growth Graphs** — Visualize individual student progress over time with interactive line charts per metric
- **Leaderboard** — Rank students by selected growth metrics, highlight top 3 performers
- **Payment Reminders** — Local notifications when a student completes their class threshold (e.g., every 4 classes)
- **Student Profiles** — Photo storage, attendance history, and personalized progress tracking
- **Dark Mode** — True AMOLED black theme option for power savings
- **Google Sheets Integration** — All data synced to your own Google Sheet, queryable and editable anytime

## Tech Stack

- **Flutter** (Dart) — Cross-platform mobile framework
- **Google Sheets API v4** — Data storage and sync
- **Provider** — State management (ChangeNotifier pattern)
- **fl_chart** — Beautiful line charts for growth graphs
- **image_picker** — Camera and gallery photo selection
- **path_provider** — Local file storage for student photos
- **flutter_local_notifications** — On-device reminders (no server needed)
- **shared_preferences** — Local configuration and caching
- **google_sign_in** — Secure Google account authentication

## Getting Started

### Prerequisites
- Flutter SDK (3.44+)
- Android Studio or VS Code with Flutter extension
- A Google account (for Google Sheets integration)
- Dartium/Chrome (for DevTools, optional)

### Setup

1. **Clone the repo:**
```bash
   git clone https://github.com/<your-username>/chess-tracker.git
   cd chess-tracker
```

2. **Install dependencies:**
```bash
   flutter pub get
```

3. **Google Cloud Console setup (one-time):**
   - Go to [Google Cloud Console](https://console.cloud.google.com)
   - Create a new project ("Chess Tracker")
   - Enable **Google Sheets API** and **Google Drive API**
   - Create an **OAuth 2.0 Client ID** for Android
   - Get your app's SHA-1 fingerprint:
```bash
     cd android && ./gradlew signingReport
```
   - Add the fingerprint + package name to your OAuth credentials in Console
   - Add yourself as a test user in the OAuth consent screen

4. **Run the app:**
```bash
   flutter run -d <device-id>
```
   (find device ID with `adb devices` or `flutter devices`)

### How It Works

1. **Sign in** with your Google account (one-time, cached locally)
2. **Configure** your custom metrics in Settings → Enter Other Data
3. **Add students** in Manage Students
4. **Mark attendance** daily in Attendance — tap checkboxes, enter scores, save
5. **View progress** via individual student profiles or the leaderboard
6. **Get payment reminders** automatically when students hit their class thresholds

All data lives in a Google Sheet you control — sync is automatic and seamless.

## What I Learned

Building this app from scratch taught me:

- **Async/await patterns** in Dart for handling API calls without freezing the UI
- **State management at scale** using Provider's ChangeNotifier pattern across 5+ screens
- **Google API integration** — authentication, read/write operations, error handling
- **Local persistence** — SharedPreferences, file I/O, proper cleanup
- **Mobile UX** — responsive layouts, gesture handling, notifications, dark mode
- **Debugging** — crash logs, silent failures, race conditions in async code
- **Architecture** — separating data (SheetsService) from UI (screens) for testability and maintainability

## Project Structure

lib/
├── main.dart                           # App entry point, theme + Provider setup
├── screens/
│   ├── attendance_screen.dart          # Daily check-in UI
│   ├── manage_students_screen.dart     # Student roster management
│   ├── manage_fields_screen.dart       # Define custom metrics
│   ├── leaderboard_screen.dart         # Ranked student view
│   ├── student_profile_screen.dart     # Individual student details + graph
│   ├── settings_screen.dart            # Google sign-in, sheet creation
│   └── leaderboard_criteria_screen.dart # Configure ranking parameters
├── services/
│   ├── sheets_service.dart             # Google Sheets API wrapper (SheetsService)
│   ├── google_auth_client.dart         # Auth interceptor for API calls
│   └── theme_provider.dart             # Dark mode toggle

## Known Limitations / Future Work

- Payment tracking is notification-only (no ledger/invoice system yet)
- Student photos are local-only (not visible in the Sheet itself)
- No offline mode — requires internet for Google Sheets sync
- No export/reporting features yet (could add PDF report generation)
- Single timezone assumption (assumes all classes in your local timezone)

## Contributing

This is a personal project for portfolio purposes, but feel free to fork it and adapt for your own coaching needs!

## License

MIT License — see LICENSE file for details.

---

**Questions?** Feel free to open an issue or reach out.

Built with ❤️ and Flutter.