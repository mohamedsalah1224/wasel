enum TimelineEventType {
  contactCreated,
  contactUpdated,
  call,
  noteAdded,
  mediaAdded,
  tagAssigned,
  locationAdded,
}

/// A normalized event shown in a person's chronological activity feed.
class TimelineEntry {
  const TimelineEntry({
    required this.id,
    required this.contactId,
    required this.type,
    required this.title,
    required this.occurredAt,
    this.description,
    this.relatedEntityId,
    this.metadataJson,
  })  : assert(id != ''),
        assert(contactId != ''),
        assert(title != '');

  final String id;
  final String contactId;
  final TimelineEventType type;
  final String title;
  final String? description;
  final DateTime occurredAt;
  final String? relatedEntityId;
  /// Optional serialized JSON for event-specific details.
  final String? metadataJson;
}
