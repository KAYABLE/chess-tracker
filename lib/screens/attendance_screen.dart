import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/sheets_service.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<AttendanceEntry> _entries = [];
  bool _entriesInitialized = false;

  void _initEntries(List<Student> students) {
    if (_entriesInitialized && _entries.length == students.length) return;
    
    _entries = students
        .map((s) => AttendanceEntry(id: s.id, name: s.name))
        .toList();
    _entriesInitialized = true;
  }

  @override
  Widget build(BuildContext context) {
    final sheetsService = context.watch<SheetsService>();

    if (sheetsService.spreadsheetId == null) {
      return const Center(child: Text('No sheet linked yet. Go to Settings first.'));
    }

    if (sheetsService.isLoading && sheetsService.students.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (sheetsService.errorMessage != null) {
      return Center(child: Text(sheetsService.errorMessage!));
    }

    _initEntries(sheetsService.students);

    Future<void> handleRefresh() async {
      await sheetsService.loadStudents();
      if (mounted) {
        setState(() {
          _entriesInitialized = false;
        });
      }
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: handleRefresh,
        child: _entries.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Center(child: Text('No students yet. Add some in Manage Students.')),
                  ),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _entries.length,
                itemBuilder: (context, index) {
                  final entry = _entries[index];
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: ExpansionTile(
                      leading: Checkbox(
                        value: entry.present,
                        onChanged: (checked) {
                          setState(() => entry.present = checked ?? false);
                        },
                      ),
                      title: Row(
                        children: [
                          Flexible(child: Text(entry.name)),
                          if (sheetsService.isMonthUnpaid(entry.id)) ...[
                            const SizedBox(width: 6),
                            Tooltip(
                              message: sheetsService.isPaymentPending(entry.id)
                                  ? 'Payment due after 4 classes'
                                  : 'This month is unpaid',
                              child: Icon(
                                Icons.warning_amber_rounded,
                                color: sheetsService.isPaymentPending(entry.id)
                                    ? Colors.orange
                                    : Colors.blueGrey,
                                size: 18,
                              ),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Text(entry.present ? 'Present' : 'Absent'),
                      children: [
                        if (sheetsService.isMonthUnpaid(entry.id))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Row(
                              children: [
                                Icon(
                                  sheetsService.isPaymentPending(entry.id)
                                      ? Icons.warning_amber_rounded
                                      : Icons.receipt_long,
                                  color: sheetsService.isPaymentPending(entry.id)
                                      ? Colors.orange
                                      : Colors.blueGrey,
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text('${sheetsService.currentMonth} payment unpaid')),
                                if (sheetsService.isPaymentPending(entry.id))
                                  TextButton.icon(
                                    icon: const Icon(Icons.paid),
                                    label: const Text('Paid'),
                                    onPressed: () async {
                                      final student = sheetsService.students.firstWhere((s) => s.id == entry.id);
                                      await sheetsService.markPaid(student);
                                    },
                                  )
                                else
                                  Text('${sheetsService.paymentCounts[entry.id] ?? 0}/4 classes'),
                              ],
                            ),
                          ),
                        for (final field in sheetsService.fields)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            child: field.type == 'number'
                                ? _buildScoreSelector(entry, field)
                                : _buildTextRemark(entry, field),
                          ),
                      ],
                    ),
                  );
                },
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'attendanceFab',
        onPressed: sheetsService.isLoading 
            ? null 
            : () async {
                await sheetsService.saveAttendance(_entries);
                if (context.mounted && sheetsService.errorMessage == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Attendance saved!')),
                  );
                  setState(() {
                    for (final e in _entries) {
                      e.present = false;
                      e.scores.clear();
                    }
                  });
                } else if (context.mounted && sheetsService.errorMessage != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to save: ${sheetsService.errorMessage}')),
                  );
                }
              },
        icon: sheetsService.isLoading
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.save),
        label: const Text('Save Attendance'),
      ),
    );
  }

  Widget _buildScoreSelector(AttendanceEntry entry, FieldDefinition field) {
    final max = field.maxScore ?? 10;
    final current = entry.scores[field.name] as int?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${field.name} (out of $max)', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: [
            for (int score = 0; score <= max; score++)
              ChoiceChip(
                label: Text('$score'),
                selected: current == score,
                onSelected: (selected) {
                  setState(() {
                    entry.scores[field.name] = selected ? score : null;
                  });
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTextRemark(AttendanceEntry entry, FieldDefinition field) {
    return TextField(
      decoration: InputDecoration(labelText: field.name),
      onChanged: (value) {
        entry.scores[field.name] = value;
      },
    );
  }
}
