import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/sheets_service.dart';
import 'student_profile_screen.dart';

class ManageStudentsScreen extends StatelessWidget {
  const ManageStudentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sheetsService = context.watch<SheetsService>();

    Future<void> showAddStudentDialog() async {
      final controller = TextEditingController();
      final sheets = context.read<SheetsService>();
      final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Add Student'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Student name'),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Add'),
            ),
          ],
        ),
      );

      if (name != null && name.isNotEmpty) {
        await sheets.addStudent(name);
      }
    }

    Future<void> showEditStudentDialog(Student student) async {
      final controller = TextEditingController(text: student.name);
      final sheets = context.read<SheetsService>();
      final newName = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Edit Name'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Student name'),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        ),
      );

      if (newName != null && newName.isNotEmpty && newName != student.name) {
        await sheets.editStudentName(student, newName);
      }
    }

    void showStudentOptions(Student student) {
      final sheets = context.read<SheetsService>();
      showModalBottomSheet(
        context: context,
        builder: (bottomSheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Edit name'),
                onTap: () {
                  Navigator.pop(bottomSheetContext);
                  showEditStudentDialog(student);
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text('Delete student', style: TextStyle(color: Colors.red)),
                onTap: () async {
                  Navigator.pop(bottomSheetContext);
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                       title: const Text('Delete student?'),
                      content: Text('This will permanently remove ${student.name}.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          child: const Text('Delete', style: TextStyle(color: Colors.red)),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    await sheets.deleteStudent(student);
                  }
                },
              ),
            ],
          ),
        ),
      );
    }

    if (sheetsService.spreadsheetId == null) {
      return const Center(child: Text('No sheet linked yet. Go to Settings first.'));
    }

    if (sheetsService.isLoading && sheetsService.students.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (sheetsService.errorMessage != null) {
      return Center(child: Text(sheetsService.errorMessage!));
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => context.read<SheetsService>().loadStudents(),
        child: sheetsService.students.isEmpty
            ? ListView(
                children: const [
                  Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Center(child: Text('No students yet. Tap + to add one.')),
                  ),
                ],
              )
            : ListView.builder(
                itemCount: sheetsService.students.length,
                itemBuilder: (context, index) {
                  final student = sheetsService.students[index];
                  return ListTile(
                    leading: CircleAvatar(child: Text(student.name.isNotEmpty ? student.name[0].toUpperCase() : '?')),
                    title: Row(
                      children: [
                        Flexible(child: Text(student.name)),
                        if (sheetsService.isMonthUnpaid(student.id)) ...[
                          const SizedBox(width: 6),
                            Tooltip(
                              message: sheetsService.isPaymentPending(student.id)
                                  ? 'Payment due after 4 classes'
                                  : 'This month is unpaid',
                            child: Icon(
                              Icons.warning_amber_rounded,
                                color: sheetsService.isPaymentPending(student.id)
                                    ? Colors.orange
                                    : Colors.blueGrey,
                              size: 18,
                            ),
                          ),
                        ],
                      ],
                    ),
                    trailing: sheetsService.isPaymentPending(student.id)
                        ? TextButton.icon(
                            icon: const Icon(Icons.paid),
                            label: const Text('Paid'),
                            onPressed: sheetsService.isLoading
                                ? null
                                : () => sheetsService.markPaid(student),
                          )
                        : (sheetsService.isPaid(student.id)
                            ? const Icon(Icons.check_circle, color: Colors.green)
                            : null),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => StudentProfileScreen(student: student),
                        ),
                      );
                    },
                    onLongPress: () => showStudentOptions(student),
                  );
                },
              ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'manageStudentsFab',
        onPressed: sheetsService.isLoading ? null : showAddStudentDialog,
        child: sheetsService.isLoading 
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
          : const Icon(Icons.add),
      ),
    );
  }
}
