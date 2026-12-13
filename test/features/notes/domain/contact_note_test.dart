import 'package:flutter_test/flutter_test.dart';
import 'package:wasel/features/notes/domain/entities/contact_note.dart';

void main() {
  final createdAt = DateTime.utc(2026, 6, 1, 8);
  final updatedAt = DateTime.utc(2026, 6, 1, 9);

  test('keeps stable identity and creation time when edited', () {
    final note = ContactNote(
      id: 'note-1',
      contactId: 'person-1',
      body: 'Initial note',
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    final edited = note.copyWith(
      body: 'Updated note',
      updatedAt: updatedAt,
    );

    expect(edited.id, note.id);
    expect(edited.contactId, note.contactId);
    expect(edited.createdAt, createdAt);
    expect(edited.updatedAt, updatedAt);
    expect(edited.body, 'Updated note');
  });

  test('copyWith preserves fields that are not changed', () {
    final note = ContactNote(
      id: 'note-2',
      contactId: 'person-2',
      body: 'Remember the meeting',
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    final edited = note.copyWith(body: 'Meeting moved');

    expect(edited.createdAt, createdAt);
    expect(edited.updatedAt, createdAt);
    expect(edited.contactId, 'person-2');
  });
}
