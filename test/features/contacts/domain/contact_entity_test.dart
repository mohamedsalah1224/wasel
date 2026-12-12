import 'package:flutter_test/flutter_test.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';

void main() {
  final createdAt = DateTime.utc(2026, 1, 1);
  final updatedAt = DateTime.utc(2026, 1, 2);

  group('Contact', () {
    test('copyWith preserves stable identity and creation date', () {
      const contact = Contact(
        id: 'contact-1',
        displayName: 'Hamada',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 2),
      );

      final updated = contact.copyWith(displayName: 'New name');

      expect(updated.id, 'contact-1');
      expect(updated.displayName, 'New name');
      expect(updated.createdAt, createdAt);
      expect(updated.updatedAt, updatedAt);
    });

    test('copyWith can explicitly clear notes', () {
      const contact = Contact(
        id: 'contact-1',
        displayName: 'Hamada',
        notes: 'Old note',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 2),
      );

      expect(contact.copyWith(clearNotes: true).notes, isNull);
    });
  });
}
