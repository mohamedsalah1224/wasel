import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../data/repositories/sqlite_contact_media_repository.dart';
import '../../data/storage/local_contact_media_storage.dart';
import '../../domain/entities/contact_media.dart';

class ContactMediaSection extends StatefulWidget {
  const ContactMediaSection({super.key, required this.contactId});
  final String contactId;
  @override
  State<ContactMediaSection> createState() => _ContactMediaSectionState();
}

class _ContactMediaSectionState extends State<ContactMediaSection> {
  List<ContactMedia> _items = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  SqliteContactMediaRepository get _repository => context.read<SqliteContactMediaRepository>();

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _repository.getMediaForContact(widget.contactId);
      if (!mounted) return;
      setState(() { _items = items; _loading = false; _error = null; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _loading = false; _error = error.toString(); });
    }
  }

  ContactMediaType _typeFor(String name) {
    final ext = p.extension(name).toLowerCase();
    if (['.jpg','.jpeg','.png','.webp','.gif','.heic'].contains(ext)) return ContactMediaType.image;
    if (['.mp4','.mov','.m4v','.avi','.mkv'].contains(ext)) return ContactMediaType.video;
    if (['.mp3','.m4a','.aac','.wav','.ogg'].contains(ext)) return ContactMediaType.audio;
    return ContactMediaType.document;
  }

  Future<void> _pickFiles() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.any);
      if (result == null) return;
      final appDir = await getApplicationDocumentsDirectory();
      final storage = LocalContactMediaStorage(rootDirectory: Directory(p.join(appDir.path, 'wasel_media')));
      for (final selected in result.files) {
        final source = selected.path;
        if (source == null) continue;
        final stored = await storage.importFile(source);
        try {
          await _repository.addMedia(ContactMedia(
            id: const Uuid().v4(),
            contactId: widget.contactId,
            storagePath: stored,
            fileName: selected.name,
            mediaType: _typeFor(selected.name),
            sizeBytes: await File(stored).length(),
            createdAt: DateTime.now().toUtc(),
          ));
        } catch (_) {
          await storage.deleteFile(stored);
          rethrow;
        }
      }
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(ContactMedia media) async {
    final strings = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.isArabic ? 'حذف المرفق؟' : 'Delete attachment?'),
        content: Text(media.fileName),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(strings.isArabic ? 'إلغاء' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(strings.isArabic ? 'حذف' : 'Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final storage = LocalContactMediaStorage(rootDirectory: Directory(p.join(appDir.path, 'wasel_media')));
      await _repository.deleteMediaAndQueue(media.id);
      final pending = await _repository.getPendingDeletions();
      var failures = 0;
      for (final item in pending) {
        try {
          await storage.deleteFile(item['storage_path']! as String);
          await _repository.completePendingDeletion(item['id']! as String);
        } catch (_) {
          failures++;
        }
      }
      await _load();
      if (failures > 0) {
        throw StateError('$failures attachment file(s) remain queued for retry.');
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }


  Future<void> _editNote(ContactMedia media) async {
    final strings = AppLocalizations.of(context);
    final controller = TextEditingController(text: media.note ?? '');
    final note = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.isArabic ? 'وصف المرفق' : 'Attachment note'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: strings.isArabic ? 'اكتب وصفًا اختياريًا' : 'Add an optional description',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(strings.isArabic ? 'حفظ' : 'Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (note == null) return;
    try {
      await _repository.updateMediaNote(media.id, note.isEmpty ? null : note);
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  void _previewImage(ContactMedia media) {
    final file = File(media.storagePath);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(media.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 480),
                child: Image.file(
                  file,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, size: 64),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _fileSize(int? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  IconData _icon(ContactMediaType type) {
    switch (type) {
      case ContactMediaType.image: return Icons.image_outlined;
      case ContactMediaType.video: return Icons.video_file_outlined;
      case ContactMediaType.audio: return Icons.audio_file_outlined;
      case ContactMediaType.document: return Icons.description_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 24),
      Row(children: [
        Expanded(child: Text(strings.isArabic ? 'الملفات والمرفقات' : 'Files & attachments', style: Theme.of(context).textTheme.titleMedium)),
        IconButton(onPressed: _busy ? null : _pickFiles, icon: _busy ? const SizedBox(width: 20,height: 20,child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_circle_outline_rounded)),
      ]),
      if (_loading) const Center(child: CircularProgressIndicator())
      else if (_error != null) Text(_error!)
      else if (_items.isEmpty) Text(strings.isArabic ? 'لا توجد مرفقات بعد' : 'No attachments yet')
      else Card(
        child: Column(
          children: _items.map((media) {
            final isImage = media.mediaType == ContactMediaType.image;
            final imageFile = File(media.storagePath);
            return ListTile(
              onTap: isImage && imageFile.existsSync()
                  ? () => _previewImage(media)
                  : null,
              leading: isImage
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        imageFile,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Icon(_icon(media.mediaType)),
                      ),
                    )
                  : Icon(_icon(media.mediaType)),
              title: Text(
                media.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text([
                media.mediaType.name,
                _fileSize(media.sizeBytes),
                if ((media.note ?? '').isNotEmpty) media.note!,
              ].where((value) => value.isNotEmpty).join(' • '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'note') _editNote(media);
                  if (value == 'delete') _delete(media);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'note',
                    child: Text(strings.isArabic ? 'تعديل الوصف' : 'Edit note'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(strings.isArabic ? 'حذف' : 'Delete'),
                  ),
                ],
              ),
            );
          }).toList(growable: false),
        ),
      ),
    ]);
  }
}
