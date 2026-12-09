// P4-22 (SPEC 14; SCREENS X83): the weekly snapshot choice.
//
// The choice is one small local file next to the vault. It holds one word and
// no personal data. The background runner is a later worker; the choice is
// stored now so the screen reports the person's setting, not a fixed claim.
//
// DECISION-PENDING: X83-SCHEDULE. The weekly job has no runner in this build.
library;

import 'dart:io';

final class RecoveryScheduleStore {
  RecoveryScheduleStore._(this._file);

  final File _file;

  static RecoveryScheduleStore at(String directory) =>
      RecoveryScheduleStore._(File('$directory/recovery-weekly'));

  /// The stored choice. A missing or unreadable file means off.
  bool readWeekly() {
    try {
      return _file.readAsStringSync().trim() == 'on';
    } on Object {
      return false;
    }
  }

  Future<void> writeWeekly(bool value) async {
    await _file.parent.create(recursive: true);
    await _file.writeAsString(value ? 'on\n' : 'off\n', flush: true);
  }
}
