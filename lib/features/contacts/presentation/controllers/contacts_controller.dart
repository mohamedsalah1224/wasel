import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../data/repositories/sqlite_contact_repository.dart';
import '../../data/repositories/sqlite_contact_media_repository.dart';
import '../../data/storage/local_contact_media_storage.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_phone_number.dart';

class ContactsController extends ChangeNotifier {
  ContactsController(
    this._repository, {
    SqliteContactMediaRepository? mediaRepository,
    LocalContactMediaStorage? mediaStorage,
  })  : _mediaRepository = mediaRepository,
        _mediaStorage = mediaStorage;

  final SqliteContactRepository _repository;
  final SqliteContactMediaRepository? _mediaRepository;
  final LocalContactMediaStorage? _mediaStorage;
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

  /// Normalizes phone punctuation without guessing or rewriting country codes.
  static String normalizePhoneNumber(String value) {
    final trimmed = value.trim();
    final normalized = trimmed.replaceAll(RegExp(r'[\s().-]'), '');
    if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(normalized)) {
      throw ArgumentError.value(
        value,
        'phoneNumber',
        'Enter a valid phone number with 7 to 15 digits.',
      );
    }
    return normalized;
  }

  Future<void> save({
    String? id,
    required String name,
    required String notes,
    required List<String> phoneValues,
  }) async {
    final displayName = name.trim();
    if (displayName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Contact name is required.');
    }

    final phones = phoneValues
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    final normalizedPhones = phones
        .map(normalizePhoneNumber)
        .toList(growable: false);
    if (normalizedPhones.toSet().length != normalizedPhones.length) {
      throw ArgumentError('A phone number cannot be added more than once.');
    }

    final now = DateTime.now().toUtc();
    final contactId = id ?? _uuid.v4();
    final existing = id == null ? null : await _repository.getContactById(id);
    final contact = Contact(
      id: contactId,
      displayName: displayName,
      notes: notes.trim().isEmpty ? null : notes.trim(),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    final phoneEntities = phones.asMap().entries.map((entry) {
      return ContactPhoneNumber(
        id: _uuid.v4(),
        contactId: contactId,
        value: entry.value,
        normalizedValue: normalizedPhones[entry.key],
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
    if (_mediaRepository != null) {
      await _mediaRepository.deleteContactAndQueue(id);
    } else {
      await _repository.permanentlyDeleteContact(id);
    }
    await load();

    if (_mediaRepository == null || _mediaStorage == null) return;
    final pending = await _mediaRepository.getPendingDeletions();
    var failures = 0;
    for (final item in pending) {
      try {
        await _mediaStorage.deleteFile(item['storage_path']! as String);
        await _mediaRepository.completePendingDeletion(item['id']! as String);
      } catch (_) {
        failures++;
      }
    }
    if (failures > 0) {
      throw StateError(
        'Contact was deleted. $failures attachment file(s) remain queued for retry.',
      );
    }
  }
}
