import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/sheets_service.dart';

class StudentProfileScreen extends StatefulWidget {
  final Student student;
  const StudentProfileScreen({super.key, required this.student});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  String? _photoPath;
  List<Map<String, dynamic>>? _attendanceHistory;
  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    _loadPhoto();
    _loadHistory();
  }

  Future<void> _loadPhoto() async {
    final prefs = await SharedPreferences.getInstance();
    final filename = prefs.getString('photo_${widget.student.id}');
    if (filename != null) {
      final dir = await getApplicationDocumentsDirectory();
      final fullPath = '${dir.path}/$filename';
      if (File(fullPath).existsSync()) {
        setState(() { _photoPath = fullPath; });
      } else {
        // File missing; clean up stored value
        await prefs.remove('photo_${widget.student.id}');
        setState(() { _photoPath = null; });
      }
    } else {
      setState(() { _photoPath = null; });
    }
  }

  Future<void> _loadHistory() async {
    final sheetsService = context.read<SheetsService>();
    final history = await sheetsService.getStudentAttendance(widget.student.id);
    if (mounted) {
      setState(() {
        _attendanceHistory = history;
        _isLoadingHistory = false;
      });
    }
  }

  Future<void> _handleRefresh() async {
    await _loadPhoto();
    await _loadHistory();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: source);
    if (pickedFile != null) {
      final docDir = await getApplicationDocumentsDirectory();
      final newPath = '${docDir.path}/${widget.student.id}.jpg';
      final file = File(pickedFile.path);
      await file.copy(newPath);
      // Evict any cached image so UI updates immediately
      await FileImage(File(newPath)).evict();

      final prefs = await SharedPreferences.getInstance();
      // Store only the filename, not the absolute path
      await prefs.setString('photo_${widget.student.id}', '${widget.student.id}.jpg');

      setState(() { _photoPath = newPath; });
    }
  }

  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Take a photo'),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Choose from gallery'),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ImageSource.gallery);
                },
              ),
            ],
          ),
        );
      }
    );
  }

  Widget _buildGrowthChartSection() {
    final sheetsService = context.watch<SheetsService>();
    final numericFields = sheetsService.fields.where((f) => f.type == 'number').toList();

    if (_attendanceHistory == null || _attendanceHistory!.length < 2) {
      return const Padding(
        padding: EdgeInsets.all(24.0),
        child: Center(
          child: Text(
            'Not enough data yet for a growth graph',
            style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (numericFields.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24.0),
        child: Center(
          child: Text(
            'No numeric fields available to display growth.',
            style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final historyChronological = _attendanceHistory!.reversed.toList();
    final List<LineChartBarData> lineBarsData = [];
    const List<Color> lineColors = [
      Colors.indigo,
      Colors.teal,
      Colors.orange,
      Colors.pink,
      Colors.purple,
      Colors.cyan,
      Colors.green,
      Colors.red,
    ];

    double maxY = 10.0;
    for (final field in numericFields) {
      if (field.maxScore != null && field.maxScore! > maxY) {
        maxY = field.maxScore!.toDouble();
      }
    }

    for (int fIdx = 0; fIdx < numericFields.length; fIdx++) {
      final field = numericFields[fIdx];
      final List<FlSpot> spots = [];

      for (int sIdx = 0; sIdx < historyChronological.length; sIdx++) {
        final session = historyChronological[sIdx];
        final val = session[field.name];
        if (val != null) {
          final parsed = double.tryParse(val.toString());
          if (parsed != null) {
            spots.add(FlSpot(sIdx.toDouble(), parsed));
          }
        }
      }

      if (spots.isNotEmpty) {
        lineBarsData.add(
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: lineColors[fIdx % lineColors.length],
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(show: false),
          ),
        );
      }
    }

    if (lineBarsData.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24.0),
        child: Center(
          child: Text(
            'No scores recorded for growth tracking yet.',
            style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.all(16.0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Growth Trend',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 220,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: maxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: true,
                    horizontalInterval: 2,
                    verticalInterval: 1,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: Colors.grey.shade200,
                      strokeWidth: 1,
                    ),
                    getDrawingVerticalLine: (value) => FlLine(
                      color: Colors.grey.shade200,
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: 1,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (value == idx.toDouble() && idx >= 0 && idx < historyChronological.length) {
                            final dateStr = historyChronological[idx]['Date']?.toString() ?? '';
                            if (dateStr.length >= 10) {
                              final parts = dateStr.split('-');
                              if (parts.length == 3) {
                                return SideTitleWidget(
                                  axisSide: meta.axisSide,
                                  child: Text('${parts[1]}-${parts[2]}', style: const TextStyle(fontSize: 9)),
                                );
                              }
                            }
                            return SideTitleWidget(
                              axisSide: meta.axisSide,
                              child: Text(dateStr, style: const TextStyle(fontSize: 9)),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 36,
                        getTitlesWidget: (value, meta) {
                          return SideTitleWidget(
                            axisSide: meta.axisSide,
                            child: Text(value.toStringAsFixed(0), style: const TextStyle(fontSize: 9)),
                          );
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  lineBarsData: lineBarsData,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: List.generate(numericFields.length, (fIdx) {
                final field = numericFields[fIdx];
                final color = lineColors[fIdx % lineColors.length];
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      field.name,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.student.name} Profile'),
      ),
      body: RefreshIndicator(
        onRefresh: _handleRefresh,
        child: _isLoadingHistory
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                    const SizedBox(height: 24),
                    Center(
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: 60,
                            backgroundColor: Colors.grey[300],
                            backgroundImage: _photoPath != null && File(_photoPath!).existsSync()
                                ? FileImage(File(_photoPath!))
                                : null,
                            child: _photoPath == null || !File(_photoPath!).existsSync()
                                ? const Icon(Icons.person, size: 60, color: Colors.grey)
                                : null,
                          ),
                          IconButton(
                            onPressed: _showImagePickerOptions,
                            icon: const CircleAvatar(
                              backgroundColor: Colors.indigo,
                              child: Icon(Icons.edit, color: Colors.white, size: 20),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.student.name,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'ID: ${widget.student.id}',
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                    const SizedBox(height: 24),
                    const Divider(),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Attendance History',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    if (_attendanceHistory == null || _attendanceHistory!.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32.0),
                        child: Center(child: Text('No attendance history found.')),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _attendanceHistory!.length,
                        itemBuilder: (context, index) {
                          final entry = _attendanceHistory![index];
                          final date = entry['Date'] ?? 'Unknown Date';
                          final presentStr = entry['Present'] ?? 'No';
                          final isPresent = presentStr == 'Yes';
                          
                          final scores = <String, String>{};
                          entry.forEach((key, value) {
                            if (key != 'Date' && key != 'Student ID' && key != 'Present' && value.toString().isNotEmpty) {
                              scores[key] = value.toString();
                            }
                          });

                          return ListTile(
                            leading: Icon(
                              isPresent ? Icons.check_circle : Icons.cancel,
                              color: isPresent ? Colors.green : Colors.red,
                            ),
                            title: Text(date.toString()),
                            subtitle: scores.isEmpty
                                ? null
                                : Text(scores.entries.map((e) => '${e.key}: ${e.value}').join(' • ')),
                          );
                        },
                      ),
                    const Divider(),
                    _buildGrowthChartSection(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
      ),
    );
  }
}
