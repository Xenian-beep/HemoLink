/// Blood-group compatibility for RED CELL donation.
///
/// Maps each RECIPIENT group to the list of DONOR groups that can safely
/// donate red cells to them. Used to notify ONLY compatible donors for a
/// request (never blast everyone).
///
/// Keep this identical to the copy in functions/lib/bloodCompatibility.js
/// so the app and the server match the same way.
class BloodCompatibility {
  static const Map<String, List<String>> canReceiveFrom = {
    'A+': ['A+', 'A-', 'O+', 'O-'],
    'A-': ['A-', 'O-'],
    'B+': ['B+', 'B-', 'O+', 'O-'],
    'B-': ['B-', 'O-'],
    'AB+': ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'], // universal recipient
    'AB-': ['A-', 'B-', 'AB-', 'O-'],
    'O+': ['O+', 'O-'],
    'O-': ['O-'], // O- can only receive O-
  };

  /// All valid blood groups (for dropdowns / validation).
  static const List<String> allGroups = [
    'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-',
  ];

  /// True if a donor of [donorGroup] can donate red cells to [recipientGroup].
  static bool canDonate({
    required String donorGroup,
    required String recipientGroup,
  }) {
    final compatible = canReceiveFrom[recipientGroup];
    if (compatible == null) return false;
    return compatible.contains(donorGroup);
  }

  /// The list of donor groups eligible to help a given [recipientGroup].
  /// Use this to build the Firestore query for matching donors.
  static List<String> eligibleDonorGroups(String recipientGroup) {
    return canReceiveFrom[recipientGroup] ?? const [];
  }
}
