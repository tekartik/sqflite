import 'package:sqflite_common_ffi_web/src/sw/transaction_pages.dart';
import 'package:test/test.dart';

void main() {
  const run1 = (pageId: 'page', runId: 'run1');
  const run2 = (pageId: 'page', runId: 'run2');
  const otherTab = (pageId: 'other', runId: 'run3');
  late SqfliteWebTransactionPages pages;

  setUp(() {
    pages = SqfliteWebTransactionPages();
  });

  Object? open(SqfliteWebCaller caller, {int id = 1}) => pages.onResult(
    'openDatabase',
    {'path': 'a.db', 'singleInstance': true},
    caller,
    {'id': id},
  );

  void begin(SqfliteWebCaller caller, {int id = 1}) => pages.onResult(
    'execute',
    {'id': id, 'sql': 'BEGIN IMMEDIATE', 'inTransaction': true},
    caller,
    {'transactionId': 1},
  );

  test('an open without transaction is unchanged', () {
    expect(open(run1), {'id': 1});
    expect(open(run2), {'id': 1});
  });

  test('a new run of the page recovers its transaction', () {
    begin(run1);
    expect(pages.callerOf(1), run1);

    expect(open(run2), {
      'id': 1,
      'recovered': true,
      'recoveredInTransaction': true,
    });
    // Another database is not concerned.
    expect(open(run2, id: 2), {'id': 2});
  });

  test('the run that started the transaction does not recover it', () {
    begin(run1);

    expect(open(run1), {'id': 1});
  });

  test('another tab does not recover the transaction', () {
    begin(run1);

    expect(open(otherTab), {'id': 1});
  });

  test('a transaction ended is forgotten', () {
    begin(run1);
    // A statement of the transaction keeps it.
    pages.onResult(
      'execute',
      {'id': 1, 'sql': 'DELETE FROM t', 'transactionId': 1},
      run1,
      null,
    );
    expect(pages.callerOf(1), run1);

    pages.onResult(
      'execute',
      {'id': 1, 'sql': 'COMMIT', 'inTransaction': false, 'transactionId': 1},
      run1,
      null,
    );

    expect(pages.callerOf(1), isNull);
    expect(open(run2), {'id': 1});
  });

  test('the forced rollback of the new run ends the transaction', () {
    begin(run1);
    open(run2);

    pages.onResult(
      'execute',
      {'id': 1, 'sql': 'ROLLBACK', 'inTransaction': false, 'transactionId': -1},
      run2,
      null,
    );

    expect(pages.callerOf(1), isNull);
  });

  test('closing the database forgets its transaction', () {
    begin(run1);

    pages.onResult('closeDatabase', {'id': 1}, run1, null);

    expect(pages.callerOf(1), isNull);
  });
}
