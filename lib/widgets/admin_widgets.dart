import 'package:flutter/material.dart';
import '../models/claim_model.dart';
import '../services/claim_intelligence.dart';
import '../theme/app_theme.dart';

// ── Colors / labels for the AI signals ──────────────────────────────────────

Color priorityColor(PriorityLevel level) {
  switch (level) {
    case PriorityLevel.critical: return const Color(0xFFFF4D4D);
    case PriorityLevel.high:     return Colors.orangeAccent;
    case PriorityLevel.medium:   return Colors.amber;
    case PriorityLevel.low:      return Colors.lightGreen;
  }
}

String priorityLabel(PriorityLevel level) {
  switch (level) {
    case PriorityLevel.critical: return 'CRITICAL';
    case PriorityLevel.high:     return 'HIGH';
    case PriorityLevel.medium:   return 'MEDIUM';
    case PriorityLevel.low:      return 'LOW';
  }
}

Color fraudColor(FraudLevel level) {
  switch (level) {
    case FraudLevel.high:   return const Color(0xFFFF4D4D);
    case FraudLevel.medium: return Colors.orangeAccent;
    case FraudLevel.low:    return Colors.amber;
    case FraudLevel.none:   return Colors.white24;
  }
}

Color statusColor(ClaimStatus s) {
  switch (s) {
    case ClaimStatus.reported:   return AppColors.accent;
    case ClaimStatus.assigned:   return Colors.orange;
    case ClaimStatus.inProgress: return Colors.amber;
    case ClaimStatus.resolved:   return Colors.green;
  }
}

String statusLabel(ClaimStatus s) {
  switch (s) {
    case ClaimStatus.reported:   return 'REPORTED';
    case ClaimStatus.assigned:   return 'ASSIGNED';
    case ClaimStatus.inProgress: return 'IN PROGRESS';
    case ClaimStatus.resolved:   return 'RESOLVED';
  }
}

IconData issueIcon(String type) {
  switch (type) {
    case 'Pothole':          return Icons.warning_amber_rounded;
    case 'Street Lighting':  return Icons.lightbulb_outline;
    case 'Damaged Signage':  return Icons.sign_language_outlined;
    case 'Road Obstruction': return Icons.block;
    case 'Drainage Issue':   return Icons.water_drop_outlined;
    default:                 return Icons.report_outlined;
  }
}

// ── Reusable pill ────────────────────────────────────────────────────────────

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const Pill({super.key, required this.text, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 11),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: TextStyle(
                  color: color, fontSize: 10, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

// ── Admin claim card (dashboard list item) ───────────────────────────────────

class AdminClaimCard extends StatelessWidget {
  final AnalyzedClaim analyzed;
  final VoidCallback onTap;

  const AdminClaimCard({super.key, required this.analyzed, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final claim = analyzed.claim;
    final pColor = priorityColor(analyzed.priority.level);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: analyzed.fraud.isFlagged
              ? fraudColor(analyzed.fraud.level).withOpacity(0.5)
              : Colors.white.withOpacity(0.07),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // Priority strip
                Container(
                  width: 4,
                  height: 56,
                  decoration: BoxDecoration(
                    color: pColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: pColor.withOpacity(0.13),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(issueIcon(claim.issueType), color: pColor, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(claim.title,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Pill(
                              text: priorityLabel(analyzed.priority.level),
                              color: pColor),
                          if (analyzed.cluster.isDuplicate)
                            Pill(
                                text: '×${analyzed.cluster.reportCount}',
                                color: AppColors.accentLight,
                                icon: Icons.copy_all_outlined),
                          if (analyzed.fraud.isFlagged)
                            Pill(
                                text: 'SUSPICIOUS',
                                color: fraudColor(analyzed.fraud.level),
                                icon: Icons.gpp_maybe_outlined),
                          Pill(
                              text: statusLabel(claim.status),
                              color: statusColor(claim.status)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${analyzed.priority.score.round()}',
                        style: TextStyle(
                            color: pColor,
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                    Text('score',
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.3), fontSize: 9)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
