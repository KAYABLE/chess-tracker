import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/sheets_service.dart';
import '../services/theme_provider.dart';
import 'manage_fields_screen.dart';
import 'leaderboard_criteria_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sheetsService = context.watch<SheetsService>();

    if (sheetsService.currentUser == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Sign in to connect your Google account',
                style: TextStyle(fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              sheetsService.isLoading
                  ? const CircularProgressIndicator()
                  : ElevatedButton.icon(
                      onPressed: () => context.read<SheetsService>().signIn(),
                      icon: const Icon(Icons.login),
                      label: const Text('Sign in with Google'),
                    ),
            ],
          ),
        ),
      );
    }

    final currentUser = sheetsService.currentUser!;
    return ListView(
      children: [
        ListTile(
          leading: CircleAvatar(
            backgroundImage: currentUser.photoUrl != null
                ? NetworkImage(currentUser.photoUrl!)
                : null,
            child: currentUser.photoUrl == null
                ? const Icon(Icons.person)
                : null,
          ),
          title: Text(currentUser.email),
          trailing: TextButton(
            onPressed: () => context.read<SheetsService>().signOut(),
            child: const Text('Sign out'),
          ),
        ),
        if (sheetsService.errorMessage != null)
          ListTile(
            title: Text(sheetsService.errorMessage!, style: const TextStyle(color: Colors.red)),
            trailing: IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () => context.read<SheetsService>().clearError(),
            ),
          ),
        const Divider(),
        Consumer<ThemeProvider>(
          builder: (context, themeProvider, _) {
            return SwitchListTile(
              title: const Text('Dark Mode (AMOLED)'),
              subtitle: const Text('Pure black dark theme'),
              value: themeProvider.isDarkMode,
              onChanged: (value) => themeProvider.toggleTheme(value),
              secondary: const Icon(Icons.dark_mode),
            );
          },
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.add_box),
          title: const Text('Create New Sheet'),
          subtitle: Text(
            sheetsService.spreadsheetId == null
                ? 'No sheet linked yet'
                : 'Linked: ${sheetsService.spreadsheetId}',
          ),
          trailing: sheetsService.isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
          onTap: sheetsService.isLoading ? null : () => context.read<SheetsService>().createNewSheet(),
        ),
        ListTile(
          leading: const Icon(Icons.tune),
          title: const Text('Enter Other Data'),
          subtitle: const Text('Define your tracked parameters'),
          trailing: const Icon(Icons.chevron_right),
          onTap: sheetsService.spreadsheetId == null
              ? null
              : () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ManageFieldsScreen(),
                    ),
                  );
                },
        ),
        ListTile(
          leading: const Icon(Icons.checklist),
          title: const Text('Headings to consider for growth'),
          subtitle: const Text('Choose which columns affect the leaderboard'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const LeaderboardCriteriaScreen()),
              );
          },
        ),
      ],
    );
  }
}