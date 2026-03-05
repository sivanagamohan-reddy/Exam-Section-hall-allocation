import 'package:exam_seat/services/faculty_service.dart';
import 'package:exam_seat/widgets/page_header_card.dart';
import 'package:flutter/material.dart';

class FacultyPage extends StatelessWidget {
  const FacultyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFF8FAFC),
      body: SafeArea(child: FacultyContent()),
    );
  }
}

class FacultyContent extends StatefulWidget {
  const FacultyContent({super.key});

  @override
  State<FacultyContent> createState() => _FacultyContentState();
}

class _FacultyContentState extends State<FacultyContent> {
  final FacultyService _service = const FacultyService();
  final TextEditingController _usernameController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _message;

  List<FacultyBlock> _blocks = const [];
  List<FacultyFloor> _floors = const [];
  List<FacultyHall> _halls = const [];
  List<FacultyAssignment> _assignments = const [];

  int? _selectedBlockId;
  int? _selectedFloorId;
  int? _selectedHallId;

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _loadMeta() async {
    setState(() { _loading = true; _error = null; });
    try {
      final meta = await _service.fetchMeta();
      if (!mounted) return;
      setState(() {
        _blocks = meta.blocks;
        _floors = meta.floors;
        _halls = meta.halls;
        _assignments = meta.assignments;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('FacultyServiceException: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<FacultyFloor> get _filteredFloors => _selectedBlockId == null ? const [] : _floors.where((f) => f.blockId == _selectedBlockId).toList();
  List<FacultyHall> get _filteredHalls => _selectedFloorId == null ? const [] : _halls.where((h) => h.floorId == _selectedFloorId).toList();

  Future<void> _submit() async {
    final username = _usernameController.text.trim();
    if (username.isEmpty || _selectedHallId == null) {
      setState(() => _error = 'Please complete all fields.');
      return;
    }
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      await _service.assignFaculty(username: username, blockId: _selectedBlockId!, floorId: _selectedFloorId!, hallId: _selectedHallId!);
      _usernameController.clear();
      await _loadMeta();
      setState(() => _message = 'Successfully assigned $username.');
    } catch (e) {
      final errorText = e.toString().replaceFirst('FacultyServiceException: ', '');
      if (mounted) {
        if (_looksLikeSlotConflict(errorText)) {
          await _showFriendlyConflictDialog(errorText);
        } else {
          await _showAssignmentErrorDialog(errorText);
        }
      }
      if (mounted) {
        setState(() => _error = errorText);
      }
    } finally {
      setState(() => _saving = false);
    }
  }

  Future<void> _removeAssignment(String username) async {
    setState(() { _loading = true; _error = null; });
    try {
      await _service.unassignFaculty(username: username);
      await _loadMeta();
      setState(() => _message = 'Removed assignment for $username.');
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('FacultyServiceException: ', ''));
    } finally {
      setState(() => _loading = false);
    }
  }

  bool _looksLikeSlotConflict(String message) {
    final m = message.toLowerCase();
    return m.contains('active slot') || m.contains('already assigned');
  }

  Future<void> _showFriendlyConflictDialog(String rawMessage) async {
    String slot = '';
    final slotRegex = RegExp(r'(\d{4}-\d{2}-\d{2}\s*\([^)]+\))');
    final match = slotRegex.firstMatch(rawMessage);
    if (match != null) {
      slot = match.group(1) ?? '';
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.lock_clock_rounded, color: Color(0xFFB45309)),
            SizedBox(width: 10),
            Expanded(child: Text('Assignment Blocked')),
          ],
        ),
        content: Text(
          slot.isEmpty
              ? 'This invigilator/hall is already assigned for the active exam session.\n\n$rawMessage'
              : 'This invigilator/hall is already assigned for active session $slot.\n\n$rawMessage',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAssignmentErrorDialog(String message) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.error_outline_rounded, color: Color(0xFFB91C1C)),
            SizedBox(width: 10),
            Expanded(child: Text('Assignment Failed')),
          ],
        ),
        content: Text(message.isEmpty ? 'Unable to complete assignment.' : message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: Color(0xFF0F172A)));

    return LayoutBuilder(
      builder: (context, constraints) {
        bool isDesktop = constraints.maxWidth > 900;

        return CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // --- Adaptive Header ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeaderWidget(),
                    if (_error != null) _statusBanner(const Color(0xFFFDECEC), const Color(0xFFC62828), _error!, Icons.error_outline),
                    if (_message != null) _statusBanner(const Color(0xFFE9F7EF), const Color(0xFF2E7D32), _message!, Icons.check_circle_outline),
                    const SizedBox(height: 20),
                    _buildAdaptiveProvisioningCard(isDesktop),
                  ],
                ),
              ),
            ),

            // --- Sticky Section Title ---
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    const Icon(Icons.badge_rounded, color: Color(0xFF0F172A), size: 20),
                    const SizedBox(width: 10),
                    const Text('Faculty Registry', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(20)),
                      child: Text('${_assignments.length} ACTIVE', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                    )
                  ],
                ),
              ),
            ),

            // --- Responsive Registry List ---
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
              sliver: _assignments.isEmpty 
                ? SliverToBoxAdapter(child: _buildEmptyState())
                : SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildFacultyCard(_assignments[index]),
                      childCount: _assignments.length,
                    ),
                  ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeaderWidget() {
    return const Column(
      children: [
        PageHeaderCard(
          title: 'Faculty Register',
          subtitle: 'Manage invigilator hall assignments for active exam sessions.',
        ),
        SizedBox(height: 24),
      ],
    );
  }

  Widget _buildAdaptiveProvisioningCard(bool isDesktop) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 20)],
      ),
      child: Column(
        children: [
          // Dropdowns Row
          isDesktop 
            ? Row(
                children: [
                  Expanded(child: _buildDropdown('Block', _blocks.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(), _selectedBlockId, (v) {
                    setState(() { _selectedBlockId = v; _selectedFloorId = null; _selectedHallId = null; });
                  })),
                  const SizedBox(width: 12),
                  Expanded(child: _buildDropdown('Floor', _filteredFloors.map((f) => DropdownMenuItem(value: f.id, child: Text(f.name))).toList(), _selectedFloorId, (v) {
                    setState(() { _selectedFloorId = v; _selectedHallId = null; });
                  })),
                  const SizedBox(width: 12),
                  Expanded(child: _buildDropdown('Hall', _filteredHalls.map((h) => DropdownMenuItem(value: h.id, child: Text(h.name))).toList(), _selectedHallId, (v) => setState(() => _selectedHallId = v))),
                ],
              )
            : Column(
                children: [
                  _buildDropdown('Block', _blocks.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(), _selectedBlockId, (v) {
                    setState(() { _selectedBlockId = v; _selectedFloorId = null; _selectedHallId = null; });
                  }),
                  const SizedBox(height: 12),
                  _buildDropdown('Floor', _filteredFloors.map((f) => DropdownMenuItem(value: f.id, child: Text(f.name))).toList(), _selectedFloorId, (v) {
                    setState(() { _selectedFloorId = v; _selectedHallId = null; });
                  }),
                  const SizedBox(height: 12),
                  _buildDropdown('Hall', _filteredHalls.map((h) => DropdownMenuItem(value: h.id, child: Text(h.name))).toList(), _selectedHallId, (v) => setState(() => _selectedHallId = v)),
                ],
              ),
          const SizedBox(height: 20),
          // Username and Action Row
          isDesktop 
            ? Row(
                children: [
                  Expanded(child: _buildTextField()),
                  const SizedBox(width: 12),
                  _buildSubmitButton(),
                ],
              )
            : Column(
                children: [
                  _buildTextField(),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: _buildSubmitButton()),
                ],
              ),
        ],
      ),
    );
  }

  Widget _buildTextField() {
    return TextField(
      controller: _usernameController,
      decoration: _inputDecoration('Faculty Username').copyWith(
        prefixIcon: const Icon(Icons.person_search_rounded, size: 20, color: Colors.blueAccent),
        hintText: 'Enter ID or Name...',
      ),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      height: 54,
      child: ElevatedButton.icon(
        onPressed: _saving ? null : _submit,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
        icon: _saving 
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : const Icon(Icons.add_task_rounded, size: 18),
        label: Text(_saving ? 'Authorizing...' : 'Authorize Assignment'),
      ),
    );
  }

  Widget _buildFacultyCard(FacultyAssignment faculty) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFFF1F5F9),
                  child: Text(faculty.username[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(faculty.username, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF0F172A))),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _tag(faculty.role, Colors.blue),
                          _tag(faculty.hallName, Colors.green),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _removeAssignment(faculty.username),
                  icon: const Icon(Icons.delete_forever_rounded, color: Color(0xFFE11D48)),
                  style: IconButton.styleFrom(backgroundColor: const Color(0xFFFFF1F2)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tag(String label, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: color.shade100)),
      child: Text(label, style: TextStyle(color: color.shade700, fontSize: 10, fontWeight: FontWeight.w900)),
    );
  }

  Widget _buildDropdown(String label, List<DropdownMenuItem<int>> items, int? value, ValueChanged<int?> onChanged) {
    return DropdownButtonFormField<int>(
      value: value,
      items: items,
      onChanged: onChanged,
      decoration: _inputDecoration(label),
      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
      style: const TextStyle(fontSize: 14, color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.bold),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      filled: true,
      fillColor: const Color(0xFFF1F5F9),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );
  }

  Widget _statusBanner(Color bg, Color fg, String text, IconData icon) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: fg.withOpacity(0.1))),
      child: Row(
        children: [
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 60),
        child: Column(
          children: [
            Icon(Icons.badge_outlined, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            const Text('No faculty assignments found.', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
