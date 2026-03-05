import 'dart:async';

import 'package:exam_seat/services/student_import_service.dart';
import 'package:exam_seat/services/subject_service.dart';
import 'package:exam_seat/widgets/page_header_card.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class StudentsPage extends StatelessWidget {
  const StudentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: StudentsContent()),
    );
  }
}

class StudentsContent extends StatefulWidget {
  const StudentsContent({super.key});

  @override
  State<StudentsContent> createState() => _StudentsContentState();
}

class _StudentsContentState extends State<StudentsContent> {
  int _activeTab = 0; // 0: Students, 1: Add, 2: Remove
  final _idController = TextEditingController();
  final _searchController = TextEditingController();
  final StudentImportService _studentImportService = const StudentImportService();
  final SubjectService _subjectService = const SubjectService();

  bool _isBusy = false;
  bool _isRegistryLoading = false;
  String? _statusMessage;
  bool _isError = false;
  StudentImportResult? _lastImportResult;
  Timer? _statusTimer;
  Timer? _searchDebounce;

  String _selectedDept = 'None';
  String _selectedSem = 'None';
  String _selectedSubject = 'None';
  String _selectedSession = 'None';
  DateTime? _selectedDate;

  final List<String> _departments = ['None', 'CSE', 'ECE', 'EEE', 'MECH', 'CIVIL'];
  final List<String> _semesters = ['None', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII'];
  List<String> _subjects = ['None'];
  final Map<String, SubjectItem> _subjectByName = <String, SubjectItem>{};
  final List<String> _sessions = ['None', 'Morning', 'Afternoon'];

  List<StudentRegistryItem> _registryItems = <StudentRegistryItem>[];

  bool get _isUploadEnabled {
    final allNone = _selectedDept == 'None' &&
        _selectedSem == 'None' &&
        _selectedSubject == 'None' &&
        _selectedSession == 'None' &&
        _selectedDate == null;
    final allSelected = _selectedDept != 'None' &&
        _selectedSem != 'None' &&
        _selectedSubject != 'None' &&
        _selectedSession != 'None' &&
        _selectedDate != null;
    final specificSelected = _selectedSubject != 'None' &&
        _selectedDate != null &&
        _selectedSession != 'None' &&
        _selectedDept == 'None' &&
        _selectedSem == 'None';
    return allNone || allSelected || specificSelected;
  }

  String _apiValue(String value) => value == 'None' ? '' : value;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
    _loadRegistry();
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _searchDebounce?.cancel();
    _idController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSubjects() async {
    try {
      final dept = _selectedDept == 'None' ? '' : _selectedDept;
      final sem = _selectedSem == 'None' ? '' : _selectedSem;
      final items = await _subjectService.listSubjectsForSelection(department: dept, semester: sem);
      if (!mounted) return;
      setState(() {
        _subjects = ['None', ...items.map((e) => e.name)];
        _subjectByName
          ..clear()
          ..addEntries(items.map((e) => MapEntry(e.name, e)));
        if (!_subjects.contains(_selectedSubject)) {
          _selectedSubject = 'None';
        }
      });
    } catch (_) {}
  }

  Future<void> _loadRegistry() async {
    if (!mounted) return;
    setState(() => _isRegistryLoading = true);
    try {
      final items = await _studentImportService.getRegistryStudents(
        department: _apiValue(_selectedDept),
        semester: _apiValue(_selectedSem),
        subjectName: _apiValue(_selectedSubject),
        examSession: _apiValue(_selectedSession),
        examDate: _selectedDate == null
            ? ''
            : '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}',
        search: _searchController.text.trim(),
      );
      if (!mounted) return;
      setState(() => _registryItems = items);
    } catch (e) {
      if (!mounted) return;
      _setStatus(e.toString(), isError: true, autoClear: true);
    } finally {
      if (mounted) {
        setState(() => _isRegistryLoading = false);
      }
    }
  }

  void _setStatus(String message, {required bool isError, bool autoClear = true}) {
    _statusTimer?.cancel();
    setState(() {
      _statusMessage = message;
      _isError = isError;
    });
    if (autoClear) {
      _statusTimer = Timer(const Duration(seconds: 4), () {
        if (!mounted) return;
        setState(() => _statusMessage = null);
      });
    }
  }

  void _clearStatus() {
    _statusTimer?.cancel();
    if (mounted) {
      setState(() => _statusMessage = null);
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), _loadRegistry);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          const SizedBox(height: 24),
          _buildSlidingToggle(),
          const SizedBox(height: 24),
          if (_statusMessage != null) ...[
            _buildStatusBanner(),
            const SizedBox(height: 16),
          ],
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _activeTab == 0
                  ? _buildRegistryTabView()
                  : (_activeTab == 1 ? _buildAddStudentTabView() : _buildRemoveStudentTabView()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return PageHeaderCard(
      title: 'Student Directory',
      subtitle: 'Relational academic data management and registry operations.',
      trailing: _activeTab == 0 ? _buildExportActions() : null,
    );
  }

  Widget _buildExportActions() {
    return Row(
      children: [
        _buildIconBtn(Icons.table_view_rounded, Colors.green, 'excel'),
        const SizedBox(width: 8),
        _buildIconBtn(Icons.description_outlined, Colors.blueGrey, 'csv'),
      ],
    );
  }

  Widget _buildIconBtn(IconData icon, Color color, String format) {
    return IconButton(
      onPressed: _isBusy ? null : () => _handleExport(format),
      icon: Icon(icon, color: color, size: 24),
      style: IconButton.styleFrom(backgroundColor: color.withOpacity(0.1)),
    );
  }

  Widget _buildSlidingToggle() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth > 600 ? 600.0 : constraints.maxWidth;
        return Center(
          child: Container(
            height: 54,
            width: maxWidth,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Stack(
              children: [
                AnimatedAlign(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOutCubic,
                  alignment: _activeTab == 0
                      ? Alignment.centerLeft
                      : (_activeTab == 1 ? Alignment.center : Alignment.centerRight),
                  child: FractionallySizedBox(
                    widthFactor: 1 / 3,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    _buildTabButton('Students', 0),
                    _buildTabButton('Add Students', 1),
                    _buildTabButton('Remove Student', 2),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTabButton(String label, int index) {
    final isSelected = _activeTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _activeTab = index);
          _clearStatus();
          if (index == 0) {
            _loadRegistry();
          }
        },
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isSelected ? const Color(0xFF0F172A) : Colors.blueGrey,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegistryTabView() {
    return Column(
      key: const ValueKey(0),
      children: [
        _buildSelectionMatrix(forAddTab: false),
        const SizedBox(height: 20),
        _buildSearchField(),
        const SizedBox(height: 16),
        Expanded(child: _buildStudentList()),
      ],
    );
  }

  Widget _buildStudentList() {
    if (_isRegistryLoading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_registryItems.isEmpty) {
      return const Center(
        child: Text(
          'No students found for current filters.',
          style: TextStyle(color: Colors.blueGrey),
        ),
      );
    }
    return ListView.separated(
      itemCount: _registryItems.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = _registryItems[index];
        final details = 'ID: ${item.studentId} | Sem: ${item.semester} | Subject: ${item.subjectName}';
        final emailInfo = item.email.trim().isEmpty ? '' : ' | ${item.email.trim()}';
        return ListTile(
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFF1F5F9),
            child: Icon(Icons.person, size: 16),
          ),
          title: Text(
            item.studentName,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          subtitle: Text(
            '$details$emailInfo',
            style: const TextStyle(fontSize: 11),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Colors.grey),
        );
      },
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Search name or ID...',
        prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF0F172A)),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF0F172A), width: 1.5),
        ),
      ),
      onChanged: _onSearchChanged,
    );
  }

  Widget _buildAddStudentTabView() {
    return SingleChildScrollView(
      key: const ValueKey(1),
      child: Column(
        children: [
          _buildSelectionMatrix(forAddTab: true),
          const SizedBox(height: 20),
          _buildActionCard(
            title: 'Bulk Import',
            description: 'Import student data via Excel based on current criteria.',
            icon: Icons.cloud_upload_rounded,
            color: _isUploadEnabled ? Colors.blueAccent : Colors.grey,
            actionLabel: 'Download Template',
            onAction: _isBusy ? null : _downloadTemplate,
            secondaryAction: _buildUploadZone(),
          ),
          if (_lastImportResult != null) _buildImportResultCard(_lastImportResult!),
        ],
      ),
    );
  }

  Widget _buildRemoveStudentTabView() {
    return SingleChildScrollView(
      key: const ValueKey(2),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _isBusy ? null : _showRemovedListPopup,
              icon: const Icon(Icons.history_edu_rounded, size: 18),
              label: const Text('REMOVED LIST'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _buildActionCard(
            title: 'Decommission Student',
            description: 'Remove a record using Student ID.',
            icon: Icons.person_remove_alt_1_rounded,
            color: Colors.redAccent,
            secondaryAction: Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Column(
                children: [
                  TextField(
                    controller: _idController,
                    decoration: InputDecoration(
                      labelText: 'Student ID',
                      prefixIcon: const Icon(Icons.fingerprint),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isBusy ? null : _removeStudentRecord,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text(
                        'REMOVE RECORD',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionMatrix({required bool forAddTab}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _buildCustomDropdown('Dept', _departments, _selectedDept, (v) async {
            setState(() => _selectedDept = v!);
            await _loadSubjects();
            _loadRegistry();
          }),
          _buildCustomDropdown('Sem', _semesters, _selectedSem, (v) async {
            setState(() => _selectedSem = v!);
            await _loadSubjects();
            _loadRegistry();
          }),
          _buildCustomDropdown('Subject', _subjects, _selectedSubject, (v) {
            setState(() => _selectedSubject = v!);
            _loadRegistry();
          }),
          _buildCustomDropdown('Session', _sessions, _selectedSession, (v) {
            setState(() => _selectedSession = v!);
            _loadRegistry();
          }),
          _buildDatePicker(),
          if (!forAddTab)
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _selectedDept = 'None';
                  _selectedSem = 'None';
                  _selectedSubject = 'None';
                  _selectedSession = 'None';
                  _selectedDate = null;
                });
                _loadSubjects();
                _loadRegistry();
              },
              icon: const Icon(Icons.clear),
              label: const Text('Clear'),
            ),
        ],
      ),
    );
  }

  Widget _buildCustomDropdown(
    String label,
    List<String> items,
    String value,
    ValueChanged<String?> onChanged,
  ) {
    return SizedBox(
      width: 130,
      child: DropdownButtonFormField<String>(
        value: value,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
        ),
        items: items
            .map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 11))))
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildDatePicker() {
    return SizedBox(
      width: 140,
      child: InkWell(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: _selectedDate ?? DateTime.now(),
            firstDate: DateTime(2025),
            lastDate: DateTime(2030),
          );
          if (picked != null) {
            setState(() => _selectedDate = picked);
            _loadRegistry();
          }
        },
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              const Icon(Icons.event, size: 14, color: Colors.blueGrey),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _selectedDate == null
                      ? 'Date'
                      : '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}',
                  style: const TextStyle(fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_selectedDate != null)
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedDate = null);
                    _loadRegistry();
                  },
                  child: const Icon(Icons.close, size: 14, color: Colors.blueGrey),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _isError ? Colors.red.shade50 : Colors.green.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        _statusMessage!,
        style: TextStyle(
          color: _isError ? Colors.red : Colors.green.shade900,
          fontWeight: FontWeight.bold,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? secondaryAction,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF1F5F9)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(width: 10),
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.download_rounded, size: 16),
              label: Text(actionLabel, style: const TextStyle(fontSize: 12)),
            ),
          ],
          if (secondaryAction != null) secondaryAction,
        ],
      ),
    );
  }

  Widget _buildUploadZone() {
    return Opacity(
      opacity: _isUploadEnabled ? 1.0 : 0.4,
      child: AbsorbPointer(
        absorbing: !_isUploadEnabled,
        child: Container(
          margin: const EdgeInsets.only(top: 20),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 30),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.blueAccent.withOpacity(0.1)),
          ),
          child: Column(
            children: [
              const Icon(Icons.upload_file_rounded, color: Colors.blueAccent, size: 32),
              const SizedBox(height: 12),
              const Text('Upload Excel File', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _isBusy || !_isUploadEnabled ? null : _pickAndUploadExcel,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                ),
                child: Text(_isBusy ? '...' : 'Select File'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImportResultCard(StudentImportResult result) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Text(
        'Summary: +${result.createdCount} New, ${result.updatedCount} Updated, ${result.skippedCount} Skipped',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }

  Future<void> _handleExport(String format) async {
    setState(() => _isBusy = true);
    _setStatus('Exporting ${format.toUpperCase()}...', isError: false, autoClear: false);
    try {
      await _studentImportService.exportRegistry(
        format: format,
        department: _apiValue(_selectedDept),
        semester: _apiValue(_selectedSem),
        subjectName: _apiValue(_selectedSubject),
        examSession: _apiValue(_selectedSession),
        examDate: _selectedDate == null
            ? ''
            : '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}',
      );
      _setStatus('${format.toUpperCase()} exported successfully.', isError: false);
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _downloadTemplate() async {
    setState(() => _isBusy = true);
    _clearStatus();
    try {
      await _studentImportService.downloadTemplate();
      _setStatus('Template downloaded successfully.', isError: false);
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _pickAndUploadExcel() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    setState(() {
      _isBusy = true;
      _lastImportResult = null;
    });
    _clearStatus();
    try {
      final result = await _studentImportService.uploadExcel(
        fileBytes: file.bytes!,
        fileName: file.name,
        selectedDepartment: _apiValue(_selectedDept),
        selectedSemester: _apiValue(_selectedSem),
        selectedSubjectName: _apiValue(_selectedSubject),
        selectedSubjectCode: _subjectByName[_selectedSubject]?.code ?? '',
        selectedExamDate: _selectedDate == null
            ? ''
            : '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}',
        selectedExamSession: _apiValue(_selectedSession),
      );
      setState(() => _lastImportResult = result);
      _setStatus('Student import completed.', isError: false);
      await _loadRegistry();
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _removeStudentRecord() async {
    final id = _idController.text.trim();
    if (id.isEmpty) return;
    setState(() => _isBusy = true);
    _clearStatus();
    try {
      await _studentImportService.removeStudent(studentId: id, confirmStudentId: id);
      _idController.clear();
      _setStatus('Student removed successfully.', isError: false);
      await _loadRegistry();
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _showRemovedListPopup() async {
    setState(() => _isBusy = true);
    try {
      final items = await _studentImportService.getRemovedStudents();
      if (!mounted) return;
      final changed = await showDialog<bool>(
        context: context,
        builder: (ctx) => _RemovedListDialog(items: items, service: _studentImportService),
      );
      if (changed == true) {
        _setStatus('Student restored successfully.', isError: false);
        await _loadRegistry();
      }
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }
}

class _RemovedListDialog extends StatefulWidget {
  final List<RemovedStudentItem> items;
  final StudentImportService service;

  const _RemovedListDialog({required this.items, required this.service});

  @override
  State<_RemovedListDialog> createState() => _RemovedListDialogState();
}

class _RemovedListDialogState extends State<_RemovedListDialog> {
  late List<RemovedStudentItem> _items;
  bool _busy = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _items = List<RemovedStudentItem>.from(widget.items);
  }

  Future<void> _revoke(RemovedStudentItem item) async {
    setState(() => _busy = true);
    try {
      await widget.service.revokeRemovedStudent(item.id);
      setState(() {
        _items.removeWhere((e) => e.id == item.id);
        _changed = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.history_rounded, color: Color(0xFF0F172A)),
          SizedBox(width: 12),
          Text('Removed Students', style: TextStyle(fontWeight: FontWeight.w900)),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: _items.isEmpty
            ? const Center(child: Text('No records found'))
            : ListView.separated(
                shrinkWrap: true,
                itemCount: _items.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, i) {
                  final item = _items[i];
                  final emailSuffix = item.email.trim().isEmpty ? '' : ' | ${item.email.trim()}';
                  return ListTile(
                    title: Text(item.studentName, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${item.studentId} | ${item.department} | ${item.semester}$emailSuffix'),
                    trailing: TextButton(
                      onPressed: _busy ? null : () => _revoke(item),
                      child: const Text(
                        'REVOKE',
                        style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold),
                      ),
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, _changed),
          child: const Text('CLOSE'),
        ),
      ],
    );
  }
}
