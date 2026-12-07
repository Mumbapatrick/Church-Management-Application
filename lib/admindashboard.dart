import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'widgets/animation.dart';
import 'package:wordprayer/adminmembershiprequest.dart';
import 'addmember.dart';
import 'eventcreation.dart';
import 'viewreports.dart';
import 'sendmessage.dart';
import 'adminprayerrequest.dart';
import 'adminmeetingschedule.dart';
import 'membersdirectory.dart';

// NEW: Communication Centre
import 'communication/communication_dashboard.dart';

// ============================================================
// COLORS
// ============================================================

const Color purple = Color(0xFF6A0DAD);
const Color purpleLight = Color(0xFF8B5CF6);
const Color purpleDark = Color(0xFF4C087A);
const Color gold = Color(0xFFFFD700);
const Color backgroundWhite = Color(0xFFF8F7FC);

// ============================================================
// ADMIN DASHBOARD
// ============================================================

class AdminDashboard extends StatefulWidget {
  final VoidCallback onBack;

  const AdminDashboard({
    super.key,
    required this.onBack,
  });

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final fb_auth.FirebaseAuth _auth = fb_auth.FirebaseAuth.instance;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _adminRoleSubscription;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _membersSubscription;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _eventsSubscription;

  int _totalMembers = 0;
  int _upcomingEvents = 0;

  bool _checkingAdmin = true;
  bool _isAdmin = false;
  bool _listenersStarted = false;
  bool _refreshing = false;
  bool _loading = true;
  bool _leavingUnauthorizedDashboard = false;

  String? _firestoreError;

  @override
  void initState() {
    super.initState();
    _verifyAdminAccess();
  }

  @override
  void dispose() {
    _adminRoleSubscription?.cancel();
    _membersSubscription?.cancel();
    _eventsSubscription?.cancel();
    super.dispose();
  }

  // ============================================================
  // SHARED SMOOTH NAVIGATION
  // ============================================================

  void _openPage(BuildContext context, Widget page) {
    if (!_isAdmin || !mounted) return;

    Navigator.push(
      context,
      SmoothPageRoute(page: page),
    );
  }

  // ============================================================
  // ADMIN AUTHORIZATION
  // ============================================================

