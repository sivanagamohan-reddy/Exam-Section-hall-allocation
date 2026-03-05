import 'package:exam_seat/services/hall_service.dart';
import 'package:exam_seat/widgets/page_header_card.dart';
import 'package:flutter/material.dart';

class HallsPage extends StatefulWidget {
  const HallsPage({super.key});

  @override
  State<HallsPage> createState() => _HallsPageState();
}

class _HallsPageState extends State<HallsPage> {
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: HallsContent()),
    );
  }
}

class HallsContent extends StatefulWidget {
  const HallsContent({super.key});

  @override
  State<HallsContent> createState() => _HallsContentState();
}

class _HallsContentState extends State<HallsContent> {
  final HallService _hallService = const HallService();

  int _activeTab = 0; // 0 add, 1 remove
  bool _isBusy = false;
  bool _showHallConfig = false;
  bool _showFinalLayout = false;

  String _selectedBlock = 'None';
  String _selectedFloor = 'None';
  String _selectedHall = 'None';

  final _rowsController = TextEditingController(text: '5');
  final _colsController = TextEditingController(text: '4');

  final List<HallBlock> _blocks = <HallBlock>[];
  final List<HallFloor> _floors = <HallFloor>[];
  final List<HallRoom> _halls = <HallRoom>[];
  final Map<int, HallLayoutItem> _layoutByHall = <int, HallLayoutItem>{};

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  @override
  void dispose() {
    _rowsController.dispose();
    _colsController.dispose();
    super.dispose();
  }

  List<HallFloor> get _filteredFloors {
    final blockId = _selectedBlockId;
    if (blockId == null) return const <HallFloor>[];
    return _floors.where((e) => e.blockId == blockId).toList();
  }

  List<HallRoom> get _filteredHalls {
    final floorId = _selectedFloorId;
    if (floorId == null) return const <HallRoom>[];
    return _halls.where((e) => e.floorId == floorId).toList();
  }

  int? get _selectedBlockId {
    if (_selectedBlock == 'None') return null;
    final item = _blocks.where((e) => e.name == _selectedBlock).toList();
    return item.isEmpty ? null : item.first.id;
  }

  int? get _selectedFloorId {
    if (_selectedFloor == 'None') return null;
    final item = _filteredFloors.where((e) => e.name == _selectedFloor).toList();
    return item.isEmpty ? null : item.first.id;
  }

  int? get _selectedHallId {
    if (_selectedHall == 'None') return null;
    final item = _filteredHalls.where((e) => e.name == _selectedHall).toList();
    return item.isEmpty ? null : item.first.id;
  }

