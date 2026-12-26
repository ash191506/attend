import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/batch_model.dart';
import '../models/student_model.dart';
import '../services/auth_device_service.dart';
import 'dashboard_screen.dart';

/// Crisp vector renderer for the official multicolor Google "G" mark.
/// No external image assets or pubspec.yaml edits required.
class GoogleGLogo extends StatelessWidget {
  final double size;

  const GoogleGLogo({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GoogleGLogoPainter(),
    );
  }
}

class _GoogleGLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.width / 48.0;

    final Paint paint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Red top arc
    final Path redPath = Path();
    redPath.moveTo(24.00 * s, 9.50 * s);
    redPath.cubicTo(27.54 * s, 9.50 * s, 30.71 * s, 10.72 * s, 33.21 * s, 13.10 * s);
    redPath.lineTo(40.06 * s, 6.25 * s);
    redPath.cubicTo(35.90 * s, 2.38 * s, 30.47 * s, 0.00 * s, 24.00 * s, 0.00 * s);
    redPath.cubicTo(14.62 * s, 0.00 * s, 6.51 * s, 5.38 * s, 2.56 * s, 13.22 * s);
    redPath.lineTo(10.54 * s, 19.41 * s);
    redPath.cubicTo(12.43 * s, 13.72 * s, 17.74 * s, 9.50 * s, 24.00 * s, 9.50 * s);
    redPath.close();
    paint.color = const Color(0xFFEA4335);
    canvas.drawPath(redPath, paint);

    // Blue right bar & arc
    final Path bluePath = Path();
    bluePath.moveTo(46.98 * s, 24.55 * s);
    bluePath.cubicTo(46.98 * s, 22.98 * s, 46.83 * s, 21.46 * s, 46.60 * s, 20.00 * s);
    bluePath.lineTo(24.00 * s, 20.00 * s);
    bluePath.lineTo(24.00 * s, 29.02 * s);
    bluePath.lineTo(36.94 * s, 29.02 * s);
    bluePath.cubicTo(36.36 * s, 31.98 * s, 34.68 * s, 34.50 * s, 32.16 * s, 36.20 * s);
    bluePath.lineTo(39.89 * s, 42.20 * s);
    bluePath.cubicTo(44.40 * s, 38.02 * s, 46.98 * s, 31.84 * s, 46.98 * s, 24.55 * s);
    bluePath.close();
    paint.color = const Color(0xFF4285F4);
    canvas.drawPath(bluePath, paint);

    // Yellow left arc
    final Path yellowPath = Path();
    yellowPath.moveTo(10.53 * s, 28.59 * s);
    yellowPath.cubicTo(10.05 * s, 27.14 * s, 9.77 * s, 25.60 * s, 9.77 * s, 24.00 * s);
    yellowPath.cubicTo(9.77 * s, 22.40 * s, 10.04 * s, 20.86 * s, 10.53 * s, 19.41 * s);
    yellowPath.lineTo(2.55 * s, 13.22 * s);
    yellowPath.cubicTo(0.92 * s, 16.46 * s, 0.00 * s, 20.12 * s, 0.00 * s, 24.00 * s);
    yellowPath.cubicTo(0.00 * s, 27.88 * s, 0.92 * s, 31.54 * s, 2.56 * s, 34.78 * s);
    yellowPath.lineTo(10.53 * s, 28.59 * s);
    yellowPath.close();
    paint.color = const Color(0xFFFBBC05);
    canvas.drawPath(yellowPath, paint);

    // Green bottom arc
    final Path greenPath = Path();
    greenPath.moveTo(24.00 * s, 48.00 * s);
    greenPath.cubicTo(30.48 * s, 48.00 * s, 35.93 * s, 45.87 * s, 39.89 * s, 42.19 * s);
    greenPath.lineTo(32.16 * s, 36.19 * s);
    greenPath.cubicTo(30.01 * s, 37.64 * s, 27.24 * s, 38.49 * s, 24.00 * s, 38.49 * s);
    greenPath.cubicTo(17.74 * s, 38.49 * s, 12.43 * s, 34.27 * s, 10.53 * s, 28.58 * s);
    greenPath.lineTo(2.55 * s, 34.77 * s);
    greenPath.cubicTo(6.51 * s, 42.62 * s, 14.62 * s, 48.00 * s, 24.00 * s, 48.00 * s);
    greenPath.close();
    paint.color = const Color(0xFF34A853);
    canvas.drawPath(greenPath, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthDeviceService _authService = AuthDeviceService();
  final TextEditingController _prnController = TextEditingController();

  String _selectedBatchId = AppConfig.defaultBatchId;
  int? _selectedRollNo;
  bool _obscurePrn = true;
  bool _isLoading = false;

  /// Populated only when a first-time Google user needs to link their Roll No once
  User? _pendingGoogleUser;

  @override
  void initState() {
    super.initState();
    _initActiveBatch();
  }

  Future<void> _initActiveBatch() async {
    final activeId = await _authService.getActiveBatchId();
    if (mounted) {
      setState(() => _selectedBatchId = activeId);
    }
  }

  @override
  void dispose() {
    _prnController.dispose();
    super.dispose();
  }

  void _showErrorDialog(String title, String message) {
    if (!mounted) return;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color cardBg =
        isDark ? const Color(0xFF141414) : const Color(0xFFFFFFFF);
    final Color borderCol =
        isDark ? const Color(0xFF262626) : const Color(0xFFE5E7EB);
    final Color textPrimary =
        isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final Color textSecondary =
        isDark ? const Color(0xFFA3A3A3) : const Color(0xFF525252);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: borderCol),
        ),
        title: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFFF0000)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message.replaceAll('Exception: ', ''),
          style: TextStyle(color: textSecondary, fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'OK',
              style: TextStyle(
                color: textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleGoogleLogin() async {
    setState(() => _isLoading = true);
    try {
      final result = await _authService.signInWithGoogleForBatch(
        batchId: _selectedBatchId,
      );

      if (!mounted) return;

      if (result.needsRollClaim) {
        setState(() {
          _pendingGoogleUser = result.firebaseUser;
          _selectedRollNo = null;
          _prnController.clear();
        });
        return;
      }

      final studentData = result.studentData!;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DashboardScreen(
            loggedInRollNo: studentData['rollNo'] as int,
            isCrSession: result.isCrSession,
            batchId: _selectedBatchId,
          ),
        ),
      );
    } catch (e) {
      _showErrorDialog("Sign-In Failed", e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleClaimRollNumber() async {
    final user = _pendingGoogleUser;
    if (user == null) return;

    if (_selectedRollNo == null) {
      _showErrorDialog("Select Name", "Please select your Roll Number.");
      return;
    }

    final prn = _prnController.text.trim();
    if (prn.isEmpty) {
      _showErrorDialog(
        "Missing PRN",
        "Enter your 10-digit College PRN once to verify your Roll Number.",
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final studentData = await _authService.claimRollNumberWithGoogle(
        rollNo: _selectedRollNo!,
        enteredPrn: prn,
        firebaseUser: user,
        batchId: _selectedBatchId,
      );

      if (!mounted) return;
      final bool isLeader = (studentData['isCR'] == true) ||
          (studentData['isAssistCR'] == true);

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DashboardScreen(
            loggedInRollNo: studentData['rollNo'] as int,
            isCrSession: isLeader,
            batchId: _selectedBatchId,
          ),
        ),
      );
    } catch (e) {
      _showErrorDialog("Verification Failed", e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _cancelPendingClaim() async {
    await _authService.logout();
    if (mounted) {
      setState(() {
        _pendingGoogleUser = null;
        _selectedRollNo = null;
        _prnController.clear();
      });
    }
  }

  void _openBatchSelectorSheet() {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color sheetBg =
        isDark ? const Color(0xFF141414) : const Color(0xFFFFFFFF);
    final Color textPrimary =
        isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final Color textSecondary =
        isDark ? const Color(0xFF9E9E9E) : const Color(0xFF525252);

    showModalBottomSheet(
      context: context,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black26,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Select Class / Batch',
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _authService.getBatchesStream(),
                builder: (context, snapshot) {
                  final List<BatchModel> batches = [
                    BatchModel(
                      id: AppConfig.defaultBatchId,
                      name: AppConfig.defaultBatchName,
                      createdAt: DateTime.now(),
                    ),
                  ];

                  if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
                    final loaded = snapshot.data!.docs
                        .map((d) => BatchModel.fromMap(d.data(), d.id))
                        .toList();
                    if (!loaded.any((b) => b.id == AppConfig.defaultBatchId)) {
                      loaded.insert(0, batches.first);
                    }
                    batches
                      ..clear()
                      ..addAll(loaded);
                  }

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: batches.map((batch) {
                      final bool selected = batch.id == _selectedBatchId;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        title: Text(
                          batch.name,
                          style: TextStyle(
                            color: textPrimary,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                        trailing: selected
                            ? Icon(Icons.check_rounded, color: textPrimary)
                            : Icon(
                                Icons.chevron_right_rounded,
                                color: textSecondary,
                              ),
                        onTap: () {
                          setState(() {
                            _selectedBatchId = batch.id;
                            _selectedRollNo = null;
                          });
                          _authService.setActiveBatchId(batch.id);
                          Navigator.pop(ctx);
                        },
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg = isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
    final Color fg = isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final Color muted =
        isDark ? const Color(0xFF8E8E93) : const Color(0xFF6B7280);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: _pendingGoogleUser == null
            ? _buildMinimalSignInView(context, isDark, fg, muted)
            : _buildFirstTimeClaimView(context, isDark, fg, muted),
      ),
    );
  }

  /// Matches the Figma Login Screen:
  /// Pure black canvas, centered bold "Attend" wordmark, subtle caption,
  /// and wide white pill button with the official multicolor Google G logo.
  Widget _buildMinimalSignInView(
    BuildContext context,
    bool isDark,
    Color fg,
    Color muted,
  ) {
    final Color buttonBg =
        isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final Color buttonFg =
        isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Quiet top-right theme toggle
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
              icon: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                color: muted,
                size: 21,
              ),
              onPressed: toggleAppTheme,
            ),
          ),

          // Centered bold "Attend" wordmark
          Expanded(
            flex: 5,
            child: Center(
              child: Text(
                'Attend',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.2,
                  color: fg,
                ),
              ),
            ),
          ),

          // Bottom Google sign-in block
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 12),
                child: Text(
                  'Sign in with Google',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: muted,
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleGoogleLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: buttonBg,
                    foregroundColor: buttonFg,
                    disabledBackgroundColor: buttonBg.withValues(alpha: 0.7),
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                  child: _isLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: buttonFg,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const GoogleGLogo(size: 19),
                            const SizedBox(width: 10),
                            Text(
                              'Sign in with Google',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: buttonFg,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),

          // Subtle batch switcher (shown only when > 1 batch exists)
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _authService.getBatchesStream(),
                  builder: (context, snapshot) {
                    final bool hasMultiple =
                        snapshot.hasData && snapshot.data!.docs.length > 1;
                    if (!hasMultiple) return const SizedBox.shrink();

                    String label = AppConfig.defaultBatchName;
                    for (final doc in snapshot.data!.docs) {
                      final b = BatchModel.fromMap(doc.data(), doc.id);
                      if (b.id == _selectedBatchId) {
                        label = b.name;
                        break;
                      }
                    }

                    return TextButton.icon(
                      onPressed: _openBatchSelectorSheet,
                      icon: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: muted,
                      ),
                      label: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: muted,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One-time Roll Number + PRN linking screen styled in the same monochrome language
  Widget _buildFirstTimeClaimView(
    BuildContext context,
    bool isDark,
    Color fg,
    Color muted,
  ) {
    final Color cardBg =
        isDark ? const Color(0xFF141414) : const Color(0xFFF5F5F5);
    final Color inputBg =
        isDark ? const Color(0xFF0A0A0A) : const Color(0xFFFFFFFF);
    final Color borderCol =
        isDark ? const Color(0xFF262626) : const Color(0xFFE5E7EB);
    final Color buttonBg =
        isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final Color buttonFg =
        isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
    final String email = _pendingGoogleUser?.email ?? '';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Attend',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  color: fg,
                ),
              ),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderCol),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Link Roll Number',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Signed in as $email\nVerify once—you will stay signed in on future launches.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: muted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Name & Roll Number',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _authService.getStudentsStream(
                        batchId: _selectedBatchId,
                      ),
                      builder: (context, sSnap) {
                        if (!sSnap.hasData) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: fg,
                              ),
                            ),
                          );
                        }

                        final unclaimedStudents = sSnap.data!.docs
                            .map((d) => StudentModel.fromMap(d.data(), d.id))
                            .where((s) => !s.isAccountClaimed)
                            .toList();

                        if (unclaimedStudents.isEmpty) {
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: inputBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: borderCol),
                            ),
                            child: Text(
                              'All Roll Numbers in this batch are already linked.\nContact your CR if you need your account reset.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, color: muted),
                            ),
                          );
                        }

                        if (_selectedRollNo == null ||
                            !unclaimedStudents
                                .any((s) => s.rollNo == _selectedRollNo)) {
                          _selectedRollNo = unclaimedStudents.first.rollNo;
                        }

                        return DropdownButtonFormField<int>(
                          key: ValueKey(
                            'claim_${_selectedBatchId}_$_selectedRollNo',
                          ),
                          initialValue: _selectedRollNo,
                          isExpanded: true,
                          dropdownColor: cardBg,
                          style: TextStyle(
                            color: fg,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: inputBg,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: borderCol),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: borderCol),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: fg, width: 1.2),
                            ),
                          ),
                          items: unclaimedStudents.map((student) {
                            final rollStr =
                                student.rollNo.toString().padLeft(2, '0');
                            return DropdownMenuItem<int>(
                              value: student.rollNo,
                              child: Text(
                                '[$rollStr] ${student.fullName}',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: fg,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedRollNo = val);
                            }
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '10-Digit College PRN',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _prnController,
                      obscureText: _obscurePrn,
                      keyboardType: TextInputType.number,
                      maxLength: 10,
                      style: TextStyle(color: fg),
                      decoration: InputDecoration(
                        hintText: 'e.g. 2026305001',
                        hintStyle: TextStyle(color: muted.withValues(alpha: 0.6)),
                        counterText: '',
                        prefixIcon: Icon(
                          Icons.lock_outline_rounded,
                          color: muted,
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePrn
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: muted,
                            size: 20,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePrn = !_obscurePrn),
                        ),
                        filled: true,
                        fillColor: inputBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: borderCol),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: borderCol),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: fg, width: 1.2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleClaimRollNumber,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: buttonBg,
                          foregroundColor: buttonFg,
                          elevation: 0,
                          shape: const StadiumBorder(),
                        ),
                        child: _isLoading
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: buttonFg,
                                ),
                              )
                            : Text(
                                'Verify & Continue',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: buttonFg,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _isLoading ? null : _cancelPendingClaim,
                      child: Text(
                        'Use a different Google account',
                        style: TextStyle(fontSize: 12.5, color: muted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
