import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/contact_note.dart';
import '../../domain/repositories/contact_note_repository.dart';

/// Create, search, edit, and delete notes belonging to a contact.
class ContactNotesSection extends StatefulWidget {
  const ContactNotesSection({
    super.key,
    required this.contactId,
    required this.isArabic,
  });

  final String contactId;
  final bool isArabic;

  @override
  State<ContactNotesSection> createState() => _ContactNotesSectionState();
}

class _ContactNotesSectionState extends State<ContactNotesSection> {
  final _searchController = TextEditingController();
  Future<List<ContactNote>>? _notes;

  ContactNoteRepository get _repository => context.read<ContactNoteRepository>();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant ContactNotesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contactId != widget.contactId) _reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    _notes = _repository.getNotesForContact(
      widget.contactId,
      searchQuery: _searchController.text,
    );
  }

  void _refresh() => setState(_reload);

  Future<void> _edit({ContactNote? note}) async {
    final controller = TextEditingController(text: note?.body ?? '');
    final body = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(note == null
            ? (widget.isArabic ? 'ملاحظة جديدة' : 'New note')
            : (widget.isArabic ? 'تعديل الملاحظة' : 'Edit note')),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 7,
          decoration: InputDecoration(
            hintText: widget.isArabic ? 'اكتب ملاحظتك هنا' : 'Write your note',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(widget.isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(widget.isArabic ? 'حفظ' : 'Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (body == null || body.trim().isEmpty) return;
    final now = DateTime.now().toUtc();
    if (note == null) {
      await _repository.addNote(ContactNote(
        id: const Uuid().v4(),
        contactId: widget.contactId,
        body: body,
        createdAt: now,
        updatedAt: now,
      ));
    } else {
      await _repository.updateNote(note.copyWith(body: body, updatedAt: now));
    }
    if (mounted) _refresh();
  }

  Future<void> _delete(ContactNote note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(widget.isArabic ? 'حذف الملاحظة؟' : 'Delete note?'),
        content: Text(note.body, maxLines: 3, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(widget.isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(widget.isArabic ? 'حذف' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _repository.deleteNote(note.id);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.isArabic ? 'ar' : 'en';
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.isArabic ? 'الملاحظات' : 'Notes',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: widget.isArabic ? 'إضافة ملاحظة' : 'Add note',
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ],
          ),
          TextField(
            controller: _searchController,
            onChanged: (_) => _refresh(),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: widget.isArabic ? 'ابحث في الملاحظات' : 'Search notes',
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          FutureBuilder<List<ContactNote>>(
            future: _notes,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return Text(widget.isArabic
                    ? 'تعذر تحميل الملاحظات'
                    : 'Could not load notes');
              }
              final notes = snapshot.data ?? const <ContactNote>[];
              if (notes.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(widget.isArabic
                      ? 'لا توجد ملاحظات'
                      : 'No notes yet'),
                );
              }
              return Column(
                children: notes.map((note) => Card(
                  child: ListTile(
                    title: Text(note.body, maxLines: 4, overflow: TextOverflow.ellipsis),
                    subtitle: Text(DateFormat.yMMMd(locale)
                        .add_jm()
                        .format(note.updatedAt.toLocal())),
                    onTap: () => _edit(note: note),
                    trailing: IconButton(
                      tooltip: widget.isArabic ? 'حذف' : 'Delete',
                      onPressed: () => _delete(note),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ),
                )).toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }
}
