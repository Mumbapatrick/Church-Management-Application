import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';

// ============================================================
// COMMUNICATION CENTRE COLORS
// ============================================================

const Color commPurple = Color(0xFF6A0DAD);
const Color commPurpleDark = Color(0xFF4C087A);
const Color commPurpleLight = Color(0xFF8B5CF6);

const Color commGold = Color(0xFFFFD700);
const Color commBackground = Color(0xFFF7F5FB);

const Color commTextDark = Color(0xFF1E293B);
const Color commTextGrey = Color(0xFF64748B);

const Color commGreen = Color(0xFF16A34A);
const Color commOrange = Color(0xFFF59E0B);
const Color commRed = Color(0xFFDC2626);

// ============================================================
// COMMUNICATION DASHBOARD
// ============================================================

class CommunicationDashboard extends StatefulWidget {
  const CommunicationDashboard({super.key});

  @override
  State<CommunicationDashboard> createState() =>
      _CommunicationDashboardState();
}

class _CommunicationDashboardState extends State<CommunicationDashboard> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Campaign collection used by the Communication Centre.
  CollectionReference<Map<String, dynamic>> get _campaigns =>
      _firestore.collection('communication_campaigns');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: commBackground,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1250),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildWelcomeSection(),
                        const SizedBox(height: 24),
                        _buildStatistics(),
                        const SizedBox(height: 28),
                        _buildSectionTitle(
                          'Communication Channels',
                          'Choose how to reach your congregation.',
                        ),
                        const SizedBox(height: 15),
                        _buildChannelCards(),
                        const SizedBox(height: 28),
                        _buildSectionTitle(
                          'Quick Actions',
                          'Manage your church communications.',
                        ),
                        const SizedBox(height: 15),
                        _buildQuickActions(),
                        const SizedBox(height: 28),
                        _buildRecentCampaigns(),
                        const SizedBox(height: 25),
                        _buildInformationCard(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 15,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Material(
            color: commPurple.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(13),
            child: InkWell(
              borderRadius: BorderRadius.circular(13),
              onTap: () => Navigator.pop(context),
              child: const SizedBox(
                width: 43,
                height: 43,
                child: Icon(
                  Icons.arrow_back_rounded,
                  color: commPurple,
                ),
              ),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Communication Centre',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: commTextDark,
                  ),
                ),
                Text(
                  'Church messaging and notifications',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: commTextGrey,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: commGreen.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.circle,
                  color: commGreen,
                  size: 8,
                ),
                const SizedBox(width: 6),
                Text(
                  'Admin',
                  style: GoogleFonts.plusJakartaSans(
                    color: commGreen,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // WELCOME SECTION
  // ============================================================

  Widget _buildWelcomeSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            commPurpleDark,
            commPurple,
            commPurpleLight,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: commPurple.withValues(alpha: 0.20),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.campaign_rounded,
              color: commGold,
              size: 28,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Stay Connected With Your Congregation',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            'Send important announcements, church updates, '
                'event reminders and notifications through SMS and email.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              height: 1.6,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: () => _openComposer(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: commGold,
                foregroundColor: commPurpleDark,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              icon: const Icon(Icons.add_rounded),
              label: Text(
                'Create Campaign',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STATISTICS
  // ============================================================

  Widget _buildStatistics() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _campaigns.snapshots(),
      builder: (context, snapshot) {
        final documents = snapshot.data?.docs ?? [];

        int total = documents.length;
        int completed = 0;
        int failed = 0;
        int pending = 0;

        for (final document in documents) {
          final status = (document.data()['status'] ?? '')
              .toString()
              .toLowerCase();

          if (status == 'completed' || status == 'sent') {
            completed++;
          } else if (status == 'failed') {
            failed++;
          } else if (status == 'pending' ||
              status == 'scheduled' ||
              status == 'processing') {
            pending++;
          }
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 700 ? 4 : 2;

            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.55,
              children: [
                _StatCard(
                  title: 'Campaigns',
                  value: total.toString(),
                  icon: Icons.campaign_rounded,
                  color: commPurple,
                ),
                _StatCard(
                  title: 'Completed',
                  value: completed.toString(),
                  icon: Icons.check_circle_rounded,
                  color: commGreen,
                ),
                _StatCard(
                  title: 'Pending',
                  value: pending.toString(),
                  icon: Icons.schedule_rounded,
                  color: commOrange,
                ),
                _StatCard(
                  title: 'Failed',
                  value: failed.toString(),
                  icon: Icons.error_outline_rounded,
                  color: commRed,
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  Widget _buildSectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: commTextDark,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            color: commTextGrey,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // CHANNEL CARDS
  // ============================================================

  Widget _buildChannelCards() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 650;

        final cards = [
          _ChannelCard(
            title: 'Bulk SMS',
            subtitle: "Reach members directly on their phones.",
            provider: "Powered by Africa's Talking",
            icon: Icons.sms_rounded,
            color: const Color(0xFF0D9488),
            onTap: () => _openComposer(
              context,
              initialChannel: 'sms',
            ),
          ),
          _ChannelCard(
            title: 'Bulk Email',
            subtitle: 'Send newsletters and church announcements.',
            provider: 'Powered by Resend',
            icon: Icons.email_rounded,
            color: const Color(0xFF2563EB),
            onTap: () => _openComposer(
              context,
              initialChannel: 'email',
            ),
          ),
          _ChannelCard(
            title: 'SMS + Email',
            subtitle: 'Reach members through both channels.',
            provider: 'Combined communication',
            icon: Icons.mark_email_read_rounded,
            color: commPurple,
            onTap: () => _openComposer(
              context,
              initialChannel: 'both',
            ),
          ),
        ];

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: cards
                .map(
                  (card) => Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: card,
                ),
              ),
            )
                .toList(),
          );
        }

        return Column(
          children: cards
              .map(
                (card) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: card,
            ),
          )
              .toList(),
        );
      },
    );
  }

  // ============================================================
  // QUICK ACTIONS
  // ============================================================

  Widget _buildQuickActions() {
    final actions = [
      _QuickAction(
        title: 'New Campaign',
        subtitle: 'Compose a message',
        icon: Icons.add_circle_outline_rounded,
        onTap: () => _openComposer(context),
      ),
      _QuickAction(
        title: 'Campaign History',
        subtitle: 'Review past campaigns',
        icon: Icons.history_rounded,
        onTap: () => _showCampaignHistory(context),
      ),
      _QuickAction(
        title: 'Delivery Reports',
        subtitle: 'Track message delivery',
        icon: Icons.analytics_outlined,
        onTap: () => _showDeliveryReports(context),
      ),
      _QuickAction(
        title: 'Templates',
        subtitle: 'Reusable message formats',
        icon: Icons.article_outlined,
        onTap: () => _showComingSoon(
          context,
          'Message Templates',
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 650 ? 4 : 2;

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.25,
          children: actions,
        );
      },
    );
  }

  // ============================================================
  // RECENT CAMPAIGNS
  // ============================================================

  Widget _buildRecentCampaigns() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildSectionTitle(
                'Recent Campaigns',
                'Your latest communication activities.',
              ),
            ),
            TextButton(
              onPressed: () => _showCampaignHistory(context),
              child: Text(
                'View all',
                style: GoogleFonts.plusJakartaSans(
                  color: commPurple,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _campaigns
              .orderBy('createdAt', descending: true)
              .limit(5)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _emptyCampaigns(
                'Unable to load campaigns. Check your connection '
                    'and Firestore permissions.',
                icon: Icons.cloud_off_rounded,
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(25),
                  child: CircularProgressIndicator(
                    color: commPurple,
                  ),
                ),
              );
            }

            final documents = snapshot.data?.docs ?? [];

            if (documents.isEmpty) {
              return _emptyCampaigns(
                'No campaigns yet. Create your first campaign '
                    'to get started.',
                icon: Icons.mark_email_unread_outlined,
              );
            }

            return Column(
              children: documents.map((document) {
                final data = document.data();

                return _CampaignTile(
                  title: (data['title'] ?? 'Untitled campaign').toString(),
                  channel: (data['channel'] ?? 'Not specified').toString(),
                  status: (data['status'] ?? 'draft').toString(),
                  date: _formatDate(data['createdAt']),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _emptyCampaigns(
      String message, {
        required IconData icon,
      }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEAE5F1)),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: 35,
            color: commPurpleLight,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              color: commTextGrey,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // INFORMATION CARD
  // ============================================================

  Widget _buildInformationCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF9E6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: commGold.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.security_rounded,
            color: Color(0xFFB7791F),
            size: 25,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Secure Communication',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: commTextDark,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'SMS and email services should be processed '
                      'through secure Firebase Cloud Functions. '
                      'Provider API keys must never be stored in the '
                      'Flutter application.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    height: 1.6,
                    color: commTextGrey,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // NAVIGATION
  // ============================================================

  void _openComposer(
      BuildContext context, {
        String initialChannel = 'sms',
      }) {
    Navigator.push(
      context,
      _smoothRoute(
        CommunicationComposerScreen(
          initialChannel: initialChannel,
        ),
      ),
    );
  }

  void _showCampaignHistory(BuildContext context) {
    Navigator.push(
      context,
      _smoothRoute(
        const CampaignHistoryScreen(),
      ),
    );
  }

  void _showDeliveryReports(BuildContext context) {
    Navigator.push(
      context,
      _smoothRoute(
        const DeliveryReportsScreen(),
      ),
    );
  }

  void _showComingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$feature is being prepared.'),
        backgroundColor: commPurple,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Route _smoothRoute(Widget page) {
    return PageRouteBuilder(
      pageBuilder: (_, animation, secondaryAnimation) => page,
      transitionDuration: const Duration(milliseconds: 450),
      reverseTransitionDuration: const Duration(milliseconds: 350),
      transitionsBuilder: (_, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );

        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.05, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  // ============================================================
  // DATE FORMAT
  // ============================================================

  String _formatDate(dynamic value) {
    DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value;
    }

    if (date == null) return 'Date unavailable';

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }
}

// ============================================================
// STATISTICS CARD
// ============================================================

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: const Color(0xFFEAE5F1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 23,
              fontWeight: FontWeight.w900,
              color: commTextDark,
            ),
          ),
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              color: commTextGrey,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// CHANNEL CARD
// ============================================================

class _ChannelCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String provider;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ChannelCard({
    required this.title,
    required this.subtitle,
    required this.provider,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(
              color: const Color(0xFFEAE5F1),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 23,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: commTextDark,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  height: 1.5,
                  color: commTextGrey,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                provider,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// QUICK ACTION CARD
// ============================================================

class _QuickAction extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _QuickAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: const Color(0xFFEAE5F1),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 27,
                color: commPurple,
              ),
              const SizedBox(height: 9),
              Text(
                title,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: commTextDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  color: commTextGrey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// CAMPAIGN TILE
// ============================================================

class _CampaignTile extends StatelessWidget {
  final String title;
  final String channel;
  final String status;
  final String date;

  const _CampaignTile({
    required this.title,
    required this.channel,
    required this.status,
    required this.date,
  });

  Color get statusColor {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'sent':
        return commGreen;
      case 'failed':
        return commRed;
      case 'scheduled':
      case 'pending':
      case 'processing':
        return commOrange;
      default:
        return commPurple;
    }
  }

  IconData get channelIcon {
    switch (channel.toLowerCase()) {
      case 'sms':
        return Icons.sms_rounded;
      case 'email':
        return Icons.email_rounded;
      case 'both':
        return Icons.mark_email_read_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFEAE5F1),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: commPurple.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              channelIcon,
              color: commPurple,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: commTextDark,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$channel • $date',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    color: commTextGrey,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 9,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              status.toUpperCase(),
              style: GoogleFonts.plusJakartaSans(
                color: statusColor,
                fontSize: 9,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// CAMPAIGN COMPOSER - INITIAL UI
// ============================================================

class CommunicationComposerScreen extends StatefulWidget {
  final String initialChannel;

  const CommunicationComposerScreen({
    super.key,
    this.initialChannel = 'sms',
  });

  @override
  State<CommunicationComposerScreen> createState() =>
      _CommunicationComposerScreenState();
}

class _CommunicationComposerScreenState
    extends State<CommunicationComposerScreen> {
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();

  String _channel = 'sms';
  String _audience = 'all_members';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _channel = widget.initialChannel;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _saveDraft() async {
    if (_titleController.text.trim().isEmpty ||
        _messageController.text.trim().isEmpty) {
      _showMessage('Please enter a campaign title and message.');
      return;
    }

    setState(() => _saving = true);

    try {
      await FirebaseFirestore.instance
          .collection('communication_campaigns')
          .add({
        'title': _titleController.text.trim(),
        'message': _messageController.text.trim(),
        'channel': _channel,
        'audience': _audience,
        'status': 'draft',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      _showMessage('Campaign draft saved successfully.');
      Navigator.pop(context);
    } catch (e) {
      _showMessage('Could not save draft: $e');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: commPurple,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: commBackground,
      appBar: AppBar(
        title: Text(
          'Create Campaign',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
          ),
        ),
        backgroundColor: commPurple,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _composerHeading(),
              const SizedBox(height: 20),
              _fieldLabel('Campaign Title'),
              TextField(
                controller: _titleController,
                decoration: _inputDecoration(
                  'e.g. Sunday Service Announcement',
                  Icons.title_rounded,
                ),
              ),
              const SizedBox(height: 20),
              _fieldLabel('Communication Channel'),
              _selectionCard(
                child: Column(
                  children: [
                    _radioOption(
                      'sms',
                      'SMS',
                      'Send text messages',
                      Icons.sms_rounded,
                    ),
                    _radioOption(
                      'email',
                      'Email',
                      'Send email notifications',
                      Icons.email_rounded,
                    ),
                    _radioOption(
                      'both',
                      'SMS + Email',
                      'Use both communication channels',
                      Icons.mark_email_read_rounded,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _fieldLabel('Select Recipients'),
              DropdownButtonFormField<String>(
                value: _audience,
                decoration: _inputDecoration(
                  'Select audience',
                  Icons.groups_rounded,
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'all_members',
                    child: Text('All Church Members'),
                  ),
                  DropdownMenuItem(
                    value: 'app_users',
                    child: Text('Registered App Users'),
                  ),
                  DropdownMenuItem(
                    value: 'both',
                    child: Text('Members and App Users'),
                  ),
                  DropdownMenuItem(
                    value: 'department',
                    child: Text('Specific Department'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _audience = value);
                  }
                },
              ),
              const SizedBox(height: 20),
              _fieldLabel('Message Content'),
              TextField(
                controller: _messageController,
                maxLines: 7,
                maxLength: _channel == 'sms' ? 1000 : null,
                decoration: _inputDecoration(
                  'Write your church announcement here...',
                  Icons.edit_note_rounded,
                ).copyWith(
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF9E6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFB7791F),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'This version saves campaigns as drafts. '
                            'Recipient selection, preview, scheduling '
                            'and actual message delivery will be connected '
                            'to the secure Firebase Functions workflow.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          height: 1.5,
                          color: commTextGrey,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _saveDraft,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: commPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _saving
                      ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    _saving ? 'Saving...' : 'Save Campaign Draft',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w800,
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

  Widget _composerHeading() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [commPurpleDark, commPurpleLight],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        'Prepare your message and choose the congregation '
            'you want to reach.',
        style: GoogleFonts.plusJakartaSans(
          color: Colors.white,
          fontSize: 14,
          height: 1.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _fieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: commTextDark,
        ),
      ),
    );
  }

  Widget _selectionCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: const Color(0xFFEAE5F1),
        ),
      ),
      child: child,
    );
  }

  Widget _radioOption(
      String value,
      String title,
      String subtitle,
      IconData icon,
      ) {
    final selected = _channel == value;

    return ListTile(
      onTap: () => setState(() => _channel = value),
      leading: Icon(
        icon,
        color: selected ? commPurple : commTextGrey,
      ),
      title: Text(
        title,
        style: GoogleFonts.plusJakartaSans(
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          color: commTextGrey,
        ),
      ),
      trailing: Radio<String>(
        value: value,
        groupValue: _channel,
        activeColor: commPurple,
        onChanged: (value) {
          if (value != null) {
            setState(() => _channel = value);
          }
        },
      ),
    );
  }

  InputDecoration _inputDecoration(
      String hint,
      IconData icon,
      ) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, color: commPurple),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.all(16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFEAE5F1),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFEAE5F1),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: commPurple,
          width: 1.5,
        ),
      ),
    );
  }
}

// ============================================================
// CAMPAIGN HISTORY
// ============================================================

class CampaignHistoryScreen extends StatelessWidget {
  const CampaignHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: commBackground,
      appBar: AppBar(
        title: const Text('Campaign History'),
        backgroundColor: commPurple,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('communication_campaigns')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Unable to load campaign history.'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: commPurple),
            );
          }

          final documents = snapshot.data?.docs ?? [];

          if (documents.isEmpty) {
            return const Center(
              child: Text('No campaigns have been created yet.'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: documents.length,
            itemBuilder: (context, index) {
              final data = documents[index].data();

              return _CampaignTile(
                title: (data['title'] ?? 'Untitled campaign').toString(),
                channel: (data['channel'] ?? 'Not specified').toString(),
                status: (data['status'] ?? 'draft').toString(),
                date: _historyDate(data['createdAt']),
              );
            },
          );
        },
      ),
    );
  }

  String _historyDate(dynamic value) {
    if (value is Timestamp) {
      final date = value.toDate();
      return '${date.day}/${date.month}/${date.year}';
    }
    return 'Date unavailable';
  }
}

// ============================================================
// DELIVERY REPORTS
// ============================================================

class DeliveryReportsScreen extends StatelessWidget {
  const DeliveryReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: commBackground,
      appBar: AppBar(
        title: const Text('Delivery Reports'),
        backgroundColor: commPurple,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('communication_campaigns')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Unable to load delivery reports.'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: commPurple),
            );
          }

          final documents = snapshot.data?.docs ?? [];

          if (documents.isEmpty) {
            return const Center(
              child: Text('No delivery records available yet.'),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Campaign delivery overview',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: commTextDark,
                ),
              ),
              const SizedBox(height: 15),
              ...documents.map((document) {
                final data = document.data();

                return _CampaignTile(
                  title: (data['title'] ?? 'Untitled campaign').toString(),
                  channel: (data['channel'] ?? 'Not specified').toString(),
                  status: (data['status'] ?? 'draft').toString(),
                  date: 'Campaign record',
                );
              }),
            ],
          );
        },
      ),
    );
  }
}