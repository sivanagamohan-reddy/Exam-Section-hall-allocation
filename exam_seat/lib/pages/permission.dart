import 'package:exam_seat/services/coordinator_permission_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:exam_seat/widgets/page_header_card.dart';
import 'package:flutter/material.dart';

class PermissionsPage extends StatelessWidget {
  const PermissionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: PermissionsContent(),
      ),
    );
  }
}

class PermissionsContent extends StatefulWidget {
  const PermissionsContent({super.key});

  @override
  State<PermissionsContent> createState() => _PermissionsContentState();
}

class _PermissionsContentState extends State<PermissionsContent> {
  final CoordinatorPermissionService _service = const CoordinatorPermissionService();

  int _selectedRoleIndex = 0;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _canManage = false;
  String? _error;

  bool _acStudents = true;
  bool _acSubjects = true;
  bool _acHalls = true;
  bool _acSeatAllocations = true;
  bool _acViewReports = true;
  bool _acNotifications = true;
  bool _invSendNotifications = true;
  bool _invInstructions = true;

  @override
  void initState() {
    super.initState();
    _loadPermissions();
  }

  Future<void> _loadPermissions() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final session = await TokenStorage.readSession();
      final role = (session?.role ?? '').toLowerCase();
      final perms = await _service.fetch();
      if (!mounted) return;
      setState(() {
        _canManage = role == 'examination';
        _acStudents = perms.canAccessStudents;
        _acSubjects = perms.canAccessSubjects;
        _acHalls = perms.canAccessHalls;
        _acSeatAllocations = perms.canAccessSeatAllocations;
        _acViewReports = perms.canAccessViewReports;
        _acNotifications = perms.canAccessNotifications;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('CoordinatorPermissionException: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveToggle({
    required String key,
    required bool value,
    required void Function() rollback,
  }) async {
    if (!_canManage || _isSaving) {
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      switch (key) {
        case 'students':
          await _service.update(canAccessStudents: value);
          break;
        case 'subjects':
          await _service.update(canAccessSubjects: value);
          break;
        case 'halls':
          await _service.update(canAccessHalls: value);
          break;
        case 'seat_allocations':
          await _service.update(canAccessSeatAllocations: value);
          break;
        case 'view_reports':
          await _service.update(canAccessViewReports: value);
          break;
        case 'notifications':
          await _service.update(canAccessNotifications: value);
          break;
      }
    } catch (e) {
      rollback();
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('CoordinatorPermissionException: ', ''));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.of(context).size.width;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: screenWidth < 600 ? 16.0 : 24.0,
        vertical: 24.0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          if (_isSaving) const LinearProgressIndicator(minHeight: 2),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _buildError(_error!),
          ],
          const SizedBox(height: 32),
          _buildSlidingToggle(),
          const SizedBox(height: 32),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (Widget child, Animation<double> animation) {
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0.05, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: _selectedRoleIndex == 0
                  ? _buildAcademicCoordinatorPermissions()
                  : _buildInvigilatorPermissions(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return const PageHeaderCard(
      title: 'Role Permissions',
      subtitle: 'Manage access levels for coordinators and invigilators.',
    );
  }

  Widget _buildError(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEECEC),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFC62828),
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _buildSlidingToggle() {
    return LayoutBuilder(
      builder: (context, constraints) {
        double toggleWidth = constraints.maxWidth > 600 ? 600 : constraints.maxWidth;

        return Center(
          child: Container(
            height: 56,
            width: toggleWidth,
            decoration: BoxDecoration(
              color: const Color(0xFFF4F7FC),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Stack(
              children: [
                AnimatedAlign(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOutCubic,
                  alignment: _selectedRoleIndex == 0 ? Alignment.centerLeft : Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: 0.5,
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    _buildToggleButton('Coordinators', 0),
                    _buildToggleButton('Invigilators', 1),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildToggleButton(String label, int index) {
    bool isSelected = _selectedRoleIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedRoleIndex = index),
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: isSelected ? const Color(0xFF1E1E2C) : Colors.blueGrey,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAcademicCoordinatorPermissions() {
    return ListView(
      key: const ValueKey(0),
      children: [
        _buildPermissionToggle(
          title: 'Students',
          subtitle: 'Access student page and student APIs',
          value: _acStudents,
          onChanged: (val) {
            final before = _acStudents;
            setState(() => _acStudents = val);
            _saveToggle(
              key: 'students',
              value: val,
              rollback: () => setState(() => _acStudents = before),
            );
          },
          icon: Icons.people_alt_rounded,
        ),
        _buildPermissionToggle(
          title: 'Subjects',
          subtitle: 'Access subject page and subject APIs',
          value: _acSubjects,
          onChanged: (val) {
            final before = _acSubjects;
            setState(() => _acSubjects = val);
            _saveToggle(
              key: 'subjects',
              value: val,
              rollback: () => setState(() => _acSubjects = before),
            );
          },
          icon: Icons.menu_book_rounded,
        ),
        _buildPermissionToggle(
          title: 'Halls',
          subtitle: 'Access hall setup and hall layout APIs',
          value: _acHalls,
          onChanged: (val) {
            final before = _acHalls;
            setState(() => _acHalls = val);
            _saveToggle(
              key: 'halls',
              value: val,
              rollback: () => setState(() => _acHalls = before),
            );
          },
          icon: Icons.meeting_room_rounded,
        ),
        _buildPermissionToggle(
          title: 'Seat Allocations',
          subtitle: 'Access seat allocation engine and allocation APIs',
          value: _acSeatAllocations,
          onChanged: (val) {
            final before = _acSeatAllocations;
            setState(() => _acSeatAllocations = val);
            _saveToggle(
              key: 'seat_allocations',
              value: val,
              rollback: () => setState(() => _acSeatAllocations = before),
            );
          },
          icon: Icons.event_seat_rounded,
        ),
        _buildPermissionToggle(
          title: 'View Reports',
          subtitle: 'Access detailed examination outcome data',
          value: _acViewReports,
          onChanged: (val) {
            final before = _acViewReports;
            setState(() => _acViewReports = val);
            _saveToggle(
              key: 'view_reports',
              value: val,
              rollback: () => setState(() => _acViewReports = before),
            );
          },
          icon: Icons.analytics_outlined,
        ),
        _buildPermissionToggle(
          title: 'Receive Notifications',
          subtitle: 'Alerts for schedule updates and logs',
          value: _acNotifications,
          onChanged: (val) {
            final before = _acNotifications;
            setState(() => _acNotifications = val);
            _saveToggle(
              key: 'notifications',
              value: val,
              rollback: () => setState(() => _acNotifications = before),
            );
          },
          icon: Icons.notifications_active_outlined,
        ),
      ],
    );
  }

  Widget _buildInvigilatorPermissions() {
    return ListView(
      key: const ValueKey(1),
      children: [
        _buildPermissionToggle(
          title: 'Send Notifications',
          subtitle: 'Broadcast alerts to students in-hall',
          value: _invSendNotifications,
          onChanged: (val) => setState(() => _invSendNotifications = val),
          icon: Icons.send_rounded,
        ),
        _buildPermissionToggle(
          title: 'View Instructions',
          subtitle: 'Access digital SOPs and guidelines',
          value: _invInstructions,
          onChanged: (val) => setState(() => _invInstructions = val),
          icon: Icons.menu_book_rounded,
        ),
      ],
    );
  }

  Widget _buildPermissionToggle({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required IconData icon,
  }) {
    final disableCoordinatorWrites = _selectedRoleIndex == 0 && !_canManage;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F7FC),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: const Color(0xFF1A73E8), size: 24),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: Colors.grey),
        ),
        trailing: Switch.adaptive(
          value: value,
          activeTrackColor: const Color(0xFF1A73E8).withValues(alpha: 0.4),
          activeThumbColor: const Color(0xFF1A73E8),
          onChanged: disableCoordinatorWrites ? null : onChanged,
        ),
      ),
    );
  }
}
