import '../entities/timeline_entry.dart';

abstract interface class TimelineRepository {
  Future<void> addEntry(TimelineEntry entry);

  Future<List<TimelineEntry>> getEntriesForContact(
    String contactId, {
    TimelineEventType? type,
    DateTime? from,
    DateTime? until,
    int? limit,
    int offset = 0,
  });

  Future<void> deleteEntry(String entryId);

  Future<void> deleteEntriesForContact(String contactId);
}
