import 'package:flutter/material.dart';
import 'package:exam_seat/services/logout_helper.dart';

class StudentDashboard extends StatelessWidget {
  const StudentDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5), // Clean modern grey
      appBar: _buildAppBar(context),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStudentGreeting(),
            const SizedBox(height: 25),
            _buildAttendanceSection(),
            const SizedBox(height: 30),
            _buildHeading("Academic Performance"),
            const SizedBox(height: 15),
            _buildPerformanceGrid(),
            const SizedBox(height: 30),
            _buildHeading("Upcoming Deadlines"),
            const SizedBox(height: 15),
            _buildDeadlinesList(),
            const SizedBox(height: 30),
            _buildQuickAccessGrid(),
          ],
        ),
      ),
    );
  }

  AppBar _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      leading: const Padding(
        padding: EdgeInsets.all(8.0),
        child: CircleAvatar(
          backgroundColor: Color(0xFF0052CC),
          child: Icon(Icons.person, color: Colors.white, size: 20),
        ),
      ),
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("S. P. Sai", style: TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold)),
          Text("ID: 25AM5A3111", style: TextStyle(color: Colors.grey, fontSize: 12)),
        ],
      ),
      actions: [
        IconButton(onPressed: () {}, icon: const Icon(Icons.qr_code_scanner_rounded, color: Colors.black87)),
        IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none_rounded, color: Colors.black87)),
        IconButton(
          onPressed: () => confirmAndLogout(context),
          tooltip: 'Logout',
          icon: const Icon(Icons.logout_rounded, color: Colors.black87),
        ),
      ],
    );
  }

  Widget _buildStudentGreeting() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Hello, Sai!", style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF172B4D))),
        Text("You have 2 assignments due this week.", style: TextStyle(color: Colors.blueGrey, fontSize: 15)),
      ],
    );
  }

  Widget _buildAttendanceSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF0052CC), Color(0xFF0747A6)]),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.blue.withValues(alpha: 0.3), blurRadius: 15, offset: const Offset(0, 8))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Overall Attendance", style: TextStyle(color: Colors.white70, fontSize: 14)),
              SizedBox(height: 5),
              Text("84.5%", style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
              SizedBox(height: 5),
              Text("Keep it up! You're in the safe zone.", style: TextStyle(color: Colors.white60, fontSize: 12)),
            ],
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                height: 80,
                width: 80,
                child: CircularProgressIndicator(
                  value: 0.84,
                  strokeWidth: 8,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.greenAccent),
                ),
              ),
              const Icon(Icons.check_circle, color: Colors.white, size: 30),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildHeading(String title) {
    return Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF172B4D)));
  }

  Widget _buildPerformanceGrid() {
    return Row(
      children: [
        _perfCard("Current CGPA", "8.92", Icons.auto_graph_rounded, Colors.purple),
        const SizedBox(width: 15),
        _perfCard("Credits Earned", "72", Icons.stars_rounded, Colors.orange),
      ],
    );
  }

  Widget _perfCard(String title, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 12),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildDeadlinesList() {
    return Column(
      children: [
        _deadlineTile("Python Lab Report", "Today, 11:59 PM", Colors.red),
        _deadlineTile("Web Dev Project", "Mar 15, 2026", Colors.blue),
      ],
    );
  }

  Widget _deadlineTile(String task, String time, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Container(width: 5, height: 40, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10))),
          const SizedBox(width: 15),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(task, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              Text(time, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
            ],
          ),
          const Spacer(),
          const Icon(Icons.chevron_right, color: Colors.grey),
        ],
      ),
    );
  }

  Widget _buildQuickAccessGrid() {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 4,
      mainAxisSpacing: 20,
      children: [
        _quickIcon(Icons.library_books, "Library"),
        _quickIcon(Icons.payment, "Fees"),
        _quickIcon(Icons.event, "Events"),
        _quickIcon(Icons.support_agent, "Support"),
      ],
    );
  }

  Widget _quickIcon(IconData icon, String label) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.grey.shade200)),
          child: Icon(icon, color: const Color(0xFF0052CC), size: 24),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
      ],
    );
  }
}
