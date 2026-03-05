import 'package:exam_seat/Dashboard/examinations_dashboard.dart';
import 'package:exam_seat/Dashboard/acoordinators_dashboard.dart';
import 'package:exam_seat/Dashboard/invigilators_dashboard.dart';
import 'package:exam_seat/Dashboard/student_dashboard.dart';
import 'package:exam_seat/models/user_session.dart';
import 'package:exam_seat/services/auth_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:flutter/material.dart';

class AdvancedLoginPage extends StatefulWidget {
  const AdvancedLoginPage({super.key});

  @override
  State<AdvancedLoginPage> createState() => _AdvancedLoginPageState();
}

class _AdvancedLoginPageState extends State<AdvancedLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final AuthService _authService = const AuthService();

  bool _isPasswordVisible = false;
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // Backend Logic - Retained Perfectly
  Future<void> _login() async {
    if (!_formKey.currentState!.validate() || _isLoading) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final session = await _authService.login(
        username: _usernameController.text,
        password: _passwordController.text,
      );

      try {
        await TokenStorage.saveSession(session);
      } catch (_) {}

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => _dashboardForRole(session)),
      );
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('AuthException: ', '');
      setState(() => _error = message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _dashboardForRole(UserSession session) {
    switch (session.role.toLowerCase()) {
      case 'examination': return const ExaminationDashboard();
      case 'academic_coordinator': return const AcademicCoordinatorsDashboard();
      case 'invigilator': return const InvigilatorDashboard();
      case 'student': return const StudentDashboard();
      default: return const _AccessDeniedPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9), // Slate background
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Container(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            // Removes Scrollbars by using a fixed Viewport
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildBranding(),
                      const SizedBox(height: 32),
                      _buildLoginCard(),
                      const SizedBox(height: 32),
                      _buildSystemFooter(),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBranding() {
    return Column(
      children: [
        Container(
          height: 80,
          width: 80,
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.shield_rounded, size: 40, color: Color(0xFF38BDF8)),
        ),
        const SizedBox(height: 20),
        const Text(
          'Welcome Back To Login',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: Color(0xFF0F172A),
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Enterprise Exam Management System',
          style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildLoginCard() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min, // Vital for centering without scroll
          children: [
            _buildFieldLabel("USERNAME"),
            _buildInputField(
              controller: _usernameController,
              hint: 'Enter identification',
              icon: Icons.person_outline_rounded,
              validator: (v) => v!.isEmpty ? 'Required' : null,
            ),
            const SizedBox(height: 20),
            _buildFieldLabel("SECURE KEY"),
            _buildInputField(
              controller: _passwordController,
              hint: '••••••••',
              icon: Icons.vpn_key_outlined,
              isPassword: true,
              validator: (v) => v!.isEmpty ? 'Required' : null,
            ),
            if (_error != null) _buildError(),
            const SizedBox(height: 28),
            _buildLoginButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 2),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8), letterSpacing: 1.1),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool isPassword = false,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: isPassword && !_isPasswordVisible,
      validator: validator,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFFCBD5E1), fontWeight: FontWeight.normal),
        prefixIcon: Icon(icon, size: 18, color: const Color(0xFF64748B)),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(_isPasswordVisible ? Icons.visibility_off : Icons.visibility, size: 18),
                onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
              )
            : null,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF0F172A), width: 1.5)),
      ),
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12)),
    );
  }

  Widget _buildLoginButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _login,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
        child: _isLoading
            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Text('LOGIN', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }

  Widget _buildSystemFooter() {
    return const Column(
      children: [
        Text("System Encrypted", style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 11)),
        SizedBox(height: 4),
        Text("v2.4.0 • Allagadda Secure Node", style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
      ],
    );
  }
}

class _AccessDeniedPage extends StatelessWidget {
  const _AccessDeniedPage();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: Text("Unauthorized")));
}