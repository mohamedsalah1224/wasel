import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/localization/app_localizations.dart';
import '../controllers/contact_tags_controller.dart';
import '../../domain/entities/contact_tag.dart';

class ContactTagsScreen extends StatefulWidget {
  const ContactTagsScreen({super.key});

  @override
  State<ContactTagsScreen> createState() => _ContactTagsScreenState();
}

class _ContactTagsScreenState extends State<ContactTagsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ContactTagsController>().load();
    });
  }

  Future<void> _editTag({ContactTag? tag}) async {
    final strings = AppLocalizations.of(context);
    final nameController = TextEditingController(text: tag?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tag == null
            ? (strings.isArabic ? 'إضافة تصنيف' : 'Add tag')
            : (strings.isArabic ? 'تعديل التصنيف' : 'Edit tag')),
        content: TextField(
          controller: nameController,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: strings.isArabic ? 'اسم التصنيف' : 'Tag name',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, nameController.text),
            child: Text(strings.isArabic ? 'حفظ' : 'Save'),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;
    try {
      await context.read<ContactTagsController>().save(id: tag?.id, name: name);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _deleteTag(ContactTag tag) async {
    final strings = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.isArabic ? 'حذف التصنيف؟' : 'Delete tag?'),
        content: Text(strings.isArabic
            ? 'سيتم إزالة التصنيف من كل الأشخاص المرتبطين به.'
            : 'This tag will be removed from every linked person.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.isArabic ? 'حذف' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<ContactTagsController>().delete(tag.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.isArabic ? 'التصنيفات' : 'Tags')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editTag(),
        icon: const Icon(Icons.add_rounded),
        label: Text(strings.isArabic ? 'تصنيف جديد' : 'New tag'),
      ),
      body: Consumer<ContactTagsController>(
        builder: (context, controller, _) {
          if (controller.isLoading && controller.tags.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (controller.error != null) {
            return Center(child: Text(controller.error!));
          }
          if (controller.tags.isEmpty) {
            return Center(
              child: Text(strings.isArabic
                  ? 'لم تضف أي تصنيفات بعد'
                  : 'No tags yet'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: controller.tags.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final tag = controller.tags[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: tag.colorValue == null
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : Color(tag.colorValue!),
                    child: const Icon(Icons.label_outline_rounded),
                  ),
                  title: Text(tag.name),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') _editTag(tag: tag);
                      if (value == 'delete') _deleteTag(tag);
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(strings.isArabic ? 'تعديل' : 'Edit'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(strings.isArabic ? 'حذف' : 'Delete'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
