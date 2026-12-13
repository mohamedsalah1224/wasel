class ContactTag {
  const ContactTag({
    required this.id,
    required this.name,
    required this.createdAt,
    this.colorValue,
  }) : assert(id != ''),
       assert(name != '');

  /// Stable identifier; tag names may be renamed without breaking links.
  final String id;
  final String name;
  final DateTime createdAt;

  /// Optional ARGB color value selected by the user.
  final int? colorValue;

  ContactTag copyWith({
    String? name,
    int? colorValue,
    bool clearColor = false,
  }) {
    return ContactTag(
      id: id,
      name: name ?? this.name,
      createdAt: createdAt,
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
    );
  }
}
