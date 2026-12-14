import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/database/wasel_database.dart';
import '../../../settings/presentation/screens/backup_restore_screen.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/settings/app_settings_controller.dart';
import '../controllers/contacts_controller.dart';
import '../controllers/contact_tags_controller.dart';
import 'contact_form_screen.dart';
import 'contact_details_screen.dart';
import 'archive_screen.dart';
import 'contact_tags_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final _searchController = TextEditingController();
  String? _selectedTagId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ContactsController>().load();
        context.read<ContactTagsController>().load();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.contacts),
        actions: [
          IconButton(
            tooltip: strings.language,
            icon: const Icon(Icons.language_rounded),
            onPressed: () => context.read<AppSettingsController>().toggleLocale(),
          ),
          IconButton(
            tooltip: context.read<AppSettingsController>().themeMode == ThemeMode.dark
                ? strings.lightMode
                : strings.darkMode,
            icon: Icon(
              context.read<AppSettingsController>().themeMode == ThemeMode.dark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
            onPressed: () => context.read<AppSettingsController>().toggleThemeMode(),
          ),
          IconButton(
            tooltip: strings.isArabic ? 'النسخ الاحتياطي' : 'Backup & restore',
            icon: const Icon(Icons.backup_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => BackupRestoreScreen(
                  database: context.read<WaselDatabase>(),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: strings.isArabic ? 'التصنيفات' : 'Tags',
            icon: const Icon(Icons.label_outline_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ContactTagsScreen()),
            ),
          ),
          IconButton(
            tooltip: strings.archive,
            icon: const Icon(Icons.archive_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ArchiveScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ContactFormScreen()),
        ),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(strings.addPerson),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => context.read<ContactsController>().load(query: value),
              decoration: InputDecoration(
                hintText: strings.searchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  onPressed: () {
                    _searchController.clear();
                    context.read<ContactsController>().load(query: '');
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Consumer<ContactTagsController>(
              builder: (context, tagController, _) => DropdownButtonFormField<String?>(
                value: _selectedTagId,
                isExpanded: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.filter_list_rounded),
                  labelText: strings.isArabic ? 'تصفية حسب التصنيف' : 'Filter by tag',
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(strings.isArabic ? 'كل الأشخاص' : 'All contacts'),
                  ),
                  ...tagController.tags.map((tag) => DropdownMenuItem<String?>(
                    value: tag.id,
                    child: Text(tag.name),
                  )),
                ],
                onChanged: (value) {
                  setState(() => _selectedTagId = value);
                  context.read<ContactsController>().filterByTag(value);
                },
              ),
            ),
          ),
          Expanded(
            child: Consumer<ContactsController>(
              builder: (context, controller, _) {
                if (controller.isLoading && controller.contacts.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (controller.error != null) {
                  return Center(child: Text(controller.error!));
                }
                if (controller.contacts.isEmpty) {
                  return Center(
                    child: Text(strings.isArabic ? 'لا توجد جهات اتصال بعد' : 'No contacts yet'),
                  );
                }
                return RefreshIndicator(
                  onRefresh: controller.load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: controller.contacts.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final contact = controller.contacts[index];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(child: Text(contact.displayName.characters.first.toUpperCase())),
                          title: Text(contact.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(contact.notes ?? (strings.isArabic ? 'بدون ملاحظات' : 'No notes')),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => ContactDetailsScreen(contactId: contact.id)),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
