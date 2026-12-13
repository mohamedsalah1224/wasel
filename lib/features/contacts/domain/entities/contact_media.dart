enum ContactMediaType {
  image,
  video,
  document,
  audio,
}

/// Metadata for a file attached to a person profile.
///
/// [storagePath] is an app-managed local path, not a remote URL. Audio
/// attachments can include recordings imported through supported system flows.
class ContactMedia {
  const ContactMedia({
    required this.id,
    required this.contactId,
    required this.storagePath,
    required this.fileName,
    required this.mediaType,
    required this.createdAt,
    this.mimeType,
    this.sizeBytes,
    this.note,
    this.latitude,
    this.longitude,
    this.capturedAt,
  }) : assert(id != ''),
       assert(contactId != ''),
       assert(storagePath != ''),
       assert(fileName != ''),
       assert(sizeBytes == null || sizeBytes >= 0),
       assert(latitude == null || (latitude >= -90 && latitude <= 90)),
       assert(longitude == null || (longitude >= -180 && longitude <= 180));

  final String id;
  final String contactId;
  final String storagePath;
  final String fileName;
  final ContactMediaType mediaType;
  final DateTime createdAt;
  final String? mimeType;
  final int? sizeBytes;
  final String? note;
  final double? latitude;
  final double? longitude;
  final DateTime? capturedAt;

  bool get hasLocation => latitude != null && longitude != null;
}
