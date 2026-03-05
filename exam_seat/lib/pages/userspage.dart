import 'package:exam_seat/services/user_management_service.dart';
import 'package:exam_seat/widgets/page_header_card.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

enum UserAction { create, update, remove }

class RoleOption {
  const RoleOption({required this.value, required this.label});
  final String value;
  final String label;
}

class UserManagementProvider extends ChangeNotifier {
  UserManagementProvider();

  final UserManagementService _service = const UserManagementService();

  final List<RoleOption> availableRoles = const <RoleOption>[
    RoleOption(value: 'examination', label: 'Examination'),
    RoleOption(value: 'academic_coordinator', label: 'Academic Coordinator'),
    RoleOption(value: 'invigilator', label: 'Invigilator'),
    RoleOption(value: 'student', label: 'Student'),
  ];

  UserAction _activeAction = UserAction.create;
  UserAction get activeAction => _activeAction;
  set activeAction(UserAction action) {
    _activeAction = action;
    _statusMessage = null;
    _isError = false;
    if (action != UserAction.update) {
      _searchedUser = null;
    }
    notifyListeners();
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  bool _isError = false;
  bool get isError => _isError;

  String _createUsername = '';
  String get createUsername => _createUsername;
  set createUsername(String v) {
    _createUsername = v;
    notifyListeners();
  }

  String _createPassword = '';
  String get createPassword => _createPassword;
  set createPassword(String v) {
    _createPassword = v;
    notifyListeners();
  }

  String _createRole = 'invigilator';
  String get createRole => _createRole;
  set createRole(String v) {
    _createRole = v;
    notifyListeners();
  }

  String _updateSearchQuery = '';
  String get updateSearchQuery => _updateSearchQuery;
  set updateSearchQuery(String v) {
    _updateSearchQuery = v;
    notifyListeners();
  }

  String _updateNewPassword = '';
  String get updateNewPassword => _updateNewPassword;
  set updateNewPassword(String v) {
    _updateNewPassword = v;
    notifyListeners();
  }

  String _updateRole = 'invigilator';
  String get updateRole => _updateRole;
  set updateRole(String v) {
    _updateRole = v;
    notifyListeners();
  }

  ManagedUser? _searchedUser;
  ManagedUser? get searchedUser => _searchedUser;
  bool get userFoundForUpdate => _searchedUser != null;

  String _removeUserQuery = '';
  String get removeUserQuery => _removeUserQuery;
  set removeUserQuery(String v) {
    _removeUserQuery = v;
    notifyListeners();
  }

  String _removeConfirmUsername = '';
  String get removeConfirmUsername => _removeConfirmUsername;
  set removeConfirmUsername(String v) {
    _removeConfirmUsername = v;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setStatus(String message, {bool error = false}) {
    _statusMessage = message;
    _isError = error;
    notifyListeners();
  }

  Future<void> completeProvisioning() async {
    if (_createUsername.trim().isEmpty || _createPassword.isEmpty) {
      _setStatus('Username and password are required.', error: true);
      return;
    }
    _setLoading(true);
    try {
      final user = await _service.createUser(
        username: _createUsername,
        password: _createPassword,
        role: _createRole,
      );
      _setStatus('User ${user.username} created successfully.');
      _createUsername = '';
      _createPassword = '';
    } catch (e) {
      _setStatus(e.toString().replaceFirst('UserManagementException: ', ''), error: true);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> searchUser() async {
    if (_updateSearchQuery.trim().isEmpty) {
      _setStatus('Enter username or ID to search.', error: true);
      return;
    }
    _setLoading(true);
    try {
      final user = await _service.searchUser(_updateSearchQuery);
      _searchedUser = user;
      _updateRole = user.role;
      _setStatus('User found: ${user.username}');
    } catch (e) {
      _searchedUser = null;
      _setStatus(e.toString().replaceFirst('UserManagementException: ', ''), error: true);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> applyChanges() async {
    final user = _searchedUser;
    if (user == null) {
      _setStatus('Search user first.', error: true);
      return;
    }
    if (_updateNewPassword.isEmpty && _updateRole == user.role) {
      _setStatus('No changes detected.', error: true);
      return;
    }
    _setLoading(true);
    try {
      final updated = await _service.updateUser(
        userId: user.id,
        password: _updateNewPassword.isNotEmpty ? _updateNewPassword : null,
        role: _updateRole,
      );
      _searchedUser = updated;
      _updateNewPassword = '';
      _setStatus('User ${updated.username} updated successfully.');
    } catch (e) {
      _setStatus(e.toString().replaceFirst('UserManagementException: ', ''), error: true);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> confirmDeletion() async {
    if (_removeUserQuery.trim().isEmpty || _removeConfirmUsername.trim().isEmpty) {
      _setStatus('User ID/username and confirm username are required.', error: true);
      return;
    }
    _setLoading(true);
    try {
      final user = await _service.searchUser(_removeUserQuery);
      await _service.removeUser(
        userId: user.id,
        confirmUsername: _removeConfirmUsername,
      );
      _setStatus('User ${user.username} removed successfully.');
      _removeUserQuery = '';
      _removeConfirmUsername = '';
    } catch (e) {
      _setStatus(e.toString().replaceFirst('UserManagementException: ', ''), error: true);
    } finally {
      _setLoading(false);
    }
  }
}

class UsersPage extends StatelessWidget {
  const UsersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFF8FAFC),
      body: SafeArea(
        child: UsersContent(),
      ),
    );
  }
}

class UsersContent extends StatelessWidget {
  const UsersContent({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => UserManagementProvider(),
      child: const _UsersBody(),
    );
  }
}

class _UsersBody extends StatelessWidget {
  const _UsersBody();

  @override
  Widget build(BuildContext context) {
    final bool isMobile = MediaQuery.of(context).size.width < 600;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeaderCard(
                title: 'Identity Control Center',
                subtitle: 'Provision and audit institutional access levels.',
              ),
              const SizedBox(height: 20),
              const _SlidingNavControl(),
              const SizedBox(height: 20),
              const _StatusBanner(),
              const SizedBox(height: 20),
              Consumer<UserManagementProvider>(
                builder: (context, p, _) {
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: switch (p.activeAction) {
                      UserAction.create => CreateUserCard(key: const ValueKey('create'), isMobile: isMobile),
                      UserAction.update => UpdateUserCard(key: const ValueKey('update'), isMobile: isMobile),
                      UserAction.remove => RemoveUserCard(key: const ValueKey('remove'), isMobile: isMobile),
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner();

  @override
  Widget build(BuildContext context) {
    return Consumer<UserManagementProvider>(
      builder: (context, p, _) {
        if (p.statusMessage == null) {
          return const SizedBox.shrink();
        }
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: p.isError ? const Color(0xFFFFEBEE) : const Color(0xFFE8F5E9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            p.statusMessage!,
            style: TextStyle(
              color: p.isError ? const Color(0xFFB71C1C) : const Color(0xFF1B5E20),
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      },
    );
  }
}

class _SlidingNavControl extends StatelessWidget {
  const _SlidingNavControl();

  @override
  Widget build(BuildContext context) {
    final p = context.watch<UserManagementProvider>();
    final double controlWidth = MediaQuery.of(context).size.width > 600 ? 550 : double.infinity;

    Alignment alignment;
    switch (p.activeAction) {
      case UserAction.create:
        alignment = Alignment.centerLeft;
      case UserAction.update:
        alignment = Alignment.center;
      case UserAction.remove:
        alignment = Alignment.centerRight;
    }

    return Center(
      child: Container(
        height: 60,
        width: controlWidth,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: const Duration(milliseconds: 250),
              alignment: alignment,
              child: FractionallySizedBox(
                widthFactor: 1 / 3,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10)],
                  ),
                ),
              ),
            ),
            Row(
              children: [
                _navItem(context, 'Create', UserAction.create, Icons.person_add_rounded),
                _navItem(context, 'Update', UserAction.update, Icons.manage_accounts_rounded),
                _navItem(context, 'Remove', UserAction.remove, Icons.person_remove_rounded),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(BuildContext context, String label, UserAction action, IconData icon) {
    final p = context.watch<UserManagementProvider>();
    final isSelected = p.activeAction == action;
    final bool isCompact = MediaQuery.of(context).size.width < 450;

    return Expanded(
      child: GestureDetector(
        onTap: () => p.activeAction = action,
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: isSelected ? const Color(0xFF0F172A) : Colors.blueGrey),
              if (!isCompact) ...[
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                    color: isSelected ? const Color(0xFF0F172A) : Colors.blueGrey,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BaseCard extends StatelessWidget {
  const _BaseCard({required this.title, required this.children, required this.color, required this.isMobile});
  final String title;
  final List<Widget> children;
  final Color color;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isMobile ? 24 : 36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.05), blurRadius: 30, offset: const Offset(0, 12))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.circle, color: color, size: 10),
            const SizedBox(width: 10),
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 28),
          ...children,
        ],
      ),
    );
  }
}

class CreateUserCard extends StatelessWidget {
  const CreateUserCard({super.key, required this.isMobile});
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<UserManagementProvider>();
    return _BaseCard(
      title: 'Provision New User',
      color: Colors.blueAccent,
      isMobile: isMobile,
      children: [
        _buildTextField('Username', Icons.alternate_email, (v) => p.createUsername = v),
        const SizedBox(height: 16),
        _buildTextField('Password', Icons.lock_outline, (v) => p.createPassword = v, isPassword: true),
        const SizedBox(height: 16),
        _buildRoleDropdown(
          p.createRole,
          (v) {
            if (v != null) p.createRole = v;
          },
          p.availableRoles,
        ),
        const SizedBox(height: 24),
        _buildActionButton(
          p.isLoading ? 'Processing...' : 'CREATE USER',
          const Color(0xFF0F172A),
          p.isLoading ? null : p.completeProvisioning,
        ),
      ],
    );
  }
}

class UpdateUserCard extends StatelessWidget {
  const UpdateUserCard({super.key, required this.isMobile});
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<UserManagementProvider>();
    return _BaseCard(
      title: 'Update Registry',
      color: Colors.orange,
      isMobile: isMobile,
      children: [
        _buildTextField(
          'Search Username or ID',
          Icons.search,
          (v) => p.updateSearchQuery = v,
          suffix: IconButton(
            icon: const Icon(Icons.manage_search_rounded, color: Colors.orange),
            onPressed: p.isLoading ? null : p.searchUser,
          ),
        ),
        if (p.userFoundForUpdate && p.searchedUser != null) ...[
          const SizedBox(height: 20),
          Text('Found: ${p.searchedUser!.username} (ID: ${p.searchedUser!.id})', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          _buildTextField('New Password', Icons.vpn_key_rounded, (v) => p.updateNewPassword = v, isPassword: true),
          const SizedBox(height: 16),
          _buildRoleDropdown(
            p.updateRole,
            (v) {
              if (v != null) p.updateRole = v;
            },
            p.availableRoles,
          ),
          const SizedBox(height: 24),
          _buildActionButton(
            p.isLoading ? 'Processing...' : 'UPDATE USER',
            Colors.orange,
            p.isLoading ? null : p.applyChanges,
          ),
        ],
      ],
    );
  }
}

class RemoveUserCard extends StatelessWidget {
  const RemoveUserCard({super.key, required this.isMobile});
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<UserManagementProvider>();
    return _BaseCard(
      title: 'Decommission Account',
      color: Colors.redAccent,
      isMobile: isMobile,
      children: [
        _buildTextField('User ID or Username', Icons.fingerprint, (v) => p.removeUserQuery = v),
        const SizedBox(height: 16),
        _buildTextField('Confirm Username', Icons.person_off_rounded, (v) => p.removeConfirmUsername = v),
        const SizedBox(height: 16),
        const Text('This action is permanent and stored in removed list audit.', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700, fontSize: 12)),
        const SizedBox(height: 20),
        _buildActionButton(
          p.isLoading ? 'Processing...' : 'REMOVE USER',
          Colors.redAccent,
          p.isLoading ? null : p.confirmDeletion,
        ),
      ],
    );
  }
}

Widget _buildTextField(String label, IconData icon, ValueChanged<String> onChanged, {bool isPassword = false, Widget? suffix}) {
  return TextFormField(
    obscureText: isPassword,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20, color: Colors.blueGrey),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFFF1F5F9),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
  );
}

Widget _buildRoleDropdown(String selected, ValueChanged<String?> onChanged, List<RoleOption> roles) {
  return DropdownButtonFormField<String>(
    initialValue: selected,
    decoration: InputDecoration(
      labelText: 'Role',
      prefixIcon: const Icon(Icons.verified_user_outlined, size: 20),
      filled: true,
      fillColor: const Color(0xFFF1F5F9),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    items: roles
        .map((r) => DropdownMenuItem(value: r.value, child: Text(r.label)))
        .toList(),
    onChanged: onChanged,
  );
}

Widget _buildActionButton(String label, Color color, VoidCallback? onPressed) {
  return SizedBox(
    width: double.infinity,
    height: 56,
    child: ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
    ),
  );
}
