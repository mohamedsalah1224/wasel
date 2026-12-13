import '../entities/contact_tag.dart';

/// Persistence contract for reusable tags and their many-to-many
/// relationships with people profiles.
abstract interface class ContactTagRepository {
  Future<List<ContactTag>> getTags({String? searchQuery});

  Future<ContactTag?> getTagById(String tagId);

  Future<void> createTag(ContactTag tag);

  Future<void> updateTag(ContactTag tag);

  Future<void> deleteTag(String tagId);

  Future<void> assignTag({
    required String contactId,
    required String tagId,
  });

  Future<void> removeTag({
    required String contactId,
    required String tagId,
  });

  Future<List<ContactTag>> getTagsForContact(String contactId);

  Future<List<String>> getContactIdsForTag(String tagId);
}
