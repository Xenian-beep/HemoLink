// Unit tests for the blood-group matching logic (the app's core rule).
// These need no Firebase, so they run in plain `flutter test`.
import 'package:flutter_test/flutter_test.dart';
import 'package:hemolink/utils/blood_compatibility.dart';

void main() {
  group('BloodCompatibility', () {
    test('O- is the universal donor', () {
      for (final recipient in BloodCompatibility.allGroups) {
        expect(
          BloodCompatibility.canDonate(donorGroup: 'O-', recipientGroup: recipient),
          isTrue,
          reason: 'O- should donate to $recipient',
        );
      }
    });

    test('AB+ is the universal recipient', () {
      for (final donor in BloodCompatibility.allGroups) {
        expect(
          BloodCompatibility.canDonate(donorGroup: donor, recipientGroup: 'AB+'),
          isTrue,
          reason: '$donor should donate to AB+',
        );
      }
    });

    test('O- can only receive from O-', () {
      expect(BloodCompatibility.eligibleDonorGroups('O-'), ['O-']);
      expect(
        BloodCompatibility.canDonate(donorGroup: 'A+', recipientGroup: 'O-'),
        isFalse,
      );
    });

    test('ABO mismatch is rejected', () {
      expect(
        BloodCompatibility.canDonate(donorGroup: 'B+', recipientGroup: 'A+'),
        isFalse,
      );
    });

    test('Rh+ donor cannot give to Rh- recipient of same ABO', () {
      expect(
        BloodCompatibility.canDonate(donorGroup: 'A+', recipientGroup: 'A-'),
        isFalse,
      );
    });
  });
}
