import 'package:uuid/uuid.dart';
import '../data/models/models.dart';
import '../data/repositories/customer_repository.dart';
import '../data/repositories/meal_entry_repository.dart';
import '../data/repositories/meal_leave_repository.dart';
import '../data/repositories/monthly_bill_repository.dart';
import '../data/repositories/shop_profile_repository.dart';

/// Synchronizes automatic daily Lunch and Dinner billing for regular customers
/// after each meal's configured cutoff time, respecting explicit cancellations,
/// scheduled leave ranges, per-customer meal plans, and finalized bills.
class MealAutoSyncService {
  final CustomerRepository _customerRepo;
  final MealEntryRepository _mealRepo;
  final MealLeaveRepository _leaveRepo;
  final ShopProfileRepository _shopRepo;
  final MonthlyBillRepository? _billRepo;
  static const _uuid = Uuid();

  MealAutoSyncService({
    required CustomerRepository customerRepo,
    required MealEntryRepository mealRepo,
    required MealLeaveRepository leaveRepo,
    required ShopProfileRepository shopRepo,
    MonthlyBillRepository? billRepo,
  })  : _customerRepo = customerRepo,
        _mealRepo = mealRepo,
        _leaveRepo = leaveRepo,
        _shopRepo = shopRepo,
        _billRepo = billRepo;

  /// Ensures all due regular meals up to [now] are recorded in [MealEntryRepository].
  /// Returns `true` if any meal entry was created or updated.
  Future<bool> syncMeals({DateTime? now}) async {
    final currentNow = now ?? DateTime.now();
    final today = DateTime(currentNow.year, currentNow.month, currentNow.day);

    final profile = _shopRepo.getProfile();
    if (profile == null) return false;

    // Initialize auto-billing start date on first run so past historical
    // dates before this feature are never retroactively billed.
    if (profile.autoBillingStartDate == null) {
      profile.autoBillingStartDate = today;
      await _shopRepo.saveProfile(profile);
    }

    final shopStart = DateTime(
      profile.autoBillingStartDate!.year,
      profile.autoBillingStartDate!.month,
      profile.autoBillingStartDate!.day,
    );

    bool anyChanged = false;
    final activeCustomers = _customerRepo.getActiveCustomers();

    for (final customer in activeCustomers) {
      if (!customer.autoLunch && !customer.autoDinner) continue;

      final custStartRaw = customer.autoBillingStartDate;
      final custStartDate = custStartRaw != null
          ? DateTime(custStartRaw.year, custStartRaw.month, custStartRaw.day)
          : shopStart;
      final effectiveStart =
          custStartDate.isAfter(shopStart) ? custStartDate : shopStart;

      if (effectiveStart.isAfter(today)) continue;

      var date = effectiveStart;
      while (!date.isAfter(today)) {
        final billStatus = _billRepo
            ?.getBillForMonth(customer.id, date.year, date.month)
            ?.status;
        if (billStatus == BillStatus.finalized) {
          date = DateTime(date.year, date.month, date.day + 1);
          continue;
        }

        final lunchCutoff = DateTime(
          date.year,
          date.month,
          date.day,
          profile.lunchAutoBillHour,
          profile.lunchAutoBillMinute,
        );
        final dinnerCutoff = DateTime(
          date.year,
          date.month,
          date.day,
          profile.dinnerAutoBillHour,
          profile.dinnerAutoBillMinute,
        );

        final shouldAutoLunch = customer.autoLunch &&
            !currentNow.isBefore(lunchCutoff) &&
            (custStartRaw == null || !custStartRaw.isAfter(lunchCutoff)) &&
            !_leaveRepo.isMealOnLeave(customer.id, date, isLunch: true);

        final shouldAutoDinner = customer.autoDinner &&
            !currentNow.isBefore(dinnerCutoff) &&
            (custStartRaw == null || !custStartRaw.isAfter(dinnerCutoff)) &&
            !_leaveRepo.isMealOnLeave(customer.id, date, isLunch: false);

        if (shouldAutoLunch || shouldAutoDinner) {
          final existing = _mealRepo.findMealEntryForDate(customer.id, date);
          if (existing == null) {
            final entry = MealEntry(
              id: _uuid.v4(),
              customerId: customer.id,
              date: date,
              hadLunch: shouldAutoLunch,
              hadDinner: shouldAutoDinner,
              lunchPricePaisa: profile.defaultLunchPricePaisa,
              dinnerPricePaisa: profile.defaultDinnerPricePaisa,
              createdAt: currentNow,
              updatedAt: currentNow,
            );
            await _mealRepo.addMealEntry(entry);
            anyChanged = true;
          } else {
            bool entryChanged = false;
            if (shouldAutoLunch &&
                !existing.hadLunch &&
                !existing.lunchCancelled) {
              existing.hadLunch = true;
              if (existing.lunchPricePaisa <= 0) {
                existing.lunchPricePaisa = profile.defaultLunchPricePaisa;
              }
              entryChanged = true;
            }
            if (shouldAutoDinner &&
                !existing.hadDinner &&
                !existing.dinnerCancelled) {
              existing.hadDinner = true;
              if (existing.dinnerPricePaisa <= 0) {
                existing.dinnerPricePaisa = profile.defaultDinnerPricePaisa;
              }
              entryChanged = true;
            }
            if (entryChanged) {
              existing.updatedAt = currentNow;
              await _mealRepo.updateMealEntry(existing);
              anyChanged = true;
            }
          }
        }

        date = DateTime(date.year, date.month, date.day + 1);
      }
    }

    return anyChanged;
  }

