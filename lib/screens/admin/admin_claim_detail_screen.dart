import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../models/claim_model.dart';
import '../../services/claim_intelligence.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_widgets.dart';

class AdminClaimDetailScreen extends StatefulWidget {
  final AnalyzedClaim analyzed;
  const AdminClaimDetailScreen({super.key, required this.analyzed});

  @override
  State<AdminClaimDetailScreen> createState() => _AdminClaimDetailScreenState();
}

class _AdminClaimDetailScreenState extends State<AdminClaimDetailScreen> {
  late ClaimStatus _status;
  late final TextEditingController _districtController;
  late final TextEditingController _noteController;
  bool _saving = false;

  Map<String, dynamic>? _reporter;
  bool _loadingReporter = true;
  String? _reporterError;

  ClaimModel get _claim => widget.analyzed.claim;

  @override
  void initState() {
    super.initState();
    _status = _claim.status;
    _districtController =
        TextEditingController(text: _claim.assignedDistrict ?? '');
    _noteController = TextEditingController(text: _claim.adminNote ?? '');
    _loadReporter();
  }

  @override
  void dispose() {
    _districtController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadReporter() async {
    if (_claim.citizenId.trim().isEmpty) {
      setState(() {
        _reporterError = 'No reporter is linked to this claim.';
        _loadingReporter = false;
      });
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_claim.citizenId)
          .get();
      if (!mounted) return;
      setState(() {
        if (!doc.exists || doc.data() == null) {
          _reporterError = 'Reporter profile not found.';
        } else {
          _reporter = doc.data();
        }
        _loadingReporter = false;
      });
    } catch (e) {
      if (!mounted) return;
      final denied = e.toString().toLowerCase().contains('permission');
      setState(() {
        _reporterError = denied
            ? "Can't read reporter profile (Firestore permission denied)."
            : 'Failed to load reporter.';
        _loadingReporter = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance
          .collection('claims')
          .doc(_claim.id)
          .update({
        'status': _statusToString(_status),
        'assignedDistrict': _districtController.text.trim(),
        'adminNote': _noteController.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Claim updated'),
            backgroundColor: AppColors.accent),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Update failed: $e'),
            backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _statusToString(ClaimStatus s) {
    switch (s) {
      case ClaimStatus.reported:   return 'reported';
      case ClaimStatus.assigned:   return 'assigned';
      case ClaimStatus.inProgress: return 'inProgress';
      case ClaimStatus.resolved:   return 'resolved';
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.analyzed;
    final pColor = priorityColor(a.priority.level);

    return Scaffold(
      backgroundColor: AppColors.bg1,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Claim Review',
            style: TextStyle(color: Colors.white, fontSize: 17)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          // Title + issue type
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: pColor.withOpacity(0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(issueIcon(_claim.issueType), color: pColor, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_claim.title,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(_claim.issueType,
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.5), fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Pill(
                  text:
                      '${priorityLabel(a.priority.level)} · ${a.priority.score.round()}',
                  color: pColor),
              if (a.cluster.isDuplicate)
                Pill(
                    text: '${a.cluster.reportCount} reports',
                    color: AppColors.accentLight,
                    icon: Icons.copy_all_outlined),
              if (a.fraud.isFlagged)
                Pill(
                    text: 'SUSPICIOUS · ${a.fraud.riskScore.round()}',
                    color: fraudColor(a.fraud.level),
                    icon: Icons.gpp_maybe_outlined),
            ],
          ),

          const SizedBox(height: 22),
          _section('Description'),
          _card(Text(_claim.description,
              style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4))),

          const SizedBox(height: 18),
          _section('Location'),
          _card(Row(
            children: [
              const Icon(Icons.location_on, color: AppColors.accent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    _claim.location.isEmpty ? 'Not provided' : _claim.location,
                    style: const TextStyle(color: Colors.white, fontSize: 14)),
              ),
              if (!_claim.hasCoordinates)
                const Pill(text: 'NO GPS', color: Colors.orangeAccent),
            ],
          )),

          const SizedBox(height: 18),
          _section('Reporter'),
          _card(_loadingReporter
              ? const Text('Loading…',
                  style: TextStyle(color: Colors.white54, fontSize: 13))
              : _reporter != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _kv('Name',
                            (_reporter?['fullName'] as String?)?.trim().isNotEmpty == true
                                ? _reporter!['fullName']
                                : 'Unknown'),
                        _kv('Email', _reporter?['email'] ?? '—'),
                        _kv('Phone', _reporter?['phone'] ?? '—'),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.info_outline,
                                color: Colors.orangeAccent, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _reporterError ?? 'Reporter unavailable.',
                                style: const TextStyle(
                                    color: Colors.orangeAccent, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                        if (_claim.citizenId.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          _kv('User ID', _claim.citizenId),
                        ],
                      ],
                    )),

          // ── Why this priority ──
          const SizedBox(height: 18),
          _section('Why this priority'),
          _card(Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: a.priority.reasons
                .map((r) => _bullet(r, AppColors.accentLight))
                .toList(),
          )),

          // ── Fraud signals ──
          if (a.fraud.reasons.isNotEmpty) ...[
            const SizedBox(height: 18),
            _section('Fraud signals'),
            _card(Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: a.fraud.reasons
                  .map((r) => _bullet(r, fraudColor(a.fraud.level)))
                  .toList(),
            )),
          ],

          // ── Duplicate reports ──
          if (a.cluster.isDuplicate) ...[
            const SizedBox(height: 18),
            _section('Grouped reports (${a.cluster.reportCount})'),
            _card(Column(
              children: a.cluster.members.map((m) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(Icons.subdirectory_arrow_right,
                          color: Colors.white.withOpacity(0.3), size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${m.title} — ${_timeAgo(m.createdAt)}',
                          style: TextStyle(
                              color: Colors.white.withOpacity(0.75),
                              fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            )),
          ],

          // ── Admin actions ──
          const SizedBox(height: 24),
          _section('Update status'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ClaimStatus.values.map((s) {
              final selected = _status == s;
              final c = statusColor(s);
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() => _status = s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: selected ? c : Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: selected
                            ? c
                            : c.withOpacity(0.45),
                      ),
                    ),
                    child: Text(
                      statusLabel(s),
                      style: TextStyle(
                        color: selected ? Colors.white : Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 18),
          _section('Assign district'),
          _input(_districtController, 'e.g. North District', Icons.map_outlined),

          const SizedBox(height: 18),
          _section('Admin note'),
          _input(_noteController, 'Internal note for this claim',
              Icons.edit_note, maxLines: 3),

          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              style: AppTheme.primaryButton,
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : const Text('Save Changes',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  // ── small building blocks ──
  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(t,
            style: const TextStyle(
                color: AppColors.accentLighter,
                fontSize: 13,
                fontWeight: FontWeight.w600)),
      );

  Widget _card(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: child,
      );

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 60,
                child: Text(k,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.4), fontSize: 13))),
            Expanded(
                child: Text(v,
                    style: const TextStyle(color: Colors.white, fontSize: 13))),
          ],
        ),
      );

  Widget _bullet(String text, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5, right: 8),
              child: Container(
                  width: 6,
                  height: 6,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle)),
            ),
            Expanded(
                child: Text(text,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.8),
                        fontSize: 13,
                        height: 1.3))),
          ],
        ),
      );

  Widget _input(TextEditingController c, String hint, IconData icon,
          {int maxLines = 1}) =>
      TextField(
        controller: c,
        maxLines: maxLines,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: AppTheme.inputDecoration(hint: hint, icon: icon),
      );

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inDays >= 1) return '${diff.inDays}d ago';
    if (diff.inHours >= 1) return '${diff.inHours}h ago';
    return '${diff.inMinutes}m ago';
  }
}
