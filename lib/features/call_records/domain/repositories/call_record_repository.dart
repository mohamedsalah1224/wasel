import '../entities/call_record.dart';

/// Persistence contract for call history linked to contacts.
abstract interface class CallRecordRepository {
  Future<void> addCallRecord(CallRecord record);

  Future<CallRecord?> getCallRecordById(String recordId);

  Future<List<CallRecord>> getCallRecordsForContact(
    String contactId, {
    CallDirection? direction,
    DateTime? from,
    DateTime? to,
    int limit = 50,
    int offset = 0,
  });

  Future<void> updateCallRecordNote(String recordId, String? note);

  Future<void> deleteCallRecord(String recordId);
}
