import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/localization/app_localizations.dart';
import '../controllers/contacts_controller.dart';

class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<ContactsController>().loadArchived();
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.archive)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Consumer<ContactsController>(
              builder: (context, controller, _) {
                if (controller.archivedContacts.isEmpty) {
                  return Center(
                    child: Text(strings.isArabic ? 'الأرشيف فارغ' : 'Archive is empty'),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: controller.archivedContacts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final contact = controller.archivedContacts[index];
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
                        title: Text(contact.displayName),
                        subtitle: Text(contact.notes ?? (strings.isArabic ? 'بدون ملاحظات' : 'No notes')),
                        trailing: IconButton(
                          tooltip: strings.isArabic ? 'استعادة' : 'Restore',
                          icon: const Icon(Icons.unarchive_outlined),
                          onPressed: () async {
                            await controller.restore(contact.id);
                          },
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
