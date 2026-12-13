import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/call_record.dart';
import '../../domain/repositories/call_record_repository.dart';

/// Call history UI. Records are added manually or imported by supported flows.
class ContactCallRecordsSection extends StatefulWidget {
  const ContactCallRecordsSection({
    super.key,
    required this.contactId,
    required this.phoneNumbers,
    required this.isArabic,
  });

  final String contactId;
  final List<String> phoneNumbers;
  final bool isArabic;

  @override
  State<ContactCallRecordsSection> createState() =>
      _ContactCallRecordsSectionState();
}

class _ContactCallRecordsSectionState extends State<ContactCallRecordsSection> {
  late Future<List<CallRecord>> _records;

  CallRecordRepository get _repository => context.read<CallRecordRepository>();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant ContactCallRecordsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contactId != widget.contactId) _reload();
  }

  void _reload() {
    _records = _repository.getCallRecordsForContact(
      widget.contactId,
      limit: 50,
    );
  }

  void _refresh() => setState(_reload);

  Future<void> _addCall() async {
    final result = await showDialog<_CallDraft>(
      context: context,
      builder: (_) => _CallDraftDialog(
        phoneNumbers: widget.phoneNumbers,
        isArabic: widget.isArabic,
      ),
    );
    if (result == null) return;
    await _repository.addCallRecord(CallRecord(
      id: const Uuid().v4(),
      contactId: widget.contactId,
      startedAt: DateTime.now().toUtc(),
      direction: result.direction,
      durationSeconds: result.durationSeconds,
      phoneNumber: result.phoneNumber,
      note: result.note,
    ));
    if (mounted) _refresh();
  }

  Future<void> _delete(CallRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(widget.isArabic ? 'حذف سجل المكالمة؟' : 'Delete call record?'),
        content: Text(_title(record.direction)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(widget.isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(widget.isArabic ? 'حذف' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _repository.deleteCallRecord(record.id);
    if (mounted) _refresh();
  }

  String _title(CallDirection direction) => switch (direction) {
        CallDirection.incoming => widget.isArabic ? 'مكالمة واردة' : 'Incoming call',
        CallDirection.outgoing => widget.isArabic ? 'مكالمة صادرة' : 'Outgoing call',
        CallDirection.missed => widget.isArabic ? 'مكالمة فائتة' : 'Missed call',
        CallDirection.unknown => widget.isArabic ? 'مكالمة' : 'Call',
      };

  IconData _icon(CallDirection direction) => switch (direction) {
        CallDirection.incoming => Icons.call_received_rounded,
        CallDirection.outgoing => Icons.call_made_rounded,
        CallDirection.missed => Icons.call_missed_rounded,
        CallDirection.unknown => Icons.call_rounded,
      };

  String _duration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.isArabic ? 'ar' : 'en';
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.isArabic ? 'سجل المكالمات' : 'Call history',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: widget.isArabic ? 'إضافة مكالمة' : 'Add call',
                onPressed: _addCall,
                icon: const Icon(Icons.add_call),
              ),
            ],
          ),
          FutureBuilder<List<CallRecord>>(
            future: _records,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return Text(widget.isArabic
                    ? 'تعذر تحميل سجل المكالمات'
                    : 'Could not load call history');
              }
              final records = snapshot.data ?? const <CallRecord>[];
              if (records.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(widget.isArabic
                      ? 'لا توجد مكالمات مسجلة'
                      : 'No call records yet'),
                );
              }
              return Column(
                children: records.map((record) => Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Icon(_icon(record.direction))),
                    title: Text(_title(record.direction)),
                    subtitle: Text([
                      DateFormat.yMMMd(locale)
                          .add_jm()
                          .format(record.startedAt.toLocal()),
                      if (record.phoneNumber != null) record.phoneNumber!,
                      if (record.durationSeconds > 0) _duration(record.durationSeconds),
                      if ((record.note ?? '').isNotEmpty) record.note!,
                    ].join(' • '), maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: IconButton(
                      tooltip: widget.isArabic ? 'حذف' : 'Delete',
                      onPressed: () => _delete(record),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ),
                )).toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CallDraft {
  const _CallDraft({
    required this.direction,
    required this.durationSeconds,
    this.phoneNumber,
    this.note,
  });

  final CallDirection direction;
  final int durationSeconds;
  final String? phoneNumber;
  final String? note;
}

class _CallDraftDialog extends StatefulWidget {
  const _CallDraftDialog({
    required this.phoneNumbers,
    required this.isArabic,
  });

  final List<String> phoneNumbers;
  final bool isArabic;

  @override
  State<_CallDraftDialog> createState() => _CallDraftDialogState();
}

class _CallDraftDialogState extends State<_CallDraftDialog> {
  final _phoneController = TextEditingController();
  final _durationController = TextEditingController(text: '0');
  final _noteController = TextEditingController();
  CallDirection _direction = CallDirection.incoming;

  @override
  void initState() {
    super.initState();
    if (widget.phoneNumbers.isNotEmpty) {
      _phoneController.text = widget.phoneNumbers.first;
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _durationController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _directionLabel(CallDirection direction) {
    if (widget.isArabic) {
      return switch (direction) {
        CallDirection.incoming => 'واردة',
        CallDirection.outgoing => 'صادرة',
        CallDirection.missed => 'فائتة',
        CallDirection.unknown => 'غير معروف',
      };
    }
    return switch (direction) {
      CallDirection.incoming => 'Incoming',
      CallDirection.outgoing => 'Outgoing',
      CallDirection.missed => 'Missed',
      CallDirection.unknown => 'Unknown',
    };
  }

  void _submit() {
    final duration = int.tryParse(_durationController.text.trim());
    if (duration == null || duration < 0) return;
    Navigator.pop(context, _CallDraft(
      direction: _direction,
      durationSeconds: duration,
      phoneNumber: _phoneController.text.trim().isEmpty
          ? null
          : _phoneController.text.trim(),
      note: _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isArabic ? 'إضافة سجل مكالمة' : 'Add call record'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<CallDirection>(
              value: _direction,
              decoration: InputDecoration(
                labelText: widget.isArabic ? 'نوع المكالمة' : 'Call direction',
              ),
              items: CallDirection.values.map((direction) =>
                DropdownMenuItem(
                  value: direction,
                  child: Text(_directionLabel(direction)),
                ),
              ).toList(growable: false),
              onChanged: (value) {
                if (value != null) setState(() => _direction = value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: widget.isArabic ? 'رقم الهاتف' : 'Phone number',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _durationController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: widget.isArabic
                    ? 'المدة بالثواني'
                    : 'Duration in seconds',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: widget.isArabic ? 'ملاحظة' : 'Note',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.isArabic ? 'إلغاء' : 'Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.isArabic ? 'حفظ' : 'Save'),
        ),
      ],
    );
  }
}
