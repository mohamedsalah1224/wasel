import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../data/repositories/sqlite_contact_tag_repository.dart';
import '../../domain/entities/contact_tag.dart';

class ContactTagsController extends ChangeNotifier {
  ContactTagsController(this._repository);

  final SqliteContactTagRepository _repository;
  final _uuid = const Uuid();
  List<ContactTag> _tags = [];
  bool _isLoading = false;
  String? _error;

  List<ContactTag> get tags => List.unmodifiable(_tags);
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> load({String? query}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _tags = await _repository.getTags(searchQuery: query);
    } catch (error) {
      _error = error.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> save({String? id, required String name}) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError('Tag name cannot be empty.');
    final existing = id == null ? null : await _repository.getTagById(id);
    final tag = ContactTag(
      id: id ?? _uuid.v4(),
      name: cleanName,
      createdAt: existing?.createdAt ?? DateTime.now().toUtc(),
      colorValue: existing?.colorValue,
    );
    if (existing == null) {
      await _repository.createTag(tag);
    } else {
      await _repository.updateTag(tag);
    }
    await load();
  }

  Future<List<ContactTag>> getTagsForContact(String contactId) =>
      _repository.getTagsForContact(contactId);

  Future<void> setAssignment({
    required String contactId,
    required String tagId,
    required bool assigned,
  }) async {
    if (assigned) {
      await _repository.assignTag(contactId: contactId, tagId: tagId);
    } else {
      await _repository.removeTag(contactId: contactId, tagId: tagId);
    }
  }

  Future<void> delete(String id) async {
    await _repository.deleteTag(id);
    await load();
  }
}
