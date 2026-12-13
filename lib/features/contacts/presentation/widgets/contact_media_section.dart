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
      await storage.deleteFile(media.storagePath);
      await _repository.deleteMedia(media.id);
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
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
      else Card(child: Column(children: _items.map((media) => ListTile(
        leading: Icon(_icon(media.mediaType)),
        title: Text(media.fileName,maxLines: 1,overflow: TextOverflow.ellipsis),
        subtitle: Text(media.mediaType.name),
        trailing: IconButton(icon: const Icon(Icons.delete_outline_rounded),onPressed: () => _delete(media)),
      )).toList(growable: false))),
    ]);
  }
}
