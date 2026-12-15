import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../../contacts/presentation/controllers/contact_tags_controller.dart';
import '../../../contacts/presentation/controllers/contacts_controller.dart';

import '../../../../core/backup/backup_encryption_service.dart';
import '../../../../core/backup/encrypted_full_backup_service.dart';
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

  Future<Directory> _canonicalApplicationDocumentsDirectory() async {
    final directory = await getApplicationDocumentsDirectory();
    return Directory(await directory.resolveSymbolicLinks());
  }

  FullBackupService _service(Directory appDirectory) => FullBackupService(
        databaseBackup: DatabaseBackupService(widget.database),
        mediaBackup: MediaFilesBackupService(
          managedMediaDirectory: Directory(
            p.join(appDirectory.path, 'wasel_media'),
          ),
        ),
      );

  EncryptedFullBackupService _encryptedService(
    Directory appDirectory,
    Directory temporaryDirectory,
  ) =>
      EncryptedFullBackupService(
        fullBackup: _service(appDirectory),
        encryption: BackupEncryptionService(),
        temporaryRoot: temporaryDirectory,
      );

  Future<String?> _askPassphrase({required bool confirm}) async {
    final strings = AppLocalizations.of(context);
    final passwordController = TextEditingController();
    final confirmController = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.isArabic ? 'كلمة مرور النسخة المشفرة' : 'Encrypted backup password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: passwordController,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: strings.isArabic ? 'كلمة المرور (12 حرفًا على الأقل)' : 'Passphrase (at least 12 characters)',
              ),
            ),
            if (confirm) ...[
              const SizedBox(height: 12),
              TextField(
                controller: confirmController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: strings.isArabic ? 'تأكيد كلمة المرور' : 'Confirm passphrase',
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              strings.isArabic
                  ? 'احتفظ بكلمة المرور في مكان آمن. لن يمكن استعادة النسخة بدونها.'
                  : 'Keep this passphrase safe. The backup cannot be restored without it.',
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final password = passwordController.text;
              if (password.trim().length < 12 ||
                  (confirm && password != confirmController.text)) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                    content: Text(strings.isArabic
                        ? 'تأكد من أن كلمة المرور 12 حرفًا على الأقل ومتطابقة.'
                        : 'Use at least 12 characters and make sure both entries match.'),
                  ),
                );
                return;
              }
              Navigator.pop(dialogContext, password);
            },
            child: Text(strings.isArabic ? 'متابعة' : 'Continue'),
          ),
        ],
      ),
    );
    passwordController.dispose();
    confirmController.dispose();
    return result;
  }

  Future<void> _createEncryptedBackup() async {
    if (_busy) return;
    final strings = AppLocalizations.of(context);
    final passphrase = await _askPassphrase(confirm: true);
    if (passphrase == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final destination = await FilePicker.platform.getDirectoryPath();
      if (destination == null) return;
      final appDirectory = await _canonicalApplicationDocumentsDirectory();
      final temporaryDirectory = await getTemporaryDirectory();
      final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
      final backupDirectory = Directory(p.join(destination, 'WASEL_Encrypted_Backup_$stamp'));
      await _encryptedService(appDirectory, temporaryDirectory).createBackup(
        destinationDirectory: backupDirectory,
        passphrase: passphrase,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.isArabic
            ? 'تم إنشاء النسخة المشفرة بنجاح'
            : 'Encrypted backup created successfully')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${strings.isArabic ? 'فشل إنشاء النسخة المشفرة' : 'Encrypted backup failed'}: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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

    final messenger = ScaffoldMessenger.of(context);
    final contactsController = context.read<ContactsController>();
    final tagsController = context.read<ContactTagsController>();
    setState(() => _busy = true);
    try {
      final source = await FilePicker.platform.getDirectoryPath();
      if (source == null) return;
      final appDirectory = await getApplicationDocumentsDirectory();
      final selectedDirectory = Directory(source);
      if (await File(p.join(source, 'manifest.enc')).exists()) {
        final passphrase = await _askPassphrase(confirm: false);
        if (passphrase == null || !mounted) return;
        final temporaryDirectory = await getTemporaryDirectory();
        await _encryptedService(appDirectory, temporaryDirectory).restoreBackup(
          encryptedDirectory: selectedDirectory,
          passphrase: passphrase,
        );
      } else {
        await _service(appDirectory).restoreBackup(
          backupDirectory: selectedDirectory,
        );
      }
      if (!mounted) return;
      await contactsController.load();
      await contactsController.loadArchived();
      await tagsController.load();
      messenger.showSnackBar(
        SnackBar(content: Text(strings.isArabic
            ? 'تمت الاستعادة وتحديث البيانات بنجاح'
            : 'Restore completed and data refreshed successfully')),
      );
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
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
                    label: Text(strings.isArabic ? 'إنشاء نسخة عادية' : 'Create standard backup'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _createEncryptedBackup,
                    icon: const Icon(Icons.lock_outline_rounded),
                    label: Text(strings.isArabic
                        ? 'إنشاء نسخة مشفرة بكلمة مرور'
                        : 'Create password-protected backup'),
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
                      ? 'اختر مجلد النسخة العادية أو المجلد المشفر. سيُطلب منك كلمة المرور إذا كانت النسخة مشفرة.'
                      : 'Choose a standard or encrypted backup folder. You will be asked for its passphrase if encrypted.'),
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
