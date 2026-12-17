import 'constant.dart' as constant;

/// Try to convert anything (int, String) to an int.
int? parseInt(Object? object) {
  if (object is int) {
    return object;
  } else if (object is String) {
    try {
      return int.tryParse(object);
    } catch (_) {}
  }
  return null;
}

/// Debug mode activated
///
/// To deprecated since 1.1.7
bool debugModeOn = false;

/// `ROLLBACK [TRANSACTION] TO [SAVEPOINT] name` only rewinds to a savepoint,
/// the transaction stays open.
/// See https://sqlite.org/lang_savepoint.html
final _rollbackToSavepointRegExp = RegExp(r'^rollback(\s+transaction)?\s+to\b');

/// True if entering, false if leaving, null otherwise.
bool? getSqlInTransactionArgument(String sql) {
  final lowerSql = sql.trim().toLowerCase();
  if (lowerSql.startsWith('begin')) {
    return true;
  } else if (_rollbackToSavepointRegExp.hasMatch(lowerSql)) {
    return null;
  } else if (lowerSql.startsWith('commit') ||
      // `END` (optionally `END TRANSACTION`) is a synonym for `COMMIT` in
      // SQLite, so it also leaves the current transaction.
      // See https://sqlite.org/lang_transaction.html
      lowerSql.startsWith('end') ||
      lowerSql.startsWith('rollback')) {
    return false;
  }
  return null;
}

/// Default duration before printing a lock warning if a database call hangs.
///
/// Non final for changing it during testing.
///
/// If a database called is delayed by this duration, a print will happen.
Duration? lockWarningDuration = constant.lockWarningDurationDefault;

/// Default lock warning callback.
///
/// Use [setLockWarningInfo] instead.
void Function()? lockWarningCallback = _lockWarningCallbackDefault;

void _lockWarningCallbackDefault() {
  // ignore: avoid_print
  print(
    'Warning database has been locked for $lockWarningDuration. '
    'Make sure you always use the transaction object for database operations during a transaction',
  );
}

/// Split a list in sub list with a maximum size.
///
/// Never returns list. if list is null, returns an empty list.
/// If [chunkSize] is null or 0, returns all in one list;
List<List<T>> listChunk<T>(List<T> list, int? chunkSize) {
  var chunks = <List<T>>[];
  final len = list.length;
  if ((chunkSize ?? 0) == 0) {
    chunkSize = len;
  }
  for (var i = 0; i < len; i += chunkSize) {
    final size = i + chunkSize!;
    chunks.add(list.sublist(i, size > len ? len : size));
  }

  return chunks;
}
