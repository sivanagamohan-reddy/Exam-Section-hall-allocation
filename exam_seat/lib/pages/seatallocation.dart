import 'dart:async';

import 'package:exam_seat/services/hall_service.dart';
import 'package:exam_seat/services/seat_allocation_service.dart';
import 'package:exam_seat/services/subject_service.dart';
import 'package:exam_seat/widgets/page_header_card.dart';
import 'package:flutter/material.dart';

class SeatAllocationPage extends StatelessWidget {
  const SeatAllocationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFF8FAFC),
      body: SafeArea(child: SeatAllocationContent()),
    );
  }
}

class SeatAllocationContent extends StatefulWidget {
  const SeatAllocationContent({super.key});

  @override
  State<SeatAllocationContent> createState() => _SeatAllocationContentState();
}

class _SeatAllocationContentState extends State<SeatAllocationContent> {
  final HallService _hallService = const HallService();
  final SubjectService _subjectService = const SubjectService();
  final SeatAllocationService _allocationService = const SeatAllocationService();

  int _activeTab = 0; // 0 allocate, 1 allocated, 2 remove
  bool _isBusy = false;
  bool _isPreviewLoading = false;
  String? _status;
  bool _isStatusError = false;

  String _pickBlock = 'None';
  String _pickFloor = 'None';
  String _pickHall = 'None';
  String _removeBlock = 'None';
  String _removeFloor = 'None';
  String _removeHall = 'None';
  String _removeSession = 'None';
  DateTime? _removeDate;
  String _selSession = 'None';
  DateTime? _selDate;

  final List<String> _selDepts = <String>[];
  final List<String> _selSems = <String>[];
  final List<String> _selSubs = <String>[];
  final Map<String, String> _multiPickerValues = <String, String>{};
  final List<int> _selBlockIds = <int>[];
  final List<int> _selFloorIds = <int>[];
  final List<int> _selHallIds = <int>[];

  final List<HallBlock> _blocks = <HallBlock>[];
  final List<HallFloor> _floors = <HallFloor>[];
  final List<HallRoom> _halls = <HallRoom>[];
  final List<SubjectItem> _subjects = <SubjectItem>[];
  List<String> _filteredSubjectOptions = <String>['None'];

  SeatAllocationPreview? _preview;
  SeatAllocationRunResult? _lastRun;
  SeatAllocationStatusResult? _filteredStatus;
  bool _isFilteredStatusLoading = false;
  int _allocatedViewMode = 0; // 0 allocated, 1 unallocated
  int _latestRunIdFromStatus = 0;

  String _allocatedDept = 'None';
  String _allocatedSem = 'None';
  String _allocatedSubject = 'None';
  String _allocatedSession = 'None';
  DateTime? _allocatedDate;

  Timer? _previewDebounce;
  Timer? _filteredStatusDebounce;

  static const List<String> _departments = <String>['CSE', 'ECE', 'EEE', 'MECH', 'CIVIL'];
  static const List<String> _semesters = <String>['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII'];

