import 'package:flutter_test/flutter_test.dart';
import 'package:wasel/features/contacts/domain/entities/contact_media.dart';

void main() {
  test('represents a photo with optional capture location', () {
    final media = ContactMedia(
      id: 'media-1',
      contactId: 'person-1',
      storagePath: '/app/media/photo-1.jpg',
      fileName: 'photo-1.jpg',
      mediaType: ContactMediaType.image,
      mimeType: 'image/jpeg',
      sizeBytes: 1024,
      createdAt: DateTime.utc(2026, 1, 1),
      capturedAt: DateTime.utc(2025, 12, 31),
      latitude: 30.0444,
      longitude: 31.2357,
    );

    expect(media.hasLocation, isTrue);
    expect(media.mediaType, ContactMediaType.image);
    expect(media.sizeBytes, 1024);
  });

  test('reports no location when coordinates are incomplete', () {
    final media = ContactMedia(
      id: 'media-2',
      contactId: 'person-1',
      storagePath: '/app/media/report.pdf',
      fileName: 'report.pdf',
      mediaType: ContactMediaType.document,
      createdAt: DateTime.utc(2026, 1, 1),
      latitude: 30.0444,
    );

    expect(media.hasLocation, isFalse);
  });

  test('supports audio as an imported attachment type', () {
    expect(ContactMediaType.values, contains(ContactMediaType.audio));
  });
}
