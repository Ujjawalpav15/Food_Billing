import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:food_billing/core/theme/app_theme.dart';
import 'package:food_billing/data/models/models.dart';
import 'package:food_billing/data/repositories/additional_item_entry_repository.dart';
import 'package:food_billing/data/repositories/adjustment_repository.dart';
import 'package:food_billing/data/repositories/customer_repository.dart';
import 'package:food_billing/data/repositories/meal_entry_repository.dart';
import 'package:food_billing/data/repositories/meal_leave_repository.dart';
import 'package:food_billing/data/repositories/monthly_bill_repository.dart';
import 'package:food_billing/data/repositories/payment_repository.dart';
import 'package:food_billing/data/repositories/shop_profile_repository.dart';
import 'package:food_billing/domain/meal_auto_sync_service.dart';
import 'package:food_billing/providers/customer_provider.dart';
import 'package:food_billing/providers/daily_entry_provider.dart';
import 'package:food_billing/providers/meal_leave_provider.dart';
import 'package:food_billing/providers/monthly_bill_provider.dart';
import 'package:food_billing/providers/payment_provider.dart';
import 'package:food_billing/screens/daily_entry/daily_entry_screen.dart';
import 'package:food_billing/services/backup_service.dart';

class _FakeCustomerRepo implements CustomerRepository {
  final Map<String, Customer> _storage = {};

  @override
  Future<void> addCustomer(Customer customer) async {
    _storage[customer.id] = customer;
  }

  @override
  Future<void> updateCustomer(Customer customer) async {
    _storage[customer.id] = customer;
  }

  @override
  Future<void> deactivateCustomer(String id) async {
    final c = _storage[id];
    if (c != null) {
      c.isActive = false;
    }
  }

  @override
  Future<void> activateCustomer(String id) async {
    final c = _storage[id];
    if (c != null) {
      c.isActive = true;
    }
  }

  @override
  Customer? getCustomer(String id) => _storage[id];

  @override
  List<Customer> getAllCustomers() => _storage.values.toList();

  @override
  List<Customer> getActiveCustomers() =>
      _storage.values.where((c) => c.isActive).toList();

  @override
  List<Customer> searchCustomers(String query) =>
      _storage.values.where((c) => c.name.contains(query)).toList();

  @override
  bool hasHistory(String customerId) => false;

  @override
  Future<void> deleteCustomer(String id) async {
    _storage.remove(id);
  }

  @override
  Stream<BoxEvent> watchAll() => const Stream.empty();
}

class _FakeMealRepo implements MealEntryRepository {
  final Map<String, MealEntry> _storage = {};

  @override
  Future<void> addMealEntry(MealEntry entry) async {
    _storage[entry.id] = entry;
  }

  @override
  Future<void> updateMealEntry(MealEntry entry) async {
    _storage[entry.id] = entry;
  }

  @override
  Future<void> deleteMealEntry(String id) async {
    _storage.remove(id);
  }

  @override
  MealEntry? getMealEntry(String id) => _storage[id];

  @override
  MealEntry? findMealEntryForDate(String customerId, DateTime date) {
    final dateOnly = DateTime(date.year, date.month, date.day);
    for (final e in _storage.values) {
      if (e.customerId == customerId &&
          DateTime(e.date.year, e.date.month, e.date.day) == dateOnly) {
        return e;
      }
    }
    return null;
  }

  @override
  List<MealEntry> getMealEntriesForCustomer(String customerId) =>
      _storage.values.where((e) => e.customerId == customerId).toList();

  @override
  List<MealEntry> getMealEntriesForMonth(
          String customerId, int year, int month) =>
      _storage.values
          .where((e) =>
              e.customerId == customerId &&
              e.date.year == year &&
              e.date.month == month)
          .toList();

  @override
  List<MealEntry> getMealEntriesForDay(DateTime date) {
    final dateOnly = DateTime(date.year, date.month, date.day);
    return _storage.values
        .where((e) =>
            DateTime(e.date.year, e.date.month, e.date.day) == dateOnly)
        .toList();
  }

