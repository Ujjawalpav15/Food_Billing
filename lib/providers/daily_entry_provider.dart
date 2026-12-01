import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../core/constants/app_constants.dart';
import '../data/models/models.dart';
import '../data/repositories/additional_item_entry_repository.dart';
import '../data/repositories/customer_repository.dart';
import '../data/repositories/meal_entry_repository.dart';
import '../data/repositories/meal_leave_repository.dart';
import '../data/repositories/shop_profile_repository.dart';
import '../domain/meal_auto_sync_service.dart';

/// Visual/billing status of a single meal (Lunch or Dinner) for a customer on a date.
enum MealDisplayStatus {
  /// Meal is recorded as served and billed (`hadLunch` / `hadDinner` is true).
  billed,

  /// Customer has auto-billing enabled for this meal and cutoff time has not
  /// yet passed; it will be auto-billed at cutoff unless cancelled.
  scheduled,

  /// Explicitly cancelled for this date (`lunchCancelled` / `dinnerCancelled` is true).
  cancelled,

  /// Covered by a scheduled vacation/leave date range.
  onLeave,

  /// Customer is not enrolled in auto-billing for this meal (or date predates
  /// auto-billing start) and no meal is recorded.
  off,
}

class DailyEntryProvider extends ChangeNotifier {
  final MealEntryRepository _mealRepo;
  final AdditionalItemEntryRepository _extraRepo;
  final ShopProfileRepository _shopRepo;
  final CustomerRepository? _customerRepo;
  final MealLeaveRepository? _leaveRepo;
  final MealAutoSyncService? _syncService;
  static const _uuid = Uuid();

  DateTime _selectedDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  bool _isLoading = false;
  String? _errorMessage;

  // Cache for the selected day:
  // customerId -> MealEntry
  final Map<String, MealEntry> _mealEntriesMap = {};
  // customerId -> List<AdditionalItemEntry>
  final Map<String, List<AdditionalItemEntry>> _extraEntriesMap = {};

  DailyEntryProvider({
    required MealEntryRepository mealRepo,
    required AdditionalItemEntryRepository extraRepo,
    required ShopProfileRepository shopRepo,
    CustomerRepository? customerRepo,
    MealLeaveRepository? leaveRepo,
    MealAutoSyncService? syncService,
  })  : _mealRepo = mealRepo,
        _extraRepo = extraRepo,
        _shopRepo = shopRepo,
        _customerRepo = customerRepo,
        _leaveRepo = leaveRepo,
        _syncService = syncService {
    _loadDayEntries();
  }

  // ── Getters ──────────────────────────────────────────────────────────────

  DateTime get selectedDate => _selectedDate;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  bool get isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  ShopProfile? get shopProfile => _shopRepo.getProfile();

  /// Total lunch count served/billed on the selected date.
  int get totalLunchCount =>
      _mealEntriesMap.values.where((e) => e.hadLunch).length;

  /// Total dinner count served/billed on the selected date.
  int get totalDinnerCount =>
      _mealEntriesMap.values.where((e) => e.hadDinner).length;

  /// Total count of additional extra items recorded on the selected date.
  int get totalExtraItemsCount {
    int sum = 0;
    for (final entries in _extraEntriesMap.values) {
      for (final e in entries) {
        sum += e.quantity;
      }
    }
    return sum;
  }

  /// Get meal entry for a specific customer on the selected date.
  MealEntry? getMealEntryForCustomer(String customerId) =>
      _mealEntriesMap[customerId];

  /// Get list of extra items ordered by a customer on the selected date.
  List<AdditionalItemEntry> getExtrasForCustomer(String customerId) =>
      _extraEntriesMap[customerId] ?? [];

  /// Returns active [MealLeave] covering [selectedDate] for the specified meal, if any.
  MealLeave? getLeaveForCustomerMeal(String customerId, {required bool isLunch}) =>
      _leaveRepo?.getLeaveForMeal(customerId, _selectedDate, isLunch: isLunch);

