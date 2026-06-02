import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/claim_model.dart';
import '../theme/app_theme.dart';
import 'claim_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  final _layerLink = LayerLink();

  List<ClaimModel> _claims = [];
  String _userName = '';
  bool _loading = true;
  String? _error;
  StreamSubscription? _claimsSub;
  OverlayEntry? _overlayEntry;
  bool _notifOpen = false;

  @override
  void initState() {
    super.initState();
    if (_uid == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.pushReplacementNamed(context, '/login');
      });
      return;
    }
    _loadUserName();
    _claimsSub = FirebaseFirestore.instance
        .collection('claims')
        .where('citizenId', isEqualTo: _uid)
        .snapshots()
        .listen((snap) {
      if (!mounted) return;
      setState(() {
        _claims = snap.docs
            .map((d) => ClaimModel.fromMap(d.id, d.data() as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _loading = false;
      });
    }, onError: (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    });
  }

  Future<void> _loadUserName() async {
    final doc = await FirebaseFirestore.instance.collection('users').doc(_uid).get();
    if (!mounted) return;
    final full = (doc.data()?['fullName'] ?? '') as String;
    setState(() => _userName = full.split(' ').first);
  }

  @override
  void dispose() {
    _claimsSub?.cancel();
    _closeNotifications();
    super.dispose();
  }

  void _toggleNotifications() {
    _notifOpen ? _closeNotifications() : _openNotifications();
  }

  void _openNotifications() {
    final overlay = Overlay.of(context);
    _overlayEntry = OverlayEntry(
      builder: (_) => _NotificationOverlay(
        layerLink: _layerLink,
        claims: _claims,
        onClose: _closeNotifications,
      ),
    );
    overlay.insert(_overlayEntry!);
    setState(() => _notifOpen = true);
  }

  void _closeNotifications() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    if (mounted) setState(() => _notifOpen = false);
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    if (_uid == null) return const SizedBox.shrink();

    final resolved   = _claims.where((c) => c.status == ClaimStatus.resolved).length;
    final inProgress = _claims.where((c) => c.status == ClaimStatus.inProgress).length;
    final unread     = _claims.length;

    return Scaffold(
      backgroundColor: AppColors.bg1,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
              child: Row(
                children: [
                  // Logo
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {},
                      child: Image.asset('assets/logo.png', width: 48, height: 48),
                    ),
                  ),
                  const Spacer(),
                  // Notification bell
                  CompositedTransformTarget(
                    link: _layerLink,
                    child: _IconBadgeButton(
                      icon: _notifOpen
                          ? Icons.notifications
                          : Icons.notifications_none,
                      badgeCount: unread,
                      onTap: _toggleNotifications,
                    ),
                  ),
                  const SizedBox(width: 4),
                  // Profile
                  IconButton(
                    icon: const Icon(Icons.person_outline,
                        color: Colors.white, size: 24),
                    onPressed: () => Navigator.pushNamed(context, '/profile'),
                  ),
                ],
              ),
            ),

            // ── Greeting ────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _userName.isEmpty
                        ? _greeting
                        : '$_greeting, $_userName',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Here are your reported issues',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.45),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),

            // ── Stats ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Row(
                children: [
                  _StatCard(
                      label: 'Total',
                      value: '${_claims.length}',
                      color: AppColors.accent),
                  const SizedBox(width: 10),
                  _StatCard(
                      label: 'In Progress',
                      value: '$inProgress',
                      color: Colors.amber),
                  const SizedBox(width: 10),
                  _StatCard(
                      label: 'Resolved',
                      value: '$resolved',
                      color: Colors.green),
                ],
              ),
            ),

            // ── Section title ────────────────────────────────────
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 24, 22, 10),
              child: Text(
                'My Claims',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ),

            // ── Claims list ──────────────────────────────────────
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.accent))
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'Error loading claims:\n$_error',
                              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                  : _claims.isEmpty
                      ? _EmptyState()
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                          itemCount: _claims.length,
                          itemBuilder: (ctx, i) =>
                              _ClaimCard(claim: _claims[i]),
                        ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.pushNamed(context, '/report'),
        label: const Text('Create Claim',
            style: TextStyle(fontWeight: FontWeight.w600)),
        icon: const Icon(Icons.add_rounded),
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
    );
  }
}

// ── Notification overlay ─────────────────────────────────────────────────────

class _NotificationOverlay extends StatefulWidget {
  final LayerLink layerLink;
  final List<ClaimModel> claims;
  final VoidCallback onClose;

  const _NotificationOverlay({
    required this.layerLink,
    required this.claims,
    required this.onClose,
  });

  @override
  State<_NotificationOverlay> createState() => _NotificationOverlayState();
}

