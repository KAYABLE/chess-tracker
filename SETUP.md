# Detailed Setup Guide

## Google Cloud Console Configuration

This is the trickiest part — follow carefully:

1. Go to https://console.cloud.google.com
2. Create a new project (top-left dropdown, "New Project")
3. Name it "Chess Tracker", click Create
4. Wait ~1 min for the project to initialize
5. In the top search bar, search for "Google Sheets API"
   - Click it, click "Enable"
6. Search again for "Google Drive API"
   - Click it, click "Enable"
7. Go to "APIs & Services" → "OAuth consent screen" (left sidebar)
   - User Type: External
   - Fill in app name, your email, save
   - Under "Test users", click "Add Users" and add your Google email
8. Go to "APIs & Services" → "Credentials" (left sidebar)
   - Click "Create Credentials" → "OAuth Client ID"
   - Application Type: Android
   - **Package name**: `com.example.attendance_app` (or whatever you changed it to in `android/app/build.gradle.kts`)
   - **SHA-1 fingerprint**: Run this to get it:
```bash
     cd android
     ./gradlew signingReport
```
     Copy the SHA1 value from the debug variant
   - Click Create
9. You're done! The app can now sign in.

## Running the App

```bash
# Check connected devices
flutter devices

# Run on a specific device
flutter run -d <device-id>

# Run in release mode (faster, no debug banner)
flutter run -d <device-id> --release
```

## Building an APK for Distribution

```bash
flutter build apk --release
# APK will be at: build/app/outputs/flutter-apk/app-release.apk
```

## Troubleshooting

**"Invalid resource ID" errors on startup?**
- Ignore them — they're from the phone OS, not your app. App will still work fine.

**"Sign-in error: User cancelled"?**
- Normal. Just tap the sign-in button again.

**Students/attendance not saving?**
- Check you're signed in (Settings screen should show your email)
- Check you created a Google Sheet (Settings → "Create New Sheet")
- Check your internet connection

**Photos not showing?**
- Make sure you tapped "Add Photo" and selected an image
- Check Settings → "Enter Other Data" to make sure your fields were synced
- Try closing the app completely and reopening (cold start)