import 'package:exam_seat/services/subject_service.dart';
import 'package:exam_seat/widgets/page_header_card.dart';
import 'package:flutter/material.dart';

class SubjectsPage extends StatelessWidget {
  const SubjectsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: SubjectsContent()),
    );
  }
}

class SubjectsContent extends StatefulWidget {
  const SubjectsContent({super.key});

  @override
  State<SubjectsContent> createState() => _SubjectsContentState();
}

class _SubjectsContentState extends State<SubjectsContent> {
  // --- Retained Backend Assets ---
  final SubjectService _service = const SubjectService();
  final TextEditingController _subjectNameController = TextEditingController();
  final TextEditingController _subjectCodeController = TextEditingController();

  int _activeTab = 0;
  bool _showAddForm = false;
  bool _busy = false;
  bool _isError = false;
  String? _statusMessage;

  String _selectedDepartment = 'None';
  String _selectedSemester = 'None';
  String _selectedLinkedSubject = 'None';
  String _selectedRemoveSubject = 'None';

  List<SubjectItem> _linkedSubjects = const [];
  List<SubjectItem> _allSubjects = const [];

  final List<String> _departments = const ['None', 'CSE', 'ECE', 'EEE', 'MECH', 'CIVIL'];
  final List<String> _semesters = const ['None', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII'];

  @override
  void initState() {
    super.initState();
    _loadLinkedSubjects();
    _loadAllSubjects();
  }

  @override
  void dispose() {
    _subjectNameController.dispose();
    _subjectCodeController.dispose();
    super.dispose();
  }

  // --- Retained Backend Logic (Untouched) ---
  Future<void> _loadLinkedSubjects() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final subjects = await _service.listSubjectsForSelection(
        department: _selectedDepartment == 'None' ? '' : _selectedDepartment,
        semester: _selectedSemester == 'None' ? '' : _selectedSemester,
      );
      if (!mounted) return;
      setState(() {
        _linkedSubjects = subjects;
        final names = <String>{'None', ...subjects.map((e) => e.name)};
        if (!names.contains(_selectedLinkedSubject)) {
          _selectedLinkedSubject = 'None';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _statusMessage = e.toString().replaceFirst('SubjectServiceException: ', '');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadAllSubjects() async {
    try {
      final subjects = await _service.listAllSubjects();
      if (!mounted) return;
      setState(() {
        _allSubjects = subjects;
        final names = <String>{'None', ...subjects.map((e) => e.name)};
        if (!names.contains(_selectedRemoveSubject)) {
          _selectedRemoveSubject = 'None';
        }
      });
    } catch (_) {}
  }

  Future<void> _createSubject() async {
    final name = _subjectNameController.text.trim();
    final code = _subjectCodeController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _isError = true;
        _statusMessage = 'Enter subject name.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final created = await _service.createSubject(
        name: name,
        code: code,
        department: _selectedDepartment == 'None' ? '' : _selectedDepartment,
        semester: _selectedSemester == 'None' ? '' : _selectedSemester,
      );
      _subjectNameController.clear();
      _subjectCodeController.clear();
      _showAddForm = false;
      await _loadLinkedSubjects();
      await _loadAllSubjects();
      if (!mounted) return;
      setState(() {
        _isError = false;
        _statusMessage = 'Subject "${created.name}" added successfully.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _statusMessage = e.toString().replaceFirst('SubjectServiceException: ', '');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeSelectedSubject() async {
    if (_selectedRemoveSubject == 'None') return;
    final subject = _allSubjects.where((s) => s.name == _selectedRemoveSubject).toList();
    if (subject.isEmpty) {
      setState(() {
        _isError = true;
        _statusMessage = 'Selected subject not found.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      await _service.deleteSubject(subject.first.id);
      _selectedRemoveSubject = 'None';
      await _loadLinkedSubjects();
      await _loadAllSubjects();
      if (!mounted) return;
      setState(() {
        _isError = false;
        _statusMessage = 'Subject removed successfully.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _statusMessage = e.toString().replaceFirst('SubjectServiceException: ', '');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --- Professional UI Methods ---

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTopHeader(),
          const SizedBox(height: 24),
          if (_statusMessage != null) _buildStatusBanner(),
          _buildSlidingTabControl(),
          const SizedBox(height: 24),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _activeTab == 0 ? _buildAddView() : _buildRemoveView(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeader() {
    return const PageHeaderCard(
      title: 'Subjects Management',
      subtitle: 'Map academic curriculum with departmental hierarchy.',
    );
  }

  Widget _buildStatusBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _isError ? const Color(0xFFFFEBEE) : const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _isError ? Colors.red.shade100 : Colors.green.shade100),
      ),
      child: Row(
        children: [
          Icon(_isError ? Icons.error_outline : Icons.check_circle_outline, 
               color: _isError ? Colors.red : Colors.green, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _statusMessage!,
              style: TextStyle(color: _isError ? const Color(0xFFC62828) : const Color(0xFF2E7D32), fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlidingTabControl() {
    return Container(
      height: 56,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          _tabButton('Registry Access', 0),
          _tabButton('Decommissioning', 1),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final selected = _activeTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _activeTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)] : [],
          ),
          child: Text(
            label,
            style: TextStyle(color: selected ? const Color(0xFF0F172A) : Colors.blueGrey, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  Widget _buildAddView() {
    final linkedNames = ['None', ..._linkedSubjects.map((e) => e.name)];
    final canShowAddForm = _showAddForm || _linkedSubjects.isEmpty || _selectedLinkedSubject == 'None';

    return Container(
      key: const ValueKey('add'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Relational Filter", style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF64748B), fontSize: 11, letterSpacing: 1.2)),
            const SizedBox(height: 16),
            _buildResponsiveDropdownRow(),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 24),
            _buildLinkedSubjectRow(linkedNames, canShowAddForm),
            if (canShowAddForm) _buildAddSubjectForm(),
          ],
        ),
      ),
    );
  }

  Widget _buildResponsiveDropdownRow() {
    return LayoutBuilder(builder: (context, constraints) {
      bool useColumn = constraints.maxWidth < 450;
      return useColumn 
        ? Column(children: [
            _buildDropdownField('Department', _departments, _selectedDepartment, (v) {
              setState(() => _selectedDepartment = v!);
              _loadLinkedSubjects();
            }),
            const SizedBox(height: 12),
            _buildDropdownField('Semester', _semesters, _selectedSemester, (v) {
              setState(() => _selectedSemester = v!);
              _loadLinkedSubjects();
            }),
          ])
        : Row(children: [
            Expanded(child: _buildDropdownField('Department', _departments, _selectedDepartment, (v) {
              setState(() => _selectedDepartment = v!);
              _loadLinkedSubjects();
            })),
            const SizedBox(width: 16),
            Expanded(child: _buildDropdownField('Semester', _semesters, _selectedSemester, (v) {
              setState(() => _selectedSemester = v!);
              _loadLinkedSubjects();
            })),
          ]);
    });
  }

  Widget _buildLinkedSubjectRow(List<String> names, bool canShowAddForm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Existing Registry", style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF64748B), fontSize: 11, letterSpacing: 1.2)),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildDropdownField('Current Linked Subjects', names, 
                names.contains(_selectedLinkedSubject) ? _selectedLinkedSubject : 'None', 
                (v) => setState(() => _selectedLinkedSubject = v!)),
            ),
            const SizedBox(width: 12),
            _buildCircleIconButton(canShowAddForm ? Icons.close : Icons.add, () => setState(() => _showAddForm = !_showAddForm)),
          ],
        ),
      ],
    );
  }

  Widget _buildAddSubjectForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        const Text("Authorization Required", style: TextStyle(fontWeight: FontWeight.w800, color: Colors.blueAccent, fontSize: 11, letterSpacing: 1.2)),
        const SizedBox(height: 16),
        _buildTextField('Subject Full Name', Icons.book_outlined, _subjectNameController),
        const SizedBox(height: 16),
        _buildTextField('Institutional Code', Icons.qr_code_2_rounded, _subjectCodeController),
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          height: 58,
          child: ElevatedButton(
            onPressed: _busy ? null : _createSubject,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 0,
            ),
            child: _busy 
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('AUTHORIZE & MAP SUBJECT', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.5)),
          ),
        ),
      ],
    );
  }

