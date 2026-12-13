import 'package:flutter_test/flutter_test.dart';
import 'package:wasel/features/contacts/domain/entities/contact_tag.dart';

void main() {
  final createdAt = DateTime.utc(2026, 1, 1);

  test('keeps stable identity and creation time when renamed', () {
    final tag = ContactTag(
      id: 'tag-1',
      name: 'Family',
      createdAt: createdAt,
      colorValue: 0xFF008577,
    );

    final renamed = tag.copyWith(name: 'Close family');

    expect(renamed.id, tag.id);
    expect(renamed.createdAt, createdAt);
    expect(renamed.name, 'Close family');
    expect(renamed.colorValue, tag.colorValue);
  });

  test('can explicitly clear an optional tag color', () {
    final tag = ContactTag(
      id: 'tag-2',
      name: 'Work',
      createdAt: createdAt,
      colorValue: 0xFF123456,
    );

    expect(tag.copyWith(clearColor: true).colorValue, isNull);
  });
}
