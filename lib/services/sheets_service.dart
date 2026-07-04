import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/sheets/v4.dart' as sheets;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../main.dart';
import 'google_auth_client.dart';

class Student {
  final String id;
  final String name;
  final int rowNumber;
  Student({required this.id, required this.name, required this.rowNumber});
}

class FieldDefinition {
  final String name;
  final String type; // 'number' or 'text'
  final int? maxScore;

  FieldDefinition({required this.name, required this.type, this.maxScore});

  Map<String, dynamic> toJson() => {
        'name': name,
        'type': type,
        'maxScore': maxScore,
      };

  factory FieldDefinition.fromJson(Map<String, dynamic> json) {
    return FieldDefinition(
      name: json['name'],
      type: json['type'],
      maxScore: json['maxScore'],
    );
  }
}

class AttendanceEntry {
  final String id;
  final String name;
  bool present = false;
  final Map<String, dynamic> scores = {};

  AttendanceEntry({required this.id, required this.name});
}

class SheetsService extends ChangeNotifier {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [
      'https://www.googleapis.com/auth/spreadsheets',
      'https://www.googleapis.com/auth/drive.file',
    ],
  );

  GoogleSignInAccount? _currentUser;
  GoogleSignInAccount? get currentUser => _currentUser;

  String? _spreadsheetId;
  String? get spreadsheetId => _spreadsheetId;

  int? _studentsTabId;
  int? get studentsTabId => _studentsTabId;

  List<FieldDefinition> _fields = [];
  List<FieldDefinition> get fields => _fields;

  List<Student> _students = [];
  List<Student> get students => _students;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  SheetsService() {
    _init();
  }

  Future<void> _init() async {
    _isLoading = true;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      _spreadsheetId = prefs.getString('spreadsheet_id');
      _studentsTabId = prefs.getInt('students_tab_id');

      final rawFields = prefs.getString('field_definitions');
      if (rawFields != null) {
        final decoded = jsonDecode(rawFields) as List;
        _fields = decoded.map((f) => FieldDefinition.fromJson(f)).toList();
      }

      await _trySilentSignIn();
    } catch (e) {
      _errorMessage = 'Init error: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<sheets.SheetsApi> _getSheetsApi() async {
    final account = await _googleSignIn.signInSilently();
    if (account == null) throw Exception("Not signed in");
    final authHeaders = await account.authHeaders;
    final client = GoogleAuthClient(authHeaders);
    return sheets.SheetsApi(client);
  }

  Future<void> _trySilentSignIn() async {
    try {
      _currentUser = await _googleSignIn.signInSilently();
      if (_currentUser != null && _spreadsheetId != null) {
        await loadStudents();
      } else {
        notifyListeners();
      }
    } catch (error) {
      _errorMessage = 'Silent sign-in failed: $error';
      notifyListeners();
    }
  }

  Future<void> signIn() async {
    try {
      _currentUser = await _googleSignIn.signIn();
      if (_currentUser != null && _spreadsheetId != null) {
        await loadStudents();
      } else {
        notifyListeners();
      }
    } catch (error) {
      _errorMessage = 'Sign-in error: $error';
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
    _currentUser = null;
    notifyListeners();
  }

  Future<void> loadStudents() async {
    if (_spreadsheetId == null || _currentUser == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      final result = await sheetsApi.spreadsheets.values.get(_spreadsheetId!, 'Students!A2:B');
      final rows = result.values ?? [];
      
      final loaded = <Student>[];
      for (int i = 0; i < rows.length; i++) {
        final row = rows[i];
        if (row.isEmpty) continue;
        loaded.add(Student(
          id: row[0].toString(),
          name: row.length > 1 ? row[1].toString() : '',
          rowNumber: i + 2,
        ));
      }
      _students = loaded;
      _errorMessage = null;
    } catch (error) {
      _errorMessage = 'Failed to load students: $error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> createNewSheet() async {
    if (_currentUser == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      final spreadsheet = sheets.Spreadsheet(
        properties: sheets.SpreadsheetProperties(title: 'Chess Tracker Data'),
        sheets: [
          sheets.Sheet(properties: sheets.SheetProperties(title: 'Students')),
          sheets.Sheet(properties: sheets.SheetProperties(title: 'Attendance')),
          sheets.Sheet(properties: sheets.SheetProperties(title: 'Payments')),
        ],
      );

      final created = await sheetsApi.spreadsheets.create(spreadsheet);
      final id = created.spreadsheetId!;
      final studentsTabId = created.sheets?.first.properties?.sheetId;

      if (studentsTabId == null) {
        throw StateError('The created sheet did not return a valid tab ID.');
      }

      final studentsHeader = ['Student ID', 'Name', ..._fields.map((f) => f.name)];
      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [studentsHeader]),
        id,
        'Students!A1',
        valueInputOption: 'RAW',
      );

      final attendanceHeader = ['Date', 'Student ID', 'Present', ..._fields.map((f) => f.name)];
      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [attendanceHeader]),
        id,
        'Attendance!A1',
        valueInputOption: 'RAW',
      );

      final paymentsHeader = ['Student ID', 'Classes Since Last Notify'];
      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [paymentsHeader]),
        id,
        'Payments!A1',
        valueInputOption: 'RAW',
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('spreadsheet_id', id);
      await prefs.setInt('students_tab_id', studentsTabId);

      _spreadsheetId = id;
      _studentsTabId = studentsTabId;
      _students = [];
      _errorMessage = null;
    } catch (error) {
      _errorMessage = 'Failed to create sheet: $error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addField(FieldDefinition field) async {
    _fields.add(field);
    await _saveFieldsLocally();
    await _syncHeaderRowToSheet();
    notifyListeners();
  }

  Future<void> deleteField(int index) async {
    _fields.removeAt(index);
    await _saveFieldsLocally();
    await _syncHeaderRowToSheet();
    notifyListeners();
  }

  Future<void> _saveFieldsLocally() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_fields.map((f) => f.toJson()).toList());
    await prefs.setString('field_definitions', encoded);
  }

  Future<void> _syncHeaderRowToSheet() async {
    if (_spreadsheetId == null || _currentUser == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      await sheetsApi.spreadsheets.values.clear(sheets.ClearValuesRequest(), _spreadsheetId!, 'Students!A1:Z1');
      await sheetsApi.spreadsheets.values.clear(sheets.ClearValuesRequest(), _spreadsheetId!, 'Attendance!A1:Z1');

      final studentsHeader = ['Student ID', 'Name', ..._fields.map((f) => f.name)];
      await sheetsApi.spreadsheets.values.update(sheets.ValueRange(values: [studentsHeader]), _spreadsheetId!, 'Students!A1', valueInputOption: 'RAW');

      final attendanceHeader = ['Date', 'Student ID', 'Present', ..._fields.map((f) => f.name)];
      await sheetsApi.spreadsheets.values.update(sheets.ValueRange(values: [attendanceHeader]), _spreadsheetId!, 'Attendance!A1', valueInputOption: 'RAW');
    } catch (error) {
      _errorMessage = 'Failed to sync headers: $error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addStudent(String name) async {
    if (_spreadsheetId == null || _currentUser == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();

      // Student ID generation: 'CHS' + incrementing number
      int maxChs = 100;
      for (final s in _students) {
        if (s.id.startsWith('CHS')) {
          final numPart = int.tryParse(s.id.substring(3));
          if (numPart != null && numPart > maxChs) {
            maxChs = numPart;
          }
        }
      }
      final newId = 'CHS${maxChs + 1}';

      await sheetsApi.spreadsheets.values.append(
        sheets.ValueRange(values: [
          [newId, name],
        ]),
        _spreadsheetId!,
        'Students!A:B',
        valueInputOption: 'RAW',
        insertDataOption: 'INSERT_ROWS',
      );
      await loadStudents(); // This sets isLoading to false and notifies
    } catch (error) {
      _errorMessage = 'Failed to add student: $error';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> editStudentName(Student student, String newName) async {
    if (_spreadsheetId == null || _currentUser == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [
          [newName],
        ]),
        _spreadsheetId!,
        'Students!B${student.rowNumber}',
        valueInputOption: 'RAW',
      );
      await loadStudents();
    } catch (error) {
      _errorMessage = 'Failed to edit student: $error';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteStudent(Student student) async {
    if (_spreadsheetId == null || _studentsTabId == null || _currentUser == null) {
      _errorMessage = 'Sheet tab ID not loaded.';
      notifyListeners();
      return;
    }
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      await sheetsApi.spreadsheets.batchUpdate(
        sheets.BatchUpdateSpreadsheetRequest(requests: [
          sheets.Request(
            deleteDimension: sheets.DeleteDimensionRequest(
              range: sheets.DimensionRange(
                sheetId: _studentsTabId,
                dimension: 'ROWS',
                startIndex: student.rowNumber - 1,
                endIndex: student.rowNumber,
              ),
            ),
          ),
        ]),
        _spreadsheetId!,
      );
      await loadStudents();
    } catch (error) {
      _errorMessage = 'Failed to delete student: $error';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveAttendance(List<AttendanceEntry> entries) async {
    if (_spreadsheetId == null || _currentUser == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      final today = DateTime.now();
      final dateStr = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      final rowsToAppend = entries.map((entry) {
        return [
          dateStr,
          entry.id,
          entry.present ? 'Yes' : 'No',
          ..._fields.map((f) => entry.scores[f.name]?.toString() ?? ''),
        ];
      }).toList();

      await sheetsApi.spreadsheets.values.append(
        sheets.ValueRange(values: rowsToAppend),
        _spreadsheetId!,
        'Attendance!A:Z',
        valueInputOption: 'RAW',
      );

      // Feature 2: Payment Reminders
      await _updatePaymentCountersAndNotify(sheetsApi, entries);
    } catch (error) {
      _errorMessage = 'Failed to save attendance: $error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> _updatePaymentCountersAndNotify(sheets.SheetsApi sheetsApi, List<AttendanceEntry> entries) async {
    final presentStudents = entries.where((e) => e.present).toList();
    if (presentStudents.isEmpty) return;

    final result = await sheetsApi.spreadsheets.values.get(_spreadsheetId!, 'Payments!A:B');
    final rows = result.values ?? [];
    
    // Map of studentId to (row index in sheet (0-based), current count)
    final paymentsMap = <String, Map<String, dynamic>>{};
    for (int i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;
      final sid = row[0].toString();
      final count = row.length > 1 ? int.tryParse(row[1].toString()) ?? 0 : 0;
      paymentsMap[sid] = {'rowIdx': i, 'count': count};
    }

    final newRowsToAppend = <List<dynamic>>[];
    final updateRequests = <sheets.ValueRange>[];

    for (final student in presentStudents) {
      if (paymentsMap.containsKey(student.id)) {
        final data = paymentsMap[student.id]!;
        final int newCount = data['count'] + 1;
        final int rowNum = data['rowIdx'] + 1; // 1-based row number
        
        updateRequests.add(
          sheets.ValueRange(
            range: 'Payments!B$rowNum',
            values: [[newCount]],
          )
        );

        if (newCount % 4 == 0) {
          _fireNotification(student.name, newCount);
        }
      } else {
        newRowsToAppend.add([student.id, 1]);
      }
    }

    if (newRowsToAppend.isNotEmpty) {
      await sheetsApi.spreadsheets.values.append(
        sheets.ValueRange(values: newRowsToAppend),
        _spreadsheetId!,
        'Payments!A:B',
        valueInputOption: 'RAW',
      );
    }

    if (updateRequests.isNotEmpty) {
      await sheetsApi.spreadsheets.values.batchUpdate(
        sheets.BatchUpdateValuesRequest(
          data: updateRequests,
          valueInputOption: 'RAW',
        ),
        _spreadsheetId!,
      );
    }
  }

  void _fireNotification(String studentName, int currentCount) {
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'payment_reminders',
      'Payment Reminders',
      channelDescription: 'Notifications for student payments',
      importance: Importance.max,
      priority: Priority.high,
    );
    const NotificationDetails platformChannelSpecifics =
        NotificationDetails(android: androidPlatformChannelSpecifics);

    flutterLocalNotificationsPlugin.show(
      id: studentName.hashCode,
      title: 'Payment Reminder',
      body: '$studentName has completed $currentCount classes — remember to collect payment!',
      notificationDetails: platformChannelSpecifics,
    );
  }

  Future<List<Map<String, dynamic>>> getStudentAttendance(String studentId) async {
    if (_spreadsheetId == null || _currentUser == null) return [];
    try {
      final sheetsApi = await _getSheetsApi();
      final result = await sheetsApi.spreadsheets.values.get(_spreadsheetId!, 'Attendance!A:Z');
      final rows = result.values ?? [];
      if (rows.isEmpty) return [];

      final header = rows[0].map((e) => e.toString()).toList();
      final history = <Map<String, dynamic>>[];

      for (int i = 1; i < rows.length; i++) {
        final row = rows[i];
        if (row.length > 1 && row[1].toString() == studentId) {
          final entryData = <String, dynamic>{};
          for (int j = 0; j < row.length; j++) {
            if (j < header.length) {
              entryData[header[j]] = row[j];
            }
          }
          history.add(entryData);
        }
      }
      
      // Sort descending by date
      history.sort((a, b) {
        final dateA = a['Date']?.toString() ?? '';
        final dateB = b['Date']?.toString() ?? '';
        return dateB.compareTo(dateA);
      });
      
      return history;
    } catch (e) {
      debugPrint('Error getting attendance: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getAllAttendance() async {
    if (_spreadsheetId == null || _currentUser == null) return [];
    try {
      final sheetsApi = await _getSheetsApi();
      final result = await sheetsApi.spreadsheets.values.get(_spreadsheetId!, 'Attendance!A:Z');
      final rows = result.values ?? [];
      if (rows.isEmpty) return [];

      final header = rows[0].map((e) => e.toString()).toList();
      final allEntries = <Map<String, dynamic>>[];

      for (int i = 1; i < rows.length; i++) {
        final row = rows[i];
        if (row.length > 1) {
          final entryData = <String, dynamic>{};
          for (int j = 0; j < row.length; j++) {
            if (j < header.length) {
              entryData[header[j]] = row[j];
            }
          }
          allEntries.add(entryData);
        }
      }
      return allEntries;
    } catch (e) {
      debugPrint('Error getting all attendance: $e');
      return [];
    }
  }
}

