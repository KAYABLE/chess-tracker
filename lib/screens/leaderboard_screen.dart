import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/sheets_service.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  List<String> _criteria = [];
  List<Map<String, dynamic>> _attendance = [];
  bool _isLoadingData = true;

  @override
  void initState() {
    super.initState();
    _loadLeaderboardData();
  }

  Future<void> _loadLeaderboardData() async {
    if (!mounted) return;
    setState(() => _isLoadingData = true);

    try {
      final sheetsService = context.read<SheetsService>();
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final criteria = prefs.getStringList('leaderboard_criteria') ?? [];
      
      // Reload students and load all attendance data
      await sheetsService.loadStudents();
      if (!mounted) return;
      final attendance = await sheetsService.getAllAttendance();

      if (mounted) {
        setState(() {
          _criteria = criteria;
          _attendance = attendance;
          _isLoadingData = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingData = false);
      }
      debugPrint('Error loading leaderboard: $e');
    }
  }

  List<_LeaderboardItem> _calculateLeaderboard(
    List<Student> students,
    List<Map<String, dynamic>> attendance,
    List<String> criteria,
  ) {
    final list = <_LeaderboardItem>[];

    for (final student in students) {
      // Find all attendance rows matching this student
      final studentSessions = attendance
          .where((row) => row['Student ID']?.toString() == student.id)
          .toList();

      double totalScore = 0.0;
      int scoredFieldsCount = 0;

      for (final field in criteria) {
        double fieldSum = 0.0;
        int fieldCount = 0;
        for (final session in studentSessions) {
          final val = session[field];
          if (val != null) {
            final parsed = double.tryParse(val.toString());
            if (parsed != null) {
              fieldSum += parsed;
              fieldCount++;
            }
          }
        }
        if (fieldCount > 0) {
          totalScore += (fieldSum / fieldCount);
          scoredFieldsCount++;
        }
      }

      final double averageScore =
          scoredFieldsCount > 0 ? (totalScore / scoredFieldsCount) : 0.0;
      list.add(_LeaderboardItem(student: student, averageScore: averageScore));
    }

    // Sort descending: highest growth score first
    list.sort((a, b) => b.averageScore.compareTo(a.averageScore));
    return list;
  }

  Widget _buildRankLeading(int rank) {
    Color? numberColor;
    Color? medalColor;

    if (rank == 1) {
      numberColor = Colors.amber.shade700;
      medalColor = Colors.amber;
    } else if (rank == 2) {
      numberColor = Colors.grey.shade700;
      medalColor = Colors.grey.shade400;
    } else if (rank == 3) {
      numberColor = Colors.orange.shade800;
      medalColor = Colors.orange.shade300;
    }

    return Container(
      width: 54,
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$rank',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: numberColor ?? Colors.grey,
            ),
          ),
          if (rank <= 3) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.emoji_events,
              color: medalColor,
              size: 18,
            ),
          ],
        ],
      ),
    );
  }

  BorderSide? _buildCardSide(int rank) {
    if (rank == 1) return const BorderSide(color: Colors.amber, width: 2);
    if (rank == 2) return BorderSide(color: Colors.grey.shade400, width: 1.5);
    if (rank == 3) return BorderSide(color: Colors.orange.shade300, width: 1.5);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final sheetsService = context.watch<SheetsService>();

    if (sheetsService.spreadsheetId == null) {
      return const Center(
        child: Text('No sheet linked yet. Go to Settings first.'),
      );
    }

    if (_isLoadingData && sheetsService.students.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (sheetsService.errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(sheetsService.errorMessage!),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _loadLeaderboardData,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_criteria.isEmpty) {
      return Scaffold(
        body: RefreshIndicator(
          onRefresh: _loadLeaderboardData,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 24.0, vertical: 48.0),
                child: Center(
                  child: Text(
                    'No growth parameters selected. Configure this in Settings > Headings for Growth.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final leaderboard = _calculateLeaderboard(
      sheetsService.students,
      _attendance,
      _criteria,
    );

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _loadLeaderboardData,
        child: leaderboard.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Center(child: Text('No students found.')),
                  ),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: leaderboard.length,
                itemBuilder: (context, index) {
                  final item = leaderboard[index];
                  final rank = index + 1;

                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: _buildCardSide(rank) ?? BorderSide.none,
                    ),
                    elevation: rank <= 3 ? 3 : 1,
                    child: ListTile(
                      leading: _buildRankLeading(rank),
                      title: Text(
                        item.student.name,
                        style: TextStyle(
                          fontWeight: rank <= 3 ? FontWeight.bold : FontWeight.normal,
                          fontSize: rank <= 3 ? 16 : 14,
                        ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: rank == 1
                              ? Colors.amber.shade50
                              : rank == 2
                                  ? Colors.grey.shade100
                                  : rank == 3
                                      ? Colors.orange.shade50
                                      : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: rank == 1
                                ? Colors.amber.shade300
                                : rank == 2
                                    ? Colors.grey.shade300
                                    : rank == 3
                                        ? Colors.orange.shade200
                                        : Colors.grey.shade300,
                          ),
                        ),
                        child: Text(
                          item.averageScore.toStringAsFixed(1),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: rank == 1
                                ? Colors.amber.shade900
                                : rank == 2
                                    ? Colors.grey.shade800
                                    : rank == 3
                                        ? Colors.orange.shade900
                                        : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _LeaderboardItem {
  final Student student;
  final double averageScore;
  _LeaderboardItem({required this.student, required this.averageScore});
}