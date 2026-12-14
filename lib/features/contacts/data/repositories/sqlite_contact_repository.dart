import 'package:sqflite/sqflite.dart';

import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_phone_number.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../../../core/database/wasel_database.dart';

/// SQLite-backed, offline-first implementation of [ContactRepository].
class SqliteContactRepository implements ContactRepository {
  SqliteContactRepository(this._database);

  final WaselDatabase _database;

  @override
  Future<List<Contact>> getContacts({
    String? searchQuery,
    bool includeArchived = false,
    String? tagId,
  }) async {
    final db = await _database.database;
    final where = <String>[];
    final args = <Object?>[];

    if (!includeArchived) where.add('c.is_archived = 0');
    if (tagId != null) {
      where.add('EXISTS (SELECT 1 FROM contact_tag_assignments a WHERE a.contact_id = c.id AND a.tag_id = ?)');
      args.add(tagId);
    }
    final query = searchQuery?.trim();
    if (query != null && query.isNotEmpty) {
      where.add('''
        (c.display_name LIKE ? COLLATE NOCASE OR EXISTS (
          SELECT 1 FROM contact_phone_numbers p
          WHERE p.contact_id = c.id AND
          (p.value LIKE ? OR p.normalized_value LIKE ?)
        ))
      ''');
      final pattern = '%$query%';
      args.addAll([pattern, pattern, pattern]);
    }

    final rows = await db.rawQuery('''
      SELECT c.* FROM contacts c
      ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
      ORDER BY c.display_name COLLATE NOCASE ASC
    ''', args);
    return rows.map(_contactFromRow).toList(growable: false);
  }

  @override
  Future<Contact?> getContactById(String contactId) async {
    final db = await _database.database;
    final rows = await db.query(
      'contacts',
      where: 'id = ?',
      whereArgs: [contactId],
      limit: 1,
    );
    return rows.isEmpty ? null : _contactFromRow(rows.first);
  }

  @override
  Future<List<ContactPhoneNumber>> getPhoneNumbers(String contactId) async {
    final db = await _database.database;
    final rows = await db.query(
      'contact_phone_numbers',
      where: 'contact_id = ?',
      whereArgs: [contactId],
      orderBy: 'is_primary DESC, rowid ASC',
    );
    return rows.map(_phoneFromRow).toList(growable: false);
  }

  @override
  Future<void> createContact({
    required Contact contact,
    List<ContactPhoneNumber> phoneNumbers = const [],
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert('contacts', _contactToRow(contact));
      await _insertPhoneNumbers(txn, contact.id, phoneNumbers);
    });
  }

  @override
  Future<void> updateContact(Contact contact) async {
    final db = await _database.database;
    final changed = await db.update(
      'contacts',
      _contactToRow(contact)..remove('id'),
      where: 'id = ?',
      whereArgs: [contact.id],
    );
    if (changed == 0) {
      throw StateError('Contact ${contact.id} does not exist.');
    }
  }

  @override
  Future<void> updateContactWithPhoneNumbers({
    required Contact contact,
    required List<ContactPhoneNumber> phoneNumbers,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final changed = await txn.update(
        'contacts',
        _contactToRow(contact)..remove('id'),
        where: 'id = ?',
        whereArgs: [contact.id],
      );
      if (changed == 0) {
        throw StateError('Contact ${contact.id} does not exist.');
      }
      await txn.delete(
        'contact_phone_numbers',
        where: 'contact_id = ?',
        whereArgs: [contact.id],
      );
      await _insertPhoneNumbers(txn, contact.id, phoneNumbers);
    });
  }

  @override
  Future<void> replacePhoneNumbers(
    String contactId,
    List<ContactPhoneNumber> phoneNumbers,
  ) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final contacts = await txn.query(
        'contacts',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [contactId],
        limit: 1,
      );
      if (contacts.isEmpty) {
        throw StateError('Contact $contactId does not exist.');
      }
      await txn.delete(
        'contact_phone_numbers',
        where: 'contact_id = ?',
        whereArgs: [contactId],
      );
      await _insertPhoneNumbers(txn, contactId, phoneNumbers);
    });
  }

  @override
  Future<void> archiveContact(String contactId) =>
      _setArchived(contactId, true);

  @override
  Future<void> restoreContact(String contactId) =>
      _setArchived(contactId, false);

  Future<void> _setArchived(String id, bool archived) async {
    final db = await _database.database;
    final changed = await db.update(
      'contacts',
      {'is_archived': archived ? 1 : 0, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) throw StateError('Contact $id does not exist.');
  }

  @override
  Future<void> permanentlyDeleteContact(String contactId) async {
    final db = await _database.database;
    await db.delete('contacts', where: 'id = ?', whereArgs: [contactId]);
  }

  Future<void> _insertPhoneNumbers(
    Transaction txn,
    String contactId,
    List<ContactPhoneNumber> phones,
  ) async {
    var primaryAssigned = false;
    for (final phone in phones) {
      final isPrimary = phone.isPrimary && !primaryAssigned;
      primaryAssigned = primaryAssigned || isPrimary;
      await txn.insert('contact_phone_numbers', {
        'id': phone.id,
        'contact_id': contactId,
        'value': phone.value,
        'normalized_value': phone.normalizedValue,
        'label': phone.label.name,
        'is_primary': isPrimary ? 1 : 0,
      });
    }
  }

  Contact _contactFromRow(Map<String, Object?> row) => Contact(
        id: row['id']! as String,
        displayName: row['display_name']! as String,
        notes: row['notes'] as String?,
        createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
        updatedAt: DateTime.parse(row['updated_at']! as String).toUtc(),
        isArchived: row['is_archived'] == 1,
      );

  ContactPhoneNumber _phoneFromRow(Map<String, Object?> row) =>
      ContactPhoneNumber(
        id: row['id']! as String,
        contactId: row['contact_id']! as String,
        value: row['value']! as String,
        normalizedValue: row['normalized_value']! as String,
        label: PhoneNumberLabel.values.firstWhere(
          (label) => label.name == row['label'],
          orElse: () => PhoneNumberLabel.other,
        ),
        isPrimary: row['is_primary'] == 1,
      );

  Map<String, Object?> _contactToRow(Contact contact) => {
        'id': contact.id,
        'display_name': contact.displayName,
        'notes': contact.notes,
        'created_at': contact.createdAt.toUtc().toIso8601String(),
        'updated_at': contact.updatedAt.toUtc().toIso8601String(),
        'is_archived': contact.isArchived ? 1 : 0,
      };
}
