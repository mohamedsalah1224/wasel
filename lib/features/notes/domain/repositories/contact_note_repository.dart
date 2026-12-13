import '../entities/contact_note.dart';

/// Persistence contract for notes associated with contact profiles.
abstract interface class ContactNoteRepository {
  Future<void> addNote(ContactNote note);

  Future<ContactNote?> getNoteById(String noteId);

  Future<List<ContactNote>> getNotesForContact(
    String contactId, {
    String? searchQuery,
    int limit = 50,
    int offset = 0,
  });

  Future<void> updateNote(ContactNote note);

  Future<void> deleteNote(String noteId);
}