class _NotificationOverlayState extends State<_NotificationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220));
    _fade = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, -0.08), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<_NotifItem> get _items {
    if (widget.claims.isEmpty) return [];
    return widget.claims.take(10).map((c) {
      switch (c.status) {
        case ClaimStatus.resolved:
          return _NotifItem(
            icon: Icons.check_circle_outline,
            color: Colors.green,
            title: 'Claim resolved',
            body: c.title,
            time: c.createdAt,
          );
        case ClaimStatus.inProgress:
          return _NotifItem(
            icon: Icons.autorenew,
            color: Colors.amber,
            title: 'In progress',
            body: c.title,
            time: c.createdAt,
          );
        case ClaimStatus.assigned:
          return _NotifItem(
            icon: Icons.person_pin_outlined,
            color: Colors.orange,
            title: 'Claim assigned',
            body: c.title,
            time: c.createdAt,
          );
        default:
          return _NotifItem(
            icon: Icons.check_circle_outline,
            color: AppColors.accent,
            title: 'Claim submitted',
            body: c.title,
            time: c.createdAt,
          );
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Dismiss tap area
        Positioned.fill(
          child: GestureDetector(
            onTap: widget.onClose,
            behavior: HitTestBehavior.translucent,
            child: const SizedBox.expand(),
          ),
        ),
        // Panel anchored to the bell button
        CompositedTransformFollower(
          link: widget.layerLink,
          showWhenUnlinked: false,
          offset: const Offset(-220, 52),
          child: FadeTransition(
            opacity: _fade,
            child: SlideTransition(
              position: _slide,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: 300,
                  constraints: const BoxConstraints(maxHeight: 380),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1E3A),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withOpacity(0.1)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.4),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
                        child: Row(
                          children: [
                            const Text(
                              'Notifications',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Spacer(),
                            if (_items.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.accent.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '${_items.length}',
                                  style: const TextStyle(
                                      color: AppColors.accentLight,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Divider(
                          color: Colors.white.withOpacity(0.07), height: 1),

                      // Items
                      if (_items.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: Column(
                            children: [
                              Icon(Icons.notifications_none,
                                  color: Colors.white24, size: 40),
                              SizedBox(height: 10),
                              Text('No notifications yet',
                                  style: TextStyle(
                                      color: Colors.white38, fontSize: 13)),
                            ],
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: _items.length,
                            separatorBuilder: (_, __) => Divider(
                                color: Colors.white.withOpacity(0.05),
                                height: 1,
                                indent: 16,
                                endIndent: 16),
                            itemBuilder: (_, i) =>
                                _NotifTile(item: _items[i]),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NotifItem {
  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final DateTime time;
  _NotifItem(
      {required this.icon,
      required this.color,
      required this.title,
      required this.body,
      required this.time});
}

class _NotifTile extends StatelessWidget {
  final _NotifItem item;
  const _NotifTile({required this.item});

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inDays >= 1) return '${diff.inDays}d ago';
    if (diff.inHours >= 1) return '${diff.inHours}h ago';
    if (diff.inMinutes >= 1) return '${diff.inMinutes}m ago';
    return 'Just now';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: item.color.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(item.icon, color: item.color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(item.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.5), fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(_timeAgo(item.time),
              style: TextStyle(
                  color: Colors.white.withOpacity(0.3), fontSize: 10)),
        ],
      ),
    );
  }
}

// ── Bell icon with badge ──────────────────────────────────────────────────────

class _IconBadgeButton extends StatelessWidget {
  final IconData icon;
  final int badgeCount;
  final VoidCallback onTap;

  const _IconBadgeButton(
      {required this.icon, required this.badgeCount, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          if (badgeCount > 0)
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                width: 16,
                height: 16,
                decoration: const BoxDecoration(
                  color: Colors.redAccent,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    badgeCount > 9 ? '9+' : '$badgeCount',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Stat card ─────────────────────────────────────────────────────────────────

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
                    color: color,
                    fontSize: 24,
                    fontWeight: FontWeight.bold)),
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

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined,
              color: Colors.white.withOpacity(0.15), size: 72),
          const SizedBox(height: 16),
          Text('No claims yet',
              style: TextStyle(
                  color: Colors.white.withOpacity(0.4),
                  fontSize: 16,
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          Text('Tap "Create Claim" to report a hazard',
              style: TextStyle(
                  color: Colors.white.withOpacity(0.22), fontSize: 13)),
        ],
      ),
    );
  }
}

// ── Claim card ────────────────────────────────────────────────────────────────

class _ClaimCard extends StatelessWidget {
  final ClaimModel claim;
  const _ClaimCard({required this.claim});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(claim.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => ClaimDetailScreen(claim: claim)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // Icon
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.13),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child:
                      Icon(_issueIcon(claim.issueType), color: color, size: 22),
                ),
                const SizedBox(width: 14),
                // Text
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
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(_statusLabel(claim.status),
                                style: TextStyle(
                                    color: color,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(width: 8),
                          Text(_timeAgo(claim.createdAt),
                              style: TextStyle(
                                  color: Colors.white.withOpacity(0.3),
                                  fontSize: 11)),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right,
                    color: Colors.white.withOpacity(0.2), size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inDays >= 1) return '${diff.inDays}d ago';
    if (diff.inHours >= 1) return '${diff.inHours}h ago';
    return '${diff.inMinutes}m ago';
  }

  String _statusLabel(ClaimStatus s) {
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
