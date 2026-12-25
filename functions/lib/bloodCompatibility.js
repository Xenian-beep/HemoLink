// Blood-group compatibility for RED CELL donation (server-side copy).
// MUST stay identical to app/lib/utils/blood_compatibility.dart.
//
// Maps each RECIPIENT group -> DONOR groups that can safely donate to them.

const canReceiveFrom = {
  'A+': ['A+', 'A-', 'O+', 'O-'],
  'A-': ['A-', 'O-'],
  'B+': ['B+', 'B-', 'O+', 'O-'],
  'B-': ['B-', 'O-'],
  'AB+': ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'], // universal recipient
  'AB-': ['A-', 'B-', 'AB-', 'O-'],
  'O+': ['O+', 'O-'],
  'O-': ['O-'],
};

const ALL_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/** Donor groups eligible to help a given recipient group. */
function eligibleDonorGroups(recipientGroup) {
  return canReceiveFrom[recipientGroup] || [];
}

/** True if donorGroup can donate red cells to recipientGroup. */
function canDonate(donorGroup, recipientGroup) {
  return eligibleDonorGroups(recipientGroup).includes(donorGroup);
}

module.exports = { canReceiveFrom, ALL_GROUPS, eligibleDonorGroups, canDonate };
