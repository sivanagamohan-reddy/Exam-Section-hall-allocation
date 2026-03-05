import 'package:exam_seat/pages/hallspage.dart';
import 'package:exam_seat/pages/notifications.dart';
import 'package:exam_seat/pages/permission.dart';
import 'package:exam_seat/pages/seatallocation.dart';
import 'package:exam_seat/pages/student_page.dart';
import 'package:exam_seat/pages/subject.dart';
import 'package:exam_seat/pages/userspage.dart';
import 'package:exam_seat/services/coordinator_permission_service.dart';
import 'package:exam_seat/services/logout_helper.dart';
import 'package:flutter/material.dart';

class AcademicCoordinatorsDashboard extends StatelessWidget {
  const AcademicCoordinatorsDashboard({super.key});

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
      home: const _CoordinatorDashboardLayout(),
    );
  }
}

class _CoordinatorDashboardLayout extends StatefulWidget {
  const _CoordinatorDashboardLayout();

  @override
  State<_CoordinatorDashboardLayout> createState() => _CoordinatorDashboardLayoutState();
}

class _CoordinatorDashboardLayoutState extends State<_CoordinatorDashboardLayout> {
  final CoordinatorPermissionService _permissionService = const CoordinatorPermissionService();
  int _selectedIndex = 2;
  bool _loadingPermissions = true;
  String? _permissionsError;
  CoordinatorPermissions? _permissions;

  final List<Map<String, dynamic>> _menuItems = const [
    {'title': 'Users', 'icon': Icons.person_add_rounded, 'key': 'users'},
    {'title': 'Permissions', 'icon': Icons.security_rounded, 'key': 'permissions'},
    {'title': 'Students', 'icon': Icons.people_alt_rounded, 'key': 'students'},
    {'title': 'Subjects', 'icon': Icons.menu_book_rounded, 'key': 'subjects'},
    {'title': 'Halls', 'icon': Icons.meeting_room_rounded, 'key': 'halls'},
    {'title': 'Seat Allocations', 'icon': Icons.event_seat_rounded, 'key': 'seat_allocations'},
    {'title': 'Notifications', 'icon': Icons.notifications_active_rounded, 'key': 'notifications'},
  ];

  @override
  void initState() {
    super.initState();
    _loadPermissions();
  }

  Future<void> _loadPermissions() async {
    setState(() {
      _loadingPermissions = true;
      _permissionsError = null;
    });
    try {
      final data = await _permissionService.fetch();
      if (!mounted) return;
      setState(() => _permissions = data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _permissionsError = e.toString().replaceFirst('CoordinatorPermissionException: ', ''));
    } finally {
      if (mounted) setState(() => _loadingPermissions = false);
    }
  }

  bool _canAccessMenuKey(String key) {
    final p = _permissions;
    if (p == null) return false;
    switch (key) {
      case 'students':
        return p.canAccessStudents;
      case 'subjects':
        return p.canAccessSubjects;
      case 'halls':
        return p.canAccessHalls;
      case 'seat_allocations':
        return p.canAccessSeatAllocations;
      case 'notifications':
        return p.canAccessNotifications;
      case 'users':
      case 'permissions':
      default:
        return false;
    }
  }

  void _onMenuSelected(int index) {
    final key = (_menuItems[index]['key'] ?? '').toString();
    if (!_canAccessMenuKey(key)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You do not have access to this page.')),
      );
      return;
    }
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 1100;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: !isDesktop
          ? AppBar(
              title: const Text('Coordinator Portal'),
              backgroundColor: const Color(0xFF1E1E2C),
              foregroundColor: Colors.white,
            )
          : null,
      drawer: !isDesktop
          ? Drawer(
              child: _Sidebar(
                menuItems: _menuItems,
                selectedIndex: _selectedIndex,
                canAccess: _canAccessMenuKey,
                onItemSelected: (i) {
                  Navigator.pop(context);
                  _onMenuSelected(i);
                },
                onLogout: () => confirmAndLogout(context),
              ),
            )
          : null,
      body: Row(
        children: [
          if (isDesktop)
            SizedBox(
              width: 260,
              child: _Sidebar(
                menuItems: _menuItems,
                selectedIndex: _selectedIndex,
                canAccess: _canAccessMenuKey,
                onItemSelected: _onMenuSelected,
                onLogout: () => confirmAndLogout(context),
              ),
            ),
          Expanded(
            child: _loadingPermissions
                ? const Center(child: CircularProgressIndicator())
                : _buildBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_permissionsError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _permissionsError!,
              style: const TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _loadPermissions,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final item = _menuItems[_selectedIndex];
    final key = (item['key'] ?? '').toString();
    if (!_canAccessMenuKey(key)) {
      return const _NoAccessContent();
    }

    switch (_selectedIndex) {
      case 0:
        return const SafeArea(child: UsersContent());
      case 1:
        return const SafeArea(child: PermissionsContent());
      case 2:
        return const SafeArea(child: StudentsContent());
      case 3:
        return const SafeArea(child: SubjectsContent());
      case 4:
        return const SafeArea(child: HallsContent());
      case 5:
        return const SafeArea(child: SeatAllocationContent());
      case 6:
        return const SafeArea(child: NotificationsContent());
      default:
        return const _NoAccessContent();
    }
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.menuItems,
    required this.selectedIndex,
    required this.canAccess,
    required this.onItemSelected,
    required this.onLogout,
  });

  final List<Map<String, dynamic>> menuItems;
  final int selectedIndex;
  final bool Function(String key) canAccess;
  final Function(int) onItemSelected;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF1E1E2C),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40.0, horizontal: 20.0),
            child: Row(
              children: [
                Icon(Icons.account_balance_rounded, color: Colors.blueAccent, size: 32),
                SizedBox(width: 15),
                Expanded(
                  child: Text(
                    'Exam System',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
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
                final item = menuItems[index];
                final key = (item['key'] ?? '').toString();
                final enabled = canAccess(key);
                return _SidebarItem(
                  title: item['title'] as String,
                  icon: item['icon'] as IconData,
                  isSelected: selectedIndex == index,
                  enabled: enabled,
                  onTap: () => onItemSelected(index),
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

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final bool isSelected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final itemColor = enabled ? Colors.white70 : Colors.white30;
    final iconColor = enabled ? (isSelected ? Colors.blueAccent : Colors.white70) : Colors.white30;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: isSelected && enabled ? Colors.blueAccent.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected && enabled ? Colors.blueAccent.withValues(alpha: 0.5) : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: 15),
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: itemColor,
                  fontWeight: isSelected && enabled ? FontWeight.bold : FontWeight.normal,
                  fontSize: 15,
                ),
              ),
            ),
            if (!enabled) const Icon(Icons.lock_outline_rounded, size: 16, color: Colors.white30),
          ],
        ),
      ),
    );
  }
}

class _NoAccessContent extends StatelessWidget {
  const _NoAccessContent();

  @override
  Widget build(BuildContext context) {
    return const SafeArea(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.no_accounts_rounded, size: 56, color: Colors.blueGrey),
            SizedBox(height: 12),
            Text(
              'You do not have access to this page.',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF2C3E50)),
            ),
            SizedBox(height: 6),
            Text(
              'Contact Examination Admin to enable this permission.',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
