import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/backup/full_backup_service.dart';
import '../../../../core/database/database_backup_service.dart';
import '../../../../core/database/wasel_database.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../contacts/data/storage/media_files_backup_service.dart';

class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key, required this.database});

  final WaselDatabase database;

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  bool _busy = false;

  FullBackupService _service(Directory appDirectory) => FullBackupService(
        databaseBackup: DatabaseBackupService(widget.database),
        mediaBackup: MediaFilesBackupService(
          managedMediaDirectory: Directory(
            p.join(appDirectory.path, 'wasel_media'),
          ),
        ),
      );

  Future<void> _createBackup() async {
    if (_busy) return;
    final strings = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final destination = await FilePicker.platform.getDirectoryPath();
      if (destination == null) return;
      final appDirectory = await getApplicationDocumentsDirectory();
      final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
      final backupDirectory = Directory(p.join(destination, 'WASEL_Backup_$stamp'));
      await _service(appDirectory).createBackup(
        backupDirectory: backupDirectory,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.isArabic
            ? 'تم إنشاء النسخة الاحتياطية بنجاح'
            : 'Backup created successfully')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${strings.isArabic ? 'فشل إنشاء النسخة' : 'Backup failed'}: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_busy) return;
    final strings = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.isArabic ? 'استعادة نسخة احتياطية؟' : 'Restore backup?'),
        content: Text(strings.isArabic
            ? 'سيتم استبدال البيانات الحالية ببيانات النسخة الاحتياطية. يُفضّل إنشاء نسخة حالية أولاً.'
            : 'Current data will be replaced by the backup. Create a current backup first if needed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.isArabic ? 'استعادة' : 'Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final source = await FilePicker.platform.getDirectoryPath();
      if (source == null) return;
      final appDirectory = await getApplicationDocumentsDirectory();
      await _service(appDirectory).restoreBackup(
        backupDirectory: Directory(source),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.isArabic
            ? 'تمت الاستعادة بنجاح. أعد فتح الشاشة لتحديث البيانات.'
            : 'Restore completed. Reopen the screen to refresh data.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${strings.isArabic ? 'فشلت الاستعادة' : 'Restore failed'}: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.isArabic ? 'النسخ الاحتياطي والاستعادة' : 'Backup & restore'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.cloud_upload_outlined, size: 34),
                  const SizedBox(height: 12),
                  Text(
                    strings.isArabic ? 'إنشاء نسخة احتياطية كاملة' : 'Create a complete backup',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(strings.isArabic
                      ? 'تشمل الأشخاص والأرقام والملاحظات والمكالمات والتصنيفات وسجلات النشاط، بالإضافة إلى الصور والمستندات والملفات المرفقة.'
                      : 'Includes people, phone numbers, notes, calls, tags, timeline records, photos, documents and attached files.'),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : _createBackup,
                    icon: const Icon(Icons.save_alt_rounded),
                    label: Text(strings.isArabic ? 'إنشاء نسخة' : 'Create backup'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.restore_rounded, size: 34),
                  const SizedBox(height: 12),
                  Text(
                    strings.isArabic ? 'استعادة نسخة احتياطية' : 'Restore a backup',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(strings.isArabic
                      ? 'اختر مجلد النسخة الذي يحتوي على ملف wasel_database_backup.json وملف wasel_media_manifest.json ومجلد media.'
                      : 'Choose the backup folder containing wasel_database_backup.json, wasel_media_manifest.json and the media folder.'),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _restoreBackup,
                    icon: const Icon(Icons.settings_backup_restore_rounded),
                    label: Text(strings.isArabic ? 'اختيار مجلد النسخة' : 'Choose backup folder'),
                  ),
                ],
              ),
            ),
          ),
          if (_busy) ...[
            const SizedBox(height: 24),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            Center(child: Text(strings.isArabic ? 'جارٍ تنفيذ العملية...' : 'Working...')),
          ],
        ],
      ),
    );
  }
}
