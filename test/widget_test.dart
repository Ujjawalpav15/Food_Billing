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
import 'package:food_billing/providers/customer_provider.dart';
import 'package:food_billing/providers/daily_entry_provider.dart';
import 'package:food_billing/providers/meal_leave_provider.dart';
import 'package:food_billing/providers/monthly_bill_provider.dart';
import 'package:food_billing/providers/payment_provider.dart';
import 'package:food_billing/providers/shop_profile_provider.dart';
import 'package:food_billing/screens/onboarding/onboarding_screen.dart';
import 'package:food_billing/widgets/main_shell.dart';

class _FakeShopProfileProvider extends ChangeNotifier
    implements ShopProfileProvider {
  final bool _isSetUp;
  final ShopProfile? _profile;

  _FakeShopProfileProvider({bool isSetUp = false, ShopProfile? profile})
      : _isSetUp = isSetUp,
        _profile = profile;

  @override
  bool get isSetUp => _isSetUp;

  @override
  ShopProfile? get shopProfile => _profile;

  @override
  bool get isLoading => false;

  @override
  String? get errorMessage => null;

  @override
  Future<bool> createProfile({
    required String shopName,
    required String ownerName,
    required String phoneNumber,
    required String address,
    int lunchPricePaisa = 8500,
    int dinnerPricePaisa = 8500,
    int lunchAutoBillHour = 14,
    int lunchAutoBillMinute = 0,
    int dinnerAutoBillHour = 21,
    int dinnerAutoBillMinute = 0,
  }) async => true;

  @override
  Future<bool> updateProfile({
    required String shopName,
    required String ownerName,
    required String phoneNumber,
    required String address,
    int? lunchPricePaisa,
    int? dinnerPricePaisa,
    int? lunchAutoBillHour,
    int? lunchAutoBillMinute,
    int? dinnerAutoBillHour,
    int? dinnerAutoBillMinute,
    String? logoPath,
  }) async => true;

  @override
  Future<void> reload() async {}

  @override
  void clearError() {}
}

class _FakeShopRepo implements ShopProfileRepository {
  @override
  ShopProfile? getProfile() => null;
  @override
  bool get isSetUp => false;
  @override
  Future<void> saveProfile(ShopProfile profile) async {}
  @override
  Stream<BoxEvent> watch() => const Stream.empty();
}

class _FakeCustomerRepo implements CustomerRepository {
  @override
  List<Customer> getAllCustomers() => [];
  @override
  List<Customer> getActiveCustomers() => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMealRepo implements MealEntryRepository {
  @override
  List<MealEntry> getMealEntriesForDay(DateTime date) => [];
  @override
  List<MealEntry> getMealEntriesForCustomer(String id) => [];
  @override
  List<MealEntry> getMealEntriesForMonth(String id, int y, int m) => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLeaveRepo implements MealLeaveRepository {
  @override
  List<MealLeave> getAllLeaves() => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeExtraRepo implements AdditionalItemEntryRepository {
  @override
  List<AdditionalItemEntry> getAllEntriesForDay(DateTime date) => [];
  @override
  List<AdditionalItemEntry> getEntriesForCustomer(String id) => [];
  @override
  List<AdditionalItemEntry> getEntriesForMonth(String id, int y, int m) => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAdjustmentRepo implements AdjustmentRepository {
  @override
  List<Adjustment> getAdjustmentsForCustomer(String id) => [];
  @override
  List<Adjustment> getAdjustmentsForMonth(String id, int y, int m) => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePaymentRepo implements PaymentRepository {
  @override
  List<Payment> getAllPayments() => [];
  @override
  List<Payment> getPaymentsForCustomer(String id) => [];
  @override
  List<Payment> getPaymentsForMonth(String id, int y, int m) => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBillRepo implements MonthlyBillRepository {
  @override
  MonthlyBill? getBillForMonth(String id, int y, int m) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrap(Widget child, {bool isSetUp = false}) {
  final shopRepo = _FakeShopRepo();
  final customerRepo = _FakeCustomerRepo();
  final mealRepo = _FakeMealRepo();
  final leaveRepo = _FakeLeaveRepo();
  final extraRepo = _FakeExtraRepo();
  final adjustmentRepo = _FakeAdjustmentRepo();
  final paymentRepo = _FakePaymentRepo();
  final billRepo = _FakeBillRepo();

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ShopProfileProvider>(
        create: (_) => _FakeShopProfileProvider(isSetUp: isSetUp),
      ),
      ChangeNotifierProvider<CustomerProvider>(
        create: (_) => CustomerProvider(customerRepo),
      ),
      ChangeNotifierProvider<MealLeaveProvider>(
        create: (_) => MealLeaveProvider(leaveRepo: leaveRepo),
      ),
      ChangeNotifierProvider<DailyEntryProvider>(
        create: (_) => DailyEntryProvider(
          mealRepo: mealRepo,
          extraRepo: extraRepo,
          shopRepo: shopRepo,
          customerRepo: customerRepo,
          leaveRepo: leaveRepo,
        ),
      ),
      ChangeNotifierProvider<MonthlyBillProvider>(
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
      ChangeNotifierProvider<PaymentProvider>(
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
      home: child,
    ),
  );
}

void main() {
  testWidgets(
    'OnboardingScreen renders app title on first run',
    (WidgetTester tester) async {
      await tester.pumpWidget(_wrap(const OnboardingScreen()));
      await tester.pump();

      expect(find.text('Mess Billing Manager'), findsOneWidget);
      expect(find.text('Step 1 of 3'), findsOneWidget);
    },
  );

  testWidgets(
    'MainShell renders bottom nav with 5 destinations',
    (WidgetTester tester) async {
      await tester.pumpWidget(_wrap(const MainShell(), isSetUp: true));
      await tester.pump();

      expect(find.text('Dashboard'), findsAtLeastNWidgets(1));
      expect(find.text('Daily Entry'), findsAtLeastNWidgets(1));
      expect(find.text('Customers'), findsAtLeastNWidgets(1));
      expect(find.text('Bills'), findsAtLeastNWidgets(1));
      expect(find.text('Settings'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets(
    'MainShell tab switching — tapping Customers shows customer screen',
    (WidgetTester tester) async {
      await tester.pumpWidget(_wrap(const MainShell(), isSetUp: true));
      await tester.pump();

      await tester.tap(find.text('Customers').last);
      await tester.pumpAndSettle();

      expect(find.text('Add Customer'), findsAtLeastNWidgets(1));
    },
  );
}
