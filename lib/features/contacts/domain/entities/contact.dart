class Contact {
  const Contact({
    required this.id,
    required this.displayName,
    required this.createdAt,
    required this.updatedAt,
    this.notes,
    this.isArchived = false,
  }) : assert(id != ''),
       assert(displayName != '');

  /// Stable application-generated identifier. Never use a phone number as ID.
  final String id;
  final String displayName;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isArchived;

  Contact copyWith({
    String? displayName,
    String? notes,
    bool clearNotes = false,
    DateTime? updatedAt,
    bool? isArchived,
  }) {
    return Contact(
      id: id,
      displayName: displayName ?? this.displayName,
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isArchived: isArchived ?? this.isArchived,
    );
  }
}
