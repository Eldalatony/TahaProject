import 'package:flutter/material.dart';
import '../models/claim_model.dart';
import '../theme/app_theme.dart';

class ClaimDetailScreen extends StatelessWidget {
  final ClaimModel claim;
  const ClaimDetailScreen({super.key, required this.claim});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(claim.status);

    return Scaffold(
      backgroundColor: AppColors.bg1,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => Navigator.pushNamedAndRemoveUntil(context, '/home', (r) => false),
            child: Image.asset('assets/logo.png', width: 36, height: 36),
          ),
        ),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(color),
            const SizedBox(height: 24),
            _buildStatusBadge(color),
            const SizedBox(height: 24),
            _buildSection('Description', claim.description),
            const SizedBox(height: 16),
            _buildInfoCard(),
            const SizedBox(height: 24),
            _buildTimeline(color),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(_issueIcon(claim.issueType), color: color, size: 28),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                claim.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                claim.issueType,
                style: const TextStyle(color: AppColors.accentLighter, fontSize: 14),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBadge(Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            _statusLabel(claim.status),
            style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Text(
            content,
            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.6),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        children: [
          _infoRow(Icons.category_outlined, 'Issue Type', claim.issueType),
          _divider(),
          _infoRow(Icons.location_on_outlined, 'Location', claim.location),
          _divider(),
          _infoRow(Icons.access_time, 'Submitted', _formatDate(claim.createdAt)),
          _divider(),
          _infoRow(Icons.tag, 'Claim ID', '#${claim.id}'),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: AppColors.accentLighter, size: 18),
          const SizedBox(width: 12),
          Text(label,
              style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 13)),
          const Spacer(),
          Text(value,
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _divider() => Divider(color: Colors.white.withOpacity(0.07), height: 1);

  Widget _buildTimeline(Color color) {
    final steps = [
      ('Submitted', ClaimStatus.reported, true),
      ('Assigned', ClaimStatus.assigned, _isReached(ClaimStatus.assigned)),
      ('In Progress', ClaimStatus.inProgress, _isReached(ClaimStatus.inProgress)),
      ('Resolved', ClaimStatus.resolved, _isReached(ClaimStatus.resolved)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Progress',
            style: TextStyle(
                color: Colors.white.withOpacity(0.5),
                fontSize: 12,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Column(
            children: steps.asMap().entries.map((entry) {
              final i = entry.key;
              final step = entry.value;
              final isLast = i == steps.length - 1;
              final isActive = _statusLabel(claim.status) == _stepStatusLabel(step.$2);
              return _timelineStep(
                label: step.$1,
                reached: step.$3,
                isActive: isActive,
                isLast: isLast,
                color: color,
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _timelineStep({
    required String label,
    required bool reached,
    required bool isActive,
    required bool isLast,
    required Color color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: reached ? color.withOpacity(0.2) : Colors.white.withOpacity(0.05),
                border: Border.all(
                  color: isActive ? color : reached ? color.withOpacity(0.5) : Colors.white12,
                  width: isActive ? 2 : 1,
                ),
              ),
              child: reached
                  ? Icon(Icons.check, color: color, size: 14)
                  : null,
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 32,
                color: reached ? color.withOpacity(0.3) : Colors.white12,
              ),
          ],
        ),
        const SizedBox(width: 14),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            label,
            style: TextStyle(
              color: isActive ? Colors.white : reached ? Colors.white70 : Colors.white30,
              fontSize: 13,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ],
    );
  }

  bool _isReached(ClaimStatus target) {
    const order = [
      ClaimStatus.reported,
      ClaimStatus.assigned,
      ClaimStatus.inProgress,
      ClaimStatus.resolved,
    ];
    return order.indexOf(claim.status) >= order.indexOf(target);
  }

  String _formatDate(DateTime dt) {
    final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  String _statusLabel(ClaimStatus s) {
    switch (s) {
      case ClaimStatus.reported:   return 'REPORTED';
      case ClaimStatus.assigned:   return 'ASSIGNED';
      case ClaimStatus.inProgress: return 'IN PROGRESS';
      case ClaimStatus.resolved:   return 'RESOLVED';
    }
  }

  String _stepStatusLabel(ClaimStatus s) {
    switch (s) {
      case ClaimStatus.reported:   return 'REPORTED';
      case ClaimStatus.assigned:   return 'ASSIGNED';
      case ClaimStatus.inProgress: return 'IN PROGRESS';
      case ClaimStatus.resolved:   return 'RESOLVED';
    }
  }

  Color _statusColor(ClaimStatus s) {
    switch (s) {
      case ClaimStatus.reported:   return AppColors.accent;
      case ClaimStatus.assigned:   return Colors.orange;
      case ClaimStatus.inProgress: return Colors.amber;
      case ClaimStatus.resolved:   return Colors.green;
    }
  }

  IconData _issueIcon(String type) {
    switch (type) {
      case 'Pothole':          return Icons.warning_amber_rounded;
      case 'Street Lighting':  return Icons.lightbulb_outline;
      case 'Damaged Signage':  return Icons.sign_language_outlined;
      case 'Road Obstruction': return Icons.block;
      case 'Drainage Issue':   return Icons.water_drop_outlined;
      default:                 return Icons.report_outlined;
    }
  }
}