  /// Applies a newly added [leave] to any already-existing [MealEntry] records
  /// within the leave date range, cancelling auto-billed or pending meals.
  Future<void> applyLeaveToExistingEntries(MealLeave leave) async {
    final start = DateTime(
        leave.startDate.year, leave.startDate.month, leave.startDate.day);
    final end =
        DateTime(leave.endDate.year, leave.endDate.month, leave.endDate.day);
    final now = DateTime.now();

    var date = start;
    while (!date.isAfter(end)) {
      final billStatus = _billRepo
          ?.getBillForMonth(leave.customerId, date.year, date.month)
          ?.status;
      if (billStatus != BillStatus.finalized) {
        final existing = _mealRepo.findMealEntryForDate(leave.customerId, date);
        if (existing != null) {
          bool changed = false;
          if (leave.cancelLunch &&
              (existing.hadLunch || !existing.lunchCancelled)) {
            existing.hadLunch = false;
            existing.lunchCancelled = true;
            changed = true;
          }
          if (leave.cancelDinner &&
              (existing.hadDinner || !existing.dinnerCancelled)) {
            existing.hadDinner = false;
            existing.dinnerCancelled = true;
            changed = true;
          }
          if (changed) {
            existing.updatedAt = now;
            await _mealRepo.updateMealEntry(existing);
          }
        }
      }
      date = DateTime(date.year, date.month, date.day + 1);
    }
  }

  /// Clears cancellation flags created for [leave] if the leave is removed
  /// (unless another overlapping leave still covers that meal), then re-syncs.
  Future<void> clearLeaveAndResync(MealLeave leave, {DateTime? now}) async {
    final start = DateTime(
        leave.startDate.year, leave.startDate.month, leave.startDate.day);
    final end =
        DateTime(leave.endDate.year, leave.endDate.month, leave.endDate.day);
    final currentNow = now ?? DateTime.now();

    var date = start;
    while (!date.isAfter(end)) {
      final billStatus = _billRepo
          ?.getBillForMonth(leave.customerId, date.year, date.month)
          ?.status;
      if (billStatus != BillStatus.finalized) {
        final existing = _mealRepo.findMealEntryForDate(leave.customerId, date);
        if (existing != null) {
          bool changed = false;
          if (leave.cancelLunch &&
              existing.lunchCancelled &&
              !_leaveRepo.isMealOnLeave(leave.customerId, date, isLunch: true)) {
            existing.lunchCancelled = false;
            changed = true;
          }
          if (leave.cancelDinner &&
              existing.dinnerCancelled &&
              !_leaveRepo.isMealOnLeave(leave.customerId, date, isLunch: false)) {
            existing.dinnerCancelled = false;
            changed = true;
          }
          if (changed) {
            existing.updatedAt = currentNow;
            await _mealRepo.updateMealEntry(existing);
          }
        }
      }
      date = DateTime(date.year, date.month, date.day + 1);
    }

    await syncMeals(now: currentNow);
  }
}
