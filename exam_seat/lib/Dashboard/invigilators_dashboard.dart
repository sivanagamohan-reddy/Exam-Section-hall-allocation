import 'package:exam_seat/services/invigilator_service.dart';
import 'package:exam_seat/services/logout_helper.dart';
import 'package:flutter/material.dart';

class InvigilatorDashboard extends StatelessWidget {
  const InvigilatorDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EduCore Invigilator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F172A),
          brightness: Brightness.light,
          surface: const Color(0xFFF3F6FB),
        ),
        fontFamily: 'Roboto',
      ),
      home: const InvigilatorLayout(),
    );
  }
}

class InvigilatorLayout extends StatefulWidget {
  const InvigilatorLayout({super.key});

  @override
  State<InvigilatorLayout> createState() => _InvigilatorLayoutState();
}

class _InvigilatorLayoutState extends State<InvigilatorLayout> {
  final InvigilatorService _service = const InvigilatorService();
  int _selectedIndex = 0;
  bool _isLoading = true;
  bool _isDownloading = false;
  String? _error;
  String? _message;

  InvigilatorLayoutData? _layout;
  InvigilatorStudentsPage? _studentsPage;
  final TextEditingController _studentListSearchController = TextEditingController();

  // Sidebar Menu restricted to your request
  static const List<Map<String, dynamic>> _menuItems = [
    {'title': 'Student List', 'icon': Icons.people_alt_rounded},
    {'title': 'Seating Layout', 'icon': Icons.grid_view_rounded},
  ];

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  @override
  void dispose() {
    _studentListSearchController.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _message = null;
    });
    try {
      await _service.getMyHall();
      final layout = await _service.getHallLayout();
      final students = await _service.getStudents(page: 1, search: '');
      if (!mounted) return;
      setState(() {
        _layout = layout;
        _studentsPage = students;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('InvigilatorException: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _downloadStudentListPdf() async {
    setState(() {
      _isDownloading = true;
      _error = null;
      _message = null;
    });
    try {
      await _service.downloadStudentsPdf();
      if (!mounted) return;
      setState(() => _message = 'Student list PDF downloaded successfully.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('InvigilatorException: ', ''));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _downloadLayoutPdf() async {
    setState(() {
      _isDownloading = true;
      _error = null;
      _message = null;
    });
    try {
      await _service.downloadLayoutPdf();
      if (!mounted) return;
      setState(() => _message = 'Seating layout PDF downloaded successfully.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('InvigilatorException: ', ''));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 1100;
    
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: !isDesktop
          ? AppBar(
              title: Text(_menuItems[_selectedIndex]['title'] as String, 
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              backgroundColor: const Color(0xFF111827),
              foregroundColor: Colors.white,
              elevation: 0,
              centerTitle: true,
            )
          : null,
      drawer: !isDesktop
          ? Drawer(
              child: _InvigilatorSidebar(
                menuItems: _menuItems,
                selectedIndex: _selectedIndex,
                onItemSelected: (index) {
                  Navigator.pop(context);
                  setState(() => _selectedIndex = index);
                },
                onLogout: () => confirmAndLogout(context),
              ),
            )
          : null,
      body: Row(
        children: [
          if (isDesktop)
            SizedBox(
              width: 280,
              child: _InvigilatorSidebar(
                menuItems: _menuItems,
                selectedIndex: _selectedIndex,
                onItemSelected: (index) => setState(() => _selectedIndex = index),
                onLogout: () => confirmAndLogout(context),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _buildContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            ElevatedButton(onPressed: _refreshAll, child: const Text('Retry')),
          ],
        ),
      );
    }

    switch (_selectedIndex) {
      case 0:
        return _buildStudentList();
      case 1:
        return _buildSeatingLayout();
      default:
        return _buildStudentList();
    }
  }

  // --- UI Section: Student List (DataTable) ---
  Widget _buildStudentList() {
    final page = _studentsPage;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Student Registry', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                    Text('Real-time verification list for assigned hall.', style: TextStyle(color: Colors.grey)),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isDownloading ? null : _downloadStudentListPdf,
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                label: const Text('Download PDF'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (_message != null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFE9F7EF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_message!, style: const TextStyle(color: Color(0xFF2E7D32), fontWeight: FontWeight.w700)),
            ),
          ],
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE6EBF2)),
            ),
            child: page == null || page.results.isEmpty
                ? const Padding(padding: EdgeInsets.all(20), child: Text('No students found.'))
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Seat')),
                        DataColumn(label: Text('Student ID')),
                        DataColumn(label: Text('Student Name')),
                        DataColumn(label: Text('Subject')),
                      ],
                      rows: page.results.map((item) => DataRow(cells: [
                        DataCell(Text(item.seat, style: const TextStyle(fontWeight: FontWeight.bold))),
                        DataCell(Text(item.studentId)),
                        DataCell(Text(item.studentName)),
                        DataCell(Text(item.subject)),
                      ])).toList(),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // --- UI Section: Seating Layout (Grid) ---
  Widget _buildSeatingLayout() {
    final layout = _layout;
    if (layout == null) return const Center(child: Text("Layout not available"));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Room schematic', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                    Text('Visual desk mapping with allocation data.', style: TextStyle(color: Colors.grey)),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isDownloading ? null : _downloadLayoutPdf,
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                label: const Text('Download PDF'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (_message != null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFE9F7EF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_message!, style: const TextStyle(color: Color(0xFF2E7D32), fontWeight: FontWeight.w700)),
            ),
          ],
          LayoutBuilder(builder: (context, constraints) {
            final crossCount = constraints.maxWidth > 800 ? 6 : 3;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: layout.seats.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossCount,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.4,
              ),
              itemBuilder: (context, index) {
                final seat = layout.seats[index];
                return Container(
                  decoration: BoxDecoration(
                    color: seat.isAllocated ? const Color(0xFFDBEAFE) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: seat.isAllocated ? const Color(0xFF3B82F6) : const Color(0xFFE2E8F0)),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(seat.seat, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                      if (seat.isAllocated) ...[
                        const SizedBox(height: 4),
                        Text(seat.studentId, style: const TextStyle(fontSize: 10, color: Color(0xFF1E40AF), fontWeight: FontWeight.bold)),
                        Text(seat.studentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9)),
                      ] else 
                        const Text('Empty', style: TextStyle(fontSize: 10, color: Colors.grey)),
                    ],
                  ),
                );
              },
            );
          }),
        ],
      ),
    );
  }
}

