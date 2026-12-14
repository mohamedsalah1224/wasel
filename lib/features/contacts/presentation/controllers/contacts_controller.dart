import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../data/repositories/sqlite_contact_repository.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_phone_number.dart';

class ContactsController extends ChangeNotifier {
  ContactsController(this._repository);

  final SqliteContactRepository _repository;
  SqliteContactRepository get repository => _repository;
  final _uuid = const Uuid();
  List<Contact> _contacts = [];
  List<Contact> _archivedContacts = [];
  bool _isLoading = false;
  String _query = '';
  String? _tagId;
  String? _error;

  List<Contact> get contacts => List.unmodifiable(_contacts);
  List<Contact> get archivedContacts => List.unmodifiable(_archivedContacts);
  bool get isLoading => _isLoading;
  String? get error => _error;
  String get query => _query;
  String? get tagId => _tagId;

  Future<void> load({String? query}) async {
    _query = query ?? _query;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _contacts = await _repository.getContacts(searchQuery: _query, tagId: _tagId);
    } catch (error) {
      _error = error.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> filterByTag(String? tagId) async {
    _tagId = tagId;
    await load();
  }

  Future<void> save({
    String? id,
    required String name,
    required String notes,
    required List<String> phoneValues,
  }) async {
    final now = DateTime.now().toUtc();
    final contactId = id ?? _uuid.v4();
    final existing = id == null ? null : await _repository.getContactById(id);
    final contact = Contact(
      id: contactId,
      displayName: name.trim(),
      notes: notes.trim().isEmpty ? null : notes.trim(),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    final phones = phoneValues
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    final phoneEntities = phones.asMap().entries.map((entry) {
      final value = entry.value;
      final normalized = value.replaceAll(RegExp(r'[^0-9+]'), '');
      return ContactPhoneNumber(
        id: _uuid.v4(),
        contactId: contactId,
        value: value,
        normalizedValue: normalized,
        isPrimary: entry.key == 0,
      );
    }).toList(growable: false);

    if (existing == null) {
      await _repository.createContact(contact: contact, phoneNumbers: phoneEntities);
    } else {
      await _repository.updateContactWithPhoneNumbers(
        contact: contact,
        phoneNumbers: phoneEntities,
      );
    }
    await load();
  }

  Future<void> archive(String id) async {
    await _repository.archiveContact(id);
    await load();
  }

  Future<void> loadArchived() async {
    _archivedContacts = await _repository.getContacts(includeArchived: true);
    _archivedContacts = _archivedContacts.where((contact) => contact.isArchived).toList();
    notifyListeners();
  }

  Future<void> restore(String id) async {
    await _repository.restoreContact(id);
    await load();
    await loadArchived();
  }

  Future<void> delete(String id) async {
    await _repository.permanentlyDeleteContact(id);
    await load();
  }
}
