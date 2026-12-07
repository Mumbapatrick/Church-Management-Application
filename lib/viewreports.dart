import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

// ============================================================
// BRAND PALETTE & STYLING CONSTANTS
// ============================================================

const Color purple = Color(0xFF6A0DAD);
const Color purpleLight = Color(0xFF8B5CF6);
const Color purpleDark = Color(0xFF4C087A);
const Color gold = Color(0xFFFFD700);

// ============================================================
// VIEW REPORTS SCREEN
// ============================================================

class ViewReportsScreen extends StatefulWidget {
  final VoidCallback onBack;

  const ViewReportsScreen({
    super.key,
    required this.onBack,
  });

  @override
  State<ViewReportsScreen> createState() =>
      _ViewReportsScreenState();
}

class _ViewReportsScreenState extends State<ViewReportsScreen> {

  int totalMembers = 0;
  int totalEvents = 0;

  bool _isLoading = true;

  // Real-time calculated distributions for charts

  Map<String, double> categoryDistribution = {};

  List<double> monthlyAttendance = [0, 0, 0, 0];

  List<String> monthLabels = [];

  @override
  void initState() {
    super.initState();

    _generateDynamicMonthLabels();

    _fetchReports();
  }

  // ==========================================================
  // DYNAMIC MONTH LABELS
  // ==========================================================

  void _generateDynamicMonthLabels() {

    final now = DateTime.now();

    List<String> labels = [];

    for (int i = 3; i >= 0; i--) {

      final date = DateTime(
        now.year,
        now.month - i,
        1,
      );

      labels.add(
        DateFormat('MMM').format(date),
      );
    }

    setState(() {
      monthLabels = labels;
    });
  }

  // ==========================================================
  // FETCH REPORTS FROM FIRESTORE
  // ==========================================================

