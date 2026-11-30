// ignore: implementation_imports
import 'package:sqflite_common/src/constant.dart'
    show
        methodCloseDatabase,
        methodExecute,
        methodOpenDatabase,
        paramId,
        paramInTransaction,
        paramRecovered,
        paramRecoveredInTransaction,
        paramTransactionId;

/// Who sends a call to the worker: a page and one run of its Dart code.
///
/// A hot restart runs `main` again in the same page: same [pageId], another
/// [runId]. Another tab has another [pageId].
typedef SqfliteWebCaller = ({String pageId, String runId});

/// The caller that started the transaction in progress of each database,
/// kept by the worker.
///
/// A hot restart leaves the worker with its databases and their
/// transactions, while the Dart code that started them is gone. When the
/// same page opens such a database again from a new run, the open answers
/// `recoveredInTransaction` and sqflite_common rolls the transaction back
/// (`rollbackActiveTransactionOnOpen`, as with the sqflite plugin).
///
/// Never for another page (another tab), nor for the run that started the
/// transaction (a second factory of the page): their calls wait for the end
/// of the transaction, which its owner can still end.
///
/// Read from the calls the worker handles: an execute answering a
/// transaction id starts a transaction, an execute leaving it
/// (`inTransaction: false`) or a close ends it. A record left after a
/// transaction ended otherwise (an error rolling it back) only makes the
/// restarted page run a `ROLLBACK` that fails, which sqflite_common ignores.
class SqfliteWebTransactionPages {
  final _callers = <int, SqfliteWebCaller>{};

  /// The caller that started the transaction in progress of database [id],
  /// null if none is known.
  SqfliteWebCaller? callerOf(int id) => _callers[id];

  /// Updates the records from the call [method] with [arguments] made by
  /// [caller], and returns its [result] to send back: an open by a new run
  /// of the page that started the transaction of the database gets
  /// `recovered` and `recoveredInTransaction`.
  Object? onResult(
    String method,
    Object? arguments,
    SqfliteWebCaller caller,
    Object? result,
  ) {
    var args = arguments is Map ? arguments : null;
    var id = args?[paramId];
    switch (method) {
      case methodOpenDatabase:
        if (result is Map) {
          var owner = _callers[result[paramId]];
          if (owner != null &&
              owner.pageId == caller.pageId &&
              owner.runId != caller.runId) {
            return <String, Object?>{
              ...result.cast<String, Object?>(),
              paramRecovered: true,
              paramRecoveredInTransaction: true,
            };
          }
        }
      case methodExecute when id is int:
        if (result is Map && result[paramTransactionId] is int) {
          _callers[id] = caller;
        } else if (args?[paramInTransaction] == false) {
          _callers.remove(id);
        }
      case methodCloseDatabase when id is int:
        _callers.remove(id);
    }
    return result;
  }
}
