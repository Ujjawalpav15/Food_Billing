import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/customer.dart';
import '../../providers/customer_provider.dart';
import '../../providers/daily_entry_provider.dart';
import '../../providers/meal_leave_provider.dart';
import '../../providers/monthly_bill_provider.dart';
import '../../providers/payment_provider.dart';
import '../customers/add_edit_customer_dialog.dart';
import 'add_extra_items_dialog.dart';
import 'schedule_leave_dialog.dart';

class DailyEntryScreen extends StatefulWidget {
  const DailyEntryScreen({super.key});

  @override
  State<DailyEntryScreen> createState() => _DailyEntryScreenState();
}

class _DailyEntryScreenState extends State<DailyEntryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  T? _tryRead<T>() {
    try {
      return Provider.of<T>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  void _refreshBillingProviders() {
    _tryRead<MonthlyBillProvider>()?.loadBills();
    _tryRead<PaymentProvider>()?.loadPayments();
  }

  String _formatTimeOfDay(int hour, int minute) {
    final dt = DateTime(2026, 1, 1, hour, minute);
    return DateFormat('h:mm a').format(dt);
  }

  Future<void> _pickDate(
      BuildContext context, DailyEntryProvider provider) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: provider.selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      provider.setSelectedDate(picked);
    }
  }

  void _confirmClearDay(BuildContext context, DailyEntryProvider dailyProvider,
      List<Customer> customers) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel All Meals?'),
        content: Text(
          'This will cancel all lunch and dinner records for all ${customers.length} customers on ${DateFormat('d MMMM y').format(dailyProvider.selectedDate)}.\n\nExtra item orders will not be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Back'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await dailyProvider.clearDayMeals(customers);
              _refreshBillingProviders();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('All meals cancelled for selected day'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Cancel All'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleMealTap(
    BuildContext context,
    DailyEntryProvider dailyProvider,
    Customer customer, {
    required bool isLunch,
    required MealDisplayStatus status,
  }) async {
    if (status == MealDisplayStatus.onLeave) {
      final mealName = isLunch ? 'Lunch' : 'Dinner';
      final leave = dailyProvider.getLeaveForCustomerMeal(
        customer.id,
        isLunch: isLunch,
      );
      final fmt = DateFormat('d MMM');
      final range = leave == null
          ? 'selected date'
          : (leave.startDate == leave.endDate
              ? fmt.format(leave.startDate)
              : '${fmt.format(leave.startDate)} – ${fmt.format(leave.endDate)}');

      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${customer.name} is On Leave'),
          content: Text(
            '$mealName is paused under scheduled leave ($range)'
            '${leave?.reason != null ? '\nReason: ${leave!.reason}' : ''}.\n\n'
            'Did ${customer.name} have $mealName today anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Keep on Leave'),
            ),
            if (leave != null)
              TextButton(
                onPressed: () => Navigator.of(ctx).pop('remove_leave'),
                child: const Text('End Leave'),
              ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop('override'),
              child: Text('Mark $mealName Served'),
            ),
          ],
        ),
      );

      if (!context.mounted || action == null) return;

      if (action == 'override') {
        if (isLunch) {
          await dailyProvider.markLunchServed(customer.id);
        } else {
          await dailyProvider.markDinnerServed(customer.id);
        }
        _refreshBillingProviders();
      } else if (action == 'remove_leave' && leave != null) {
        final leaveProvider = _tryRead<MealLeaveProvider>();
        if (leaveProvider != null) {
          await leaveProvider.deleteLeave(leave.id);
          await dailyProvider.reload();
          _refreshBillingProviders();
        }
      }
      return;
    }

    if (isLunch) {
      await dailyProvider.toggleLunch(customer.id, customer: customer);
    } else {
      await dailyProvider.toggleDinner(customer.id, customer: customer);
    }
    _refreshBillingProviders();
  }

  @override
  Widget build(BuildContext context) {
    final customerProvider = context.watch<CustomerProvider>();
    final dailyProvider = context.watch<DailyEntryProvider>();
    // Watch MealLeaveProvider if present so leave changes rebuild immediately.
    try {
      context.watch<MealLeaveProvider>();
    } catch (_) {}

    final allActiveCustomers = customerProvider.activeCustomers;
    final filteredCustomers = allActiveCustomers.where((c) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          (c.phoneNumber != null && c.phoneNumber!.toLowerCase().contains(q));
    }).toList();

    final dateFormatted =
        DateFormat('EEE, d MMM y').format(dailyProvider.selectedDate);
    final profile = dailyProvider.shopProfile;
    final lunchTimeStr = _formatTimeOfDay(
      profile?.lunchAutoBillHour ?? AppConstants.defaultLunchAutoBillHour,
      profile?.lunchAutoBillMinute ?? AppConstants.defaultLunchAutoBillMinute,
    );
    final dinnerTimeStr = _formatTimeOfDay(
      profile?.dinnerAutoBillHour ?? AppConstants.defaultDinnerAutoBillHour,
      profile?.dinnerAutoBillMinute ?? AppConstants.defaultDinnerAutoBillMinute,
    );

    final scheduledLunchCount = dailyProvider.countLunchWithStatus(
      allActiveCustomers,
      MealDisplayStatus.scheduled,
    );
    final scheduledDinnerCount = dailyProvider.countDinnerWithStatus(
      allActiveCustomers,
      MealDisplayStatus.scheduled,
    );
    final cancelledLunchCount = dailyProvider.countLunchWithStatus(
      allActiveCustomers,
      MealDisplayStatus.cancelled,
    );
    final cancelledDinnerCount = dailyProvider.countDinnerWithStatus(
      allActiveCustomers,
      MealDisplayStatus.cancelled,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily Meal Entry'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Bulk Actions',
            icon: const Icon(Icons.playlist_add_check),
            onSelected: (val) async {
              if (allActiveCustomers.isEmpty) return;

              switch (val) {
                case 'cancel_all_lunch':
                  await dailyProvider.bulkSetLunch(allActiveCustomers, false);
                  _refreshBillingProviders();
                  break;
                case 'mark_all_lunch':
                  await dailyProvider.bulkSetLunch(allActiveCustomers, true);
                  _refreshBillingProviders();
                  break;
                case 'cancel_all_dinner':
                  await dailyProvider.bulkSetDinner(allActiveCustomers, false);
                  _refreshBillingProviders();
                  break;
                case 'mark_all_dinner':
                  await dailyProvider.bulkSetDinner(allActiveCustomers, true);
                  _refreshBillingProviders();
                  break;
                case 'clear_all':
                  _confirmClearDay(context, dailyProvider, allActiveCustomers);
                  break;
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'cancel_all_lunch',
                child: Row(
                  children: [
                    Icon(Icons.cancel_outlined,
                        color: AppColors.error, size: 18),
                    SizedBox(width: 10),
                    Text('Cancel All Lunch'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'mark_all_lunch',
                child: Row(
                  children: [
                    Icon(Icons.wb_sunny, color: AppColors.lunch, size: 18),
                    SizedBox(width: 10),
                    Text('Mark All Lunch Billed'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'cancel_all_dinner',
                child: Row(
                  children: [
                    Icon(Icons.cancel_outlined,
                        color: AppColors.error, size: 18),
                    SizedBox(width: 10),
                    Text('Cancel All Dinner'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'mark_all_dinner',
                child: Row(
                  children: [
                    Icon(Icons.nights_stay, color: AppColors.dinner, size: 18),
                    SizedBox(width: 10),
                    Text('Mark All Dinner Billed'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'clear_all',
                child: Row(
                  children: [
                    Icon(Icons.clear_all, color: AppColors.error, size: 18),
                    SizedBox(width: 10),
                    Text('Cancel All Meals',
                        style: TextStyle(color: AppColors.error)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Date Navigation Bar ─────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: AppColors.divider)),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  tooltip: 'Previous Day',
                  onPressed: dailyProvider.goToPreviousDay,
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _pickDate(context, dailyProvider),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.calendar_month,
                              size: 18, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              dailyProvider.isToday
                                  ? 'Today ($dateFormatted)'
                                  : dateFormatted,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!dailyProvider.isToday)
                  TextButton(
                    onPressed: dailyProvider.goToToday,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Today'),
                  ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: 'Next Day',
                  onPressed: dailyProvider.goToNextDay,
                ),
              ],
            ),
          ),

          // ── Summary Cards ───────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: AppColors.cardBackground,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        icon: Icons.wb_sunny,
                        iconColor: AppColors.lunch,
                        label: 'Lunch',
                        count: dailyProvider.totalLunchCount,
                        total: allActiveCustomers.length,
                        sublabel: scheduledLunchCount > 0
                            ? '$scheduledLunchCount auto • $cancelledLunchCount off'
                            : (cancelledLunchCount > 0
                                ? '$cancelledLunchCount cancelled'
                                : null),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatCard(
                        icon: Icons.nights_stay,
                        iconColor: AppColors.dinner,
                        label: 'Dinner',
                        count: dailyProvider.totalDinnerCount,
                        total: allActiveCustomers.length,
                        sublabel: scheduledDinnerCount > 0
                            ? '$scheduledDinnerCount auto • $cancelledDinnerCount off'
                            : (cancelledDinnerCount > 0
                                ? '$cancelledDinnerCount cancelled'
                                : null),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatCard(
                        icon: Icons.egg_outlined,
                        iconColor: AppColors.accent,
                        label: 'Extras',
                        count: dailyProvider.totalExtraItemsCount,
                        total: null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.info.withAlpha(15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Auto-bills regular meals at $lunchTimeStr (Lunch) & $dinnerTimeStr (Dinner). Tap a meal to cancel/restore, or tap Leave for vacation.',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.info,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // ── Fast Filter / Search ────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Filter customers...',
                prefixIcon: const Icon(Icons.search, size: 20),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
              onChanged: (val) {
                setState(() => _searchQuery = val.trim());
              },
            ),
          ),

          // ── Customer Attendance List ────────────────────────────────────
          Expanded(
            child: allActiveCustomers.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.people_outline,
                              size: 64, color: AppColors.textHint),
                          const SizedBox(height: 16),
                          Text(
                            'No active customers',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Add customers to start tracking daily lunch and dinner.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () =>
                                AddEditCustomerDialog.show(context),
                            icon: const Icon(Icons.person_add),
                            label: const Text('Add Customer'),
                          ),
                        ],
                      ),
                    ),
                  )
                : filteredCustomers.isEmpty
                    ? Center(
                        child: Text(
                          'No customers match "$_searchQuery"',
                          style:
                              const TextStyle(color: AppColors.textSecondary),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                        itemCount: filteredCustomers.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final customer = filteredCustomers[index];
                          final lunchStatus =
                              dailyProvider.getLunchStatus(customer);
                          final dinnerStatus =
                              dailyProvider.getDinnerStatus(customer);
                          final extras = dailyProvider
                              .getExtrasForCustomer(customer.id);
                          final extraCount =
                              extras.fold(0, (sum, e) => sum + e.quantity);
                          final isOnLeave =
                              lunchStatus == MealDisplayStatus.onLeave ||
                                  dinnerStatus == MealDisplayStatus.onLeave;

                          return Card(
                            elevation: 1,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(color: AppColors.divider),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                children: [
                                  // Customer Info Row
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundColor:
                                            AppColors.primary.withAlpha(25),
                                        child: Text(
                                          customer.name.isNotEmpty
                                              ? customer.name[0].toUpperCase()
                                              : '?',
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              customer.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (customer.notes != null &&
                                                customer.notes!.isNotEmpty)
                                              Text(
                                                customer.notes!,
                                                style: const TextStyle(
                                                  color:
                                                      AppColors.textSecondary,
                                                  fontSize: 12,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),

                                  // Quick Meal Action Buttons
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _MealActionButton(
                                          label: 'Lunch',
                                          icon: Icons.wb_sunny,
                                          status: lunchStatus,
                                          activeColor: AppColors.lunch,
                                          scheduledTimeStr: lunchTimeStr,
                                          onTap: () => _handleMealTap(
                                            context,
                                            dailyProvider,
                                            customer,
                                            isLunch: true,
                                            status: lunchStatus,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _MealActionButton(
                                          label: 'Dinner',
                                          icon: Icons.nights_stay,
                                          status: dinnerStatus,
                                          activeColor: AppColors.dinner,
                                          scheduledTimeStr: dinnerTimeStr,
                                          onTap: () => _handleMealTap(
                                            context,
                                            dailyProvider,
                                            customer,
                                            isLunch: false,
                                            status: dinnerStatus,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),

                                  // Secondary Row: Leave & Extra Items
                                  Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: () {
                                            ScheduleLeaveDialog.show(
                                              context,
                                              customer: customer,
                                              initialDate:
                                                  dailyProvider.selectedDate,
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isOnLeave
                                                  ? AppColors.warning
                                                      .withAlpha(25)
                                                  : AppColors.surface,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: isOnLeave
                                                    ? AppColors.warning
                                                    : AppColors.divider,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.event_busy,
                                                  size: 15,
                                                  color: isOnLeave
                                                      ? AppColors.warning
                                                      : AppColors.textSecondary,
                                                ),
                                                const SizedBox(width: 5),
                                                Flexible(
                                                  child: Text(
                                                    isOnLeave
                                                        ? 'On Leave'
                                                        : 'Leave',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: isOnLeave
                                                          ? AppColors.warning
                                                          : AppColors
                                                              .textSecondary,
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: () {
                                            AddExtraItemsDialog.show(
                                              context,
                                              customer: customer,
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: extraCount > 0
                                                  ? AppColors.accent
                                                      .withAlpha(25)
                                                  : AppColors.surface,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: extraCount > 0
                                                    ? AppColors.accent
                                                    : AppColors.divider,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.egg_outlined,
                                                  size: 15,
                                                  color: extraCount > 0
                                                      ? AppColors.accent
                                                      : AppColors.textSecondary,
                                                ),
                                                const SizedBox(width: 5),
                                                Flexible(
                                                  child: Text(
                                                    extraCount > 0
                                                        ? '+$extraCount Extra'
                                                        : '+ Extra',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: extraCount > 0
                                                          ? AppColors.accent
                                                          : AppColors
                                                              .textSecondary,
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final int count;
  final int? total;
  final String? sublabel;

  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.count,
    this.total,
    this.sublabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: iconColor.withAlpha(15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: iconColor.withAlpha(40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: iconColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            total != null ? '$count / $total' : '$count items',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          if (sublabel != null) ...[
            const SizedBox(height: 2),
            Text(
              sublabel!,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

class _MealActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final MealDisplayStatus status;
  final Color activeColor;
  final String scheduledTimeStr;
  final VoidCallback onTap;

  const _MealActionButton({
    required this.label,
    required this.icon,
    required this.status,
    required this.activeColor,
    required this.scheduledTimeStr,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color bgColor;
    Color borderColor;
    Color textColor;
    Color subColor;
    IconData badgeIcon;
    String titleText;
    String subtitleText;

    switch (status) {
      case MealDisplayStatus.billed:
        bgColor = activeColor;
        borderColor = activeColor;
        textColor = Colors.white;
        subColor = Colors.white.withAlpha(220);
        badgeIcon = Icons.check_circle;
        titleText = '$label • Billed';
        subtitleText = 'Tap to cancel';
        break;
      case MealDisplayStatus.scheduled:
        bgColor = activeColor.withAlpha(22);
        borderColor = activeColor.withAlpha(140);
        textColor = AppColors.textPrimary;
        subColor = activeColor;
        badgeIcon = Icons.schedule;
        titleText = '$label • Auto';
        subtitleText = '$scheduledTimeStr • Tap to cancel';
        break;
      case MealDisplayStatus.cancelled:
        bgColor = AppColors.error.withAlpha(15);
        borderColor = AppColors.error.withAlpha(120);
        textColor = AppColors.error;
        subColor = AppColors.textSecondary;
        badgeIcon = Icons.cancel_outlined;
        titleText = '$label • Cancelled';
        subtitleText = 'Tap to restore';
        break;
      case MealDisplayStatus.onLeave:
        bgColor = AppColors.warning.withAlpha(18);
        borderColor = AppColors.warning.withAlpha(120);
        textColor = AppColors.warning;
        subColor = AppColors.textSecondary;
        badgeIcon = Icons.event_busy;
        titleText = '$label • On Leave';
        subtitleText = 'Tap to override';
        break;
      case MealDisplayStatus.off:
        bgColor = Colors.transparent;
        borderColor = AppColors.divider;
        textColor = AppColors.textSecondary;
        subColor = AppColors.textHint;
        badgeIcon = Icons.add_circle_outline;
        titleText = '+ Add $label';
        subtitleText = 'Not on auto-plan';
        break;
    }

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: borderColor, width: 1.4),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: status == MealDisplayStatus.billed
                    ? Colors.white
                    : (status == MealDisplayStatus.off
                        ? AppColors.textSecondary
                        : textColor),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleText,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      subtitleText,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: subColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                badgeIcon,
                size: 15,
                color: status == MealDisplayStatus.billed
                    ? Colors.white
                    : textColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
