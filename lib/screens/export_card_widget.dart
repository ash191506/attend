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
import '../services/auth_device_service.dart';
import '../widgets/expressive_loader.dart';

class ExportCardDialog extends StatefulWidget {
  final String lectureName;
  final String lectureType;
  final DateTime lectureDate;
  final FirestoreMap attendanceMap;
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
        pixelRatio: 2.5,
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
          backgroundColor: AppTheme.red(context),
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
    final double pct =
        totalCount == 0 ? 100.0 : (presentStudents.length / totalCount) * 100.0;
    final String formattedDate =
        DateFormat('dd MMM yyyy').format(widget.lectureDate);
    final String formattedDay = DateFormat('EEE').format(widget.lectureDate);

    final Color canvasBg =
        isDark ? const Color(0xFF0A0A0C) : const Color(0xFFF6F6F8);
    final Color sheetCard =
        isDark ? const Color(0xFF141417) : const Color(0xFFFFFFFF);
    final Color heroBg =
        isDark ? const Color(0xFFF5F5F7) : const Color(0xFF0E0E11);
    final Color heroFg =
        isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final Color fg = isDark ? const Color(0xFFF7F7F8) : const Color(0xFF09090B);
    final Color muted =
        isDark ? const Color(0xFF9A9AA3) : const Color(0xFF63636E);
    final Color green =
        isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
    final Color red =
        isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48);
    final Color hairline = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.07);

    return Dialog(
      backgroundColor: AppTheme.cardBg(context),
      insetPadding: const EdgeInsets.all(14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(30),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
            child: Row(
              children: [
                Text(
                  "Export Report",
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    letterSpacing: -0.4,
                    color: fg,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: muted),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Screenshot(
                controller: _screenshotController,
                child: Container(
                  width: 520,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: canvasBg,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: heroBg,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  AppConfig.appTitle.toUpperCase(),
                                  style: TextStyle(
                                    color: heroFg.withValues(alpha: 0.65),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: heroFg.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    widget.lectureType.toUpperCase(),
                                    style: TextStyle(
                                      color: heroFg,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 10.5,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.lectureName,
                              style: TextStyle(
                                color: heroFg,
                                fontWeight: FontWeight.w900,
                                fontSize: 24,
                                letterSpacing: -0.7,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "${AppConfig.appSubtitle}  •  $formattedDay, $formattedDate",
                              style: TextStyle(
                                color: heroFg.withValues(alpha: 0.68),
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                _summaryMetric(
                                  "Present",
                                  "${presentStudents.length}",
                                  heroFg,
                                ),
                                const SizedBox(width: 10),
                                _summaryMetric(
                                  "Absent",
                                  "${absentStudents.length}",
                                  heroFg,
                                ),
                                const SizedBox(width: 10),
                                _summaryMetric(
                                  "Turnout",
                                  "${pct.toStringAsFixed(0)}%",
                                  heroFg,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: sheetCard,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: hairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: green,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  "PRESENT (${presentStudents.length})",
                                  style: TextStyle(
                                    color: green,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (presentStudents.isEmpty)
                              Text(
                                "None marked present.",
                                style: TextStyle(color: muted, fontSize: 12),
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
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: green.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      "$rNo · ${s.shortName}",
                                      style: TextStyle(
                                        color: fg,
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
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: sheetCard,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: hairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: red,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  "ABSENT (${absentStudents.length})",
                                  style: TextStyle(
                                    color: red,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (absentStudents.isEmpty)
                              Text(
                                "100% Attendance — zero absentees 🎉",
                                style: TextStyle(
                                  color: green,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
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
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: red.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      "$rNo · ${s.shortName}",
                                      style: TextStyle(
                                        color: red,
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
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _isExporting ? null : _captureAndShareImage,
                icon: _isExporting
                    ? ExpressiveLoader(
                        size: 20,
                        contained: false,
                        color: AppTheme.cardBg(context),
                      )
                    : const Icon(Icons.share_rounded, size: 19),
                label: Text(
                  _isExporting
                      ? "Generating Image..."
                      : "Share Report to WhatsApp",
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryMetric(String label, String value, Color heroFg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: heroFg.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                color: heroFg,
                fontWeight: FontWeight.w900,
                fontSize: 18,
                letterSpacing: -0.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              label,
              style: TextStyle(
                color: heroFg.withValues(alpha: 0.62),
                fontWeight: FontWeight.w600,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
