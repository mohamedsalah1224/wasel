import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/localization/app_localizations.dart';
import '../controllers/contacts_controller.dart';

class ContactFormScreen extends StatefulWidget {
  const ContactFormScreen({super.key, this.contactId});

  final String? contactId;

  @override
  State<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends State<ContactFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _notes = TextEditingController();
  final List<TextEditingController> _phones = [TextEditingController()];
  bool _saving = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.contactId != null) _loadContact();
  }

  Future<void> _loadContact() async {
    setState(() => _loading = true);
    try {
      final controller = context.read<ContactsController>();
      final contact = await controller.repository.getContactById(widget.contactId!);
      if (contact == null) throw StateError('Contact not found');
      final phones = await controller.repository.getPhoneNumbers(widget.contactId!);
      if (!mounted) return;
      _name.text = contact.displayName;
      _notes.text = contact.notes ?? '';
      for (final phone in _phones) {
        phone.dispose();
      }
      _phones
        ..clear()
        ..addAll(phones.map((phone) => TextEditingController(text: phone.value)));
      if (_phones.isEmpty) _phones.add(TextEditingController());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    for (final phone in _phones) {
      phone.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.isArabic ? 'بيانات الشخص' : 'Person details')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: strings.isArabic ? 'الاسم' : 'Name'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? (strings.isArabic ? 'الاسم مطلوب' : 'Name is required')
                  : null,
            ),
            const SizedBox(height: 16),
            ..._phones.asMap().entries.map((entry) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: entry.value,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: strings.isArabic ? 'رقم الهاتف ${entry.key + 1}' : 'Phone ${entry.key + 1}',
                    ),
                    validator: (value) {
                      final phone = value?.trim() ?? '';
                      if (phone.isEmpty) return null;
                      try {
                        ContactsController.normalizePhoneNumber(phone);
                        return null;
                      } on ArgumentError {
                        return strings.isArabic
                            ? 'أدخل رقمًا صحيحًا من 7 إلى 15 رقمًا'
                            : 'Enter a valid 7–15 digit phone number';
                      }
                    },
                  ),
                ),
                if (_phones.length > 1)
                  IconButton(
                    onPressed: () => setState(() {
                      _phones.removeAt(entry.key).dispose();
                    }),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
              ]),
            )),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() => _phones.add(TextEditingController())),
                icon: const Icon(Icons.add),
                label: Text(strings.isArabic ? 'إضافة رقم آخر' : 'Add another number'),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              minLines: 3,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: strings.isArabic ? 'ملاحظات' : 'Notes',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_rounded),
              label: Text(strings.isArabic ? 'حفظ الشخص' : 'Save person'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<ContactsController>().save(
        id: widget.contactId,
        name: _name.text,
        notes: _notes.text,
        phoneValues: _phones.map((controller) => controller.text).toList(),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
