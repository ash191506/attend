import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import '../config/app_config.dart';

class ExportCardDialog extends StatefulWidget {
  final String lectureName;
  final DateTime lectureDate;
  final Map<String, dynamic> attendanceMap;

  const ExportCardDialog({
    super.key,
    required this.lectureName,
    required this.lectureDate,
    required this.attendanceMap,
  });

  @override
  State<ExportCardDialog> createState() => _ExportCardDialogState();
}

class _ExportCardDialogState extends State<ExportCardDialog> {
  final ScreenshotController _screenshotController = ScreenshotController();
  bool _isExporting = false;

  Future<void> _captureAndShareImage() async {
    setState(() => _isExporting = true);
    try {
      final Uint8List? imageBytes = await _screenshotController.capture(
        pixelRatio: 2.5, // Crisp high-res export for WhatsApp
      );

      if (imageBytes == null) {
        throw Exception("Failed to render attendance image.");
      }

      final directory = await getTemporaryDirectory();
      final String dateSlug =
          DateFormat('dd_MMM_yyyy').format(widget.lectureDate);
      final String safeLecture =
          widget.lectureName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      final File imageFile =
          File('${directory.path}/GCOP_${safeLecture}_$dateSlug.png');

      await imageFile.writeAsBytes(imageBytes);

      await Share.shareXFiles(
        [XFile(imageFile.path)],
        text:
            "📋 *${AppConfig.collegeName}*\n*${AppConfig.batchTitle}*\n📚 Lecture: *${widget.lectureName}*\n📅 Date: ${DateFormat('dd MMM yyyy (EEEE)').format(widget.lectureDate)}",
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text("Export error: $e"),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<StudentSeedModel> presentStudents = [];
    final List<StudentSeedModel> absentStudents = [];

    for (final student in AppConfig.initialRoster) {
      final bool isPresent =
          widget.attendanceMap[student.rollNo.toString()] == true;
      if (isPresent) {
        presentStudents.add(student);
      } else {
        absentStudents.add(student);
      }
    }

    final String formattedDate =
        DateFormat('dd MMM yyyy').format(widget.lectureDate);
    final String formattedDay = DateFormat('EEEE').format(widget.lectureDate);

    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Action Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "1-Pager Attendance Preview",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.white,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Scrollable Preview of the 1-Pager Graphic
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Screenshot(
                controller: _screenshotController,
                child: Container(
                  width: 520,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white24, width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // HEADER BANNER
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF1E293B), Color(0xFF312E81)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.indigoAccent),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              AppConfig.collegeName,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.amberAccent,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              "${AppConfig.batchTitle} — Attendance Report",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const Divider(color: Colors.white24, height: 18),
                            Wrap(
                              spacing: 12,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                _infoChip(
                                  Icons.menu_book_rounded,
                                  widget.lectureName,
                                  Colors.cyanAccent,
                                ),
                                _infoChip(
                                  Icons.calendar_today_rounded,
                                  "$formattedDate ($formattedDay)",
                                  Colors.white,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Text(
                                "Present: ${presentStudents.length}  |  Absent: ${absentStudents.length}  |  Total: 32",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // SECTION 1: PRESENT STUDENTS (GREEN CONTAINER)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF064E3B).withOpacity(0.35),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFF10B981),
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: Color(0xFF10B981),
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "PRESENT STUDENTS (${presentStudents.length})",
                                  style: const TextStyle(
                                    color: Color(0xFF10B981),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (presentStudents.isEmpty)
                              const Text(
                                "None marked present.",
                                style: TextStyle(
                                    color: Colors.white54, fontSize: 12),
                              )
                            else
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: presentStudents.map((s) {
                                  final rNo =
                                      s.rollNo.toString().padLeft(2, '0');
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF065F46),
                                      borderRadius: BorderRadius.circular(7),
                                      border: Border.all(
                                        color: const Color(0xFF34D399),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      "$rNo. ${s.shortName}",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // SECTION 2: ABSENT STUDENTS (RED CONTAINER)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7F1D1D).withOpacity(0.35),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFEF4444),
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.cancel_rounded,
                                  color: Color(0xFFEF4444),
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "ABSENT STUDENTS (${absentStudents.length})",
                                  style: const TextStyle(
                                    color: Color(0xFFEF4444),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (absentStudents.isEmpty)
                              const Text(
                                "100% Attendance! Zero absentees 🎉",
                                style: TextStyle(
                                    color: Colors.greenAccent, fontSize: 12),
                              )
                            else
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: absentStudents.map((s) {
                                  final rNo =
                                      s.rollNo.toString().padLeft(2, '0');
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF991B1B),
                                      borderRadius: BorderRadius.circular(7),
                                      border: Border.all(
                                        color: const Color(0xFFF87171),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      "$rNo. ${s.shortName}",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Share to WhatsApp Button
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isExporting ? null : _captureAndShareImage,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _isExporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.share_rounded),
                label: Text(
                  _isExporting
                      ? "GENERATING HIGH-RES PNG..."
                      : "SHARE 1-PAGER IMAGE TO WHATSAPP",
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(IconData icon, String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
