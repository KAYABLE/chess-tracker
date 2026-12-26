import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/sheets_service.dart';
import '../services/theme_provider.dart';
import '../services/external_links.dart';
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
              if (sheetsService.errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  sheetsService.errorMessage!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () => context.read<SheetsService>().clearError(),
                  child: const Text('Dismiss'),
                ),
              ],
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
          leading: const Icon(Icons.link),
          title: const Text('Link Existing Sheet'),
          subtitle: const Text('Connect a sheet with its link or sheet ID'),
          trailing: const Icon(Icons.chevron_right),
          onTap: sheetsService.isLoading
              ? null
              : () => _showLinkSheetDialog(context),
        ),
        ListTile(
          leading: const Icon(Icons.payments_outlined),
          title: const Text('Fee per 4 classes'),
          subtitle: Text(
            sheetsService.feePerCycle > 0
                ? '${sheetsService.feePerCycle.toStringAsFixed(2)} per completed month'
                : 'Set the amount collected after 4 attended classes',
          ),
          trailing: const Icon(Icons.edit),
          onTap: () => _showFeeDialog(context, sheetsService),
        ),
        ListTile(
          leading: const Icon(Icons.auto_fix_high),
          title: const Text('Format / Upgrade Sheet'),
          subtitle: const Text('Add Dashboard, Payment History and Income tabs'),
          trailing: sheetsService.isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.chevron_right),
          onTap: sheetsService.spreadsheetId == null || sheetsService.isLoading
              ? null
              : () => context.read<SheetsService>().formatAndUpgradeSheet(),
        ),
        ListTile(
          leading: const Icon(Icons.drive_file_move),
          title: const Text('Open Google Drive'),
          subtitle: Text(
            sheetsService.spreadsheetId == null
                ? 'Browse your Drive'
                : 'Open the linked sheet in Drive',
          ),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => openDrive(sheetsService.spreadsheetId),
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
        ListTile(
          leading: const Icon(Icons.calendar_month),
          title: const Text('Class days'),
          subtitle: Text(
            sheetsService.classDays.isEmpty
                ? 'No class days selected'
                : sheetsService.classDays.map(_weekdayName).join(', '),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showClassDaysDialog(context, sheetsService),
        ),
      ],
    );
  }
}

Future<void> _showLinkSheetDialog(BuildContext context) async {
  final controller = TextEditingController();
  final sheetsService = context.read<SheetsService>();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Link existing sheet'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Google Sheets link or sheet ID',
            hintText: 'https://docs.google.com/spreadsheets/d/...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final input = controller.text;
              Navigator.pop(dialogContext);
              sheetsService.linkExistingSheet(input);
            },
            child: const Text('Link'),
          ),
        ],
      );
    },
  );
  controller.dispose();
}

Future<void> _showFeeDialog(
  BuildContext context,
  SheetsService sheetsService,
) async {
  final controller = TextEditingController(
    text: sheetsService.feePerCycle > 0
        ? sheetsService.feePerCycle.toStringAsFixed(2)
        : '',
  );
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Fee per 4 classes'),
      content: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Amount',
          hintText: 'Example: 40',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final amount = double.tryParse(controller.text.trim());
            if (amount == null || amount < 0) return;
            sheetsService.setFeePerCycle(amount);
            Navigator.pop(dialogContext);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
}

String _weekdayName(int weekday) {
  const names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return names[weekday - 1];
}

Future<void> _showClassDaysDialog(
  BuildContext context,
  SheetsService sheetsService,
) async {
  final selected = sheetsService.classDays.toSet();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            title: const Text('Class days'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var day = 1; day <= 7; day++)
                    CheckboxListTile(
                      title: Text(_weekdayName(day)),
                      value: selected.contains(day),
                      onChanged: (checked) {
                        setDialogState(() {
                          if (checked == true) {
                            selected.add(day);
                          } else {
                            selected.remove(day);
                          }
                        });
                      },
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  context.read<SheetsService>().setClassDays(selected);
                  Navigator.pop(dialogContext);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
}
