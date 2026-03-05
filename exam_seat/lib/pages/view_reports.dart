import 'package:flutter/material.dart';
import 'package:exam_seat/widgets/page_header_card.dart';

class ViewReportsPage extends StatelessWidget {
  const ViewReportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFF8FAFC),
      body: SafeArea(
        child: ViewReportsContent(),
      ),
    );
  }
}

class ViewReportsContent extends StatelessWidget {
  const ViewReportsContent({super.key});

  @override
  Widget build(BuildContext context) {
    final bool isMobile = MediaQuery.of(context).size.width < 700;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeaderCard(
            title: 'Institutional Analytics',
            subtitle: 'Real-time examination and attendance performance metrics.',
          ),
          const SizedBox(height: 32),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: isMobile ? 1 : 3,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            childAspectRatio: isMobile ? 2.5 : 1.8,
            children: [
              _buildReportCard('Overall Pass %', '94.2%', Icons.trending_up_rounded, Colors.green),
              _buildReportCard('Total Exams', '128', Icons.assignment_rounded, Colors.blueAccent),
              _buildReportCard('Staff On-Duty', '42', Icons.badge_rounded, Colors.orange),
            ],
          ),
          const SizedBox(height: 32),
          _buildDetailedReportSection(),
        ],
      ),
    );
  }

  Widget _buildReportCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 20)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 16),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          Text(title, style: const TextStyle(color: Colors.grey, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _buildDetailedReportSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Recent Exam Logs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          _buildLogTile('Mid-Term CSE-A', 'Completed', 'Mar 04', Colors.green),
          _buildLogTile('Lab External ECE', 'In-Progress', 'Mar 04', Colors.blue),
          _buildLogTile('Final Project Review', 'Scheduled', 'Mar 06', Colors.orange),
        ],
      ),
    );
  }

  Widget _buildLogTile(String title, String status, String date, Color color) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.1),
        child: Icon(Icons.circle, color: color, size: 12),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(status),
      trailing: Text(date, style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
    );
  }
}