// --- Sidebar Implementation (Enterprise Style) ---
class _InvigilatorSidebar extends StatelessWidget {
  const _InvigilatorSidebar({
    required this.menuItems,
    required this.selectedIndex,
    required this.onItemSelected,
    required this.onLogout,
  });

  final List<Map<String, dynamic>> menuItems;
  final int selectedIndex;
  final Function(int) onItemSelected;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF111827),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40.0, horizontal: 24.0),
            child: Row(
              children: [
                Icon(Icons.shield_rounded, color: Colors.blueAccent, size: 32),
                SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Exam System', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                      Text('Invigilator Console', style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white10, height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 15),
              itemCount: menuItems.length,
              itemBuilder: (context, index) {
                final selected = index == selectedIndex;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: ListTile(
                    onTap: () => onItemSelected(index),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    tileColor: selected ? Colors.blueAccent.withValues(alpha: 0.15) : Colors.transparent,
                    leading: Icon(
                      menuItems[index]['icon'] as IconData,
                      color: selected ? Colors.blueAccent : Colors.white60,
                    ),
                    title: Text(
                      menuItems[index]['title'] as String,
                      style: TextStyle(
                        color: selected ? Colors.white : Colors.white70,
                        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(color: Colors.white12, height: 1),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 10),
            leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
            title: const Text('Logout', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
            onTap: onLogout,
          ),
          const SizedBox(height: 15),
        ],
      ),
    );
  }
}
