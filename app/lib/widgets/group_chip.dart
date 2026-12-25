import 'package:flutter/material.dart';

import '../models/blood_request.dart';
import '../theme/app_theme.dart';

/// Signature brand element (design doc 07): the blood-group chip.
/// Positive groups are FILLED crimson, negative groups are OUTLINED —
/// so +/− is never encoded by the tiny sign alone (misreading O+ vs O−
/// can be dangerous). Blood group is always big and bold.
class GroupChip extends StatelessWidget {
  final String bloodGroup;
  final double size; // diameter of the chip

  const GroupChip({super.key, required this.bloodGroup, this.size = 48});

  bool get _isPositive => bloodGroup.endsWith('+');

  @override
  Widget build(BuildContext context) {
    final filled = _isPositive;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? DbColors.crimson : Colors.transparent,
        border: Border.all(color: DbColors.crimson, width: filled ? 0 : 2.5),
        // Droplet silhouette: circle with one squared-off top corner.
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(6),
          topRight: Radius.circular(size / 2),
          bottomLeft: Radius.circular(size / 2),
          bottomRight: Radius.circular(size / 2),
        ),
      ),
      child: Text(
        bloodGroup,
        style: TextStyle(
          color: filled ? Colors.white : DbColors.crimson,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.34,
        ),
      ),
    );
  }
}

/// Urgency is triple-encoded (color + icon + label) — never color alone.
class UrgencyBadge extends StatelessWidget {
  final RequestUrgency urgency;

  const UrgencyBadge({super.key, required this.urgency});

  @override
  Widget build(BuildContext context) {
    final (color, icon, label) = switch (urgency) {
      RequestUrgency.emergency => (
          DbColors.crimson,
          Icons.warning_amber_rounded,
          'EMERGENCY'
        ),
      RequestUrgency.urgent => (DbColors.amber, Icons.circle, 'Urgent'),
      RequestUrgency.normal =>
        (DbColors.slate, Icons.circle_outlined, 'Scheduled'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
