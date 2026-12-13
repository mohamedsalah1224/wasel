import 'package:flutter_test/flutter_test.dart';
import 'package:wasel/features/call_records/domain/entities/call_record.dart';

void main() {
  final startedAt = DateTime.utc(2026, 5, 10, 9);

  test('represents an incoming call linked to a stable contact ID', () {
    final record = CallRecord(
      id: 'call-1',
      contactId: 'person-1',
      startedAt: startedAt,
      direction: CallDirection.incoming,
      durationSeconds: 125,
      phoneNumber: '+201000000000',
    );

    expect(record.contactId, 'person-1');
    expect(record.direction, CallDirection.incoming);
    expect(record.durationSeconds, 125);
    expect(record.isMissed, isFalse);
  });

  test('identifies missed calls and defaults their duration to zero', () {
    final record = CallRecord(
      id: 'call-2',
      contactId: 'person-1',
      startedAt: startedAt,
      direction: CallDirection.missed,
    );

    expect(record.isMissed, isTrue);
    expect(record.durationSeconds, 0);
  });

  test('copyWith preserves identity and supports clearing optional fields', () {
    final record = CallRecord(
      id: 'call-3',
      contactId: 'person-2',
      startedAt: startedAt,
      direction: CallDirection.outgoing,
      phoneNumber: '+201111111111',
      note: 'Discussed appointment',
    );

    final updated = record.copyWith(
      direction: CallDirection.unknown,
      clearPhoneNumber: true,
      clearNote: true,
    );

    expect(updated.id, record.id);
    expect(updated.contactId, record.contactId);
    expect(updated.direction, CallDirection.unknown);
    expect(updated.phoneNumber, isNull);
    expect(updated.note, isNull);
  });

  test('supports all explicit call directions', () {
    expect(CallDirection.values, hasLength(4));
  });
}