  bool _isWithinAutoWindow(
    Customer customer,
    ShopProfile? profile,
    DateTime date,
    DateTime cutoff,
  ) {
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final shopStartRaw = profile?.autoBillingStartDate;
    final shopStart = shopStartRaw != null
        ? DateTime(shopStartRaw.year, shopStartRaw.month, shopStartRaw.day)
        : null;
    final custStartRaw = customer.autoBillingStartDate;
    final custStart = custStartRaw != null
        ? DateTime(custStartRaw.year, custStartRaw.month, custStartRaw.day)
        : null;

    DateTime? effectiveStart;
    if (shopStart != null && custStart != null) {
      effectiveStart = custStart.isAfter(shopStart) ? custStart : shopStart;
    } else {
      effectiveStart = custStart ?? shopStart;
    }

    if (effectiveStart != null && normalizedDate.isBefore(effectiveStart)) {
      return false;
    }
    if (custStartRaw != null && custStartRaw.isAfter(cutoff)) {
      return false;
    }
    return true;
  }

  /// Determines the display/billing status of Lunch for [customer] on [selectedDate].
  MealDisplayStatus getLunchStatus(Customer customer, {DateTime? now}) {
    final entry = _mealEntriesMap[customer.id];
    if (entry?.hadLunch == true) return MealDisplayStatus.billed;

    final onLeave =
        _leaveRepo?.isMealOnLeave(customer.id, _selectedDate, isLunch: true) ??
            false;
    if (onLeave) return MealDisplayStatus.onLeave;

    if (entry?.lunchCancelled == true) return MealDisplayStatus.cancelled;

    if (!customer.autoLunch) return MealDisplayStatus.off;

    final profile = _shopRepo.getProfile();
    final cutoff = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      profile?.lunchAutoBillHour ?? AppConstants.defaultLunchAutoBillHour,
      profile?.lunchAutoBillMinute ?? AppConstants.defaultLunchAutoBillMinute,
    );

    if (!_isWithinAutoWindow(customer, profile, _selectedDate, cutoff)) {
      return MealDisplayStatus.off;
    }

