import '../entities/contact.dart';
import '../entities/contact_phone_number.dart';

abstract interface class ContactRepository {
  Future<List<Contact>> getContacts({
    String? searchQuery,
    bool includeArchived = false,
    String? tagId,
  });

  Future<Contact?> getContactById(String contactId);

  Future<List<ContactPhoneNumber>> getPhoneNumbers(String contactId);

  Future<void> createContact({
    required Contact contact,
    List<ContactPhoneNumber> phoneNumbers = const [],
  });

  Future<void> updateContact(Contact contact);

  /// Updates a contact and replaces its phone numbers as one atomic operation.
  Future<void> updateContactWithPhoneNumbers({
    required Contact contact,
    required List<ContactPhoneNumber> phoneNumbers,
  });

  Future<void> replacePhoneNumbers(
    String contactId,
    List<ContactPhoneNumber> phoneNumbers,
  );

  Future<void> archiveContact(String contactId);

  Future<void> restoreContact(String contactId);

  Future<void> permanentlyDeleteContact(String contactId);
}