  @override
  Stream<BoxEvent> watchAll() => const Stream.empty();
}

class _FakeLeaveRepo implements MealLeaveRepository {
  final Map<String, MealLeave> _storage = {};

  @override
  Future<void> addLeave(MealLeave leave) async {
    _storage[leave.id] = leave;
  }

  @override
  Future<void> updateLeave(MealLeave leave) async {
    _storage[leave.id] = leave;
  }

  @override
  Future<void> deleteLeave(String id) async {
    _storage.remove(id);
  }

  @override
  MealLeave? getLeave(String id) => _storage[id];

  @override
  List<MealLeave> getAllLeaves() => _storage.values.toList();

  @override
  List<MealLeave> getLeavesForCustomer(String customerId) =>
      _storage.values.where((l) => l.customerId == customerId).toList();

  @override
  List<MealLeave> getLeavesForDate(DateTime date) =>
      _storage.values.where((l) => l.coversDate(date)).toList();

  @override
  MealLeave? getLeaveForMeal(String customerId, DateTime date,
      {required bool isLunch}) {
    for (final l in _storage.values) {
      if (l.customerId != customerId) continue;
      if (!l.coversDate(date)) continue;
      if (isLunch && l.cancelLunch) return l;
      if (!isLunch && l.cancelDinner) return l;
    }
    return null;
  }

  @override
  bool isMealOnLeave(String customerId, DateTime date,
          {required bool isLunch}) =>
      getLeaveForMeal(customerId, date, isLunch: isLunch) != null;

  @override
  Stream<BoxEvent> watchAll() => const Stream.empty();
}

class _FakeExtraRepo implements AdditionalItemEntryRepository {
  @override
  Future<void> addEntry(AdditionalItemEntry entry) async {}
  @override
  Future<void> updateEntry(AdditionalItemEntry entry) async {}
  @override
  Future<void> deleteEntry(String id) async {}
  @override
  AdditionalItemEntry? getEntry(String id) => null;
  @override
  List<AdditionalItemEntry> getEntriesForCustomer(String customerId) => [];
  @override
  List<AdditionalItemEntry> getEntriesForMonth(
          String customerId, int year, int month) =>
      [];
  @override
  List<AdditionalItemEntry> getEntriesForDay(
          String customerId, DateTime date) =>
      [];
  @override
  List<AdditionalItemEntry> getAllEntriesForDay(DateTime date) => [];
  @override
  Stream<BoxEvent> watchAll() => const Stream.empty();
}

class _FakeShopRepo implements ShopProfileRepository {
  ShopProfile? _profile;
  _FakeShopRepo(this._profile);

  @override
  ShopProfile? getProfile() => _profile;
  @override
  bool get isSetUp => _profile != null;
  @override
  Future<void> saveProfile(ShopProfile profile) async {
    _profile = profile;
  }

  @override
  Stream<BoxEvent> watch() => const Stream.empty();
}

class _FakeBillRepo implements MonthlyBillRepository {
  final Map<String, MonthlyBill> _bills = {};

  void putBill(MonthlyBill bill) {
    _bills['${bill.customerId}_${bill.billingYear}_${bill.billingMonth}'] =
        bill;
  }

