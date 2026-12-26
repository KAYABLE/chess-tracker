import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/sheets_service.dart'; // reusing FieldDefinition

class LeaderboardCriteriaScreen extends StatefulWidget {
  const LeaderboardCriteriaScreen({super.key});

  @override
  State<LeaderboardCriteriaScreen> createState() => _LeaderboardCriteriaScreenState();
}

class _LeaderboardCriteriaScreenState extends State<LeaderboardCriteriaScreen> {
  List<FieldDefinition> _fields = [];
  Set<String> _selectedFieldNames = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();

    final rawFields = prefs.getString('field_definitions');
    if (rawFields != null) {
      final decoded = jsonDecode(rawFields) as List;
      _fields = decoded.map((f) => FieldDefinition.fromJson(f)).toList();
    }

    final rawSelected = prefs.getStringList('leaderboard_criteria');
    _selectedFieldNames = rawSelected != null ? rawSelected.toSet() : {};

    setState(() => _isLoading = false);
  }

  Future<void> _toggleField(String fieldName, bool selected) async {
    setState(() {
      if (selected) {
        _selectedFieldNames.add(fieldName);
      } else {
        _selectedFieldNames.remove(fieldName);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('leaderboard_criteria', _selectedFieldNames.toList());
  }

  @override
  Widget build(BuildContext context) {
    // Only number-type fields make sense for ranking (can't average text remarks).
    final numberFields = _fields.where((f) => f.type == 'number').toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Headings for Growth')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : numberFields.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: Text(
                      'No number-based parameters yet. Add some under "Enter Other Data" first.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView(
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Text(
                        'Select which parameters should count toward a student\'s growth score and leaderboard ranking.',
                      ),
                    ),
                    for (final field in numberFields)
                      CheckboxListTile(
                        title: Text(field.name),
                        subtitle: Text('Out of ${field.maxScore}'),
                        value: _selectedFieldNames.contains(field.name),
                        onChanged: (checked) => _toggleField(field.name, checked ?? false),
                      ),
                  ],
                ),
    );
  }
}