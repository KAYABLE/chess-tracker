import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/sheets_service.dart';

class ManageFieldsScreen extends StatelessWidget {
  const ManageFieldsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sheetsService = context.watch<SheetsService>();

    Future<void> showAddFieldDialog() async {
      final nameController = TextEditingController();
      final maxController = TextEditingController();
      String selectedType = 'number';
      final sheets = context.read<SheetsService>();

      final result = await showDialog<FieldDefinition>(
        context: context,
        builder: (context) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: const Text('Add Parameter'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Field name (e.g. Attention)'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButton<String>(
                      value: selectedType,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(value: 'number', child: Text('Number score (e.g. /10)')),
                        DropdownMenuItem(value: 'text', child: Text('Text remark')),
                      ],
                      onChanged: (value) {
                        setDialogState(() => selectedType = value!);
                      },
                    ),
                    if (selectedType == 'number') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: maxController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Max score (e.g. 10)'),
                      ),
                    ],
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      final enteredName = nameController.text.trim();
                      if (enteredName.isEmpty) return;
                      
                      if (sheetsService.fields.any((f) => f.name.toLowerCase() == enteredName.toLowerCase())) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('A field with this name already exists')),
                        );
                        return;
                      }
                      
                      final field = FieldDefinition(
                        name: enteredName,
                        type: selectedType,
                        maxScore: selectedType == 'number'
                            ? int.tryParse(maxController.text.trim())
                            : null,
                      );
                      Navigator.pop(context, field);
                    },
                    child: const Text('Add'),
                  ),
                ],
              );
            },
          );
        },
      );

      if (result != null) {
        await sheets.addField(result);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Enter Other Data'),
        actions: [
          if (sheetsService.isLoading)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
            ),
        ],
      ),
      body: sheetsService.fields.isEmpty
          ? const Center(child: Text('No parameters yet. Tap + to add one.'))
          : ListView.builder(
              itemCount: sheetsService.fields.length,
              itemBuilder: (context, index) {
                final field = sheetsService.fields[index];
                return ListTile(
                  leading: Icon(field.type == 'number' ? Icons.numbers : Icons.short_text),
                  title: Text(field.name),
                  subtitle: Text(
                    field.type == 'number' ? 'Number out of ${field.maxScore}' : 'Text remark',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete),
                    onPressed: () async {
                      await context.read<SheetsService>().deleteField(index);
                    },
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'manageFieldsFab',
        onPressed: sheetsService.isLoading ? null : showAddFieldDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}