  @override
  MonthlyBill? getBillForMonth(String customerId, int year, int month) =>
      _bills['${customerId}_${year}_$month'];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAdjustmentRepo implements AdjustmentRepository {
  @override
  List<Adjustment> getAdjustmentsForCustomer(String customerId) => [];
  @override
  List<Adjustment> getAdjustmentsForMonth(
          String customerId, int year, int month) =>
      [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePaymentRepo implements PaymentRepository {
  @override
  List<Payment> getAllPayments() => [];
  @override
  List<Payment> getPaymentsForCustomer(String customerId) => [];
  @override
  List<Payment> getPaymentsForMonth(String customerId, int year, int month) =>
      [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('MealAutoSyncService', () {
    late _FakeCustomerRepo customerRepo;
    late _FakeMealRepo mealRepo;
    late _FakeLeaveRepo leaveRepo;
    late _FakeShopRepo shopRepo;
    late _FakeBillRepo billRepo;
    late MealAutoSyncService syncService;

    setUp(() {
      customerRepo = _FakeCustomerRepo();
      mealRepo = _FakeMealRepo();
      leaveRepo = _FakeLeaveRepo();
      billRepo = _FakeBillRepo();
      shopRepo = _FakeShopRepo(
        ShopProfile(
          id: 'shop-1',
          ownerName: 'Owner',
          shopName: 'Test Mess',
          address: 'KTM',
          phoneNumber: '9800000000',
          defaultLunchPricePaisa: 8500,
          defaultDinnerPricePaisa: 9500,
          lunchAutoBillHour: 14, // 2:00 PM
          lunchAutoBillMinute: 0,
          dinnerAutoBillHour: 21, // 9:00 PM
          dinnerAutoBillMinute: 0,
          autoBillingStartDate: DateTime(2026, 12, 1),
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      );

      syncService = MealAutoSyncService(
        customerRepo: customerRepo,
        mealRepo: mealRepo,
        leaveRepo: leaveRepo,
        shopRepo: shopRepo,
        billRepo: billRepo,
      );
    });

    test('Does not auto-bill before meal cutoff times', () async {
      await customerRepo.addCustomer(
        Customer(
          id: 'c1',
          name: 'Ram',
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      );

      final changed =
          await syncService.syncMeals(now: DateTime(2026, 12, 1, 11, 30));
      expect(changed, isFalse);
      expect(mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 1)), isNull);
    });

    test('Auto-bills Lunch after 2:00 PM and Dinner after 9:00 PM', () async {
      await customerRepo.addCustomer(
        Customer(
          id: 'c1',
          name: 'Ram',
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      );

      // At 2:05 PM: only Lunch is auto-billed
      final changed1 =
          await syncService.syncMeals(now: DateTime(2026, 12, 1, 14, 5));
      expect(changed1, isTrue);
      var entry = mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 1))!;
      expect(entry.hadLunch, isTrue);
      expect(entry.hadDinner, isFalse);
      expect(entry.lunchPricePaisa, 8500);

      // At 9:05 PM: Dinner is also auto-billed
      final changed2 =
          await syncService.syncMeals(now: DateTime(2026, 12, 1, 21, 5));
      expect(changed2, isTrue);
      entry = mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 1))!;
      expect(entry.hadLunch, isTrue);
      expect(entry.hadDinner, isTrue);
      expect(entry.dinnerPricePaisa, 9500);
    });

    test('Respects explicit pre-cancellation and never overwrites it after cutoff',
        () async {
      await customerRepo.addCustomer(
        Customer(
          id: 'c1',
          name: 'Sita',
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      );

      // Owner pre-cancels Lunch at 10:00 AM
      await mealRepo.addMealEntry(
        MealEntry(
          id: 'm1',
          customerId: 'c1',
          date: DateTime(2026, 12, 1),
          hadLunch: false,
          hadDinner: false,
          lunchPricePaisa: 8500,
          dinnerPricePaisa: 9500,
          lunchCancelled: true,
          createdAt: DateTime(2026, 12, 1, 10, 0),
          updatedAt: DateTime(2026, 12, 1, 10, 0),
        ),
      );

      // Sync runs at 10:00 PM
      await syncService.syncMeals(now: DateTime(2026, 12, 1, 22, 0));

      final entry = mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 1))!;
      expect(entry.hadLunch, isFalse);
      expect(entry.lunchCancelled, isTrue);
      expect(entry.hadDinner, isTrue);
    });

    test('Respects per-customer autoLunch / autoDinner toggles', () async {
      await customerRepo.addCustomer(
        Customer(
          id: 'c_dinner_only',
          name: 'Hari',
          autoLunch: false,
          autoDinner: true,
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      );

      await syncService.syncMeals(now: DateTime(2026, 12, 1, 22, 0));

      final entry = mealRepo.findMealEntryForDate(
          'c_dinner_only', DateTime(2026, 12, 1))!;
      expect(entry.hadLunch, isFalse);
      expect(entry.hadDinner, isTrue);
    });

    test('Backfills missed days from autoBillingStartDate and skips leave dates',
        () async {
      await customerRepo.addCustomer(
        Customer(
          id: 'c1',
          name: 'Gita',
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      );

      // Leave from Dec 2 to Dec 3 for both meals
      await leaveRepo.addLeave(
        MealLeave(
          id: 'l1',
          customerId: 'c1',
          startDate: DateTime(2026, 12, 2),
          endDate: DateTime(2026, 12, 3),
          cancelLunch: true,
          cancelDinner: true,
          reason: 'Vacation',
          createdAt: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 1),
        ),
      );

      // Sync on Dec 4 at 10:00 PM
      await syncService.syncMeals(now: DateTime(2026, 12, 4, 22, 0));

      expect(mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 1))?.hadLunch,
          isTrue);
      expect(mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 2)), isNull);
      expect(mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 3)), isNull);
      expect(mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 4))?.hadLunch,
          isTrue);
      expect(
          mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 4))?.hadDinner,
          isTrue);
    });

    test('Customer added mid-day after Lunch cutoff does not auto-bill Lunch on day 1',
        () async {
      await customerRepo.addCustomer(
        Customer(
          id: 'c_new',
          name: 'New Student',
          createdAt: DateTime(2026, 12, 1, 15, 30), // 3:30 PM
          updatedAt: DateTime(2026, 12, 1, 15, 30),
          autoBillingStartDate: DateTime(2026, 12, 1, 15, 30),
        ),
      );

      await syncService.syncMeals(now: DateTime(2026, 12, 1, 22, 0));

      final entry =
          mealRepo.findMealEntryForDate('c_new', DateTime(2026, 12, 1))!;
      expect(entry.hadLunch, isFalse);
      expect(entry.hadDinner, isTrue);
    });

    test('Initializes autoBillingStartDate to today when null (no retroactive history billing)',
        () async {
      shopRepo.getProfile()!.autoBillingStartDate = null;
      await customerRepo.addCustomer(
        Customer(
          id: 'c_old',
          name: 'Existing Student',
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
      );

      await syncService.syncMeals(now: DateTime(2026, 12, 1, 22, 0));

      // Nov 30 should NOT be created; Dec 1 SHOULD be billed.
      expect(
          mealRepo.findMealEntryForDate('c_old', DateTime(2026, 11, 30)), isNull);
      expect(
          mealRepo.findMealEntryForDate('c_old', DateTime(2026, 12, 1))?.hadLunch,
          isTrue);
    });

    test('Does not modify finalized monthly bill period', () async {
      await customerRepo.addCustomer(
        Customer(
          id: 'c1',
          name: 'Ram',
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      );

      billRepo.putBill(
        MonthlyBill(
          id: 'b1',
          customerId: 'c1',
          billingYear: 2026,
          billingMonth: 12,
          lunchCount: 0,
          lunchTotalPaisa: 0,
          dinnerCount: 0,
          dinnerTotalPaisa: 0,
          additionalItemsTotalPaisa: 0,
          adjustmentsTotalPaisa: 0,
          previousBalancePaisa: 0,
          paymentsReceivedPaisa: 0,
          status: BillStatus.finalized,
          createdAt: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 1),
        ),
      );

      final changed =
          await syncService.syncMeals(now: DateTime(2026, 12, 1, 22, 0));
      expect(changed, isFalse);
      expect(mealRepo.findMealEntryForDate('c1', DateTime(2026, 12, 1)), isNull);
    });
  });

  group('DailyEntryProvider + MealLeaveProvider Auto-Billing UX', () {
    test('Scheduled -> Cancelled -> Restored transitions work before and after cutoff',
        () async {
      final customerRepo = _FakeCustomerRepo();
      final mealRepo = _FakeMealRepo();
      final leaveRepo = _FakeLeaveRepo();
      final extraRepo = _FakeExtraRepo();
      final shopRepo = _FakeShopRepo(
        ShopProfile(
          id: 'shop-1',
          ownerName: 'Owner',
          shopName: 'Test Mess',
          address: 'KTM',
          phoneNumber: '9800000000',
          lunchAutoBillHour: 14,
          lunchAutoBillMinute: 0,
          dinnerAutoBillHour: 21,
          dinnerAutoBillMinute: 0,
          autoBillingStartDate: DateTime(2026, 12, 1),
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      );

      final customer = Customer(
        id: 'c1',
        name: 'Ram',
        createdAt: DateTime(2026, 11, 1),
        updatedAt: DateTime(2026, 11, 1),
      );
      await customerRepo.addCustomer(customer);

      final syncService = MealAutoSyncService(
        customerRepo: customerRepo,
        mealRepo: mealRepo,
        leaveRepo: leaveRepo,
        shopRepo: shopRepo,
      );

      final dailyProvider = DailyEntryProvider(
        mealRepo: mealRepo,
        extraRepo: extraRepo,
        shopRepo: shopRepo,
        customerRepo: customerRepo,
        leaveRepo: leaveRepo,
        syncService: syncService,
      );
      dailyProvider.setSelectedDate(DateTime(2026, 12, 1));

      final morning = DateTime(2026, 12, 1, 10, 0);
      expect(dailyProvider.getLunchStatus(customer, now: morning),
          MealDisplayStatus.scheduled);

      // Cancel in morning
      await dailyProvider.toggleLunch('c1', customer: customer, now: morning);
      expect(dailyProvider.getLunchStatus(customer, now: morning),
          MealDisplayStatus.cancelled);

      // Restore in morning -> back to scheduled (not billed yet)
      await dailyProvider.toggleLunch('c1', customer: customer, now: morning);
      expect(dailyProvider.getLunchStatus(customer, now: morning),
          MealDisplayStatus.scheduled);
      expect(dailyProvider.totalLunchCount, 0);

      // After cutoff -> sync bills it, then tap cancels, tap restores immediately to billed
      final afternoon = DateTime(2026, 12, 1, 15, 0);
      await dailyProvider.syncAndReload(now: afternoon);
      expect(dailyProvider.getLunchStatus(customer, now: afternoon),
          MealDisplayStatus.billed);
      expect(dailyProvider.totalLunchCount, 1);

      // Cancel billed meal
      await dailyProvider.toggleLunch('c1', customer: customer, now: afternoon);
      expect(dailyProvider.getLunchStatus(customer, now: afternoon),
          MealDisplayStatus.cancelled);
      expect(dailyProvider.totalLunchCount, 0);

      // Restore after cutoff -> immediately billed again
      await dailyProvider.toggleLunch('c1', customer: customer, now: afternoon);
      expect(dailyProvider.getLunchStatus(customer, now: afternoon),
          MealDisplayStatus.billed);
      expect(dailyProvider.totalLunchCount, 1);

      // Scheduling a leave cancels the already-billed entry immediately
      final leaveProvider = MealLeaveProvider(
        leaveRepo: leaveRepo,
        syncService: syncService,
      );
      await leaveProvider.addLeave(
        customerId: 'c1',
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 3),
        cancelLunch: true,
        cancelDinner: false,
        reason: 'Trip',
      );
      await dailyProvider.reload();
      expect(dailyProvider.getLunchStatus(customer, now: afternoon),
          MealDisplayStatus.onLeave);
      expect(dailyProvider.totalLunchCount, 0);

      // Deleting the leave re-syncs and restores auto-billing
      final leaveId = leaveProvider.allLeaves.first.id;
      await leaveProvider.deleteLeave(leaveId, now: afternoon);
      await dailyProvider.reload();
      expect(dailyProvider.getLunchStatus(customer, now: afternoon),
          MealDisplayStatus.billed);
      expect(dailyProvider.totalLunchCount, 1);
    });
  });

  group('BackupService Compatibility', () {
    test('Validates backup payload containing mealLeaves', () {
      const backupService = BackupService();
      final jsonStr = jsonEncode({
        'app': 'Mess Billing Manager',
        'schemaVersion': 1,
        'exportedAt': '2026-12-01T12:00:00.000Z',
        'data': {
          'shopProfile': {'shopName': 'Test Mess'},
          'customers': [],
          'menuItems': [],
          'mealEntries': [],
          'mealLeaves': [
            {
              'id': 'lv1',
              'customerId': 'c1',
              'startDate': '2026-12-01T00:00:00.000Z',
              'endDate': '2026-12-03T00:00:00.000Z',
              'cancelLunch': true,
              'cancelDinner': true,
              'reason': 'Holiday',
              'createdAt': '2026-12-01T00:00:00.000Z',
              'updatedAt': '2026-12-01T00:00:00.000Z',
            }
          ],
          'additionalItemEntries': [],
          'payments': [],
          'adjustments': [],
          'monthlyBills': [],
          'auditEntries': [],
        },
      });

      final result = backupService.validateBackup(jsonStr);
      expect(result.isValid, isTrue);
      expect(result.metadata!.mealLeaveCount, 1);
    });
  });

  group('DailyEntryScreen Widget', () {
    testWidgets('Renders Lunch & Dinner controls without overflow on 320px width',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final now = DateTime.now();
      final customerRepo = _FakeCustomerRepo();
      await customerRepo.addCustomer(
        Customer(
          id: 'c1',
          name: 'Aayush Shrestha',
          notes: 'Room 204',
          createdAt: now,
          updatedAt: now,
        ),
      );
      final mealRepo = _FakeMealRepo();
      final leaveRepo = _FakeLeaveRepo();
      final extraRepo = _FakeExtraRepo();
      final shopRepo = _FakeShopRepo(
        ShopProfile(
          id: 's1',
          ownerName: 'Owner',
          shopName: 'Test Mess',
          address: 'KTM',
          phoneNumber: '9800000000',
          autoBillingStartDate: DateTime(now.year, now.month, now.day),
          createdAt: now,
          updatedAt: now,
        ),
      );
      final billRepo = _FakeBillRepo();
      final adjustmentRepo = _FakeAdjustmentRepo();
      final paymentRepo = _FakePaymentRepo();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(
                create: (_) => CustomerProvider(customerRepo)),
            ChangeNotifierProvider(
                create: (_) => MealLeaveProvider(leaveRepo: leaveRepo)),
            ChangeNotifierProvider(
              create: (_) => DailyEntryProvider(
                mealRepo: mealRepo,
                extraRepo: extraRepo,
                shopRepo: shopRepo,
                customerRepo: customerRepo,
                leaveRepo: leaveRepo,
              ),
            ),
            ChangeNotifierProvider(
              create: (_) => MonthlyBillProvider(
                billRepo: billRepo,
                mealRepo: mealRepo,
                extraRepo: extraRepo,
                adjustmentRepo: adjustmentRepo,
                paymentRepo: paymentRepo,
                customerRepo: customerRepo,
                shopRepo: shopRepo,
              ),
            ),
            ChangeNotifierProvider(
              create: (_) => PaymentProvider(
                paymentRepo: paymentRepo,
                customerRepo: customerRepo,
                mealRepo: mealRepo,
                extraRepo: extraRepo,
                adjustmentRepo: adjustmentRepo,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DailyEntryScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('Dinner'), findsOneWidget);
      expect(find.text('Leave'), findsOneWidget);
      expect(find.text('Breakfast'), findsNothing);
    });
  });
}