  Future<void> _verifyAdminAccess() async {
    final currentUser = _auth.currentUser;

    if (currentUser == null) {
      _denyAdminAccess();
      return;
    }

    try {
      final userRef = _firestore.collection('users').doc(currentUser.uid);

      // Initial verification must come from the server.
      final initialDoc = await userRef.get(
        const GetOptions(source: Source.server),
      );

      if (!mounted || _leavingUnauthorizedDashboard) return;

      final initialRole = initialDoc.data()?['role']
          ?.toString()
          .trim()
          .toLowerCase();

      if (!initialDoc.exists || initialRole != 'admin') {
        _denyAdminAccess();
        return;
      }

      // Continue monitoring role changes.
      _adminRoleSubscription = userRef
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snapshot) {
          if (!mounted || _leavingUnauthorizedDashboard) return;

          // Ignore cached snapshots.
          if (snapshot.metadata.isFromCache) return;

          final currentRole = snapshot.data()?['role']
              ?.toString()
              .trim()
              .toLowerCase();

          if (!snapshot.exists || currentRole != 'admin') {
            _denyAdminAccess();
            return;
          }

          if (!_isAdmin) {
            setState(() {
              _isAdmin = true;
              _checkingAdmin = false;
            });

            _startFirestoreListeners();
          }
        },
        onError: (error) {
          debugPrint('Admin role listener error: $error');
          _denyAdminAccess();
        },
      );
    } on FirebaseException catch (e) {
      debugPrint(
        'Admin verification failed: ${e.code} - ${e.message}',
      );

      if (mounted) {
        _denyAdminAccess();
      }
    } catch (e) {
      debugPrint('Admin verification error: $e');

      if (mounted) {
        _denyAdminAccess();
      }
    }
  }

  // ============================================================
  // DENY ADMIN ACCESS
  // ============================================================

  void _denyAdminAccess() {
    if (!mounted || _leavingUnauthorizedDashboard) return;

    _leavingUnauthorizedDashboard = true;
    _isAdmin = false;
    _checkingAdmin = false;
    _listenersStarted = false;

    _adminRoleSubscription?.cancel();
    _adminRoleSubscription = null;

    _membersSubscription?.cancel();
    _eventsSubscription?.cancel();

    _membersSubscription = null;
    _eventsSubscription = null;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onBack();
      }
    });
  }

  // ============================================================
  // PARSE EVENT DATE + TIME
  // ============================================================

  DateTime? _parseEventDateTime(Map<String, dynamic> data) {
    final dynamic rawDate = data['date'];

    if (rawDate is Timestamp) {
      return rawDate.toDate();
    }

    if (rawDate is DateTime) {
      return rawDate;
    }

    final String? fromDate = data['fromDate']?.toString().trim();
    final String? fromTime = data['fromTime']?.toString().trim();

    if (fromDate == null || fromDate.isEmpty) {
      return null;
    }

    DateTime? date;

    try {
      date = DateTime.parse(fromDate);
    } catch (_) {
      return null;
    }

    if (fromTime == null || fromTime.isEmpty) {
      return DateTime(date.year, date.month, date.day);
    }

    final timeRegex = RegExp(
      r'^(\d{1,2}):(\d{2})\s*(AM|PM)$',
      caseSensitive: false,
    );

    final match = timeRegex.firstMatch(fromTime);

    if (match == null) {
      final parts = fromTime.split(':');

      if (parts.length >= 2) {
        final hour = int.tryParse(parts[0]);

        final minute = int.tryParse(
          parts[1].replaceAll(RegExp(r'[^0-9]'), ''),
        );

        if (hour != null &&
            minute != null &&
            hour >= 0 &&
            hour <= 23 &&
            minute >= 0 &&
            minute <= 59) {
          return DateTime(
            date.year,
            date.month,
            date.day,
            hour,
            minute,
          );
        }
      }

      return DateTime(date.year, date.month, date.day);
    }

    int hour = int.parse(match.group(1)!);
    final int minute = int.parse(match.group(2)!);
    final String period = match.group(3)!.toUpperCase();

    if (hour < 1 || hour > 12 || minute > 59) {
      return null;
    }

    if (period == 'PM' && hour != 12) {
      hour += 12;
    }

    if (period == 'AM' && hour == 12) {
      hour = 0;
    }

    return DateTime(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );
  }

  // ============================================================
  // COUNT UPCOMING EVENTS
  // ============================================================

  int _countUpcomingEvents(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
      ) {
    final now = DateTime.now();
    int upcoming = 0;

    for (final doc in documents) {
      final data = doc.data();
      final eventDate = _parseEventDateTime(data);

      if (eventDate == null) {
        debugPrint(
          'Event ${doc.id} has no valid date/time. Data: $data',
        );
        continue;
      }

      if (eventDate.isAfter(now)) {
        upcoming++;
      }
    }

    return upcoming;
  }

  // ============================================================
  // FIRESTORE LISTENERS
  // ============================================================

  void _startFirestoreListeners() {
    if (!_isAdmin || _listenersStarted) return;

    _listenersStarted = true;
    _firestoreError = null;

    _membersSubscription = _firestore
        .collection('members')
        .snapshots()
        .listen(
          (snapshot) {
        if (!mounted || !_isAdmin) return;

        setState(() {
          _totalMembers = snapshot.docs.length;
          _loading = false;
        });
      },
      onError: (error) {
        debugPrint('Members Firestore Error: $error');

        if (!mounted) return;

        setState(() {
          _firestoreError = 'Unable to retrieve members data.';
          _loading = false;
        });
      },
    );

    _eventsSubscription = _firestore
        .collection('events')
        .snapshots()
        .listen(
          (snapshot) {
        if (!mounted || !_isAdmin) return;

        final upcoming = _countUpcomingEvents(snapshot.docs);

        setState(() {
          _upcomingEvents = upcoming;
          _loading = false;
        });

        debugPrint('Total events: ${snapshot.docs.length}');
        debugPrint('Upcoming events: $upcoming');
      },
      onError: (error) {
        debugPrint('Events Firestore Error: $error');

        if (!mounted) return;

        setState(() {
          _firestoreError = 'Unable to retrieve events data.';
          _loading = false;
        });
      },
    );
  }

  // ============================================================
  // MANUAL REFRESH
  // ============================================================

  Future<void> _refreshDashboard() async {
    if (_refreshing || !_isAdmin) return;

    setState(() {
      _refreshing = true;
    });

    try {
      final membersSnap = await _firestore
          .collection('members')
          .get(const GetOptions(source: Source.server));

      final eventsSnap = await _firestore
          .collection('events')
          .get(const GetOptions(source: Source.server));

      if (!mounted || !_isAdmin) return;

      final upcoming = _countUpcomingEvents(eventsSnap.docs);

      setState(() {
        _totalMembers = membersSnap.docs.length;
        _upcomingEvents = upcoming;
        _firestoreError = null;
        _loading = false;
      });
    } on FirebaseException catch (e) {
      debugPrint(
        'Dashboard refresh Firestore Error: ${e.code} - ${e.message}',
      );

      if (!mounted) return;

      setState(() {
        _firestoreError = 'Firestore error: ${e.message}';
      });
    } catch (e) {
      debugPrint('Dashboard refresh error: $e');

      if (!mounted) return;

      setState(() {
        _firestoreError = 'Unable to refresh dashboard.';
      });
    } finally {
      if (mounted && _isAdmin) {
        setState(() {
          _refreshing = false;
        });
      }
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    if (_checkingAdmin || !_isAdmin) {
      return const SizedBox.shrink();
    }

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF4C087A),
              Color(0xFF6A0DAD),
              Color(0xFF8B5CF6),
              Color(0xFFFFD700),
            ],
            stops: [0.0, 0.35, 0.70, 1.0],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refreshDashboard,
                  color: purple,
                  backgroundColor: Colors.white,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 1250,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            20,
                            24,
                            20,
                            40,
                          ),
                          child: Column(
                            children: [
                              if (_firestoreError != null)
                                _buildFirestoreError(),
                              if (_firestoreError != null)
                                const SizedBox(height: 18),
                              _buildMetricsGrid(),
                              const SizedBox(height: 24),
                              _buildAnalyticsSection(),
                              const SizedBox(height: 24),
                              _buildQuickActions(),
                              if (_loading) ...[
                                const SizedBox(height: 16),
                                const LinearProgressIndicator(
                                  color: gold,
                                  backgroundColor: Colors.white24,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // TOP BAR
  // ============================================================

  Widget _buildTopBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1250),
          child: Row(
            children: [
              _buildTopBarButton(
                icon: Icons.arrow_back_rounded,
                onTap: () {
                  if (_isAdmin) {
                    widget.onBack();
                  }
                },
              ),
              const SizedBox(width: 12),
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [purple, purpleLight],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: purple.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.admin_panel_settings_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Admin Dashboard',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF202124),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Church Management',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF777777),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              _buildRefreshButton(),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // REFRESH BUTTON
  // ============================================================

  Widget _buildRefreshButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _refreshing ? null : _refreshDashboard,
        borderRadius: BorderRadius.circular(13),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: _refreshing
                ? const Color(0xFFF0E8F8)
                : const Color(0xFFF4ECFA),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: purple.withValues(alpha: 0.08),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_refreshing)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: purple,
                  ),
                )
              else
                const Icon(
                  Icons.refresh_rounded,
                  color: purple,
                  size: 21,
                ),
              if (_refreshing) ...[
                const SizedBox(width: 8),
                const Text(
                  'Refreshing...',
                  style: TextStyle(
                    color: purple,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // TOP BAR BUTTON
  // ============================================================

  Widget _buildTopBarButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: const Color(0xFFF4ECFA),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: purple.withValues(alpha: 0.08),
            ),
          ),
          child: Icon(
            icon,
            color: purple,
            size: 21,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // FIRESTORE ERROR
  // ============================================================

  Widget _buildFirestoreError() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFFECACA),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFFFE4E4),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.error_outline_rounded,
              color: Color(0xFFDC2626),
              size: 21,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              _firestoreError!,
              style: const TextStyle(
                color: Color(0xFFB91C1C),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // RESPONSIVE COLUMNS
  // ============================================================

  int _getCrossAxisCount(double width) {
    if (width >= 900) return 3;
    return 2;
  }

  // ============================================================
  // METRICS GRID
  // ============================================================

  Widget _buildMetricsGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _getCrossAxisCount(constraints.maxWidth);

        final cards = [
          _buildMetricCard(
            title: 'Total Members',
            value: _totalMembers.toString(),
            icon: Icons.people_alt_rounded,
            colors: const [purple, purpleLight],
          ),
          _buildMetricCard(
            title: 'Upcoming Events',
            value: _upcomingEvents.toString(),
            icon: Icons.event_available_rounded,
            colors: const [
              Color(0xFFEA580C),
              Color(0xFFFB923C),
            ],
          ),
        ];

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: columns == 2 ? 1.28 : 1.45,
          ),
          itemBuilder: (context, index) => cards[index],
        );
      },
    );
  }

  // ============================================================
  // METRIC CARD
  // ============================================================

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required List<Color> colors,
  }) {
    return _AnimatedCard(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.20),
          ),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.28),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.18),
                ),
              ),
              child: Icon(
                icon,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(height: 11),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ANALYTICS
  // ============================================================

  Widget _buildAnalyticsSection() {
    return _buildChartCard(
      title: 'Monthly Attendance',
      icon: Icons.people_alt_rounded,
      colors: const [purple, purpleLight],
    );
  }

  // ============================================================
  // CHART CARD
  // ============================================================

  Widget _buildChartCard({
    required String title,
    required IconData icon,
    required List<Color> colors,
  }) {
    return Container(
      width: double.infinity,
      height: 245,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      padding: const EdgeInsets.all(19),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: colors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF202124),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.first.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Coming Soon',
                  style: TextStyle(
                    color: colors.first,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: backgroundWhite,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.analytics_outlined,
                      size: 42,
                      color: colors.first.withValues(alpha: 0.25),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Monthly data will appear here',
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // QUICK ACTIONS
  // ============================================================

  Widget _buildQuickActions() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [purple, purpleLight],
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.apps_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quick Actions',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF202124),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Access church management functions',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF777777),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = _getCrossAxisCount(
                constraints.maxWidth,
              );

              final actions = [
                // MEMBERS DIRECTORY
                _buildActionButton(
                  context,
                  Icons.people_alt_rounded,
                  'Members Directory',
                  const [purple, purpleLight],
                      () {
                    _openPage(
                      context,
                      MemberDirectory(
                        onBack: () => Navigator.pop(context),
                        onSelectMember: (member) {
                          debugPrint('Selected: ${member.name}');
                        },
                      ),
                    );
                  },
                ),

                // ADD MEMBER
                _buildActionButton(
                  context,
                  Icons.person_add_alt_1_rounded,
                  'Add Member',
                  const [
                    Color(0xFF7C3AED),
                    Color(0xFFA78BFA),
                  ],
                      () {
                    _openPage(
                      context,
                      AddMemberScreen(
                        mode: MemberFormMode.add,
                        onBack: () => Navigator.pop(context),
                        onSave: (member) async {
                          if (!_isAdmin) return;

                          await _firestore
                              .collection('members')
                              .add(member.toMap());
                        },
                      ),
                    );
                  },
                ),

                // MEMBERSHIP REQUESTS
                _buildActionButton(
                  context,
                  Icons.assignment_rounded,
                  'Membership Requests',
                  const [
                    Color(0xFFDC2626),
                    Color(0xFFF87171),
                  ],
                      () {
                    _openPage(
                      context,
                      AdminMembershipRequests(
                        onBack: () => Navigator.pop(context),
                      ),
                    );
                  },
                ),

                // CREATE EVENT
                _buildActionButton(
                  context,
                  Icons.event_rounded,
                  'Create Event',
                  const [
                    Color(0xFF2563EB),
                    Color(0xFF60A5FA),
                  ],
                      () {
                    _openPage(
                      context,
                      CreateEventScreen(
                        onBack: () => Navigator.pop(context),
                      ),
                    );
                  },
                ),

                // VIEW REPORTS
                _buildActionButton(
                  context,
                  Icons.bar_chart_rounded,
                  'View Reports',
                  const [
                    Color(0xFF059669),
                    Color(0xFF34D399),
                  ],
                      () {
                    _openPage(
                      context,
                      ViewReportsScreen(
                        onBack: () => Navigator.pop(context),
                      ),
                    );
                  },
                ),

                // SEND MESSAGE
                _buildActionButton(
                  context,
                  Icons.message_rounded,
                  'Send Message',
                  const [
                    Color(0xFFEA580C),
                    Color(0xFFFB923C),
                  ],
                      () {
                    _openPage(
                      context,
                      SendMessageScreen(
                        onBack: () => Navigator.pop(context),
                      ),
                    );
                  },
                ),

                // COMMUNICATION CENTRE - NEW
                _buildActionButton(
                  context,
                  Icons.campaign_rounded,
                  'Communication Centre',
                  const [
                    Color(0xFF0F766E),
                    Color(0xFF2DD4BF),
                  ],
                      () {
                    _openPage(
                      context,
                      const CommunicationDashboard(),
                    );
                  },
                ),

                // PRAYER REQUESTS
                _buildActionButton(
                  context,
                  Icons.volunteer_activism_rounded,
                  'Prayer Requests',
                  const [
                    Color(0xFF0F766E),
                    Color(0xFF2DD4BF),
                  ],
                      () {
                    _openPage(
                      context,
                      AdminPrayerRequests(),
                    );
                  },
                ),

                // MEETING SCHEDULES
                _buildActionButton(
                  context,
                  Icons.schedule_rounded,
                  'Meeting Schedules',
                  const [
                    Color(0xFF4338CA),
                    Color(0xFF818CF8),
                  ],
                      () {
                    _openPage(
                      context,
                      const AdminMeetingSchedule(),
                    );
                  },
                ),
              ];

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: actions.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: columns == 2 ? 1.20 : 1.35,
                ),
                itemBuilder: (context, index) => actions[index],
              );
            },
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ACTION BUTTON
  // ============================================================

  Widget _buildActionButton(
      BuildContext context,
      IconData icon,
      String label,
      List<Color> colors,
      VoidCallback onPressed,
      ) {
    return _AnimatedCard(
      onTap: onPressed,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
          ),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.22),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 49,
              height: 49,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.17),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Icon(
                icon,
                color: Colors.white,
                size: 25,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// ANIMATED CARD
// ============================================================

class _AnimatedCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _AnimatedCard({
    required this.child,
    this.onTap,
  });

  @override
  State<_AnimatedCard> createState() => _AnimatedCardState();
}

class _AnimatedCardState extends State<_AnimatedCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) {
        if (widget.onTap != null) {
          setState(() => _pressed = true);
        }
      },
      onExit: (_) {
        if (widget.onTap != null) {
          setState(() => _pressed = false);
        }
      },
      child: GestureDetector(
        onTapDown: (_) {
          if (widget.onTap != null) {
            setState(() => _pressed = true);
          }
        },
        onTapUp: (_) {
          if (widget.onTap != null) {
            setState(() => _pressed = false);
          }
        },
        onTapCancel: () {
          if (widget.onTap != null) {
            setState(() => _pressed = false);
          }
        },
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: widget.child,
        ),
      ),
    );
  }
}