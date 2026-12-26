import 'package:material_ui/material_ui.dart';
import 'screens/attendance_screen.dart';
import 'screens/manage_students_screen.dart';
import 'screens/leaderboard_screen.dart';
import 'package:provider/provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'screens/settings_screen.dart';
import 'services/sheets_service.dart';
import 'services/theme_provider.dart';
import 'services/external_links.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initializationSettings =
      InitializationSettings(android: initializationSettingsAndroid);
  
  await flutterLocalNotificationsPlugin.initialize(settings: initializationSettings);

  runApp(const ChessTrackerApp());
}

class ChessTrackerApp extends StatelessWidget {
  const ChessTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SheetsService()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'Chess Tracker',
            themeMode: themeProvider.themeMode,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
              useMaterial3: true,
            ),
            darkTheme: ThemeData.dark().copyWith(
              scaffoldBackgroundColor: Colors.black,
              colorScheme: const ColorScheme.dark(
                primary: Colors.indigo,
                secondary: Colors.indigoAccent,
                surface: Colors.black,
              ),
              cardColor: Colors.black,
            ),
            home: const HomeShell(),
          );
        },
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  final List<_NavItem> _navItems = const [
    _NavItem('Attendance', Icons.how_to_reg, AttendanceScreen()),
    _NavItem('Manage Students', Icons.people, ManageStudentsScreen()),
    _NavItem('Leaderboard', Icons.leaderboard, LeaderboardScreen()),
    _NavItem('Settings', Icons.settings, SettingsScreen()),
  ];

  void _onSelectItem(int index) {
    setState(() {
      _selectedIndex = index;
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final sheetsService = context.watch<SheetsService>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_navItems[_selectedIndex].title),
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: Colors.indigo),
              child: Text(
                'Chess Tracker',
                style: TextStyle(color: Colors.white, fontSize: 24),
              ),
            ),
            for (int i = 0; i < _navItems.length; i++)
              ListTile(
                leading: Icon(_navItems[i].icon),
                title: Text(_navItems[i].title),
                selected: i == _selectedIndex,
                onTap: () => _onSelectItem(i),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.drive_file_move),
              title: const Text('Open Google Drive'),
              onTap: () {
                Navigator.pop(context);
                openDrive(sheetsService.spreadsheetId);
              },
            ),
          ],
        ),
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: _navItems.map((item) => item.screen).toList(),
      ),
    );
  }
}

class _NavItem {
  final String title;
  final IconData icon;
  final Widget screen;
  const _NavItem(this.title, this.icon, this.screen);
}