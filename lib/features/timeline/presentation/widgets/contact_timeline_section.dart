import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../domain/entities/timeline_entry.dart';
import '../../domain/repositories/timeline_repository.dart';

/// Chronological activity feed for one contact profile.
class ContactTimelineSection extends StatefulWidget {
  const ContactTimelineSection({
    super.key,
    required this.contactId,
    required this.isArabic,
  });

  final String contactId;
  final bool isArabic;

  @override
  State<ContactTimelineSection> createState() => _ContactTimelineSectionState();
}

class _ContactTimelineSectionState extends State<ContactTimelineSection> {
  late Future<List<TimelineEntry>> _entries;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ContactTimelineSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contactId != widget.contactId) _load();
  }

  void _load() {
    _entries = context.read<TimelineRepository>().getEntriesForContact(
          widget.contactId,
          limit: 30,
        );
  }

  void _refresh() {
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isArabic ? 'النشاط الأخير' : 'Recent activity';
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: Theme.of(context).textTheme.titleMedium),
              ),
              IconButton(
                tooltip: widget.isArabic ? 'تحديث' : 'Refresh',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          FutureBuilder<List<TimelineEntry>>(
            future: _entries,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return _message(widget.isArabic
                    ? 'تعذر تحميل النشاط'
                    : 'Could not load activity');
              }
              final entries = snapshot.data ?? const <TimelineEntry>[];
              if (entries.isEmpty) {
                return _message(widget.isArabic
                    ? 'لا يوجد نشاط مسجل حتى الآن'
                    : 'No activity recorded yet');
              }
              return Column(
                children: entries.map((entry) => _TimelineTile(
                  entry: entry,
                  isArabic: widget.isArabic,
                )).toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _message(String value) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.history_rounded),
              const SizedBox(width: 12),
              Expanded(child: Text(value)),
            ],
          ),
        ),
      );
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({required this.entry, required this.isArabic});

  final TimelineEntry entry;
  final bool isArabic;

  IconData get _icon => switch (entry.type) {
        TimelineEventType.contactCreated => Icons.person_add_alt_1_rounded,
        TimelineEventType.contactUpdated => Icons.edit_note_rounded,
        TimelineEventType.call => Icons.call_rounded,
        TimelineEventType.noteAdded => Icons.sticky_note_2_outlined,
        TimelineEventType.mediaAdded => Icons.attach_file_rounded,
        TimelineEventType.tagAssigned => Icons.sell_outlined,
        TimelineEventType.locationAdded => Icons.location_on_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final date = DateFormat.yMMMd(
      isArabic ? 'ar' : 'en',
    ).add_jm().format(entry.occurredAt.toLocal());
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(child: Icon(_icon, size: 19)),
        title: Text(entry.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((entry.description ?? '').isNotEmpty) Text(entry.description!),
            const SizedBox(height: 4),
            Text(date, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        isThreeLine: (entry.description ?? '').isNotEmpty,
      ),
    );
  }
}