  Future<void> _loadMeta() async {
    setState(() => _isBusy = true);
    try {
      final data = await _hallService.getMeta();
      if (!mounted) return;
      setState(() {
        _blocks
          ..clear()
          ..addAll(data.blocks);
        _floors
          ..clear()
          ..addAll(data.floors);
        _halls
          ..clear()
          ..addAll(data.halls);
        _layoutByHall
          ..clear()
          ..addEntries(data.layouts.map((e) => MapEntry(e.hallId, e)));
      });
      _normalizeSelections();
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _normalizeSelections() {
    if (_selectedBlock != 'None' && !_blocks.any((e) => e.name == _selectedBlock)) {
      _selectedBlock = 'None';
    }
    if (_selectedFloor != 'None' && !_filteredFloors.any((e) => e.name == _selectedFloor)) {
      _selectedFloor = 'None';
    }
    if (_selectedHall != 'None' && !_filteredHalls.any((e) => e.name == _selectedHall)) {
      _selectedHall = 'None';
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _toast(String msg, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError ? Colors.red.shade700 : const Color(0xFF0F172A),
        content: Text(msg),
      ),
    );
  }

  Future<void> _showAddNameDialog({
    required String title,
    required Future<void> Function(String name) onSubmit,
  }) async {
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Enter name'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final name = controller.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(ctx);
                setState(() => _isBusy = true);
                try {
                  await onSubmit(name);
                  await _loadMeta();
                } catch (e) {
                  _toast(e.toString(), isError: true);
                } finally {
                  if (mounted) {
                    setState(() => _isBusy = false);
                  }
                }
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _addBlock() async {
    await _showAddNameDialog(
      title: 'Add Block',
      onSubmit: (name) async {
        await _hallService.createBlock(name);
        _selectedBlock = name;
        _selectedFloor = 'None';
        _selectedHall = 'None';
        _toast('Block added.', isError: false);
      },
    );
  }

  Future<void> _addFloor() async {
    final blockId = _selectedBlockId;
    if (blockId == null) {
      _toast('Select block first.', isError: true);
      return;
    }
    await _showAddNameDialog(
      title: 'Add Floor',
      onSubmit: (name) async {
        await _hallService.createFloor(blockId: blockId, name: name);
        _selectedFloor = name;
        _selectedHall = 'None';
        _toast('Floor added.', isError: false);
      },
    );
  }

  Future<void> _addHall() async {
    final floorId = _selectedFloorId;
    if (floorId == null) {
      _toast('Select floor first.', isError: true);
      return;
    }
    await _showAddNameDialog(
      title: 'Add Hall',
      onSubmit: (name) async {
        await _hallService.createHall(floorId: floorId, name: name);
        _selectedHall = name;
        _toast('Hall added.', isError: false);
      },
    );
  }

  Future<void> _removeInfrastructure(String type) async {
    int? id;
    if (type == 'Block') id = _selectedBlockId;
    if (type == 'Floor') id = _selectedFloorId;
    if (type == 'Hall') id = _selectedHallId;

    if (id == null) {
      _toast('Select a valid $type.', isError: true);
      return;
    }
    setState(() => _isBusy = true);
    try {
      if (type == 'Block') await _hallService.deleteBlock(id);
      if (type == 'Floor') await _hallService.deleteFloor(id);
      if (type == 'Hall') await _hallService.deleteHall(id);
      _selectedBlock = type == 'Block' ? 'None' : _selectedBlock;
      _selectedFloor = (type == 'Block' || type == 'Floor') ? 'None' : _selectedFloor;
      _selectedHall = 'None';
      _showHallConfig = false;
      _showFinalLayout = false;
      await _loadMeta();
      _toast('$type removed.', isError: false);
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _initializeHallSetup() {
    final hallId = _selectedHallId;
    if (hallId == null) {
      _toast('Select block, floor and hall first.', isError: true);
      return;
    }
    final existing = _layoutByHall[hallId];
    if (existing != null) {
      _rowsController.text = existing.rows.toString();
      _colsController.text = existing.columns.toString();
    }
    setState(() {
      _showHallConfig = true;
      _showFinalLayout = false;
    });
  }

  Future<void> _saveLayout() async {
    final hallId = _selectedHallId;
    if (hallId == null) {
      _toast('Select hall first.', isError: true);
      return;
    }
    final rows = int.tryParse(_rowsController.text.trim()) ?? 0;
    final cols = int.tryParse(_colsController.text.trim()) ?? 0;
    if (rows <= 0 || cols <= 0) {
      _toast('Rows and columns must be positive numbers.', isError: true);
      return;
    }
    setState(() => _isBusy = true);
    try {
      await _hallService.saveLayout(hallId: hallId, rows: rows, columns: cols);
      await _loadMeta();
      _toast('Layout saved successfully.', isError: false);
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              _buildSlidingToggle(),
              const SizedBox(height: 24),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    child: _activeTab == 0 ? _buildAddView() : _buildRemoveView(),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_isBusy)
          Container(
            color: Colors.black.withValues(alpha: 0.08),
            child: const Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  Widget _buildHeader() {
    return PageHeaderCard(
      title: _activeTab == 0 ? 'Exam Hall Layout' : 'System Decommissioning',
      subtitle: _activeTab == 0
          ? 'Architectural seating and block configuration workspace.'
          : 'Secure removal of infrastructure from database.',
    );
  }

  Widget _buildSlidingToggle() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth > 500 ? 500.0 : constraints.maxWidth;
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
                  alignment: _activeTab == 0 ? Alignment.centerLeft : Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: 0.5,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                ),
                Row(children: [_tabBtn('Add Blocks', 0), _tabBtn('Remove Blocks', 1)]),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tabBtn(String label, int index) {
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _activeTab = index;
          _showFinalLayout = false;
        }),
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: _activeTab == index ? const Color(0xFF0F172A) : Colors.blueGrey,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAddView() {
    return Column(
      key: const ValueKey(0),
      children: [
        _buildCenteredSection(_buildRelationalMatrix(isRemoval: false)),
        const SizedBox(height: 24),
        if (_showHallConfig) _buildHallGeometryCard(),
        if (_showFinalLayout) ...[
          const SizedBox(height: 24),
          _buildRealWorldSeatingGrid(),
          const SizedBox(height: 32),
          _buildSaveActionSection(),
          const SizedBox(height: 40),
        ],
      ],
    );
  }

  Widget _buildRemoveView() {
    return Column(
      key: const ValueKey(1),
      children: [
        _buildCenteredSection(_buildRelationalMatrix(isRemoval: true)),
        const SizedBox(height: 24),
        const Text(
          'Remove in order: Hall -> Floor -> Block.',
          style: TextStyle(color: Colors.grey, fontSize: 12, fontStyle: FontStyle.italic),
        ),
      ],
    );
  }

  Widget _buildCenteredSection(Widget child) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: child,
      ),
    );
  }

  Widget _buildRelationalMatrix({required bool isRemoval}) {
    final blockNames = ['None', ..._blocks.map((e) => e.name)];
    final floorNames = ['None', ..._filteredFloors.map((e) => e.name)];
    final hallNames = ['None', ..._filteredHalls.map((e) => e.name)];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 16,
            children: [
              _buildDropdownWithActions(
                label: 'Block',
                items: blockNames,
                value: _selectedBlock,
                onChanged: (v) {
                  setState(() {
                    _selectedBlock = v ?? 'None';
                    _selectedFloor = 'None';
                    _selectedHall = 'None';
                    _showHallConfig = false;
                    _showFinalLayout = false;
                  });
                },
                isRemoval: isRemoval,
              ),
              _buildDropdownWithActions(
                label: 'Floor',
                items: floorNames,
                value: _selectedFloor,
                onChanged: (v) {
                  setState(() {
                    _selectedFloor = v ?? 'None';
                    _selectedHall = 'None';
                    _showHallConfig = false;
                    _showFinalLayout = false;
                  });
                },
                isRemoval: isRemoval,
              ),
              _buildDropdownWithActions(
                label: 'Hall',
                items: hallNames,
                value: _selectedHall,
                onChanged: (v) {
                  setState(() {
                    _selectedHall = v ?? 'None';
                    _showHallConfig = false;
                    _showFinalLayout = false;
                  });
                },
                isRemoval: isRemoval,
              ),
            ],
          ),
          if (!isRemoval) ...[
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _initializeHallSetup,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text(
                  'INITIALIZE HALL SETUP',
                  style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDropdownWithActions({
    required String label,
    required List<String> items,
    required String value,
    required ValueChanged<String?> onChanged,
    required bool isRemoval,
  }) {
    return SizedBox(
      width: 220,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          DropdownButtonFormField<String>(
            initialValue: items.contains(value) ? value : 'None',
            decoration: InputDecoration(
              labelText: label,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
            items: items
                .map((e) => DropdownMenuItem<String>(value: e, child: Text(e, style: const TextStyle(fontSize: 12))))
                .toList(),
            onChanged: onChanged,
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: isRemoval
                ? () => _removeInfrastructure(label)
                : (label == 'Block' ? _addBlock : (label == 'Floor' ? _addFloor : _addHall)),
            icon: Icon(isRemoval ? Icons.delete_outline_rounded : Icons.add, size: 16),
            label: Text(isRemoval ? 'Remove $label' : 'Add $label'),
            style: TextButton.styleFrom(
              foregroundColor: isRemoval ? Colors.redAccent : Colors.blueAccent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHallGeometryCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Dimensional Configuration', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: _buildNumInput('Rows', _rowsController)),
              const SizedBox(width: 12),
              Expanded(child: _buildNumInput('Columns', _colsController)),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: () => setState(() => _showFinalLayout = true),
              icon: const Icon(Icons.grid_view_rounded),
              label: const Text('GENERATE VIEW'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRealWorldSeatingGrid() {
    final rows = int.tryParse(_rowsController.text) ?? 5;
    final cols = int.tryParse(_colsController.text) ?? 4;
    final leftCols = (cols / 2).floor();
    final rightCols = cols - leftCols;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          children: List.generate(
            rows,
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Row(
                children: [
                  ...List.generate(leftCols, (c) => _buildSeatWidget(r + 1, c + 1)),
                  const SizedBox(width: 60),
                  ...List.generate(rightCols, (c) => _buildSeatWidget(r + 1, c + 1 + leftCols)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSeatWidget(int r, int c) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        children: [
          Container(
            width: 55,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFE5E7EB),
              border: Border.all(color: const Color(0xFF9CA3AF)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Text(
                '$r-$c',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Container(
            width: 28,
            height: 12,
            decoration: const BoxDecoration(
              color: Color(0xFF6B7280),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(4)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveActionSection() {
    return Column(
      children: [
        const Divider(height: 1, color: Color(0xFFE2E8F0)),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 60,
          child: ElevatedButton.icon(
            onPressed: _saveLayout,
            icon: const Icon(Icons.cloud_done_rounded),
            label: const Text(
              'SAVE INFRASTRUCTURE',
              style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Audited infrastructure update required.',
          style: TextStyle(fontSize: 11, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildNumInput(String label, TextEditingController controller) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: const Color(0xFFF1F5F9),
        border: InputBorder.none,
      ),
    );
  }
}
