/// Counter simple test
const commandVarSet = 'varSet';
// key: value:
// no response
/// Counter simple test
const commandVarGet = 'varGet';
// key:
// response value

/// Web options
const methodSetWebOptions = 'setWebOptions';

/// Get web options
const methodGetWebOptions = 'getWebOptions';

/// Whether the worker can store databases in OPFS (bool), answered without
/// loading sqlite3.wasm.
const methodOpfsSupported = 'opfsSupported';

/// Key of a call message (next to `method` and `arguments`): the id of the
/// page sending it, the same after a hot restart.
const ffiWebPageIdKey = 'pageId';

/// Key of a call message: the id of the run of the Dart code sending it,
/// another one after a hot restart.
const ffiWebRunIdKey = 'runId';