  @override
  void initState() {
    super.initState();
    _loadMasterData();
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    _filteredStatusDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadMasterData() async {
    setState(() => _isBusy = true);
    try {
      final results = await Future.wait([
        _hallService.getMeta(),
        _subjectService.listAllSubjects(),
      ]);
      final meta = results[0] as HallMetaData;
      final subs = results[1] as List<SubjectItem>;
      if (!mounted) return;
      setState(() {
        _blocks
          ..clear()
          ..addAll(meta.blocks);
        _floors
          ..clear()
          ..addAll(meta.floors);
        _halls
          ..clear()
          ..addAll(meta.halls);
        _subjects
          ..clear()
          ..addAll(subs);
      });
      _recomputeSubjectOptions();
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _setStatus(String value, {required bool isError}) {
    setState(() {
      _status = value;
      _isStatusError = isError;
    });
  }

  int? _blockIdByName(String name) {
    final items = _blocks.where((e) => e.name == name).toList();
    return items.isEmpty ? null : items.first.id;
  }

  int? _floorIdByName(String name, {int? blockId}) {
    final base = blockId == null ? _floors : _floors.where((e) => e.blockId == blockId);
    final items = base.where((e) => e.name == name).toList();
    return items.isEmpty ? null : items.first.id;
  }

  int? _hallIdByName(String name, {int? floorId}) {
    final base = floorId == null ? _halls : _halls.where((e) => e.floorId == floorId);
    final items = base.where((e) => e.name == name).toList();
    return items.isEmpty ? null : items.first.id;
  }

  List<HallFloor> get _pickableFloors {
    final bid = _blockIdByName(_pickBlock);
    if (bid == null) return const <HallFloor>[];
    return _floors.where((f) => f.blockId == bid).toList();
  }

  List<HallRoom> get _pickableHalls {
    final fid = _floorIdByName(_pickFloor, blockId: _blockIdByName(_pickBlock));
    if (fid == null) return const <HallRoom>[];
    return _halls.where((h) => h.floorId == fid).toList();
  }

  List<HallFloor> get _removePickableFloors {
    final bid = _blockIdByName(_removeBlock);
    if (bid == null) return const <HallFloor>[];
    return _floors.where((f) => f.blockId == bid).toList();
  }

  List<HallRoom> get _removePickableHalls {
    final fid = _floorIdByName(_removeFloor, blockId: _blockIdByName(_removeBlock));
    if (fid == null) return const <HallRoom>[];
    return _halls.where((h) => h.floorId == fid).toList();
  }

  void _schedulePreview() {
    _previewDebounce?.cancel();
    _previewDebounce = Timer(const Duration(milliseconds: 400), _refreshPreview);
  }

  Future<void> _refreshPreview() async {
    if (_selDate == null || _selSession == 'None' || _selHallIds.isEmpty) {
      if (mounted) {
        setState(() => _preview = null);
      }
      return;
    }
    setState(() => _isPreviewLoading = true);
    try {
      final preview = await _allocationService.preview(
        departments: _selDepts,
        semesters: _selSems,
        subjects: _selSubs,
        blockIds: _selBlockIds,
        floorIds: _selFloorIds,
        hallIds: _selHallIds,
        examDate: _selDate!,
        examSession: _selSession,
      );
      if (!mounted) return;
      setState(() => _preview = preview);
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isPreviewLoading = false);
    }
  }

  Future<void> _initializeAllocation({required bool proceed}) async {
    if (_selDate == null || _selSession == 'None') {
      _setStatus('Select exam date and exam session.', isError: true);
      return;
    }
    if (_selHallIds.isEmpty) {
      _setStatus('Select at least one hall.', isError: true);
      return;
    }
    setState(() => _isBusy = true);
    try {
      final result = await _allocationService.initialize(
        departments: _selDepts,
        semesters: _selSems,
        subjects: _selSubs,
        blockIds: _selBlockIds,
        floorIds: _selFloorIds,
        hallIds: _selHallIds,
        examDate: _selDate!,
        examSession: _selSession,
        proceed: proceed,
      );

      if (result.requiresProceed && !proceed) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) {
            return AlertDialog(
              title: const Text('Insufficient Seats'),
              content: Text(
                'Allocatable: ${result.allocatedCount}\nNot Allocatable: ${result.unallocatedCount}\n\nProceed with partial allocation?',
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _initializeAllocation(proceed: true);
                  },
                  child: const Text('Proceed'),
                ),
              ],
            );
          },
        );
        return;
      }

      if (!mounted) return;
      setState(() {
        _lastRun = result;
        _activeTab = 1;
        _allocatedDate = _selDate;
        _allocatedSession = _selSession;
      });
      _setStatus('Allocation completed successfully.', isError: false);
      _schedulePreview();
      _scheduleFilteredStatusLoad();
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _addString(List<String> target, String value) {
    if (value == 'None' || value.trim().isEmpty || target.contains(value)) return;
    setState(() => target.add(value));
    if (identical(target, _selDepts) || identical(target, _selSems)) {
      _recomputeSubjectOptions();
    }
    _schedulePreview();
  }

  void _removeString(List<String> target, String value) {
    setState(() => target.remove(value));
    if (identical(target, _selDepts) || identical(target, _selSems)) {
      _recomputeSubjectOptions();
    }
    _schedulePreview();
  }

  void _recomputeSubjectOptions() {
    final seen = <String>{};
    final options = <String>['None'];

    bool matches(SubjectItem item) {
      final itemDept = item.department.trim().toLowerCase();
      final itemSem = item.semester.trim().toLowerCase();
      final depFilters = _selDepts.map((e) => e.trim().toLowerCase()).toSet();
      final semFilters = _selSems.map((e) => e.trim().toLowerCase()).toSet();

      final deptOk = depFilters.isEmpty || itemDept.isEmpty || depFilters.contains(itemDept);
      final semOk = semFilters.isEmpty || itemSem.isEmpty || semFilters.contains(itemSem);
      return deptOk && semOk;
    }

    for (final subject in _subjects) {
      if (!matches(subject)) continue;
      final name = subject.name.trim();
      if (name.isEmpty) continue;
      final key = name.toLowerCase();
      if (seen.add(key)) {
        options.add(name);
      }
    }

    setState(() {
      _filteredSubjectOptions = options;
      _selSubs.removeWhere((s) => !_filteredSubjectOptions.any((o) => o.toLowerCase() == s.toLowerCase()));
    });
  }

  void _addBlock() {
    final id = _blockIdByName(_pickBlock);
    if (id == null) {
      _setStatus('Select a block to add.', isError: true);
      return;
    }
    if (_selBlockIds.contains(id)) return;
    setState(() => _selBlockIds.add(id));
    _schedulePreview();
  }

  void _addFloor() {
    final blockId = _blockIdByName(_pickBlock);
    if (blockId == null) {
      _setStatus('Select block first before adding floor.', isError: true);
      return;
    }
    if (!_selBlockIds.contains(blockId)) {
      _setStatus('Add selected block first, then add floor.', isError: true);
      return;
    }
    final floorId = _floorIdByName(_pickFloor, blockId: blockId);
    if (floorId == null) {
      _setStatus('Select floor to add.', isError: true);
      return;
    }
    if (_selFloorIds.contains(floorId)) return;
    setState(() => _selFloorIds.add(floorId));
    _schedulePreview();
  }

  void _addHall() {
    final blockId = _blockIdByName(_pickBlock);
    final floorId = _floorIdByName(_pickFloor, blockId: blockId);
    if (floorId == null) {
      _setStatus('Select floor first before adding hall.', isError: true);
      return;
    }
    if (!_selFloorIds.contains(floorId)) {
      _setStatus('Add selected floor first, then add hall.', isError: true);
      return;
    }
    final hallId = _hallIdByName(_pickHall, floorId: floorId);
    if (hallId == null) {
      _setStatus('Select hall to add.', isError: true);
      return;
    }
    if (_selHallIds.contains(hallId)) return;
    setState(() => _selHallIds.add(hallId));
    _schedulePreview();
  }

  String _nameByBlockId(int id) => _blocks.where((e) => e.id == id).map((e) => e.name).firstOrNull ?? '$id';
  String _nameByFloorId(int id) => _floors.where((e) => e.id == id).map((e) => e.name).firstOrNull ?? '$id';
  String _nameByHallId(int id) => _halls.where((e) => e.id == id).map((e) => e.name).firstOrNull ?? '$id';
  int get _currentRunId => (_lastRun?.runId ?? 0) > 0 ? _lastRun!.runId : _latestRunIdFromStatus;

  List<String> _subjectOptionsBySingleFilter(String department, String semester) {
    final seen = <String>{};
    final options = <String>['None'];
    for (final subject in _subjects) {
      final dep = subject.department.trim().toLowerCase();
      final sem = subject.semester.trim().toLowerCase();
      final depOk = department == 'None' || dep.isEmpty || dep == department.trim().toLowerCase();
      final semOk = semester == 'None' || sem.isEmpty || sem.contains(semester.trim().toLowerCase());
      if (!depOk || !semOk) continue;
      final name = subject.name.trim();
      if (name.isEmpty) continue;
      if (seen.add(name.toLowerCase())) options.add(name);
    }
    return options;
  }

  void _scheduleFilteredStatusLoad() {
    _filteredStatusDebounce?.cancel();
    _filteredStatusDebounce = Timer(const Duration(milliseconds: 350), _loadFilteredStatus);
  }

  Future<void> _loadFilteredStatus() async {
    if (_allocatedDate == null || _allocatedSession == 'None') {
      if (mounted) setState(() => _filteredStatus = null);
      return;
    }
    setState(() => _isFilteredStatusLoading = true);
    try {
      final status = await _allocationService.getFilteredStatus(
        examDate: _allocatedDate!,
        examSession: _allocatedSession,
        department: _allocatedDept,
        semester: _allocatedSem,
        subject: _allocatedSubject,
      );
      if (!mounted) return;
      setState(() {
        _filteredStatus = status;
        _latestRunIdFromStatus = status.latestRunId;
      });
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isFilteredStatusLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildResponsiveHeader(),
                  const SizedBox(height: 24),
                  _buildSlidingTabControl(),
                  if (_status != null) ...[
                    const SizedBox(height: 12),
                    _statusBanner(),
                  ],
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                physics: const BouncingScrollPhysics(),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: _activeTab == 0
                      ? _buildAllocateTabView()
                      : (_activeTab == 1 ? _buildAllocatedRegistryView() : _buildRemoveWorkflowView()),
                ),
              ),
            ),
            if (_activeTab == 0) _buildFixedIntelligenceFooter(),
          ],
        ),
        if (_isBusy)
          Container(
            color: Colors.black.withValues(alpha: 0.08),
            child: const Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  Widget _statusBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _isStatusError ? Colors.red.shade50 : Colors.green.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        _status!,
        style: TextStyle(
          color: _isStatusError ? Colors.red.shade800 : Colors.green.shade800,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildAllocateTabView() {
    return Column(
      key: const ValueKey(0),
      children: [
        _buildPanelCard(
          title: 'Student Targeting Registry',
          icon: Icons.person_add_alt_1_rounded,
          children: [
            _buildSimpleMultiAdder('Department', _departments, _selDepts),
            _buildSimpleMultiAdder('Semester', _semesters, _selSems),
            _buildSimpleMultiAdder('Subject', _filteredSubjectOptions, _selSubs),
            _buildDropdown(
              'Exam Session',
              const ['None', 'Morning', 'Afternoon'],
              _selSession,
              (v) {
                setState(() => _selSession = v ?? 'None');
                _schedulePreview();
              },
            ),
            _buildDatePickerField(),
          ],
        ),
        const SizedBox(height: 24),
        _buildPanelCard(
          title: 'Infrastructure Provisioning',
          icon: Icons.domain_add_rounded,
          children: [
            _buildDropdown(
              'Block',
              ['None', ..._blocks.map((e) => e.name)],
              _pickBlock,
              (v) => setState(() {
                _pickBlock = v ?? 'None';
                _pickFloor = 'None';
                _pickHall = 'None';
              }),
            ),
            _actionAddRow('Add Block', _addBlock),
            _buildIdChips(_selBlockIds, _nameByBlockId, (id) {
              setState(() {
                _selBlockIds.remove(id);
                _selFloorIds.removeWhere((fid) {
                  final floor = _floors.where((f) => f.id == fid).toList();
                  return floor.isNotEmpty && floor.first.blockId == id;
                });
                _selHallIds.removeWhere((hid) {
                  final hall = _halls.where((h) => h.id == hid).toList();
                  if (hall.isEmpty) return false;
                  final floor = _floors.where((f) => f.id == hall.first.floorId).toList();
                  return floor.isNotEmpty && floor.first.blockId == id;
                });
              });
              _schedulePreview();
            }),
            _buildDropdown(
              'Floor',
              ['None', ..._pickableFloors.map((e) => e.name)],
              _pickFloor,
              (v) => setState(() {
                _pickFloor = v ?? 'None';
                _pickHall = 'None';
              }),
            ),
            _actionAddRow('Add Floor', _addFloor),
            _buildIdChips(_selFloorIds, _nameByFloorId, (id) {
              setState(() {
                _selFloorIds.remove(id);
                _selHallIds.removeWhere((hid) {
                  final hall = _halls.where((h) => h.id == hid).toList();
                  return hall.isNotEmpty && hall.first.floorId == id;
                });
              });
              _schedulePreview();
            }),
            _buildDropdown(
              'Hall',
              ['None', ..._pickableHalls.map((e) => e.name)],
              _pickHall,
              (v) => setState(() => _pickHall = v ?? 'None'),
            ),
            _actionAddRow('Add Hall', _addHall),
            _buildIdChips(_selHallIds, _nameByHallId, (id) {
              setState(() => _selHallIds.remove(id));
              _schedulePreview();
            }),
          ],
        ),
      ],
    );
  }

  Widget _actionAddRow(String label, VoidCallback onTap) {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
        label: Text(label),
      ),
    );
  }

  Widget _buildAllocatedRegistryView() {
    final effectiveRunId = _currentRunId;
    final filteredSubjectOptions = _subjectOptionsBySingleFilter(_allocatedDept, _allocatedSem);
    if (!filteredSubjectOptions.contains(_allocatedSubject)) {
      _allocatedSubject = 'None';
    }
    return Column(
      key: const ValueKey(1),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildPanelCard(
          title: 'Allocated Data Filters',
          icon: Icons.filter_alt_rounded,
          children: [
            _buildDropdown(
              'Department',
              ['None', ..._departments],
              _allocatedDept,
              (v) {
                setState(() {
                  _allocatedDept = v ?? 'None';
                  _allocatedSubject = 'None';
                });
                _scheduleFilteredStatusLoad();
              },
            ),
            _buildDropdown(
              'Semester',
              ['None', ..._semesters],
              _allocatedSem,
              (v) {
                setState(() {
                  _allocatedSem = v ?? 'None';
                  _allocatedSubject = 'None';
                });
                _scheduleFilteredStatusLoad();
              },
            ),
            _buildDropdown(
              'Subject',
              filteredSubjectOptions,
              _allocatedSubject,
              (v) {
                setState(() => _allocatedSubject = v ?? 'None');
                _scheduleFilteredStatusLoad();
              },
            ),
            _buildDropdown(
              'Exam Session',
              const ['None', 'Morning', 'Afternoon'],
              _allocatedSession,
              (v) {
                setState(() => _allocatedSession = v ?? 'None');
                _scheduleFilteredStatusLoad();
              },
            ),
            InkWell(
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _allocatedDate ?? DateTime.now(),
                  firstDate: DateTime(2025),
                  lastDate: DateTime(2035),
                );
                if (d != null) {
                  setState(() => _allocatedDate = d);
                  _scheduleFilteredStatusLoad();
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month_rounded, size: 18, color: Colors.blueGrey),
                    const SizedBox(width: 12),
                    Text(
                      _allocatedDate == null
                          ? 'Select Exam Date'
                          : '${_allocatedDate!.day}/${_allocatedDate!.month}/${_allocatedDate!.year}',
                      style: const TextStyle(fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (_isFilteredStatusLoading) const LinearProgressIndicator(minHeight: 2),
          ],
        ),
        const SizedBox(height: 16),
        _buildPanelCard(
          title: 'Filtered Summary',
          icon: Icons.analytics_rounded,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _metricTile('Allocated', '${_filteredStatus?.allocatedCount ?? 0}', const Color(0xFF10B981)),
                _metricTile('Unallocated', '${_filteredStatus?.unallocatedCount ?? 0}', const Color(0xFFF59E0B)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildPanelCard(
          title: 'Allocation Records',
          icon: Icons.list_alt_rounded,
          children: [
            Container(
              height: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  _modeBtn('Allocated', 0),
                  _modeBtn('Unallocated', 1),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_allocatedViewMode == 0)
              _buildAllocatedListView(_filteredStatus?.allocated ?? const <AllocationStudentItem>[])
            else
              _buildUnallocatedListView(_filteredStatus?.unallocated ?? const <UnallocatedStudentItem>[]),
            const SizedBox(height: 14),
            if (_allocatedViewMode == 0)
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: effectiveRunId > 0 ? () => _downloadAllocatedWithRun(effectiveRunId) : null,
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('Download PDF'),
                ),
              ),
            if (_allocatedViewMode == 1) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: effectiveRunId > 0 ? () => _downloadUnallocatedWithRun(effectiveRunId) : null,
                  icon: const Icon(Icons.description_rounded),
                  label: const Text('Download Unallocated'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _downloadAllocatedWithRun(int runId) async {
    setState(() => _isBusy = true);
    try {
      await _allocationService.downloadAllocatedPdf(runId);
      _setStatus('Allocated layout PDF downloaded.', isError: false);
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _downloadUnallocatedWithRun(int runId) async {
    setState(() => _isBusy = true);
    try {
      await _allocationService.downloadUnallocatedCsv(runId);
      _setStatus('Unallocated students downloaded.', isError: false);
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _removeHallAllocation() async {
    final blockId = _blockIdByName(_removeBlock);
    final floorId = _floorIdByName(_removeFloor, blockId: blockId);
    final hallId = _hallIdByName(_removeHall, floorId: floorId);
    if (blockId == null || floorId == null || hallId == null) {
      _setStatus('Select block, floor and hall.', isError: true);
      return;
    }
    if (_removeSession == 'None' || _removeDate == null) {
      _setStatus('Select exam session and exam date.', isError: true);
      return;
    }

    setState(() => _isBusy = true);
    try {
      final result = await _allocationService.removeByHallSlot(
        blockId: blockId,
        floorId: floorId,
        hallId: hallId,
        examDate: _removeDate!,
        examSession: _removeSession,
      );
      if (!mounted) return;
      _setStatus(result.detail, isError: false);
      if (_allocatedDate != null && _allocatedSession != 'None') {
        _scheduleFilteredStatusLoad();
      }
      _schedulePreview();
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Widget _modeBtn(String label, int index) {
    final selected = _allocatedViewMode == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _allocatedViewMode = index),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: selected ? const Color(0xFF0F172A) : Colors.blueGrey,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAllocatedListView(List<AllocationStudentItem> items) {
    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Text('No allocated students for selected filters.'),
      );
    }
    return SizedBox(
      height: 360,
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, index) => const Divider(),
        itemBuilder: (context, index) {
          final a = items[index];
          return ListTile(
            dense: true,
            title: Text(a.studentName, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${a.studentId} | ${a.subjectCode}\n${a.blockName} | ${a.floorName} | ${a.hallName} | Seat ${a.seatLabel}',
            ),
          );
        },
      ),
    );
  }

  Widget _buildUnallocatedListView(List<UnallocatedStudentItem> items) {
    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Text('No unallocated students for selected filters.'),
      );
    }
    return SizedBox(
      height: 360,
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, index) => const Divider(),
        itemBuilder: (context, index) {
          final u = items[index];
          return ListTile(
            dense: true,
            title: Text(u.studentName, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${u.studentId} | ${u.subjectCode}'),
          );
        },
      ),
    );
  }

  Widget _buildRemoveWorkflowView() {
    return Column(
      key: const ValueKey(2),
      children: [
        _buildPanelCard(
          title: 'Remove Hall Allocation',
          icon: Icons.delete_sweep_rounded,
          children: [
            _buildDropdown(
              'Block',
              ['None', ..._blocks.map((e) => e.name)],
              _removeBlock,
              (v) => setState(() {
                _removeBlock = v ?? 'None';
                _removeFloor = 'None';
                _removeHall = 'None';
              }),
            ),
            _buildDropdown(
              'Floor',
              ['None', ..._removePickableFloors.map((e) => e.name)],
              _removeFloor,
              (v) => setState(() {
                _removeFloor = v ?? 'None';
                _removeHall = 'None';
              }),
            ),
            _buildDropdown(
              'Hall',
              ['None', ..._removePickableHalls.map((e) => e.name)],
              _removeHall,
              (v) => setState(() => _removeHall = v ?? 'None'),
            ),
            _buildDropdown(
              'Exam Session',
              const ['None', 'Morning', 'Afternoon'],
              _removeSession,
              (v) => setState(() => _removeSession = v ?? 'None'),
            ),
            InkWell(
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _removeDate ?? DateTime.now(),
                  firstDate: DateTime(2025),
                  lastDate: DateTime(2035),
                );
                if (d != null) {
                  setState(() => _removeDate = d);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month_rounded, size: 18, color: Colors.blueGrey),
                    const SizedBox(width: 12),
                    Text(
                      _removeDate == null
                          ? 'Select Exam Date'
                          : '${_removeDate!.day}/${_removeDate!.month}/${_removeDate!.year}',
                      style: const TextStyle(fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isBusy ? null : _removeHallAllocation,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade600,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove Allocation'),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'This removes assigned seat data only for the selected Block, Floor, Hall, Session and Date.',
              style: TextStyle(color: Colors.blueGrey, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFixedIntelligenceFooter() {
    final p = _preview;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 10, offset: const Offset(0, -2))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isPreviewLoading)
            const LinearProgressIndicator(minHeight: 2, color: Color(0xFF38BDF8), backgroundColor: Colors.white24),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStat('Students', '${p?.totalStudents ?? 0}', Colors.white),
              _buildStat('Allocatable', '${p?.allocatable ?? 0}', const Color(0xFF38BDF8)),
              _buildStat('Capacity', '${p?.seatCapacity ?? 0}', const Color(0xFF10B981)),
              _buildStat(
                (p?.sufficient ?? false) ? 'Remaining' : 'Not Sufficient',
                '${(p?.sufficient ?? false) ? (p?.remainingSeats ?? 0) : (p?.notAllocatable ?? 0)}',
                (p?.sufficient ?? false) ? const Color(0xFFF59E0B) : Colors.redAccent,
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: _isBusy ? null : () => _initializeAllocation(proceed: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text(
                'INITIALIZE ALLOCATION ENGINE',
                style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricTile(String label, String value, Color color) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900)),
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildDatePickerField() {
    return InkWell(
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: DateTime.now(),
          firstDate: DateTime(2025),
          lastDate: DateTime(2035),
        );
        if (d != null) {
          setState(() => _selDate = d);
          _schedulePreview();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
        child: Row(
          children: [
            const Icon(Icons.calendar_month_rounded, size: 18, color: Colors.blueGrey),
            const SizedBox(width: 12),
            Text(
              _selDate == null
                  ? 'Select Exam Date'
                  : '${_selDate!.day}/${_selDate!.month}/${_selDate!.year}',
              style: const TextStyle(fontSize: 14, color: Color(0xFF0F172A)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResponsiveHeader() {
    return const PageHeaderCard(
      title: 'Allocation Hub',
      subtitle: 'Sync target students with infrastructure availability.',
    );
  }

  Widget _buildSlidingTabControl() {
    return Container(
      height: 54,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [_tabBtn('Allocate', 0), _tabBtn('Allocated', 1), _tabBtn('Remove', 2)]),
    );
  }

  Widget _tabBtn(String l, int i) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _activeTab = i);
          if (i == 1) {
            _scheduleFilteredStatusLoad();
          }
        },
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _activeTab == i ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: _activeTab == i ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4)] : [],
          ),
          child: Text(
            l,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: _activeTab == i ? const Color(0xFF0F172A) : const Color(0xFF64748B),
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDropdown(String label, List<String> items, String val, ValueChanged<String?> onChanged) {
    final normalizedItems = _withSingleNone(items);
    final selectedValue = normalizedItems.contains(val) ? val : 'None';
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DropdownButtonFormField<String>(
        key: ValueKey('single-$label-${normalizedItems.join(",")}-$selectedValue'),
        initialValue: selectedValue,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
        items: normalizedItems
            .map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 14))))
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildSimpleMultiAdder(String label, List<String> options, List<String> queue) {
    final normalizedOptions = _withSingleNone(options);
    final current = _multiPickerValues[label];
    if (current == null || !normalizedOptions.contains(current)) {
      _multiPickerValues[label] = 'None';
    }
    final selected = _multiPickerValues[label] ?? 'None';
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('multi-$label-${normalizedOptions.join(",")}-$selected'),
                  initialValue: selected,
                  decoration: InputDecoration(
                    labelText: 'Select $label',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                  items: normalizedOptions.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                  onChanged: (v) => setState(() => _multiPickerValues[label] = v ?? 'None'),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                onPressed: () => _addString(queue, _multiPickerValues[label] ?? 'None'),
                icon: const Icon(Icons.add_circle_rounded, color: Color(0xFF0F172A), size: 36),
              ),
            ],
          ),
          if (queue.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: queue
                  .map(
                    (val) => Chip(
                      label: Text(val, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      onDeleted: () => _removeString(queue, val),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  List<String> _withSingleNone(List<String> source) {
    final cleaned = source.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final deduped = <String>[];
    for (final item in cleaned) {
      if (!deduped.contains(item) && item.toLowerCase() != 'none') {
        deduped.add(item);
      }
    }
    return ['None', ...deduped];
  }

  Widget _buildIdChips(List<int> ids, String Function(int) labelById, void Function(int) onDelete) {
    if (ids.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: ids
            .map(
              (id) => Chip(
                label: Text(labelById(id), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                onDeleted: () => onDelete(id),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildPanelCard({required String title, required IconData icon, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: const Color(0xFF0F172A)),
              const SizedBox(width: 12),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  Widget _buildStat(String l, String v, Color c) {
    return Column(
      children: [
        Text(v, style: TextStyle(color: c, fontSize: 18, fontWeight: FontWeight.w900)),
        Text(l, style: const TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
