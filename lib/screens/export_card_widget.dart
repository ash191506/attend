import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/student_model.dart';

class ExportCardDialog extends StatefulWidget {
  final String lectureName;
  final String lectureType; // 'Theory' or 'Practical'
  final DateTime lectureDate;
  final Map<String, dynamic> attendanceMap;
  final List<StudentModel>? roster;

  const ExportCardDialog({
    super.key,
    required this.lectureName,
    this.lectureType = 'Theory',
    required this.lectureDate,
    required this.attendanceMap,
    this.roster,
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
            "📋 *${AppConfig.appTitle}*\n*${AppConfig.appSubtitle}*\n📚 Lecture: *${widget.lectureName}* [${widget.lectureType}]\n📅 Date: ${DateFormat('dd MMM yyyy (EEEE)').format(widget.lectureDate)}",
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFEF4444),
          content: Text("Export error: $e"),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = AppTheme.isDark(context);

    // Build roster from widget.roster or AppConfig.initialRoster or attendanceMap
    final List<StudentModel> fullRoster = [];
    if (widget.roster != null && widget.roster!.isNotEmpty) {
      fullRoster.addAll(widget.roster!);
    } else {
      for (final seed in AppConfig.initialRoster) {
        fullRoster.add(
          StudentModel(
            rollNo: seed.rollNo,
            prn: seed.prn,
            fullName: seed.fullName,
            shortName: seed.shortName,
            isCR: seed.isCR,
            isAssistCR: seed.isAssistCR,
          ),
        );
      }
    }

    final List<StudentModel> presentStudents = [];
    final List<StudentModel> absentStudents = [];

    for (final student in fullRoster) {
      final bool isPresent =
          widget.attendanceMap[student.rollNo.toString()] == true;
      if (isPresent) {
        presentStudents.add(student);
      } else {
        absentStudents.add(student);
      }
    }

    final int totalCount = fullRoster.length;
    final String formattedDate =
        DateFormat('dd MMM yyyy').format(widget.lectureDate);
    final String formattedDay = DateFormat('EEEE').format(widget.lectureDate);
    final bool isPractical = (widget.lectureType == 'Practical');

    return Dialog(
      backgroundColor: AppTheme.cardBg(context),
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Action Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "1-Pager Attendance Preview",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: AppTheme.textSecondary(context)),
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
                    color: isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark ? const Color(0xFF262629) : const Color(0xFFE2E8F0),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // HEADER BANNER (Executive 2-shade Blue Gradient)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: AppTheme.primaryGradient,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            const Text(
                              AppConfig.appTitle,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              "${AppConfig.appSubtitle} • Attendance Report",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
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
                                  Colors.white,
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isPractical
                                        ? const Color(0xFF8B5CF6)
                                        : const Color(0xFF10B981),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    "[${widget.lectureType.toUpperCase()}]",
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 11.5,
                                    ),
                                  ),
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
                                color: Colors.black.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Text(
                                "Present: ${presentStudents.length}  |  Absent: ${absentStudents.length}  |  Total: $totalCount",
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
                          color: isDark
                              ? const Color(0xFF064E3B).withValues(alpha: 0.35)
                              : const Color(0xFFECFDF5),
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
                              Text(
                                "None marked present.",
                                style: TextStyle(
                                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                  fontSize: 12,
                                ),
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
                                      color: isDark ? const Color(0xFF065F46) : const Color(0xFF10B981),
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
                          color: isDark
                              ? const Color(0xFF7F1D1D).withValues(alpha: 0.35)
                              : const Color(0xFFFEF2F2),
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
                                  color: Color(0xFF10B981),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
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
                                      color: isDark ? const Color(0xFF991B1B) : const Color(0xFFEF4444),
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
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: ElevatedButton.icon(
                onPressed: _isExporting ? null : _captureAndShareImage,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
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
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _isExporting
                        ? "GENERATING HIGH-RES PNG..."
                        : "SHARE 1-PAGER IMAGE TO WHATSAPP",
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: 0.5,
                    ),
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
            fontSize: 12.5,
          ),
        ),
      ],
    );
  }
}
