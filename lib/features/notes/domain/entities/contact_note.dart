/// A user-authored note attached to a contact profile.
class ContactNote {
  const ContactNote({
    required this.id,
    required this.contactId,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
  }) : assert(id != ''),
       assert(contactId != ''),
       assert(body != '');

  final String id;
  final String contactId;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;

  ContactNote copyWith({
    String? body,
    DateTime? updatedAt,
  }) {
    return ContactNote(
      id: id,
      contactId: contactId,
      body: body ?? this.body,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