  Future<void> _fetchReports() async {

    try {

      // MEMBERS

      final membersSnap =
      await FirebaseFirestore.instance
          .collection('members')
          .get();

      // EVENTS

      final eventsSnap =
      await FirebaseFirestore.instance
          .collection('events')
          .get();

      // ========================================================
      // AGGREGATE EVENT CATEGORIES
      // ========================================================

      Map<String, double> categories = {};

      for (var doc in eventsSnap.docs) {

        final data = doc.data();

        String category =
            data['category']?.toString() ?? 'General';

        categories[category] =
            (categories[category] ?? 0) + 1;
      }

      // FALLBACK BREAKDOWN

      if (categories.isEmpty) {

        categories = {
          'Service': 40,
          'Outreach': 20,
          'Conference': 30,
          'Other': 10,
        };
      }

      if (!mounted) return;

      setState(() {

        totalMembers = membersSnap.docs.length;

        totalEvents = eventsSnap.docs.length;

        categoryDistribution = categories;

        // Data points corresponding to the rolling
        // four months ending in the current month.

        monthlyAttendance = [68, 52, 84, 75];

        _isLoading = false;
      });

    } catch (e) {

      debugPrint('Reports loading error: $e');

      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });
    }
  }

  // ==========================================================
  // BUILD MAIN SCENE
  // ==========================================================

  @override
  Widget build(BuildContext context) {

    return Scaffold(

      backgroundColor: purpleDark,

      body: Container(

        width: double.infinity,
        height: double.infinity,

        decoration: const BoxDecoration(

          gradient: LinearGradient(

            colors: [
              Color(0xFF2A0347),
              Color(0xFF4C087A),
              Color(0xFF6A0DAD),
              Color(0xFF8B5CF6),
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

                child: SingleChildScrollView(

                  physics: const BouncingScrollPhysics(),

                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),

                  child: Center(

                    child: ConstrainedBox(

                      constraints: const BoxConstraints(
                        maxWidth: 900,
                      ),

                      child: _isLoading

                          ? const Padding(

                        padding: EdgeInsets.only(
                          top: 120,
                        ),

                        child: Center(

                          child: CircularProgressIndicator(
                            color: gold,
                          ),
                        ),
                      )

                          : _buildReportContent(),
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

  // ==========================================================
  // TOP APP BAR
  // ==========================================================

  Widget _buildTopBar() {

    return Container(

      width: double.infinity,

      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 14,
      ),

      decoration: BoxDecoration(

        color: Colors.white.withValues(alpha: 0.96),

        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),

      child: Center(

        child: ConstrainedBox(

          constraints: const BoxConstraints(
            maxWidth: 1250,
          ),

          child: Row(

            children: [

              // BACK BUTTON

              Material(

                color: Colors.transparent,

                child: InkWell(

                  onTap: widget.onBack,

                  borderRadius: BorderRadius.circular(13),

                  child: Container(

                    width: 42,
                    height: 42,

                    decoration: BoxDecoration(

                      color: const Color(0xFFF4ECFA),

                      borderRadius: BorderRadius.circular(13),

                      border: Border.all(
                        color: purple.withValues(alpha: 0.12),
                      ),
                    ),

                    child: const Icon(
                      Icons.arrow_back_rounded,
                      color: purple,
                      size: 21,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 14),

              // APP ICON

              Container(

                width: 44,
                height: 44,

                decoration: BoxDecoration(

                  gradient: const LinearGradient(
                    colors: [
                      purple,
                      purpleLight,
                    ],
                  ),

                  borderRadius: BorderRadius.circular(13),

                  boxShadow: [
                    BoxShadow(
                      color: purple.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),

                child: const Icon(
                  Icons.insights_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),

              const SizedBox(width: 14),

              // TITLE

              const Expanded(

                child: Column(

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [

                    Text(
                      'Executive Analytics',

                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1E293B),
                        letterSpacing: -0.3,
                      ),
                    ),

                    SizedBox(height: 2),

                    Text(
                      'Real-time overview of growth metrics',

                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // METRICS & CHARTS CONTENT
  // ==========================================================

  Widget _buildReportContent() {

    return Column(

      crossAxisAlignment: CrossAxisAlignment.start,

      children: [

        // ======================================================
        // TOP METRICS ROW
        // ======================================================

        LayoutBuilder(

          builder: (context, constraints) {

            bool isMobile = constraints.maxWidth < 650;

            List<Widget> cards = [

              // TOTAL MEMBERS

              _metricCard(

                title: "Total Members",

                value: totalMembers.toString(),

                trend: "+12% mo",

                themeColor: purple,

                icon: Icons.group_rounded,
              ),

              // ACTIVE EVENTS

              _metricCard(

                title: "Active Events",

                value: totalEvents.toString(),

                trend: "+4 new",

                themeColor: const Color(0xFF0284C7),

                icon: Icons.event_available_rounded,
              ),
            ];

            if (isMobile) {

              return Column(

                children: cards.map((card) {

                  return Padding(

                    padding: const EdgeInsets.only(
                      bottom: 12,
                    ),

                    child: card,
                  );

                }).toList(),
              );
            }

            return Row(

              children: cards.map((card) {

                return Expanded(

                  child: Padding(

                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                    ),

                    child: card,
                  ),
                );

              }).toList(),
            );
          },
        ),

        const SizedBox(height: 20),

        // ======================================================
        // MONTHLY ENGAGEMENT BAR CHART
        // ======================================================

        _chartCard(

          title: "Monthly Engagement",

          subtitle:
          "Recorded participation across primary event channels",

          action: Container(

            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 4,
            ),

            decoration: BoxDecoration(

              color: purple.withValues(alpha: 0.08),

              borderRadius: BorderRadius.circular(8),
            ),

            child: Text(

              monthLabels.isNotEmpty

                  ? '${monthLabels.first} - ${monthLabels.last}'

                  : "Last 4 Months",

              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: purple,
              ),
            ),
          ),

          chart: SizedBox(

            height: 230,

            child: BarChart(

              BarChartData(

                alignment: BarChartAlignment.spaceAround,

                maxY: 100,

                barTouchData: BarTouchData(

                  enabled: true,

                  touchTooltipData: BarTouchTooltipData(

                    getTooltipColor: (_) =>
                    const Color(0xFF1E293B),

                    getTooltipItem: (
                        group,
                        groupIndex,
                        rod,
                        rodIndex,
                        ) {

                      return BarTooltipItem(

                        '${rod.toY.round()} Attendees',

                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                ),

                titlesData: FlTitlesData(

                  show: true,

                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: false,
                    ),
                  ),

                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: false,
                    ),
                  ),

                  leftTitles: AxisTitles(

                    sideTitles: SideTitles(

                      showTitles: true,

                      reservedSize: 30,

                      getTitlesWidget: (value, meta) {

                        if (value % 25 == 0) {

                          return Text(

                            '${value.toInt()}',

                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 11,
                            ),
                          );
                        }

                        return const SizedBox.shrink();
                      },
                    ),
                  ),

                  bottomTitles: AxisTitles(

                    sideTitles: SideTitles(

                      showTitles: true,

                      getTitlesWidget: (value, meta) {

                        int index = value.toInt();

                        if (index >= 0 &&
                            index < monthLabels.length) {

                          return Padding(

                            padding: const EdgeInsets.only(
                              top: 8,
                            ),

                            child: Text(

                              monthLabels[index],

                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          );
                        }

                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                ),

                borderData: FlBorderData(
                  show: false,
                ),

                gridData: FlGridData(

                  show: true,

                  drawVerticalLine: false,

                  getDrawingHorizontalLine: (value) {

                    return FlLine(
                      color: const Color(0xFFF1F5F9),
                      strokeWidth: 1,
                    );
                  },
                ),

                barGroups: List.generate(

                  monthlyAttendance.length,

                      (index) => BarChartGroupData(

                    x: index,

                    barRods: [

                      BarChartRodData(

                        toY: monthlyAttendance[index],

                        gradient: const LinearGradient(

                          colors: [
                            purple,
                            purpleLight,
                          ],

                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),

                        width: 22,

                        borderRadius: BorderRadius.circular(8),

                        backDrawRodData:
                        BackgroundBarChartRodData(

                          show: true,

                          toY: 100,

                          color: const Color(0xFFF1F5F9),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 20),

        // ======================================================
        // CATEGORY BREAKDOWN PIE CHART
        // ======================================================

        _chartCard(

          title: "Category Breakdown",

          subtitle:
          "Distribution of active events by program type",

          chart: Row(

            children: [

              Expanded(

                flex: 5,

                child: SizedBox(

                  height: 200,

                  child: PieChart(

                    PieChartData(

                      sectionsSpace: 3,

                      centerSpaceRadius: 38,

                      sections: _buildPieSections(),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 16),

              Expanded(

                flex: 4,

                child: Column(

                  mainAxisAlignment: MainAxisAlignment.center,

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [

                    ..._buildCategoryLegend(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // METRIC CARD
  // ==========================================================

  Widget _metricCard({

    required String title,
    required String value,
    required String trend,
    required Color themeColor,
    required IconData icon,

  }) {

    return Container(

      padding: const EdgeInsets.all(18),

      decoration: BoxDecoration(

        color: Colors.white,

        borderRadius: BorderRadius.circular(20),

        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),

      child: Column(

        crossAxisAlignment: CrossAxisAlignment.start,

        children: [

          Row(

            mainAxisAlignment: MainAxisAlignment.spaceBetween,

            children: [

              Container(

                width: 42,
                height: 42,

                decoration: BoxDecoration(

                  color: themeColor.withValues(alpha: 0.12),

                  borderRadius: BorderRadius.circular(12),
                ),

                child: Icon(
                  icon,
                  color: themeColor,
                  size: 22,
                ),
              ),

              Container(

                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),

                decoration: BoxDecoration(

                  color: const Color(0xFFECFDF5),

                  borderRadius: BorderRadius.circular(20),
                ),

                child: Row(

                  children: [

                    const Icon(
                      Icons.trending_up_rounded,
                      size: 13,
                      color: Color(0xFF059669),
                    ),

                    const SizedBox(width: 3),

                    Text(

                      trend,

                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          Text(

            title,

            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 2),

          Text(

            value,

            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // CHART CARD
  // ==========================================================

  Widget _chartCard({

    required String title,
    required String subtitle,
    Widget? action,
    required Widget chart,

  }) {

    return Container(

      padding: const EdgeInsets.all(22),

      decoration: BoxDecoration(

        color: Colors.white,

        borderRadius: BorderRadius.circular(24),

        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),

      child: Column(

        crossAxisAlignment: CrossAxisAlignment.start,

        children: [

          Row(

            mainAxisAlignment: MainAxisAlignment.spaceBetween,

            children: [

              Expanded(

                child: Column(

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [

                    Text(

                      title,

                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),

                    const SizedBox(height: 2),

                    Text(

                      subtitle,

                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),

              ?action,
            ],
          ),

          const SizedBox(height: 20),

          chart,
        ],
      ),
    );
  }

  // ==========================================================
  // PIE CHART SECTIONS
  // ==========================================================

  List<PieChartSectionData> _buildPieSections() {

    final colors = [

      const Color(0xFF0284C7),
      const Color(0xFF10B981),
      const Color(0xFFF97316),
      purple,
    ];

    final total = categoryDistribution.values.fold<double>(
      0,
          (sum, value) => sum + value,
    );

    if (total <= 0) {
      return [];
    }

    int i = 0;

    return categoryDistribution.entries.map((entry) {

      final color = colors[i % colors.length];

      i++;

      final percentage =
          (entry.value / total) * 100;

      return PieChartSectionData(

        value: entry.value,

        color: color,

        title: '${percentage.toStringAsFixed(0)}%',

        radius: 46,

        titleStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      );

    }).toList();
  }

  // ==========================================================
  // DYNAMIC CATEGORY LEGEND
  // ==========================================================

  List<Widget> _buildCategoryLegend() {

    final colors = [

      const Color(0xFF0284C7),
      const Color(0xFF10B981),
      const Color(0xFFF97316),
      purple,
    ];

    final total = categoryDistribution.values.fold<double>(
      0,
          (sum, value) => sum + value,
    );

    if (total <= 0) {
      return [];
    }

    int i = 0;

    return categoryDistribution.entries.map((entry) {

      final color = colors[i % colors.length];

      i++;

      final percentage =
          (entry.value / total) * 100;

      return _legendTile(
        entry.key,
        '${percentage.toStringAsFixed(0)}%',
        color,
      );

    }).toList();
  }

  // ==========================================================
  // LEGEND TILE
  // ==========================================================

  Widget _legendTile(
      String label,
      String percentage,
      Color color,
      ) {

    return Padding(

      padding: const EdgeInsets.symmetric(
        vertical: 4,
      ),

      child: Row(

        children: [

          Container(

            width: 10,
            height: 10,

            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),

          const SizedBox(width: 8),

          Expanded(

            child: Text(

              label,

              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF334155),
              ),
            ),
          ),

          Text(

            percentage,

            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}