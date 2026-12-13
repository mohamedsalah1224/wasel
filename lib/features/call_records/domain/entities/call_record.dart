enum CallDirection {
  incoming,
  outgoing,
  missed,
  unknown,
}

/// A call record associated with a stable contact ID.
///
/// Records may be entered manually or imported through OS-supported flows.
/// This entity does not imply background call monitoring or recording.
class CallRecord {
  const CallRecord({
    required this.id,
    required this.contactId,
    required this.startedAt,
    required this.direction,
    this.durationSeconds = 0,
    this.phoneNumber,
    this.note,
  }) : assert(id != ''),
       assert(contactId != ''),
       assert(durationSeconds >= 0);

  final String id;
  final String contactId;
  final DateTime startedAt;
  final CallDirection direction;
  final int durationSeconds;
  final String? phoneNumber;
  final String? note;

  bool get isMissed => direction == CallDirection.missed;

  CallRecord copyWith({
    DateTime? startedAt,
    CallDirection? direction,
    int? durationSeconds,
    String? phoneNumber,
    String? note,
    bool clearPhoneNumber = false,
    bool clearNote = false,
  }) {
    return CallRecord(
      id: id,
      contactId: contactId,
      startedAt: startedAt ?? this.startedAt,
      direction: direction ?? this.direction,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      phoneNumber: clearPhoneNumber ? null : (phoneNumber ?? this.phoneNumber),
      note: clearNote ? null : (note ?? this.note),
    );
  }
}
