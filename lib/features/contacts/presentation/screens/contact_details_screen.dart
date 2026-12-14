import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_phone_number.dart';
import '../controllers/contacts_controller.dart';
import 'contact_form_screen.dart';
import '../widgets/contact_tag_assignments_section.dart';
import '../widgets/contact_media_section.dart';
import '../../../timeline/presentation/widgets/contact_timeline_section.dart';
import '../../../call_records/presentation/widgets/contact_call_records_section.dart';
import '../../../notes/presentation/widgets/contact_notes_section.dart';

class ContactDetailsScreen extends StatelessWidget {
  const ContactDetailsScreen({super.key, required this.contactId});

  final String contactId;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final repository = context.read<ContactsController>();
    return FutureBuilder<_ContactBundle>(
      future: _load(repository, contactId),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Scaffold(appBar: AppBar(), body: Center(child: Text(strings.isArabic ? 'تعذر تحميل الشخص' : 'Could not load person')));
        }
        final bundle = snapshot.data!;
        return Scaffold(
          appBar: AppBar(
            title: Text(bundle.contact.displayName),
            actions: [
              IconButton(
                tooltip: strings.isArabic ? 'تعديل' : 'Edit',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ContactFormScreen(contactId: contactId)),
                ),
                icon: const Icon(Icons.edit_outlined),
              ),
              PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'archive') {
                    await context.read<ContactsController>().archive(contactId);
                    if (context.mounted) Navigator.of(context).pop();
                  } else if (value == 'delete') {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: Text(
                          strings.isArabic ? 'حذف الشخص نهائيًا؟' : 'Delete this person permanently?',
                        ),
                        content: Text(
                          strings.isArabic
                              ? 'سيتم حذف بيانات الشخص وكل السجلات والوسائط المرتبطة به. لا يمكن التراجع عن هذا الإجراء.'
                              : 'This removes the person and all related records and attachments. This action cannot be undone.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(dialogContext).pop(false),
                            child: Text(strings.isArabic ? 'إلغاء' : 'Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(dialogContext).pop(true),
                            child: Text(strings.isArabic ? 'حذف نهائي' : 'Delete permanently'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true || !context.mounted) return;
                    try {
                      await context.read<ContactsController>().delete(contactId);
                      if (context.mounted) Navigator.of(context).pop();
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(error.toString())),
                        );
                      }
                    }
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'archive', child: Text(strings.archive)),
                  PopupMenuItem(value: 'delete', child: Text(strings.isArabic ? 'حذف نهائي' : 'Delete permanently')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              CircleAvatar(radius: 38, child: Text(bundle.contact.displayName.characters.first.toUpperCase(), style: Theme.of(context).textTheme.headlineMedium)),
              const SizedBox(height: 16),
              Center(child: Text(bundle.contact.displayName, style: Theme.of(context).textTheme.headlineSmall)),
              const SizedBox(height: 24),
              Text(strings.isArabic ? 'أرقام الهاتف' : 'Phone numbers', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (bundle.phones.isEmpty) Text(strings.isArabic ? 'لا توجد أرقام' : 'No phone numbers'),
              ...bundle.phones.map((phone) => Card(
                child: ListTile(
                  leading: Icon(phone.isPrimary ? Icons.star_rounded : Icons.phone_outlined),
                  title: Text(phone.value),
                  subtitle: Text(phone.label.name),
                ),
              )),
              ContactTagAssignmentsSection(contactId: contactId),
              ContactMediaSection(contactId: contactId),
              ContactNotesSection(contactId: contactId, isArabic: strings.isArabic),
              ContactCallRecordsSection(
                contactId: contactId,
                phoneNumbers: bundle.phones.map((phone) => phone.value).toList(growable: false),
                isArabic: strings.isArabic,
              ),
              ContactTimelineSection(contactId: contactId, isArabic: strings.isArabic),
              if ((bundle.contact.notes ?? '').isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(strings.isArabic ? 'ملاحظات' : 'Notes', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(bundle.contact.notes!))),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<_ContactBundle> _load(ContactsController controller, String id) async {
    final repository = controller.repository;
    final contact = await repository.getContactById(id);
    if (contact == null) throw StateError('Contact not found');
    final phones = await repository.getPhoneNumbers(id);
    return _ContactBundle(contact, phones);
  }
}

class _ContactBundle {
  const _ContactBundle(this.contact, this.phones);
  final Contact contact;
  final List<ContactPhoneNumber> phones;
}
