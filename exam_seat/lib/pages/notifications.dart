import 'package:exam_seat/services/notification_service.dart';
import 'package:exam_seat/widgets/page_header_card.dart';
import 'package:flutter/material.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: NotificationsContent()),
    );
  }
}

class NotificationsContent extends StatefulWidget {
  const NotificationsContent({super.key});

  @override
  State<NotificationsContent> createState() => _NotificationsContentState();
}

class _NotificationsContentState extends State<NotificationsContent> {
  final NotificationService _service = const NotificationService();
  final TextEditingController _msgController = TextEditingController();

  bool _sendEmail = true;
  bool _sendSeatUpdate = false;
  bool _isProcessing = false;
  String? _error;
  String? _success;

  bool get _autoTemplateMode => _sendEmail && _sendSeatUpdate;

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  Future<void> _handleSend() async {
    final message = _msgController.text.trim();

    if (!_sendEmail && !_sendSeatUpdate) {
      setState(() => _error = 'Select at least one delivery channel.');
      return;
    }
    if (message.isEmpty && !_autoTemplateMode && !_sendSeatUpdate) {
      setState(() => _error = 'Please enter an announcement message.');
      return;
    }

    setState(() {
      _isProcessing = true;
      _error = null;
      _success = null;
    });

    try {
      final result = await _service.dispatch(
        message: message,
        sendEmail: _sendEmail,
        sendSeatUpdate: _sendSeatUpdate,
      );
      if (!mounted) return;
      setState(() {
        final missingPreview = result.missingStudentIds.isEmpty
            ? ''
            : ' Missing IDs: ${result.missingStudentIds.take(8).join(', ')}${result.missingStudentIds.length > 8 ? ' ...' : ''}.';
        _success =
            '${result.detail} Sent: ${result.sentCount}, Missing Student Email: ${result.skippedMissingEmail}, '
            'Faculty Sent: ${result.facultySentCount}, Missing Faculty Email: ${result.facultySkippedMissingEmail}.$missingPreview';
        if (_autoTemplateMode) {
          _msgController.clear();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('NotificationServiceException: ', ''));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildHeader(),
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDispatcherCard(),
                const SizedBox(height: 32),
                _buildSystemGuide(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 0),
      child: PageHeaderCard(
        title: 'Communication Hub',
        subtitle: 'Centralized channel for exam alerts and seat notifications.',
        trailing: Icon(Icons.contact_mail_rounded, color: Color(0xFF0F172A), size: 28),
      ),
    );
  }

  Widget _buildDispatcherCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.campaign_rounded, color: Color(0xFF0F172A), size: 22),
              SizedBox(width: 12),
              Text(
                'Broadcast Configuration',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Color(0xFF0F172A)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_error != null) _statusBanner(_error!, const Color(0xFFC62828), const Color(0xFFFDECEC)),
          if (_success != null) _statusBanner(_success!, const Color(0xFF2E7D32), const Color(0xFFE9F7EF)),
          if (_autoTemplateMode)
            _statusBanner(
              'Auto Template Mode enabled: message input is locked. Mail includes name, block, floor, hall and seat details.',
              const Color(0xFF1E40AF),
              const Color(0xFFDBEAFE),
            ),
          TextField(
            controller: _msgController,
            maxLines: 6,
            enabled: !_isProcessing && !_autoTemplateMode,
            decoration: InputDecoration(
              hintText: _autoTemplateMode
                  ? 'Auto template enabled from seat data...'
                  : 'Enter the student announcement here...',
              hintStyle: TextStyle(color: Colors.blueGrey.shade300, fontSize: 14),
              filled: true,
              fillColor: _autoTemplateMode ? const Color(0xFFF1F5F9) : Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              contentPadding: const EdgeInsets.all(20),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Distribution Channels',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.blueGrey),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildChannelToggle('Email', _sendEmail, (v) => setState(() => _sendEmail = v!)),
              const SizedBox(width: 24),
              _buildChannelToggle('Seat', _sendSeatUpdate, (v) => setState(() => _sendSeatUpdate = v!)),
            ],
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 60,
            child: ElevatedButton.icon(
              onPressed: _isProcessing ? null : _handleSend,
              icon: _isProcessing
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_to_mobile_rounded, size: 20),
              label: Text(
                _isProcessing ? 'DISPATCHING...' : 'AUTHORIZE & SEND',
                style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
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

  Widget _buildSystemGuide() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('System Integrity Protocol', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF64748B))),
        const SizedBox(height: 12),
        _guideItem(Icons.mail_outline_rounded, 'Email dispatch sends messages to allocated student emails from the latest allocation run.'),
        _guideItem(Icons.grid_view_rounded, 'When both Email and Seat are checked, professional seat-template mail is auto-generated and message box is disabled.'),
      ],
    );
  }

  Widget _guideItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.grey, fontSize: 12, height: 1.5))),
        ],
      ),
    );
  }

  Widget _buildChannelToggle(String label, bool value, ValueChanged<bool?> onChanged) {
    return InkWell(
      onTap: _isProcessing ? null : () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: value,
            onChanged: _isProcessing ? null : onChanged,
            activeColor: const Color(0xFF0F172A),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
        ],
      ),
    );
  }

  Widget _statusBanner(String message, Color fg, Color bg) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(message, style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
    );
  }
}
