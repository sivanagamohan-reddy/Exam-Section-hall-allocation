import 'package:flutter/material.dart';
import 'package:exam_seat/pages/permission.dart';
import 'package:exam_seat/pages/hallspage.dart';
import 'package:exam_seat/pages/userspage.dart';
import 'package:exam_seat/pages/faculty.dart';
import 'package:exam_seat/pages/student_page.dart';
import 'package:exam_seat/pages/subject.dart';
import 'package:exam_seat/pages/seatallocation.dart';
import 'package:exam_seat/pages/notifications.dart';
import 'package:exam_seat/services/logout_helper.dart';

class ExaminationDashboard extends StatelessWidget {
  const ExaminationDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Enterprise Exam System',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E1E2C),
          brightness: Brightness.light,
          surface: const Color(0xFFF4F7FC),
        ),
        fontFamily: 'Roboto',
      ),
      home: const DashboardLayout(),
    );
  }
}

// --- Responsive Wrapper ---
class Responsive extends StatelessWidget {
  final Widget mobile;
  final Widget tablet;
  final Widget desktop;

  const Responsive({
    super.key,
    required this.mobile,
    required this.tablet,
    required this.desktop,
  });

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < 850;
  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= 850 &&
      MediaQuery.of(context).size.width < 1100;
  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= 1100;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1100) {
          return desktop;
        } else if (constraints.maxWidth >= 850) {
          return tablet;
        } else {
          return mobile;
        }
      },
    );
  }
}

// --- Main Layout ---
class DashboardLayout extends StatefulWidget {
  const DashboardLayout({super.key});

  @override
  State<DashboardLayout> createState() => _DashboardLayoutState();
}

class _DashboardLayoutState extends State<DashboardLayout> {
  int _selectedIndex = 0;

  final List<Map<String, dynamic>> _menuItems = [
    {'title': 'Users', 'icon': Icons.person_add_rounded},
    {'title': 'Faculty', 'icon': Icons.school_rounded},
    {'title': 'Permissions', 'icon': Icons.security_rounded},
    {'title': 'Students', 'icon': Icons.people_alt_rounded},
    {'title': 'Subjects', 'icon': Icons.menu_book_rounded},
    {'title': 'Halls', 'icon': Icons.meeting_room_rounded},
    {'title': 'Seat Allocations', 'icon': Icons.event_seat_rounded},
    {'title': 'Notifications', 'icon': Icons.notifications_active_rounded},
  ];

  void _onMenuSelected(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface, // Fixed deprecation
      appBar: !isDesktop
          ? AppBar(
              title: const Text(
                'Exam System',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              backgroundColor: const Color(0xFF1E1E2C),
              foregroundColor: Colors.white,
              elevation: 0,
            )
          : null,
      drawer: !isDesktop
          ? Drawer(
              child: Sidebar(
                menuItems: _menuItems,
                selectedIndex: _selectedIndex,
                onItemSelected: _onMenuSelected,
                onLogout: () => confirmAndLogout(context),
              ),
            )
          : null,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isDesktop)
            SizedBox( // Constraints for Desktop Sidebar
              width: 260, 
              child: Sidebar(
                menuItems: _menuItems,
                selectedIndex: _selectedIndex,
                onItemSelected: _onMenuSelected,
                onLogout: () => confirmAndLogout(context),
              ),
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (Widget child, Animation<double> animation) {
                return FadeTransition(opacity: animation, child: child);
              },
              child: MainContent(
                key: ValueKey<int>(_selectedIndex),
                title: _menuItems[_selectedIndex]['title'],
                selectedIndex: _selectedIndex,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// --- Sidebar Widget ---
class Sidebar extends StatelessWidget {
  final List<Map<String, dynamic>> menuItems;
  final int selectedIndex;
  final Function(int) onItemSelected;
  final VoidCallback onLogout;

  const Sidebar({
    super.key,
    required this.menuItems,
    required this.selectedIndex,
    required this.onItemSelected,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: double.infinity,
      color: const Color(0xFF1E1E2C),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40.0, horizontal: 20.0),
            child: Row(
              children: [
                Icon(Icons.account_balance_rounded, color: Colors.blueAccent, size: 32),
                SizedBox(width: 15),
                Flexible( // Added to prevent overflow on very small drawer widths
                  child: Text(
                    'Exam System',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white24, height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 10),
              itemCount: menuItems.length,
              itemBuilder: (context, index) {
                return SidebarItem(
                  title: menuItems[index]['title'],
                  icon: menuItems[index]['icon'],
                  isSelected: selectedIndex == index,
                  onTap: () {
                    if (!Responsive.isDesktop(context)) {
                      Navigator.pop(context);
                    }
                    onItemSelected(index);
                  },
                );
              },
            ),
          ),
          const Divider(color: Colors.white24, height: 1),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: Colors.white70),
            title: const Text(
              'Logout',
              style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
            ),
            onTap: onLogout,
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

// --- Sidebar Item (No UI Change) ---
class SidebarItem extends StatefulWidget {
  final String title;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const SidebarItem({
    super.key,
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<SidebarItem> {
  bool isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => isHovered = true),
      onExit: (_) => setState(() => isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            color: widget.isSelected
                ? Colors.blueAccent.withValues(alpha: 0.2)
                : isHovered
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.isSelected
                  ? Colors.blueAccent.withValues(alpha: 0.5)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                color: widget.isSelected ? Colors.blueAccent : Colors.white70,
                size: 22,
              ),
              const SizedBox(width: 15),
              Flexible(
                child: Text(
                  widget.title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.isSelected ? Colors.white : Colors.white70,
                    fontWeight: widget.isSelected ? FontWeight.bold : FontWeight.normal,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- Optimized Main Content ---
class MainContent extends StatelessWidget {
  final String title;
  final int selectedIndex;

  const MainContent({super.key, required this.title, required this.selectedIndex});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    switch (selectedIndex) {
      case 0:
        return const SafeArea(child: UsersContent());
      case 1:
        return const SafeArea(child: FacultyContent());
      case 2:
        return const SafeArea(child: PermissionsContent());
      case 3:
        return const SafeArea(child: StudentsContent());
      case 4:
        return const SafeArea(child: SubjectsContent());
      case 5:
        return const SafeArea(child: HallsContent());
      case 6:
        return const SafeArea(child: SeatAllocationContent());
      case 7:
        return const SafeArea(child: NotificationsContent());
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(screenWidth < 600 ? 15.0 : 30.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2C3E50),
                    ),
                  ),
                ),
                const CircleAvatar(
                  backgroundColor: Colors.blueAccent,
                  child: Icon(Icons.person, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 30),
            Expanded(
              child: GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: Responsive.isMobile(context)
                      ? 1
                      : (Responsive.isTablet(context) ? 2 : 3),
                  crossAxisSpacing: 20,
                  mainAxisSpacing: 20,
                  childAspectRatio: Responsive.isMobile(context) ? 2.8 : 2.5,
                ),
                itemCount: 3,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _buildStatCard('Total Students', '12,450', Icons.people_alt, Colors.purple);
                  } else if (index == 1) {
                    return _buildStatCard('Active Halls', '48', Icons.meeting_room, Colors.orange);
                  } else {
                    return _buildStatCard('Conflicts', '0', Icons.check_circle, Colors.green);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String count, IconData icon, Color color) {
    return TweenAnimationBuilder(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      builder: (context, double val, child) {
        return Transform.scale(
          scale: val,
          child: Opacity(
            opacity: val,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: color, size: 28),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          count,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
