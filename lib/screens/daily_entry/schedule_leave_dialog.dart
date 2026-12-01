import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/customer.dart';
import '../../providers/daily_entry_provider.dart';
import '../../providers/meal_leave_provider.dart';
import '../../providers/monthly_bill_provider.dart';
import '../../providers/payment_provider.dart';

/// Modal bottom sheet for scheduling a customer leave/vacation date range
/// during which Lunch and/or Dinner will not be auto-billed.
class ScheduleLeaveDialog extends StatefulWidget {
  final Customer customer;
  final DateTime initialDate;

  const ScheduleLeaveDialog({
    super.key,
    required this.customer,
    required this.initialDate,
  });

  static Future<bool?> show(
    BuildContext context, {
    required Customer customer,
    DateTime? initialDate,
  }) {
    final baseDate = initialDate ?? DateTime.now();
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ScheduleLeaveDialog(
        customer: customer,
        initialDate: DateTime(baseDate.year, baseDate.month, baseDate.day),
      ),
    );
  }

  @override
  State<ScheduleLeaveDialog> createState() => _ScheduleLeaveDialogState();
}

class _ScheduleLeaveDialogState extends State<ScheduleLeaveDialog> {
  late DateTime _startDate;
  late DateTime _endDate;
  late bool _cancelLunch;
  late bool _cancelDinner;
  final TextEditingController _reasonCtrl = TextEditingController();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _startDate = widget.initialDate;
    _endDate = widget.initialDate;
    _cancelLunch = widget.customer.autoLunch || !widget.customer.autoDinner;
    _cancelDinner = widget.customer.autoDinner || !widget.customer.autoLunch;
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      helpText: 'Select Leave / Vacation Dates',
    );
    if (picked != null) {
      setState(() {
        _startDate =
            DateTime(picked.start.year, picked.start.month, picked.start.day);
        _endDate = DateTime(picked.end.year, picked.end.month, picked.end.day);
      });
    }
  }

  int get _dayCount => _endDate.difference(_startDate).inDays + 1;

  T? _tryRead<T>() {
    try {
      return Provider.of<T>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _submit() async {
    if (!_cancelLunch && !_cancelDinner) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least Lunch or Dinner to cancel.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    final leaveProvider = context.read<MealLeaveProvider>();
    final success = await leaveProvider.addLeave(
      customerId: widget.customer.id,
      startDate: _startDate,
      endDate: _endDate,
      cancelLunch: _cancelLunch,
      cancelDinner: _cancelDinner,
      reason: _reasonCtrl.text,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      await _tryRead<DailyEntryProvider>()?.reload();
      _tryRead<MonthlyBillProvider>()?.loadBills();
      _tryRead<PaymentProvider>()?.loadPayments();

      if (!mounted) return;
      Navigator.of(context).pop(true);
      final fmt = DateFormat('d MMM');
      final rangeStr = _startDate == _endDate
          ? fmt.format(_startDate)
          : '${fmt.format(_startDate)} – ${fmt.format(_endDate)}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Leave scheduled for ${widget.customer.name} ($rangeStr)',
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(leaveProvider.errorMessage ?? 'Failed to save leave'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final fmt = DateFormat('EEE, d MMM y');

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.warning.withAlpha(25),
                  radius: 20,
                  child: const Icon(
                    Icons.event_busy,
                    color: AppColors.warning,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Schedule Leave / Vacation',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      Text(
                        widget.customer.name,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Quick date presets
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: const Text('Today Only'),
                  onPressed: () {
                    final now = DateTime.now();
                    final d = DateTime(now.year, now.month, now.day);
                    setState(() {
                      _startDate = d;
                      _endDate = d;
                    });
                  },
                ),
                ActionChip(
                  label: const Text('3 Days'),
                  onPressed: () {
                    setState(() {
                      _endDate = _startDate.add(const Duration(days: 2));
                    });
                  },
                ),
                ActionChip(
                  label: const Text('7 Days'),
                  onPressed: () {
                    setState(() {
                      _endDate = _startDate.add(const Duration(days: 6));
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Date range card
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickDateRange,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.date_range, color: AppColors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _startDate == _endDate
                                ? fmt.format(_startDate)
                                : '${fmt.format(_startDate)}  →  ${fmt.format(_endDate)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$_dayCount ${_dayCount == 1 ? 'day' : 'days'} • Tap to change dates',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.edit_calendar_outlined,
                        size: 20, color: AppColors.primary),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Meals to cancel
            const Text(
              'Meals to Cancel',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilterChip(
                    selected: _cancelLunch,
                    showCheckmark: true,
                    selectedColor: AppColors.lunch.withAlpha(40),
                    checkmarkColor: AppColors.lunch,
                    avatar: Icon(
                      Icons.wb_sunny,
                      size: 16,
                      color: _cancelLunch
                          ? AppColors.lunch
                          : AppColors.textSecondary,
                    ),
                    label: const Text('Cancel Lunch'),
                    onSelected: (v) => setState(() => _cancelLunch = v),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilterChip(
                    selected: _cancelDinner,
                    showCheckmark: true,
                    selectedColor: AppColors.dinner.withAlpha(40),
                    checkmarkColor: AppColors.dinner,
                    avatar: Icon(
                      Icons.nights_stay,
                      size: 16,
                      color: _cancelDinner
                          ? AppColors.dinner
                          : AppColors.textSecondary,
                    ),
                    label: const Text('Cancel Dinner'),
                    onSelected: (v) => setState(() => _cancelDinner = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Reason
            TextField(
              controller: _reasonCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Reason (Optional)',
                hintText: 'e.g., Vacation, Home visit, Out of station',
                prefixIcon: Icon(Icons.notes_outlined),
              ),
            ),
            const SizedBox(height: 20),

            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Back'),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: const Icon(Icons.event_busy),
                  label: Text(_isSaving ? 'Saving…' : 'Confirm Leave'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.warning,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
