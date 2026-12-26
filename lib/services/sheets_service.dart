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

class PaymentRecord {
  final String studentId;
  final String studentName;
  final String month;
  int classesAttended;
  bool paid;
  String paidDate;
  double fee;

  PaymentRecord({
    required this.studentId,
    required this.studentName,
    required this.month,
    this.classesAttended = 0,
    this.paid = false,
    this.paidDate = '',
    this.fee = 0,
  });
}

class _StudentSheet {
  final Student student;
  String? tabTitle;
  final Map<String, Map<String, dynamic>> byDate;
  _StudentSheet({required this.student, this.tabTitle, required this.byDate});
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

  // Weekdays (1 = Monday .. 7 = Sunday) on which classes are held.
  List<int> _classDays = [];
  List<int> get classDays => _classDays;

  List<Student> _students = [];
  List<Student> get students => _students;

  // Current-month payment ledger, keyed by student ID.
  Map<String, int> _paymentCounts = {};
  Map<String, int> get paymentCounts => _paymentCounts;

  final Map<String, PaymentRecord> _currentMonthPayments = {};
  double _feePerCycle = 0;
  double get feePerCycle => _feePerCycle;
  String get currentMonth => _monthKey(DateTime.now());

  static String _monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  bool isMonthUnpaid(String studentId) {
    final record = _currentMonthPayments[studentId];
    return record != null && record.classesAttended > 0 && !record.paid;
  }

  bool isPaid(String studentId) => _currentMonthPayments[studentId]?.paid == true;

  // True when the student just reached a 4-class payment mark.
  bool isPaymentPending(String studentId) {
    final count = _paymentCounts[studentId] ?? 0;
    return count >= 4 && !isPaid(studentId);
  }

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
      _feePerCycle = prefs.getDouble('fee_per_cycle') ?? 0;

      final rawFields = prefs.getString('field_definitions');
      if (rawFields != null) {
        final decoded = jsonDecode(rawFields) as List;
        _fields = decoded.map((f) => FieldDefinition.fromJson(f)).toList();
      }

      final rawClassDays = prefs.getStringList('class_days');
      if (rawClassDays != null) {
        _classDays = rawClassDays.map(int.tryParse).whereType<int>().toList()..sort();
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

  Future<void> setClassDays(Set<int> days) async {
    _classDays = days.toList()..sort();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'class_days',
      _classDays.map((d) => d.toString()).toList(),
    );
    notifyListeners();
  }

  Future<void> setFeePerCycle(double fee) async {
    _feePerCycle = fee < 0 ? 0 : fee;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('fee_per_cycle', _feePerCycle);
    notifyListeners();
  }

