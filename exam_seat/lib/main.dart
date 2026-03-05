import 'package:exam_seat/Login Pages/login.dart';
import 'package:exam_seat/Dashboard/examinations_dashboard.dart';
import 'package:exam_seat/Dashboard/acoordinators_dashboard.dart';
import 'package:exam_seat/Dashboard/invigilators_dashboard.dart';
import 'package:exam_seat/Dashboard/student_dashboard.dart';
import 'package:exam_seat/services/auth_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Exam Seat Portal',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1A73E8)),
        useMaterial3: true,
      ),
      home: const SessionGate(),
    );
  }
}

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  final AuthService _authService = const AuthService();
  late final Future<Widget> _initialPageFuture = _resolveInitialPage();

  Future<Widget> _resolveInitialPage() async {
    final storedSession = await TokenStorage.readSession();
    if (storedSession == null) {
      return const AdvancedLoginPage();
    }

    try {
      final role = await _authService.getRoleFromToken(storedSession.accessToken);
      return _dashboardForRole(role);
    } catch (_) {
      await TokenStorage.clear();
      return const AdvancedLoginPage();
    }
  }

  Widget _dashboardForRole(String role) {
    switch (role.toLowerCase()) {
      case 'examination':
        return const ExaminationDashboard();
      case 'academic_coordinator':
        return const AcademicCoordinatorsDashboard();
      case 'invigilator':
        return const InvigilatorDashboard();
      case 'student':
        return const StudentDashboard();
      default:
        return const AdvancedLoginPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _initialPageFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return snapshot.data ?? const AdvancedLoginPage();
      },
    );
  }
}
