import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../models/claim_model.dart';
import '../../services/claim_intelligence.dart';
import '../../services/ml_api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_widgets.dart';
import 'admin_claim_detail_screen.dart';

enum _Filter { all, critical, flagged, open }

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  _Filter _filter = _Filter.all;

  StreamSubscription? _sub;
  List<AnalyzedClaim> _analysis = [];
  bool _loading = true;
  String? _error;

  /// Which engine produced the current analysis (shown in the header).
  String _engine = '…';
  bool _usingModel = false;

  // Used to ignore stale async results when snapshots arrive quickly.
  int _runToken = 0;

  @override
  void initState() {
    super.initState();
    _sub = FirebaseFirestore.instance
        .collection('claims')
        .snapshots()
        .listen(_onClaims, onError: (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _onClaims(QuerySnapshot snap) async {
    final claims = snap.docs
        .map((d) => ClaimModel.fromMap(d.id, d.data() as Map<String, dynamic>))
        .toList();

    final token = ++_runToken;

    // Try the trained models first; fall back to the on-device heuristic
    // baseline if the API is unreachable.
    List<AnalyzedClaim> result;
    bool usedModel;
    try {
      result = await MlApiService.analyze(claims);
      usedModel = true;
    } catch (_) {
      result = ClaimIntelligence.analyze(claims);
      usedModel = false;
    }

    if (!mounted || token != _runToken) return;
    setState(() {
      _analysis = result;
      _usingModel = usedModel;
      _engine = usedModel
          ? 'AI models · RandomForest + DBSCAN'
          : 'Heuristic baseline (API offline)';
      _loading = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg1,
      body: SafeArea(
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.accent))
            : _error != null
                ? _centerMsg('Error loading claims:\n$_error',
                    color: Colors.redAccent)
                : _buildContent(),
      ),
    );
  }

  Widget _buildContent() {
    final analyzed = _analysis;
    final criticalCount = analyzed
        .where((a) => a.priority.level == PriorityLevel.critical)
        .length;
    final flaggedCount = analyzed.where((a) => a.fraud.isFlagged).length;
    final openCount = analyzed
        .where((a) => a.claim.status != ClaimStatus.resolved)
        .length;

    final visible = _applyFilter(analyzed);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              _StatCard(
                  label: 'Total Issues',
                  value: '${analyzed.length}',
                  color: AppColors.accent),
              const SizedBox(width: 10),
              _StatCard(
                  label: 'Critical',
                  value: '$criticalCount',
                  color: const Color(0xFFFF4D4D)),
              const SizedBox(width: 10),
              _StatCard(
                  label: 'Flagged',
                  value: '$flaggedCount',
                  color: Colors.orangeAccent),
            ],
          ),
        ),
        _filterBar(openCount, criticalCount, flaggedCount),
        Expanded(
          child: visible.isEmpty
              ? _centerMsg('No issues in this view.')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: visible.length,
                  itemBuilder: (ctx, i) => AdminClaimCard(
                    analyzed: visible[i],
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            AdminClaimDetailScreen(analyzed: visible[i]),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  List<AnalyzedClaim> _applyFilter(List<AnalyzedClaim> all) {
    switch (_filter) {
      case _Filter.all:
        return all;
      case _Filter.critical:
        return all
            .where((a) => a.priority.level == PriorityLevel.critical)
            .toList();
      case _Filter.flagged:
        return all.where((a) => a.fraud.isFlagged).toList();
      case _Filter.open:
        return all
            .where((a) => a.claim.status != ClaimStatus.resolved)
            .toList();
    }
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      child: Row(
        children: [
          Image.asset('assets/logo.png', width: 42, height: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Admin Console',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    Icon(
                      _usingModel ? Icons.auto_awesome : Icons.functions,
                      size: 12,
                      color: _usingModel
                          ? AppColors.accentLight
                          : Colors.orangeAccent,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(_engine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.white.withOpacity(0.4),
                              fontSize: 11)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout, color: Colors.white70, size: 22),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(
                    context, '/login', (r) => false);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _filterBar(int open, int critical, int flagged) {
    Widget chip(String label, _Filter f) {
      final selected = _filter == f;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _filter = f),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.accent
                    : Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? AppColors.accent
                      : Colors.white.withOpacity(0.15),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            chip('All', _Filter.all),
            chip('Open ($open)', _Filter.open),
            chip('Critical ($critical)', _Filter.critical),
            chip('Flagged ($flagged)', _Filter.flagged),
          ],
        ),
      ),
    );
  }

  Widget _centerMsg(String msg, {Color color = Colors.white54}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(msg,
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontSize: 13)),
        ),
      );
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCard(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                style: TextStyle(
                    color: color, fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                    color: Colors.white.withOpacity(0.5), fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