  String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTime? _parseDate(String value) {
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  // ---------------------------------------------------------------------------
  // Per-student sheet layout
  //
  // Tab title: "<Name> (<ID>)"
  // Row 1: A1 = "<Name> (<ID>)"
  // Row 2: A2 = "Date", B2.. = dates (YYYY-MM-DD)
  // Row 3: A3 = "Present", B3.. = "X" when present
  // Row 4: A4 = "Absent", B4.. = "X" when absent
  // Row 5+: one row per tracked field: A = field name, cells = values per date
  // ---------------------------------------------------------------------------

  String _tabTitleFor(Student s) {
    final cleanName = s.name.replaceAll(RegExp(r'[\[\]\*\?/\\:]'), ' ').trim();
    var title = '$cleanName (${s.id})';
    if (title.length > 100) {
      title = title.substring(0, 100);
    }
    return title;
  }

  String _quoteTab(String title) => title.replaceAll("'", "''");

  String _nameBoxText(Student s) =>
      '${s.name} (${s.id})${isPaymentPending(s.id) ? '  ⚠ PAYMENT DUE' : ''}';

  String? _findStudentTab(sheets.Spreadsheet spreadsheet, Student s) {
    final suffix = '(${s.id})';
    for (final sheet in spreadsheet.sheets ?? []) {
      final title = sheet.properties?.title;
      if (title == null) continue;
      if (title == _tabTitleFor(s) || title.endsWith(suffix)) return title;
    }
    return null;
  }

  Future<int?> _createStudentTab(
    sheets.SheetsApi sheetsApi,
    String title,
    Student student, [
    sheets.Spreadsheet? spreadsheet,
  ]) async {
    final ss = spreadsheet ?? await sheetsApi.spreadsheets.get(_spreadsheetId!);
    for (final sheet in ss.sheets ?? []) {
      if (sheet.properties?.title == title) {
        return sheet.properties?.sheetId;
      }
    }
    final created = await sheetsApi.spreadsheets.batchUpdate(
      sheets.BatchUpdateSpreadsheetRequest(requests: [
        sheets.Request(
          addSheet: sheets.AddSheetRequest(
            properties: sheets.SheetProperties(title: title),
          ),
        ),
      ]),
      _spreadsheetId!,
    );
    int? sheetId;
    final replies = created.replies;
    if (replies != null && replies.isNotEmpty) {
      sheetId = replies.first.addSheet?.properties?.sheetId;
    }
    await _writeStudentTab(sheetsApi, title, student, {}, sheetId: sheetId);
    return sheetId;
  }

  Future<Map<String, Map<String, dynamic>>> _readStudentTab(
    sheets.SheetsApi sheetsApi,
    String tabTitle,
  ) async {
    final result = await sheetsApi.spreadsheets.values.get(
      _spreadsheetId!,
      "'${_quoteTab(tabTitle)}'!A1:ZZ1000",
    );
    final rows = result.values ?? [];
    if (rows.length < 2) return {};

    final header = rows[1];
    final presentRow = rows.length > 2 ? rows[2] : <dynamic>[];
    final absentRow = rows.length > 3 ? rows[3] : <dynamic>[];
    final fieldRows = <String, List<dynamic>>{};
    for (var i = 4; i < rows.length; i++) {
      if (rows[i].isEmpty) continue;
      final label = rows[i][0].toString().trim();
      if (label.isEmpty) continue;
      fieldRows[label] = List<dynamic>.from(rows[i]);
    }

    final byDate = <String, Map<String, dynamic>>{};
    for (var col = 1; col < header.length; col++) {
      final date = header[col].toString().trim();
      if (date.isEmpty) continue;
      final presentMark =
          col < presentRow.length ? presentRow[col].toString().trim() : '';
      final absentMark =
          col < absentRow.length ? absentRow[col].toString().trim() : '';
      final present = presentMark == 'X' ||
          presentMark == '1' ||
          presentMark == 'Yes' ||
          presentMark.toLowerCase() == 'true' ||
          (presentMark.isNotEmpty &&
              absentMark.isEmpty &&
              presentMark != '0' &&
              presentMark.toLowerCase() != 'no');
      final scores = <String, dynamic>{};
      for (final field in _fields) {
        final row = fieldRows[field.name];
        if (row != null && col < row.length) {
          final value = row[col].toString();
          if (value.isNotEmpty) scores[field.name] = value;
        }
      }
      byDate[date] = {'present': present, 'scores': scores};
    }
    return byDate;
  }

  Future<void> _writeStudentTab(
    sheets.SheetsApi sheetsApi,
    String tabTitle,
    Student student,
    Map<String, Map<String, dynamic>> byDate, {
    int? sheetId,
  }) async {
    final dates = byDate.keys.toList()..sort();
    final rows = <List<dynamic>>[
      [_nameBoxText(student)],
      ['Date', ...dates],
      [
        'Present',
        ...dates.map((d) => byDate[d]!['present'] == true ? 'X' : ''),
      ],
      [
        'Absent',
        ...dates.map((d) => byDate[d]!['present'] == true ? '' : 'X'),
      ],
    ];
    for (final field in _fields) {
      rows.add([
        field.name,
        ...dates.map((d) {
          final scores = byDate[d]!['scores'];
          if (scores is Map) {
            return scores[field.name]?.toString() ?? '';
          }
          return '';
        }),
      ]);
    }

    final range = "'${_quoteTab(tabTitle)}'";
    await sheetsApi.spreadsheets.values.clear(
      sheets.ClearValuesRequest(),
      _spreadsheetId!,
      '$range!A1:ZZ1000',
    );
    await sheetsApi.spreadsheets.values.update(
      sheets.ValueRange(values: rows),
      _spreadsheetId!,
      '$range!A1',
      valueInputOption: 'RAW',
    );
    if (sheetId != null) {
      await _formatStudentTab(sheetsApi, sheetId, dates.length);
    }
  }

  sheets.Color _color(int hex) => sheets.Color(
        red: ((hex >> 16) & 0xFF) / 255,
        green: ((hex >> 8) & 0xFF) / 255,
        blue: (hex & 0xFF) / 255,
      );

  sheets.CellFormat _cellFormat({
    int? background,
    bool bold = false,
    int? foreground,
    int? fontSize,
    String? align,
    bool borders = false,
  }) {
    final format = sheets.CellFormat();
    if (background != null) {
      format.backgroundColorStyle =
          sheets.ColorStyle(rgbColor: _color(background));
    }
    format.textFormat = sheets.TextFormat(
      bold: bold,
      fontSize: fontSize,
      foregroundColorStyle: foreground != null
          ? sheets.ColorStyle(rgbColor: _color(foreground))
          : null,
    );
    format.horizontalAlignment = align;
    format.verticalAlignment = 'MIDDLE';
    if (borders) {
      final border = sheets.Border(
        style: 'SOLID',
        colorStyle: sheets.ColorStyle(rgbColor: _color(0xBDBDBD)),
      );
      format.borders = sheets.Borders(
        top: border,
        bottom: border,
        left: border,
        right: border,
      );
    }
    return format;
  }

  sheets.Request _repeatCell(
    int sheetId,
    int startRow,
    int endRow,
    int startCol,
    int endCol,
    sheets.CellFormat format, {
    String fields = 'userEnteredFormat',
  }) {
    return sheets.Request(
      repeatCell: sheets.RepeatCellRequest(
        range: sheets.GridRange(
          sheetId: sheetId,
          startRowIndex: startRow,
          endRowIndex: endRow,
          startColumnIndex: startCol,
          endColumnIndex: endCol,
        ),
        cell: sheets.CellData(userEnteredFormat: format),
        fields: fields,
      ),
    );
  }

  /// Makes a student's attendance tab look neat: colored header rows,
  /// frozen name/date rows, sized columns and borders.
  Future<void> _formatStudentTab(
    sheets.SheetsApi sheetsApi,
    int sheetId,
    int numDates,
  ) async {
    final colCount = 1 + numDates;
    final rowCount = 4 + _fields.length;
    final requests = <sheets.Request>[];

    requests.add(sheets.Request(
      updateSheetProperties: sheets.UpdateSheetPropertiesRequest(
        properties: sheets.SheetProperties(
          sheetId: sheetId,
          gridProperties: sheets.GridProperties(
            frozenRowCount: 2,
            frozenColumnCount: 1,
          ),
        ),
        fields: 'gridProperties.frozenRowCount,gridProperties.frozenColumnCount',
      ),
    ));

    requests.add(sheets.Request(
      updateDimensionProperties: sheets.UpdateDimensionPropertiesRequest(
        range: sheets.DimensionRange(
          sheetId: sheetId,
          dimension: 'COLUMNS',
          startIndex: 0,
          endIndex: 1,
        ),
        properties: sheets.DimensionProperties(pixelSize: 250),
        fields: 'pixelSize',
      ),
    ));
    requests.add(sheets.Request(
      updateDimensionProperties: sheets.UpdateDimensionPropertiesRequest(
        range: sheets.DimensionRange(
          sheetId: sheetId,
          dimension: 'COLUMNS',
          startIndex: 1,
          endIndex: colCount.clamp(2, 26),
        ),
        properties: sheets.DimensionProperties(pixelSize: 100),
        fields: 'pixelSize',
      ),
    ));

    // Name band (row 1)
    requests.add(_repeatCell(
      sheetId,
      0,
      1,
      0,
      colCount,
      _cellFormat(
        background: 0x3F51B5,
        bold: true,
        foreground: 0xFFFFFF,
        fontSize: 13,
        align: 'CENTER',
      ),
    ));
    // Date header row
    requests.add(_repeatCell(
      sheetId,
      1,
      2,
      0,
      colCount,
      _cellFormat(
        background: 0xE8EAF6,
        bold: true,
        foreground: 0x1A237E,
        align: 'CENTER',
      ),
    ));
    // Present row
    requests.add(_repeatCell(
      sheetId,
      2,
      3,
      0,
      1,
      _cellFormat(background: 0xC8E6C9, bold: true, foreground: 0x1B5E20),
    ));
    requests.add(_repeatCell(
      sheetId,
      2,
      3,
      1,
      colCount,
      _cellFormat(background: 0xE8F5E9, align: 'CENTER'),
    ));
    // Absent row
    requests.add(_repeatCell(
      sheetId,
      3,
      4,
      0,
      1,
      _cellFormat(background: 0xFFCDD2, bold: true, foreground: 0xB71C1C),
    ));
    requests.add(_repeatCell(
      sheetId,
      3,
      4,
      1,
      colCount,
      _cellFormat(background: 0xFFEBEE, align: 'CENTER'),
    ));
    // Score rows
    if (rowCount > 4) {
      requests.add(_repeatCell(
        sheetId,
        4,
        rowCount,
        0,
        1,
        _cellFormat(bold: true, foreground: 0x1A237E),
      ));
      requests.add(_repeatCell(
        sheetId,
        4,
        rowCount,
        1,
        colCount,
        _cellFormat(align: 'CENTER'),
      ));
    }
    // Table borders
    requests.add(_repeatCell(
      sheetId,
      0,
      rowCount,
      0,
      colCount,
      _cellFormat(borders: true),
      fields: 'userEnteredFormat.borders',
    ));

    await sheetsApi.spreadsheets.batchUpdate(
      sheets.BatchUpdateSpreadsheetRequest(requests: requests),
      _spreadsheetId!,
    );
  }

  /// Formats the Students and Payments list tabs.
  Future<void> _formatListTab(sheets.SheetsApi sheetsApi, int sheetId) async {
    final requests = <sheets.Request>[
      sheets.Request(
        updateSheetProperties: sheets.UpdateSheetPropertiesRequest(
          properties: sheets.SheetProperties(
            sheetId: sheetId,
            gridProperties: sheets.GridProperties(frozenRowCount: 1),
          ),
          fields: 'gridProperties.frozenRowCount',
        ),
      ),
      sheets.Request(
        updateDimensionProperties: sheets.UpdateDimensionPropertiesRequest(
          range: sheets.DimensionRange(
            sheetId: sheetId,
            dimension: 'COLUMNS',
            startIndex: 0,
            endIndex: 1,
          ),
          properties: sheets.DimensionProperties(pixelSize: 150),
          fields: 'pixelSize',
        ),
      ),
      for (final column in [
        [2, 3, 120],
        [3, 4, 140],
        [4, 5, 140],
        [5, 6, 120],
      ])
        sheets.Request(
          updateDimensionProperties: sheets.UpdateDimensionPropertiesRequest(
            range: sheets.DimensionRange(
              sheetId: sheetId,
              dimension: 'COLUMNS',
              startIndex: column[0] as int,
              endIndex: column[1] as int,
            ),
            properties: sheets.DimensionProperties(pixelSize: column[2] as int),
            fields: 'pixelSize',
          ),
        ),
      sheets.Request(
        updateDimensionProperties: sheets.UpdateDimensionPropertiesRequest(
          range: sheets.DimensionRange(
            sheetId: sheetId,
            dimension: 'COLUMNS',
            startIndex: 1,
            endIndex: 2,
          ),
          properties: sheets.DimensionProperties(pixelSize: 260),
          fields: 'pixelSize',
        ),
      ),
      _repeatCell(
        sheetId,
        0,
        1,
        0,
        7,
        _cellFormat(
          background: 0x3F51B5,
          bold: true,
          foreground: 0xFFFFFF,
          align: 'CENTER',
        ),
      ),
    ];
    await sheetsApi.spreadsheets.batchUpdate(
      sheets.BatchUpdateSpreadsheetRequest(requests: requests),
      _spreadsheetId!,
    );
  }

  /// Applies the new look to all tabs of the linked spreadsheet.
  Future<void> _applyFormatting(sheets.SheetsApi sheetsApi) async {
    final spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
    for (final sheet in spreadsheet.sheets ?? []) {
      final title = sheet.properties?.title;
      final sheetId = sheet.properties?.sheetId;
      if (title == null || sheetId == null) continue;
      if (title == 'Students' || title == 'Payments' ||
          title == 'Payment History' || title == 'Income') {
        await _formatListTab(sheetsApi, sheetId);
      }
    }
    for (final student in _students) {
      final tabTitle = _findStudentTab(spreadsheet, student);
      if (tabTitle == null) continue;
      int? sheetId;
      for (final sheet in spreadsheet.sheets ?? []) {
        if (sheet.properties?.title == tabTitle) {
          sheetId = sheet.properties?.sheetId;
          break;
        }
      }
      if (sheetId == null) continue;
      final byDate = await _readStudentTab(sheetsApi, tabTitle);
      await _formatStudentTab(sheetsApi, sheetId, byDate.length);
      // Keep the name box symbol (⚠ = payment pending) up to date.
      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [
          [_nameBoxText(student)],
        ]),
        _spreadsheetId!,
        "'${_quoteTab(tabTitle)}'!A1",
        valueInputOption: 'RAW',
      );
    }
  }

  /// Reads a student's attendance tab and returns one history entry per date.
  Future<List<Map<String, dynamic>>> _studentHistory(
    sheets.SheetsApi sheetsApi,
    String tabTitle,
    String studentId,
  ) async {
    final byDate = await _readStudentTab(sheetsApi, tabTitle);
    final history = <Map<String, dynamic>>[];
    for (final entry in byDate.entries) {
      final data = <String, dynamic>{
        'Date': entry.key,
        'Student ID': studentId,
        'Present': entry.value['present'] == true ? 'Yes' : 'No',
      };
      final scores = entry.value['scores'];
      if (scores is Map) {
        scores.forEach((key, value) => data[key.toString()] = value);
      }
      history.add(data);
    }
    history.sort(
        (a, b) => (b['Date']?.toString() ?? '').compareTo(a['Date']?.toString() ?? ''));
    return history;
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

      // Load the current month's payment ledger. Each row is one student-month,
      // which keeps the workbook easy to filter and preserves payment history.
      try {
        final pay = await sheetsApi.spreadsheets.values
            .get(_spreadsheetId!, 'Payments!A2:G');
        final counts = <String, int>{};
        _currentMonthPayments.clear();
        for (final row in pay.values ?? []) {
          if (row.isEmpty) continue;
          final id = row[0].toString();
          if (row.length >= 4 && row[2].toString().trim().isNotEmpty) {
            final record = PaymentRecord(
              studentId: id,
              studentName: row.length > 1 ? row[1].toString() : '',
              month: row[2].toString(),
              classesAttended: int.tryParse(row[3].toString()) ?? 0,
              paid: row.length > 4 && row[4].toString().toLowerCase() == 'paid',
              paidDate: row.length > 6 ? row[6].toString() : (row.length > 5 ? row[5].toString() : ''),
              fee: row.length > 6
                  ? double.tryParse(row[5].toString()) ?? _feePerCycle
                  : _feePerCycle,
            );
            if (record.month == currentMonth) {
              _currentMonthPayments[id] = record;
              counts[id] = record.classesAttended;
            }
          } else {
            // Read the old two-column counter format as this month's starting data.
            final count = row.length > 1 ? int.tryParse(row[1].toString()) ?? 0 : 0;
            _currentMonthPayments[id] = PaymentRecord(
              studentId: id,
              studentName: _students.firstWhere(
                (s) => s.id == id,
                orElse: () => Student(id: id, name: '', rowNumber: 0),
              ).name,
              month: currentMonth,
              classesAttended: count,
              fee: _feePerCycle,
            );
            counts[id] = count;
          }
        }
        _paymentCounts = counts;
      } catch (_) {
        // Keep the old counts if the Payments tab is missing.
      }

      // One-time move of old Attendance-tab rows into per-student tabs.
      final prefs = await SharedPreferences.getInstance();
      final migratedKey = 'layout_v2_migrated_$_spreadsheetId';
      if (prefs.getBool(migratedKey) != true) {
        await _migrateLegacyAttendance(sheetsApi);
        await prefs.setBool(migratedKey, true);
      }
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
          sheets.Sheet(properties: sheets.SheetProperties(title: 'Payments')),
          sheets.Sheet(properties: sheets.SheetProperties(title: 'Dashboard')),
          sheets.Sheet(properties: sheets.SheetProperties(title: 'Payment History')),
          sheets.Sheet(properties: sheets.SheetProperties(title: 'Income')),
        ],
      );

      final created = await sheetsApi.spreadsheets.create(spreadsheet);
      final id = created.spreadsheetId!;
      final studentsTabId = created.sheets?.first.properties?.sheetId;

      if (studentsTabId == null) {
        throw StateError('The created sheet did not return a valid tab ID.');
      }

      final studentsHeader = ['Student ID', 'Name'];
      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [studentsHeader]),
        id,
        'Students!A1',
        valueInputOption: 'RAW',
      );

      final paymentsHeader = [
        'Student ID',
        'Student Name',
        'Month',
        'Classes Attended',
        'Payment Status',
        'Fee per 4 Classes',
        'Paid Date',
      ];
      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [paymentsHeader]),
        id,
        'Payments!A1',
        valueInputOption: 'RAW',
      );

      for (final sheet in created.sheets ?? []) {
        final title = sheet.properties?.title;
        final sheetId = sheet.properties?.sheetId;
        if (sheetId != null &&
            (title == 'Students' || title == 'Payments' ||
                title == 'Dashboard' || title == 'Payment History' || title == 'Income')) {
          await _formatListTab(sheetsApi, sheetId);
        }
      }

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

  static String? extractSpreadsheetId(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final match =
        RegExp(r'/spreadsheets/d/([a-zA-Z0-9-_]+)').firstMatch(trimmed);
    if (match != null) return match.group(1);
    if (RegExp(r'^[a-zA-Z0-9-_]{20,}$').hasMatch(trimmed)) return trimmed;
    return null;
  }

  Future<void> linkExistingSheet(String input) async {
    if (_currentUser == null) {
      _errorMessage = 'Sign in before linking a sheet.';
      notifyListeners();
      return;
    }
    final id = extractSpreadsheetId(input);
    if (id == null) {
      _errorMessage = 'Enter a valid Google Sheets link or sheet ID.';
      notifyListeners();
      return;
    }
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      var spreadsheet = await sheetsApi.spreadsheets.get(id);
      final existing = <String, int>{};
      for (final sheet in spreadsheet.sheets ?? []) {
        final title = sheet.properties?.title;
        final sheetId = sheet.properties?.sheetId;
        if (title != null && sheetId != null) existing[title] = sheetId;
      }

      const requiredTabs = ['Students', 'Payments', 'Dashboard', 'Payment History', 'Income'];
      final missing = requiredTabs
          .where((title) => !existing.containsKey(title))
          .toList();
      if (missing.isNotEmpty) {
        await sheetsApi.spreadsheets.batchUpdate(
          sheets.BatchUpdateSpreadsheetRequest(requests: [
            for (final title in missing)
              sheets.Request(
                addSheet: sheets.AddSheetRequest(
                  properties: sheets.SheetProperties(title: title),
                ),
              ),
          ]),
          id,
        );
        spreadsheet = await sheetsApi.spreadsheets.get(id);
      }

      int? studentsTabId;
      for (final sheet in spreadsheet.sheets ?? []) {
        if (sheet.properties?.title == 'Students') {
          studentsTabId = sheet.properties?.sheetId;
          break;
        }
      }
      if (studentsTabId == null) {
        throw StateError('The sheet has no Students tab.');
      }

      await _ensureHeaderRow(
        sheetsApi,
        id,
        'Students!A1',
        ['Student ID', 'Name'],
      );
      await _ensureHeaderRow(
        sheetsApi,
        id,
        'Payments!A1',
        ['Student ID', 'Student Name', 'Month', 'Classes Attended', 'Payment Status', 'Fee per 4 Classes', 'Paid Date'],
      );
      await _upgradeLegacyPaymentsTab(sheetsApi, id);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('spreadsheet_id', id);
      await prefs.setInt('students_tab_id', studentsTabId);

      _spreadsheetId = id;
      _studentsTabId = studentsTabId;
      _students = [];
      _errorMessage = null;
      await loadStudents();

      // Move old Attendance-tab rows into the new per-student tabs.
      await _migrateLegacyAttendance(sheetsApi);
      // Give the whole spreadsheet the new look.
      await _applyFormatting(sheetsApi);
      await _refreshManagementTabs(sheetsApi);
    } catch (error) {
      _errorMessage = 'Failed to link sheet: $error';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _ensureHeaderRow(
    sheets.SheetsApi sheetsApi,
    String spreadsheetId,
    String cell,
    List<String> header,
  ) async {
    final tab = cell.split('!').first;
    final result =
        await sheetsApi.spreadsheets.values.get(spreadsheetId, '$tab!A1:Z1');
    final rows = result.values ?? [];
    final hasHeader = rows.isNotEmpty &&
        rows.first.any((value) => value.toString().trim().isNotEmpty);
    if (!hasHeader) {
      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [header]),
        spreadsheetId,
        cell,
        valueInputOption: 'RAW',
      );
    }
  }

  Future<void> _upgradeLegacyPaymentsTab(
    sheets.SheetsApi sheetsApi,
    String spreadsheetId,
  ) async {
    final result = await sheetsApi.spreadsheets.values.get(spreadsheetId, 'Payments!A:G');
    final rows = result.values ?? [];
    if (rows.isEmpty) return;
    final header = rows.first.map((value) => value.toString()).toList();
    final isOldCounter = header.length >= 2 && header[1] == 'Classes Since Last Notify';
    final isSixColumnLedger = header.length >= 6 &&
        header[4] == 'Payment Status' && header[5] == 'Paid Date';
    if (!isOldCounter && !isSixColumnLedger) return;
    final upgraded = <List<dynamic>>[
      ['Student ID', 'Student Name', 'Month', 'Classes Attended', 'Payment Status', 'Fee per 4 Classes', 'Paid Date'],
    ];
    for (final row in rows.skip(1)) {
      if (row.isEmpty) continue;
      final id = row[0].toString();
      final student = _students.firstWhere(
        (s) => s.id == id,
        orElse: () => Student(id: id, name: '', rowNumber: 0),
      );
      if (isOldCounter) {
        final count = row.length > 1 ? row[1].toString() : '0';
        upgraded.add([id, student.name, currentMonth, count, 'Unpaid', _feePerCycle, '']);
      } else {
        upgraded.add([
          id,
          row.length > 1 ? row[1].toString() : student.name,
          row.length > 2 ? row[2].toString() : currentMonth,
          row.length > 3 ? row[3].toString() : '0',
          row.length > 4 ? row[4].toString() : 'Unpaid',
          _feePerCycle,
          row.length > 5 ? row[5].toString() : '',
        ]);
      }
    }
    await sheetsApi.spreadsheets.values.clear(
      sheets.ClearValuesRequest(), spreadsheetId, 'Payments!A1:G1000');
    await sheetsApi.spreadsheets.values.update(
      sheets.ValueRange(values: upgraded), spreadsheetId, 'Payments!A1', valueInputOption: 'RAW');
  }

  Future<void> _migrateLegacyAttendance(sheets.SheetsApi sheetsApi) async {
    final spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
    final hasLegacy = (spreadsheet.sheets ?? [])
        .any((sheet) => sheet.properties?.title == 'Attendance');
    if (!hasLegacy || _students.isEmpty) return;

    List<List<dynamic>> rows;
    try {
      final result = await sheetsApi.spreadsheets.values
          .get(_spreadsheetId!, 'Attendance!A:Z');
      rows = result.values ?? [];
    } catch (_) {
      return;
    }
    if (rows.length < 2) return;

    final header = rows.first.map((e) => e.toString().trim()).toList();
    final legacy = <String, Map<String, Map<String, dynamic>>>{};
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.length < 2) continue;
      final date = row[0].toString().trim();
      final sid = row[1].toString().trim();
      if (date.isEmpty || sid.isEmpty) continue;
      var present = false;
      final scores = <String, dynamic>{};
      for (var j = 0; j < header.length && j < row.length; j++) {
        final name = header[j];
        final value = row[j].toString();
        if (name == 'Present') {
          final lower = value.toLowerCase();
          present = value == 'Yes' || value == 'X' || value == '1' || lower == 'true';
        } else if (name != 'Date' && name != 'Student ID' && value.isNotEmpty) {
          scores[name] = value;
        }
      }
      legacy.putIfAbsent(sid, () => {})[date] = {
        'present': present,
        'scores': scores,
      };
    }
    if (legacy.isEmpty) return;

    for (final student in _students) {
      final legacyForStudent = legacy[student.id];
      if (legacyForStudent == null) continue;
      var tabTitle = _findStudentTab(spreadsheet, student);
      var byDate = <String, Map<String, dynamic>>{};
      if (tabTitle == null) {
        tabTitle = _tabTitleFor(student);
        final newSheetId =
            await _createStudentTab(sheetsApi, tabTitle, student, spreadsheet);
        if (newSheetId == null) continue;
      } else {
        byDate = await _readStudentTab(sheetsApi, tabTitle);
      }
      var changed = false;
      for (final entry in legacyForStudent.entries) {
        if (!byDate.containsKey(entry.key)) {
          byDate[entry.key] = entry.value;
          changed = true;
        }
      }
      if (changed) {
        await _writeStudentTab(sheetsApi, tabTitle, student, byDate);
      }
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
      final spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
      for (final student in _students) {
        final tabTitle = _findStudentTab(spreadsheet, student);
        if (tabTitle == null) continue;
        int? sheetId;
        for (final sheet in spreadsheet.sheets ?? []) {
          if (sheet.properties?.title == tabTitle) {
            sheetId = sheet.properties?.sheetId;
            break;
          }
        }
        final byDate = await _readStudentTab(sheetsApi, tabTitle);
        await _writeStudentTab(sheetsApi, tabTitle, student, byDate,
            sheetId: sheetId);
      }
      _errorMessage = null;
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

      final newStudent = Student(id: newId, name: name, rowNumber: 0);
      await _createStudentTab(
        sheetsApi,
        _tabTitleFor(newStudent),
        newStudent,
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
      final spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);

      await sheetsApi.spreadsheets.values.update(
        sheets.ValueRange(values: [
          [newName],
        ]),
        _spreadsheetId!,
        'Students!B${student.rowNumber}',
        valueInputOption: 'RAW',
      );

      final oldTab = _findStudentTab(spreadsheet, student);
      if (oldTab != null) {
        final byDate = await _readStudentTab(sheetsApi, oldTab);
        final newTitle = _tabTitleFor(
          Student(id: student.id, name: newName, rowNumber: student.rowNumber),
        );
        int? sheetId;
        for (final sheet in spreadsheet.sheets ?? []) {
          if (sheet.properties?.title == oldTab) {
            sheetId = sheet.properties?.sheetId;
            break;
          }
        }
        if (newTitle != oldTab && sheetId != null) {
          await sheetsApi.spreadsheets.batchUpdate(
            sheets.BatchUpdateSpreadsheetRequest(requests: [
              sheets.Request(
                updateSheetProperties: sheets.UpdateSheetPropertiesRequest(
                  properties: sheets.SheetProperties(
                    sheetId: sheetId,
                    title: newTitle,
                  ),
                  fields: 'title',
                ),
              ),
            ]),
            _spreadsheetId!,
          );
        }
        await _writeStudentTab(
          sheetsApi,
          newTitle,
          Student(id: student.id, name: newName, rowNumber: student.rowNumber),
          byDate,
          sheetId: sheetId,
        );
      }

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
      final spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
      final tabTitle = _findStudentTab(spreadsheet, student);
      int? studentSheetId;
      if (tabTitle != null) {
        for (final sheet in spreadsheet.sheets ?? []) {
          if (sheet.properties?.title == tabTitle) {
            studentSheetId = sheet.properties?.sheetId;
            break;
          }
        }
      }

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
          if (studentSheetId != null)
            sheets.Request(
              deleteSheet: sheets.DeleteSheetRequest(sheetId: studentSheetId),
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
      final todayStr = _formatDate(today);

      final spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
      final data = <String, _StudentSheet>{};
      for (final student in _students) {
        final tabTitle = _findStudentTab(spreadsheet, student);
        final byDate = tabTitle == null
            ? <String, Map<String, dynamic>>{}
            : await _readStudentTab(sheetsApi, tabTitle);
        data[student.id] =
            _StudentSheet(student: student, tabTitle: tabTitle, byDate: byDate);
      }

      // Find the earliest recorded date and all dates that already exist.
      DateTime? earliestDate;
      final existingDates = <String>{};
      for (final sheet in data.values) {
        for (final date in sheet.byDate.keys) {
          existingDates.add(date);
          final parsed = _parseDate(date);
          if (parsed != null &&
              (earliestDate == null || parsed.isBefore(earliestDate))) {
            earliestDate = parsed;
          }
        }
      }

      // Replace today's values with the newly submitted entries. Keep a
      // separate list so saving the same day again does not count a second
      // class toward payment.
      final paymentEntries = entries.where((entry) {
        final previous = data[entry.id]?.byDate[todayStr];
        return entry.present && previous?['present'] != true;
      }).toList();
      for (final sheet in data.values) {
        sheet.byDate.remove(todayStr);
      }
      for (final entry in entries) {
        final sheet = data[entry.id];
        if (sheet == null) continue;
        sheet.byDate[todayStr] = {
          'present': entry.present,
          'scores': Map<String, dynamic>.from(entry.scores),
        };
      }

      // Scheduled class days since the first recorded session that have no
      // data at all count as days where nobody was marked present.
      if (_classDays.isNotEmpty &&
          earliestDate != null &&
          _students.isNotEmpty) {
        var day = DateTime(
          earliestDate.year,
          earliestDate.month,
          earliestDate.day,
        );
        final end = DateTime(today.year, today.month, today.day);
        while (!day.isAfter(end)) {
          final dayStr = _formatDate(day);
          if (_classDays.contains(day.weekday) &&
              !existingDates.contains(dayStr) &&
              dayStr != todayStr) {
            for (final sheet in data.values) {
              sheet.byDate[dayStr] = {'present': false, 'scores': <String, dynamic>{}};
            }
          }
          day = DateTime(day.year, day.month, day.day + 1);
        }
      }

      // Update payment counters first so the pending symbol is current.
      await _updatePaymentCountersAndNotify(sheetsApi, paymentEntries);

      // Write each student's tab.
      for (final sheet in data.values) {
        var tabTitle = sheet.tabTitle;
        int? sheetId;
        if (tabTitle == null) {
          tabTitle = _tabTitleFor(sheet.student);
          sheetId = await _createStudentTab(
              sheetsApi, tabTitle, sheet.student, spreadsheet);
        } else {
          for (final tab in spreadsheet.sheets ?? []) {
            if (tab.properties?.title == tabTitle) {
              sheetId = tab.properties?.sheetId;
              break;
            }
          }
        }
        await _writeStudentTab(
          sheetsApi,
          tabTitle,
          sheet.student,
          sheet.byDate,
          sheetId: sheetId,
        );
      }
      await _refreshManagementTabs(sheetsApi);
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

  Future<void> formatAndUpgradeSheet() async {
    if (_spreadsheetId == null || _currentUser == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      var spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
      final existing = <String>{};
      for (final sheet in spreadsheet.sheets ?? []) {
        final title = sheet.properties?.title;
        if (title != null) existing.add(title);
      }
      const requiredTabs = ['Dashboard', 'Payment History', 'Income'];
      final missing = requiredTabs.where((title) => !existing.contains(title)).toList();
      if (missing.isNotEmpty) {
        await sheetsApi.spreadsheets.batchUpdate(
          sheets.BatchUpdateSpreadsheetRequest(requests: [
            for (final title in missing)
              sheets.Request(addSheet: sheets.AddSheetRequest(
                properties: sheets.SheetProperties(title: title),
              )),
          ]),
          _spreadsheetId!,
        );
        spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
      }
      await _upgradeLegacyPaymentsTab(sheetsApi, _spreadsheetId!);
      await _refreshManagementTabs(sheetsApi);
      await _applyFormatting(sheetsApi);
      _errorMessage = null;
    } catch (error) {
      _errorMessage = 'Failed to format sheet: $error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _refreshManagementTabs(sheets.SheetsApi sheetsApi) async {
    if (_spreadsheetId == null) return;
    final result = await sheetsApi.spreadsheets.values.get(_spreadsheetId!, 'Payments!A:G');
    final paymentRows = result.values ?? [];
    final rows = <List<dynamic>>[
      ['Student ID', 'Student Name', 'Month', 'Classes Attended', 'Payment Status', 'Fee per 4 Classes', 'Paid Date'],
    ];
    for (final row in paymentRows.skip(1)) {
      if (row.isEmpty) continue;
      rows.add([
        row[0].toString(),
        row.length > 1 ? row[1].toString() : '',
        row.length > 2 ? row[2].toString() : currentMonth,
        row.length > 3 ? row[3].toString() : '0',
        row.length > 4 ? row[4].toString() : 'Unpaid',
        row.length > 6 ? row[5].toString() : _feePerCycle,
        row.length > 6 ? row[6].toString() : (row.length > 5 ? row[5].toString() : ''),
      ]);
    }
    await sheetsApi.spreadsheets.values.clear(
      sheets.ClearValuesRequest(), _spreadsheetId!, "'Payment History'!A1:G10000");
    await sheetsApi.spreadsheets.values.update(
      sheets.ValueRange(values: rows), _spreadsheetId!, "'Payment History'!A1", valueInputOption: 'RAW');

    var paidCycles = 0;
    var unpaidCycles = 0;
    var classes = 0;
    var collected = 0.0;
    var expected = 0.0;
    final incomeByMonth = <String, Map<String, dynamic>>{};
    final currentStatus = <List<dynamic>>[];
    for (final student in _students) {
      final record = _currentMonthPayments[student.id];
      currentStatus.add([
        student.id,
        student.name,
        record?.classesAttended ?? 0,
        record?.classesAttended != null && record!.classesAttended >= 4
            ? (record.paid ? 'Paid' : 'Unpaid')
            : 'In progress',
        record?.fee ?? _feePerCycle,
        record?.paidDate ?? '',
      ]);
    }
    for (final row in paymentRows.skip(1)) {
      if (row.length < 4) continue;
      final month = row[2].toString().isEmpty ? currentMonth : row[2].toString();
      final count = int.tryParse(row[3].toString()) ?? 0;
      final paid = row.length > 4 && row[4].toString().toLowerCase() == 'paid';
      final fee = double.tryParse(
            (row.length > 6 ? row[5] : '').toString(),
          ) ?? _feePerCycle;
      classes += count;
      final summary = incomeByMonth.putIfAbsent(month, () => {
        'paid': 0,
        'collected': 0.0,
        'unpaid': 0,
        'expected': 0.0,
      });
      if (count >= 4) {
        if (paid) {
          paidCycles++;
          collected += fee;
          summary['paid']++;
          summary['collected'] += fee;
        } else {
          unpaidCycles++;
          expected += fee;
          summary['unpaid']++;
          summary['expected'] += fee;
        }
      }
    }
    final dashboard = <List<dynamic>>[
      ['CHESS TRACKER DASHBOARD'],
      ['Month', currentMonth],
      ['Last refreshed', _formatDate(DateTime.now())],
      [],
      ['Metric', 'Value'],
      ['Students', _students.length],
      ['Classes attended this month', classes],
      ['Paid four-class months', paidCycles],
      ['Unpaid four-class months', unpaidCycles],
      ['Collected income', collected],
      ['Outstanding income', expected],
      [],
      ['CURRENT MONTH PAYMENT STATUS'],
      ['Student ID', 'Student Name', 'Classes Attended', 'Status', 'Fee', 'Paid Date'],
      ...currentStatus,
    ];
    await sheetsApi.spreadsheets.values.clear(
      sheets.ClearValuesRequest(), _spreadsheetId!, "'Dashboard'!A1:Z10000");
    await sheetsApi.spreadsheets.values.update(
      sheets.ValueRange(values: dashboard), _spreadsheetId!, "'Dashboard'!A1", valueInputOption: 'RAW');

    final income = <List<dynamic>>[
      ['TEACHER INCOME'],
      ['Income is counted when a student has 4 attended classes and Payment Status is Paid.'],
      [],
      ['Month', 'Paid 4-class Months', 'Collected Income', 'Unpaid 4-class Months', 'Outstanding Income'],
    ];
    final months = incomeByMonth.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final month in months) {
      final summary = incomeByMonth[month]!;
      income.add([month, summary['paid'], summary['collected'], summary['unpaid'], summary['expected']]);
    }
    await sheetsApi.spreadsheets.values.clear(
      sheets.ClearValuesRequest(), _spreadsheetId!, "'Income'!A1:Z10000");
    await sheetsApi.spreadsheets.values.update(
      sheets.ValueRange(values: income), _spreadsheetId!, "'Income'!A1", valueInputOption: 'RAW');
  }

  Future<void> _updatePaymentCountersAndNotify(sheets.SheetsApi sheetsApi, List<AttendanceEntry> entries) async {
    final presentStudents = entries.where((e) => e.present).toList();
    if (presentStudents.isEmpty) return;

    final result = await sheetsApi.spreadsheets.values.get(_spreadsheetId!, 'Payments!A:G');
    final rows = result.values ?? [];
    final paymentsMap = <String, Map<String, dynamic>>{};
    for (int i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;
      final month = row.length > 2 && row[2].toString().isNotEmpty ? row[2].toString() : currentMonth;
      if (month == currentMonth) {
        paymentsMap[row[0].toString()] = {
          'rowIdx': i,
          'count': row.length > 3 ? int.tryParse(row[3].toString()) ?? 0 : (row.length > 1 ? int.tryParse(row[1].toString()) ?? 0 : 0),
          'paid': row.length > 4 && row[4].toString().toLowerCase() == 'paid',
          'paidDate': row.length > 6 ? row[6].toString() : (row.length > 5 ? row[5].toString() : ''),
          'fee': row.length > 6 ? double.tryParse(row[5].toString()) ?? _feePerCycle : _feePerCycle,
        };
      }
    }

    final newRowsToAppend = <List<dynamic>>[];
    final updateRequests = <sheets.ValueRange>[];
    final updatedCounts = Map<String, int>.from(_paymentCounts);
    for (final student in presentStudents) {
      final data = paymentsMap[student.id];
      final newCount = (data?['count'] as int? ?? 0) + 1;
      updatedCounts[student.id] = newCount;
      if (data == null) {
        newRowsToAppend.add([student.id, student.name, currentMonth, newCount, 'Unpaid', _feePerCycle, '']);
      } else {
        final rowNum = (data['rowIdx'] as int) + 1;
        updateRequests.add(sheets.ValueRange(
          range: 'Payments!B$rowNum:G$rowNum',
          values: [[student.name, currentMonth, newCount, data['paid'] == true ? 'Paid' : 'Unpaid', data['fee'] ?? _feePerCycle, data['paidDate'] ?? '']],
        ));
        if (newCount == 4 && data['paid'] != true) _fireNotification(student.name, newCount);
      }
      final old = _currentMonthPayments[student.id];
      _currentMonthPayments[student.id] = PaymentRecord(
        studentId: student.id, studentName: student.name, month: currentMonth,
        classesAttended: newCount, paid: old?.paid ?? data?['paid'] == true,
        paidDate: old?.paidDate ?? data?['paidDate'] ?? '',
        fee: old?.fee ?? data?['fee'] ?? _feePerCycle,
      );
    }
    _paymentCounts = updatedCounts;
    if (newRowsToAppend.isNotEmpty) {
      await sheetsApi.spreadsheets.values.append(
        sheets.ValueRange(values: newRowsToAppend), _spreadsheetId!, 'Payments!A:G', valueInputOption: 'RAW');
    }
    if (updateRequests.isNotEmpty) {
      await sheetsApi.spreadsheets.values.batchUpdate(
        sheets.BatchUpdateValuesRequest(data: updateRequests, valueInputOption: 'RAW'), _spreadsheetId!);
    }
  }

  Future<void> markPaid(Student student) async {
    if (_spreadsheetId == null || _currentUser == null) return;
    final currentRecord = _currentMonthPayments[student.id];
    if ((currentRecord?.classesAttended ?? 0) < 4) {
      _errorMessage = 'Payment can be marked after 4 attended classes.';
      notifyListeners();
      return;
    }
    _isLoading = true;
    notifyListeners();
    try {
      final sheetsApi = await _getSheetsApi();
      final result = await sheetsApi.spreadsheets.values.get(_spreadsheetId!, 'Payments!A:G');
      final rows = result.values ?? [];
      int? rowNumber;
      for (int i = 1; i < rows.length; i++) {
        final row = rows[i];
        if (row.isNotEmpty && row[0].toString() == student.id && row.length > 2 && row[2].toString() == currentMonth) {
          rowNumber = i + 1;
          break;
        }
      }
      final paidDate = _formatDate(DateTime.now());
      if (rowNumber == null) {
        await sheetsApi.spreadsheets.values.append(
          sheets.ValueRange(values: [[student.id, student.name, currentMonth, 0, 'Paid', _feePerCycle, paidDate]]),
          _spreadsheetId!, 'Payments!A:G', valueInputOption: 'RAW');
      } else {
        await sheetsApi.spreadsheets.values.update(
          sheets.ValueRange(values: [['Paid', _currentMonthPayments[student.id]?.fee ?? _feePerCycle, paidDate]]), _spreadsheetId!,
          'Payments!E$rowNumber:G$rowNumber', valueInputOption: 'RAW');
      }
      final old = _currentMonthPayments[student.id];
      _currentMonthPayments[student.id] = PaymentRecord(
        studentId: student.id, studentName: student.name, month: currentMonth,
        classesAttended: old?.classesAttended ?? 0, paid: true, paidDate: paidDate,
        fee: old?.fee ?? _feePerCycle);
      await loadStudents();
    } catch (error) {
      _errorMessage = 'Failed to mark payment: $error';
      _isLoading = false;
      notifyListeners();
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
      final spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
      Student? student;
      for (final s in _students) {
        if (s.id == studentId) {
          student = s;
          break;
        }
      }
      if (student == null) return [];
      final tabTitle = _findStudentTab(spreadsheet, student);
      if (tabTitle == null) return [];
      return await _studentHistory(sheetsApi, tabTitle, studentId);
    } catch (e) {
      debugPrint('Error getting attendance: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getAllAttendance() async {
    if (_spreadsheetId == null || _currentUser == null) return [];
    try {
      final sheetsApi = await _getSheetsApi();
      final spreadsheet = await sheetsApi.spreadsheets.get(_spreadsheetId!);
      final all = <Map<String, dynamic>>[];
      for (final student in _students) {
        final tabTitle = _findStudentTab(spreadsheet, student);
        if (tabTitle == null) continue;
        final history = await _studentHistory(sheetsApi, tabTitle, student.id);
        all.addAll(history);
      }
      return all;
    } catch (e) {
      debugPrint('Error getting all attendance: $e');
      return [];
    }
  }
}