  Widget _buildRemoveView() {
    final allNames = ['None', ..._allSubjects.map((e) => e.name)];
    return Container(
      key: const ValueKey('remove'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFEE2E2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Secure Decommissioning", style: TextStyle(fontWeight: FontWeight.w800, color: Colors.redAccent, fontSize: 11, letterSpacing: 1.2)),
          const SizedBox(height: 24),
          _buildDropdownField('Select Target Subject', allNames, 
            allNames.contains(_selectedRemoveSubject) ? _selectedRemoveSubject : 'None', 
            (v) => setState(() => _selectedRemoveSubject = v!)),
          const SizedBox(height: 32),
          const Text("WARNING: This action is permanent and will detach this subject from all departmental records.", 
                     style: TextStyle(color: Colors.red, fontSize: 12, fontStyle: FontStyle.italic)),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 58,
            child: ElevatedButton.icon(
              onPressed: _busy || _selectedRemoveSubject == 'None' ? null : _removeSelectedSubject,
              icon: const Icon(Icons.delete_forever_rounded),
              label: const Text('PERMANENT REMOVAL', style: TextStyle(fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- UI Component Helpers ---

  Widget _buildDropdownField(String label, List<String> items, String current, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      value: current,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w600, fontSize: 13),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildTextField(String label, IconData icon, TextEditingController controller) {
    return TextField(
      controller: controller,
      style: const TextStyle(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20, color: const Color(0xFF94A3B8)),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildCircleIconButton(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(50),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFF0F172A), shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }
}