    final currentNow = now ?? DateTime.now();
    if (currentNow.isBefore(cutoff)) {
      return MealDisplayStatus.scheduled;
    }
    // Past cutoff and still unbilled (e.g., before sync ran): show scheduled
    return MealDisplayStatus.scheduled;
  }

  /// Determines the display/billing status of Dinner for [customer] on [selectedDate].
  MealDisplayStatus getDinnerStatus(Customer customer, {DateTime? now}) {
    final entry = _mealEntriesMap[customer.id];
    if (entry?.hadDinner == true) return MealDisplayStatus.billed;

    final onLeave =
        _leaveRepo?.isMealOnLeave(customer.id, _selectedDate, isLunch: false) ??
            false;
    if (onLeave) return MealDisplayStatus.onLeave;

    if (entry?.dinnerCancelled == true) return MealDisplayStatus.cancelled;

    if (!customer.autoDinner) return MealDisplayStatus.off;

    final profile = _shopRepo.getProfile();
    final cutoff = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      profile?.dinnerAutoBillHour ?? AppConstants.defaultDinnerAutoBillHour,
      profile?.dinnerAutoBillMinute ?? AppConstants.defaultDinnerAutoBillMinute,
    );

    if (!_isWithinAutoWindow(customer, profile, _selectedDate, cutoff)) {
      return MealDisplayStatus.off;
    }

    final currentNow = now ?? DateTime.now();
    if (currentNow.isBefore(cutoff)) {
      return MealDisplayStatus.scheduled;
    }
    return MealDisplayStatus.scheduled;
  }

  int countLunchWithStatus(
      List<Customer> customers, MealDisplayStatus status,
      {DateTime? now}) {
    return customers
        .where((c) => getLunchStatus(c, now: now) == status)
        .length;
  }

  int countDinnerWithStatus(
      List<Customer> customers, MealDisplayStatus status,
      {DateTime? now}) {
    return customers
        .where((c) => getDinnerStatus(c, now: now) == status)
        .length;
  }

  // ── Date Navigation ──────────────────────────────────────────────────────

  void setSelectedDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    if (_selectedDate != normalized) {
      _selectedDate = normalized;
      _loadDayEntries();
      syncAndReload();
    }
  }

  void goToPreviousDay() {
    setSelectedDate(_selectedDate.subtract(const Duration(days: 1)));
  }

  void goToNextDay() {
    setSelectedDate(_selectedDate.add(const Duration(days: 1)));
  }

  void goToToday() {
    setSelectedDate(DateTime.now());
  }

  // ── Data Loading ─────────────────────────────────────────────────────────

  void _loadDayEntries() {
    _isLoading = true;
    _errorMessage = null;
    _mealEntriesMap.clear();
    _extraEntriesMap.clear();
    notifyListeners();

    try {
      final meals = _mealRepo.getMealEntriesForDay(_selectedDate);
      for (final m in meals) {
        _mealEntriesMap[m.customerId] = m;
      }

      final extras = _extraRepo.getAllEntriesForDay(_selectedDate);
      for (final e in extras) {
        _extraEntriesMap.putIfAbsent(e.customerId, () => []).add(e);
      }
    } catch (e) {
      _errorMessage = 'Failed to load entries: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> reload() async {
    _loadDayEntries();
  }

  Future<bool> syncAndReload({DateTime? now}) async {
    final changed = await _syncService?.syncMeals(now: now) ?? false;
    _loadDayEntries();
    return changed;
  }

  // ── Meal Operations ──────────────────────────────────────────────────────

  /// Toggle lunch for a customer on the selected date.
  /// For regular auto-billed customers:
  /// - Billed or Scheduled -> Cancelled
  /// - Cancelled -> Restored (Billed if past cutoff, Scheduled if before cutoff)
  /// - Off / On Leave -> Manually marked Billed
  Future<void> toggleLunch(
    String customerId, {
    Customer? customer,
    DateTime? now,
  }) async {
    final currentNow = now ?? DateTime.now();
    final existing = _mealEntriesMap[customerId];
    final resolvedCustomer = customer ?? _customerRepo?.getCustomer(customerId);
    final profile = _shopRepo.getProfile();
    final defaultLunch =
        profile?.defaultLunchPricePaisa ?? AppConstants.defaultLunchPricePaisa;
    final defaultDinner = profile?.defaultDinnerPricePaisa ??
        AppConstants.defaultDinnerPricePaisa;

    if (resolvedCustomer == null) {
      // Fallback simple toggle when no customer context is provided
      if (existing != null) {
        existing.hadLunch = !existing.hadLunch;
        existing.lunchCancelled = false;
        existing.updatedAt = currentNow;
        if (existing.hadLunch && existing.lunchPricePaisa <= 0) {
          existing.lunchPricePaisa = defaultLunch;
        }
        await _mealRepo.updateMealEntry(existing);
        _mealEntriesMap[customerId] = existing;
      } else {
        final newEntry = MealEntry(
          id: _uuid.v4(),
          customerId: customerId,
          date: _selectedDate,
          hadLunch: true,
          hadDinner: false,
          lunchPricePaisa: defaultLunch,
          dinnerPricePaisa: defaultDinner,
          createdAt: currentNow,
          updatedAt: currentNow,
        );
        await _mealRepo.addMealEntry(newEntry);
        _mealEntriesMap[customerId] = newEntry;
      }
      notifyListeners();
      return;
    }

    final status = getLunchStatus(resolvedCustomer, now: currentNow);
    final cutoff = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      profile?.lunchAutoBillHour ?? AppConstants.defaultLunchAutoBillHour,
      profile?.lunchAutoBillMinute ?? AppConstants.defaultLunchAutoBillMinute,
    );
    final isPastCutoff = !currentNow.isBefore(cutoff);
    final onLeave = _leaveRepo?.isMealOnLeave(
            customerId, _selectedDate, isLunch: true) ??
        false;
    final withinWindow =
        _isWithinAutoWindow(resolvedCustomer, profile, _selectedDate, cutoff);

    bool newHadLunch;
    bool newLunchCancelled;

    switch (status) {
      case MealDisplayStatus.billed:
        newHadLunch = false;
        newLunchCancelled = resolvedCustomer.autoLunch && withinWindow && !onLeave;
        break;
      case MealDisplayStatus.scheduled:
        newHadLunch = false;
        newLunchCancelled = true;
        break;
      case MealDisplayStatus.cancelled:
        newLunchCancelled = false;
        if (resolvedCustomer.autoLunch && withinWindow && !onLeave) {
          newHadLunch = isPastCutoff;
        } else {
          newHadLunch = true;
        }
        break;
      case MealDisplayStatus.onLeave:
      case MealDisplayStatus.off:
        newHadLunch = true;
        newLunchCancelled = false;
        break;
    }

    await _upsertMealEntry(
      customerId: customerId,
      now: currentNow,
      defaultLunch: defaultLunch,
      defaultDinner: defaultDinner,
      hadLunch: newHadLunch,
      lunchCancelled: newLunchCancelled,
    );
  }

  /// Toggle dinner for a customer on the selected date.
  Future<void> toggleDinner(
    String customerId, {
    Customer? customer,
    DateTime? now,
  }) async {
    final currentNow = now ?? DateTime.now();
    final existing = _mealEntriesMap[customerId];
    final resolvedCustomer = customer ?? _customerRepo?.getCustomer(customerId);
    final profile = _shopRepo.getProfile();
    final defaultLunch =
        profile?.defaultLunchPricePaisa ?? AppConstants.defaultLunchPricePaisa;
    final defaultDinner = profile?.defaultDinnerPricePaisa ??
        AppConstants.defaultDinnerPricePaisa;

    if (resolvedCustomer == null) {
      if (existing != null) {
        existing.hadDinner = !existing.hadDinner;
        existing.dinnerCancelled = false;
        existing.updatedAt = currentNow;
        if (existing.hadDinner && existing.dinnerPricePaisa <= 0) {
          existing.dinnerPricePaisa = defaultDinner;
        }
        await _mealRepo.updateMealEntry(existing);
        _mealEntriesMap[customerId] = existing;
      } else {
        final newEntry = MealEntry(
          id: _uuid.v4(),
          customerId: customerId,
          date: _selectedDate,
          hadLunch: false,
          hadDinner: true,
          lunchPricePaisa: defaultLunch,
          dinnerPricePaisa: defaultDinner,
          createdAt: currentNow,
          updatedAt: currentNow,
        );
        await _mealRepo.addMealEntry(newEntry);
        _mealEntriesMap[customerId] = newEntry;
      }
      notifyListeners();
      return;
    }

    final status = getDinnerStatus(resolvedCustomer, now: currentNow);
    final cutoff = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      profile?.dinnerAutoBillHour ?? AppConstants.defaultDinnerAutoBillHour,
      profile?.dinnerAutoBillMinute ?? AppConstants.defaultDinnerAutoBillMinute,
    );
    final isPastCutoff = !currentNow.isBefore(cutoff);
    final onLeave = _leaveRepo?.isMealOnLeave(
            customerId, _selectedDate, isLunch: false) ??
        false;
    final withinWindow =
        _isWithinAutoWindow(resolvedCustomer, profile, _selectedDate, cutoff);

    bool newHadDinner;
    bool newDinnerCancelled;

    switch (status) {
      case MealDisplayStatus.billed:
        newHadDinner = false;
        newDinnerCancelled =
            resolvedCustomer.autoDinner && withinWindow && !onLeave;
        break;
      case MealDisplayStatus.scheduled:
        newHadDinner = false;
        newDinnerCancelled = true;
        break;
      case MealDisplayStatus.cancelled:
        newDinnerCancelled = false;
        if (resolvedCustomer.autoDinner && withinWindow && !onLeave) {
          newHadDinner = isPastCutoff;
        } else {
          newHadDinner = true;
        }
        break;
      case MealDisplayStatus.onLeave:
      case MealDisplayStatus.off:
        newHadDinner = true;
        newDinnerCancelled = false;
        break;
    }

    await _upsertMealEntry(
      customerId: customerId,
      now: currentNow,
      defaultLunch: defaultLunch,
      defaultDinner: defaultDinner,
      hadDinner: newHadDinner,
      dinnerCancelled: newDinnerCancelled,
    );
  }

  /// Explicitly mark Lunch served (override leave or manual entry).
  Future<void> markLunchServed(String customerId, {DateTime? now}) async {
    final currentNow = now ?? DateTime.now();
    final profile = _shopRepo.getProfile();
    await _upsertMealEntry(
      customerId: customerId,
      now: currentNow,
      defaultLunch:
          profile?.defaultLunchPricePaisa ?? AppConstants.defaultLunchPricePaisa,
      defaultDinner: profile?.defaultDinnerPricePaisa ??
          AppConstants.defaultDinnerPricePaisa,
      hadLunch: true,
      lunchCancelled: false,
    );
  }

  /// Explicitly mark Dinner served (override leave or manual entry).
  Future<void> markDinnerServed(String customerId, {DateTime? now}) async {
    final currentNow = now ?? DateTime.now();
    final profile = _shopRepo.getProfile();
    await _upsertMealEntry(
      customerId: customerId,
      now: currentNow,
      defaultLunch:
          profile?.defaultLunchPricePaisa ?? AppConstants.defaultLunchPricePaisa,
      defaultDinner: profile?.defaultDinnerPricePaisa ??
          AppConstants.defaultDinnerPricePaisa,
      hadDinner: true,
      dinnerCancelled: false,
    );
  }

  Future<void> _upsertMealEntry({
    required String customerId,
    required DateTime now,
    required int defaultLunch,
    required int defaultDinner,
    bool? hadLunch,
    bool? lunchCancelled,
    bool? hadDinner,
    bool? dinnerCancelled,
  }) async {
    final existing = _mealEntriesMap[customerId];
    if (existing != null) {
      if (hadLunch != null) existing.hadLunch = hadLunch;
      if (lunchCancelled != null) existing.lunchCancelled = lunchCancelled;
      if (hadDinner != null) existing.hadDinner = hadDinner;
      if (dinnerCancelled != null) existing.dinnerCancelled = dinnerCancelled;
      existing.updatedAt = now;

      if (existing.hadLunch && existing.lunchPricePaisa <= 0) {
        existing.lunchPricePaisa = defaultLunch;
      }
      if (existing.hadDinner && existing.dinnerPricePaisa <= 0) {
        existing.dinnerPricePaisa = defaultDinner;
      }

      await _mealRepo.updateMealEntry(existing);
      _mealEntriesMap[customerId] = existing;
    } else {
      final newEntry = MealEntry(
        id: _uuid.v4(),
        customerId: customerId,
        date: _selectedDate,
        hadLunch: hadLunch ?? false,
        hadDinner: hadDinner ?? false,
        lunchPricePaisa: defaultLunch,
        dinnerPricePaisa: defaultDinner,
        lunchCancelled: lunchCancelled ?? false,
        dinnerCancelled: dinnerCancelled ?? false,
        createdAt: now,
        updatedAt: now,
      );
      await _mealRepo.addMealEntry(newEntry);
      _mealEntriesMap[customerId] = newEntry;
    }
    notifyListeners();
  }

  /// Bulk action: mark all provided active customers as hadLunch = true (or cancel all).
  Future<void> bulkSetLunch(List<Customer> customers, bool hadLunch) async {
    final profile = _shopRepo.getProfile();
    final defaultLunch =
        profile?.defaultLunchPricePaisa ?? AppConstants.defaultLunchPricePaisa;
    final defaultDinner = profile?.defaultDinnerPricePaisa ??
        AppConstants.defaultDinnerPricePaisa;
    final now = DateTime.now();

    for (final customer in customers) {
      final existing = _mealEntriesMap[customer.id];
      if (existing != null) {
        final targetCancelled = !hadLunch && customer.autoLunch;
        if (existing.hadLunch != hadLunch ||
            existing.lunchCancelled != targetCancelled) {
          existing.hadLunch = hadLunch;
          existing.lunchCancelled = targetCancelled;
          existing.updatedAt = now;
          if (hadLunch && existing.lunchPricePaisa <= 0) {
            existing.lunchPricePaisa = defaultLunch;
          }
          await _mealRepo.updateMealEntry(existing);
        }
      } else if (hadLunch || customer.autoLunch) {
        final newEntry = MealEntry(
          id: _uuid.v4(),
          customerId: customer.id,
          date: _selectedDate,
          hadLunch: hadLunch,
          hadDinner: false,
          lunchPricePaisa: defaultLunch,
          dinnerPricePaisa: defaultDinner,
          lunchCancelled: !hadLunch && customer.autoLunch,
          createdAt: now,
          updatedAt: now,
        );
        await _mealRepo.addMealEntry(newEntry);
        _mealEntriesMap[customer.id] = newEntry;
      }
    }
    notifyListeners();
  }

  /// Bulk action: mark all provided active customers as hadDinner = true (or cancel all).
  Future<void> bulkSetDinner(List<Customer> customers, bool hadDinner) async {
    final profile = _shopRepo.getProfile();
    final defaultLunch =
        profile?.defaultLunchPricePaisa ?? AppConstants.defaultLunchPricePaisa;
    final defaultDinner = profile?.defaultDinnerPricePaisa ??
        AppConstants.defaultDinnerPricePaisa;
    final now = DateTime.now();

    for (final customer in customers) {
      final existing = _mealEntriesMap[customer.id];
      if (existing != null) {
        final targetCancelled = !hadDinner && customer.autoDinner;
        if (existing.hadDinner != hadDinner ||
            existing.dinnerCancelled != targetCancelled) {
          existing.hadDinner = hadDinner;
          existing.dinnerCancelled = targetCancelled;
          existing.updatedAt = now;
          if (hadDinner && existing.dinnerPricePaisa <= 0) {
            existing.dinnerPricePaisa = defaultDinner;
          }
          await _mealRepo.updateMealEntry(existing);
        }
      } else if (hadDinner || customer.autoDinner) {
        final newEntry = MealEntry(
          id: _uuid.v4(),
          customerId: customer.id,
          date: _selectedDate,
          hadLunch: false,
          hadDinner: hadDinner,
          lunchPricePaisa: defaultLunch,
          dinnerPricePaisa: defaultDinner,
          dinnerCancelled: !hadDinner && customer.autoDinner,
          createdAt: now,
          updatedAt: now,
        );
        await _mealRepo.addMealEntry(newEntry);
        _mealEntriesMap[customer.id] = newEntry;
      }
    }
    notifyListeners();
  }

  /// Bulk action: cancel/clear all meal records for the selected day for these customers.
  Future<void> clearDayMeals(List<Customer> customers) async {
    final profile = _shopRepo.getProfile();
    final defaultLunch =
        profile?.defaultLunchPricePaisa ?? AppConstants.defaultLunchPricePaisa;
    final defaultDinner = profile?.defaultDinnerPricePaisa ??
        AppConstants.defaultDinnerPricePaisa;
    final now = DateTime.now();

    for (final customer in customers) {
      final existing = _mealEntriesMap[customer.id];
      if (existing != null) {
        existing.hadLunch = false;
        existing.hadDinner = false;
        existing.lunchCancelled = customer.autoLunch;
        existing.dinnerCancelled = customer.autoDinner;
        existing.updatedAt = now;
        await _mealRepo.updateMealEntry(existing);
      } else if (customer.autoLunch || customer.autoDinner) {
        final newEntry = MealEntry(
          id: _uuid.v4(),
          customerId: customer.id,
          date: _selectedDate,
          hadLunch: false,
          hadDinner: false,
          lunchPricePaisa: defaultLunch,
          dinnerPricePaisa: defaultDinner,
          lunchCancelled: customer.autoLunch,
          dinnerCancelled: customer.autoDinner,
          createdAt: now,
          updatedAt: now,
        );
        await _mealRepo.addMealEntry(newEntry);
        _mealEntriesMap[customer.id] = newEntry;
      }
    }
    notifyListeners();
  }

  // ── Extra Items Operations ───────────────────────────────────────────────

  /// Add or increment an extra menu item order for a customer on selected date.
  Future<void> addExtraItem({
    required String customerId,
    required MenuItem item,
    int quantity = 1,
    String? notes,
  }) async {
    final existingList = _extraEntriesMap[customerId] ?? [];
    final matchingIndex =
        existingList.indexWhere((e) => e.menuItemId == item.id);
    final now = DateTime.now();

    if (matchingIndex != -1) {
      final entry = existingList[matchingIndex];
      entry.quantity += quantity;
      entry.updatedAt = now;
      if (notes != null && notes.isNotEmpty) entry.notes = notes;
      await _extraRepo.updateEntry(entry);
    } else {
      final newEntry = AdditionalItemEntry(
        id: _uuid.v4(),
        customerId: customerId,
        menuItemId: item.id,
        menuItemName: item.name,
        date: _selectedDate,
        quantity: quantity,
        unitPricePaisa: item.pricePaisa, // Snapshot current menu price
        notes: notes,
        createdAt: now,
        updatedAt: now,
      );
      await _extraRepo.addEntry(newEntry);
      _extraEntriesMap.putIfAbsent(customerId, () => []).add(newEntry);
    }
    notifyListeners();
  }

  /// Update the quantity of an existing extra item entry. If <= 0, deletes it.
  Future<void> setExtraItemQuantity(
      String customerId, String entryId, int newQuantity) async {
    final list = _extraEntriesMap[customerId];
    if (list == null) return;

    final index = list.indexWhere((e) => e.id == entryId);
    if (index == -1) return;

    if (newQuantity <= 0) {
      await _extraRepo.deleteEntry(entryId);
      list.removeAt(index);
    } else {
      final entry = list[index];
      entry.quantity = newQuantity;
      entry.updatedAt = DateTime.now();
      await _extraRepo.updateEntry(entry);
    }
    notifyListeners();
  }

  /// Remove an extra item entry completely.
  Future<void> deleteExtraItem(String customerId, String entryId) async {
    await _extraRepo.deleteEntry(entryId);
    _extraEntriesMap[customerId]?.removeWhere((e) => e.id == entryId);
    notifyListeners();
  }
}
