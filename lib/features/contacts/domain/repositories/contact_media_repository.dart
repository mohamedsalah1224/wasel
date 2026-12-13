import '../entities/contact_media.dart';

/// Persistence contract for files associated with person profiles.
abstract interface class ContactMediaRepository {
  Future<void> addMedia(ContactMedia media);

  Future<ContactMedia?> getMediaById(String mediaId);

  Future<List<ContactMedia>> getMediaForContact(
    String contactId, {
    ContactMediaType? mediaType,
  });

  Future<void> updateMediaNote(String mediaId, String? note);

  Future<void> deleteMedia(String mediaId);
}
