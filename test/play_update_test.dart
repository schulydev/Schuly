import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:schuly/services/update/play_update.dart';

void main() {
  test('Play immediate update starts only for an allowed update or a stalled one', () {
    expect(canStartImmediate(UpdateAvailability.updateAvailable, immediateAllowed: true), isTrue);
    expect(canStartImmediate(UpdateAvailability.updateAvailable, immediateAllowed: false), isFalse);
    expect(canStartImmediate(UpdateAvailability.developerTriggeredUpdateInProgress, immediateAllowed: false), isTrue);
    expect(canStartImmediate(UpdateAvailability.updateNotAvailable, immediateAllowed: true), isFalse);
    expect(canStartImmediate(UpdateAvailability.unknown, immediateAllowed: true), isFalse);
  });
}
