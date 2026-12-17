# Transactions and savepoints

## Use `transaction()`, never `BEGIN` yourself

Run every transaction with `db.transaction((txn) async {...})`, or a batch with
`batch.commit()`, which makes its own. An app never runs `BEGIN`, `COMMIT`,
`ROLLBACK` or `END` itself with `execute`:

* `transaction()` keeps the database for the transaction: the other calls of the
  app (another screen, a stream listener) wait for its end. Between a `BEGIN`
  and a `COMMIT` run by hand, they run inside the transaction and are committed
  or rolled back with it.
* `transaction()` rolls back when the callback throws. An error between a
  `BEGIN` and its `COMMIT` leaves the transaction open, the next calls of the
  app run in it.
* It does not work everywhere: `sqflite_common_ffi_async` runs each call made
  outside `transaction()` in a transaction of its own, a `BEGIN` there fails
  with `cannot start a transaction within a transaction`.

`onCreate`, `onUpgrade` and `onDowngrade` already run in a transaction: use the
`db` they receive, do not start a transaction in them.

```dart
// DON'T
await db.execute('BEGIN');
await db.insert('Product', {'title': 'Table'});
await db.execute('COMMIT');

// DO
await db.transaction((txn) async {
  await txn.insert('Product', {'title': 'Table'});
});
```

## Savepoints

Inside `transaction()`, a savepoint undoes part of the transaction only:

```dart
await db.transaction((txn) async {
  var invoiceId = await txn.insert('Invoice', {'customer': 'Alice'});
  await txn.execute('SAVEPOINT lines');
  try {
    for (var line in lines) {
      await txn.insert('InvoiceLine', {...line, 'invoice_id': invoiceId});
    }
  } on DatabaseException catch (_) {
    // Undoes the lines inserted before the failing one, the invoice is kept.
    await txn.execute('ROLLBACK TO lines');
  }
  await txn.execute('RELEASE lines');
});
```

* `ROLLBACK TO name` undoes what was done since `SAVEPOINT name`; the savepoint
  and the transaction stay open. `ROLLBACK TO SAVEPOINT name` and
  `ROLLBACK TRANSACTION TO SAVEPOINT name` are the same statement.
* `RELEASE name` removes the savepoint (and the ones created after it): its
  changes stay in the transaction. Nothing is saved before `transaction()`
  commits, and its rollback undoes the released savepoints too.
* Savepoints nest: `ROLLBACK TO` an outer savepoint also undoes the inner ones.
* Use them inside `transaction()` only. A `SAVEPOINT` outside a transaction
  starts one that sqflite does not know about, with the issues of a manual
  `BEGIN`; on `sqflite_common_ffi_async` it is released at once, the next
  `ROLLBACK TO` fails with `no such savepoint`.
* A single failed statement needs no savepoint: SQLite already undoes it
  (except with `OR ROLLBACK`, below), the transaction goes on.

## When SQLite ends the transaction itself

Some errors make SQLite roll back the whole transaction, savepoints included:
`INSERT OR ROLLBACK` (`ConflictAlgorithm.rollback`) on a conflict,
`RAISE(ROLLBACK)` in a trigger, a full disk. The next call in the transaction
then fails, so that nothing runs outside of it, and nothing is saved. If the
callback catches these errors, `transaction()` can still return normally
although everything was rolled back: let them through.

## Compatibility

| | Android, iOS, macOS (`sqflite`) | `sqflite_common_ffi`, `sqflite_common_ffi_web` | `sqflite_common_ffi_async` |
|---|---|---|---|
| `transaction()`, savepoints inside | yes | yes | yes |
| A `db` call inside `transaction()` | waits forever (a warning after 10 s) | waits forever (a warning after 10 s) | fails at once (`DatabaseException`) |
| Reads outside the transaction, `readTransaction` | wait for its end | wait for its end | run at once, on the last committed data |
| After SQLite rolled back the transaction | the next call fails (`transaction_closed`), `transaction()` completes | same | the next call and `transaction()` fail (`Transaction rolled back by earlier statement`) |
| `execute('BEGIN')`, `SAVEPOINT` outside a transaction (do not) | run | run | `BEGIN` fails, `SAVEPOINT` released at once |

Older versions took `ROLLBACK TO` for the end of the transaction:

* `sqflite_common` 2.5.18+1 and before: after a `ROLLBACK TO`, closing the
  database no longer rolled back the open transaction; with ffi, a rollback by
  SQLite was no longer detected (the next calls ran without a transaction and
  were saved).
* `sqflite_android` 2.4.7 and before: before Android 9 (API 28), `ROLLBACK TO`
  rolled back the whole transaction, and failed outside a transaction; on later
  versions too when `TO` was not between two spaces (a line break for example).

See also [handling errors](handling_errors.md) and the
[`sqflite_common_ffi_async` differences](https://pub.dev/packages/sqflite_common_ffi_async).
