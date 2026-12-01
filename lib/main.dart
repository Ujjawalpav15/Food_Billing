import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'data/hive_init.dart';
import 'data/repositories/additional_item_entry_repository.dart';
import 'data/repositories/adjustment_repository.dart';
import 'data/repositories/customer_repository.dart';
import 'data/repositories/meal_entry_repository.dart';
import 'data/repositories/meal_leave_repository.dart';
import 'data/repositories/menu_item_repository.dart';
import 'data/repositories/monthly_bill_repository.dart';
import 'data/repositories/payment_repository.dart';
import 'data/repositories/shop_profile_repository.dart';
import 'domain/meal_auto_sync_service.dart';
import 'providers/customer_provider.dart';
import 'providers/daily_entry_provider.dart';
import 'providers/meal_leave_provider.dart';
import 'providers/menu_item_provider.dart';
import 'providers/monthly_bill_provider.dart';
import 'providers/payment_provider.dart';
import 'providers/shop_profile_provider.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'widgets/main_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initHive();

  final customerRepo = CustomerRepository();
  final shopRepo = ShopProfileRepository();
  final menuRepo = MenuItemRepository();
  final mealRepo = MealEntryRepository();
  final leaveRepo = MealLeaveRepository();
  final extraRepo = AdditionalItemEntryRepository();
  final adjustmentRepo = AdjustmentRepository();
  final paymentRepo = PaymentRepository();
  final billRepo = MonthlyBillRepository();

  final syncService = MealAutoSyncService(
    customerRepo: customerRepo,
    mealRepo: mealRepo,
    leaveRepo: leaveRepo,
    shopRepo: shopRepo,
    billRepo: billRepo,
  );

  // Sync due auto-billed meals up to right now before providers load.
  await syncService.syncMeals();

  runApp(
    MultiProvider(
      providers: [
        Provider<MealAutoSyncService>.value(value: syncService),
        ChangeNotifierProvider(
          create: (_) => ShopProfileProvider(shopRepo),
        ),
        ChangeNotifierProvider(
          create: (_) => CustomerProvider(customerRepo),
        ),
        ChangeNotifierProvider(
          create: (_) => MenuItemProvider(menuRepo),
        ),
        ChangeNotifierProvider(
          create: (_) => MealLeaveProvider(
            leaveRepo: leaveRepo,
            syncService: syncService,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => DailyEntryProvider(
            mealRepo: mealRepo,
            extraRepo: extraRepo,
            shopRepo: shopRepo,
            customerRepo: customerRepo,
            leaveRepo: leaveRepo,
            syncService: syncService,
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
            syncService: syncService,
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
      child: const MessBillingApp(),
    ),
  );
}

class MessBillingApp extends StatelessWidget {
  const MessBillingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mess Billing Manager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const _AppRoot(),
    );
  }
}

/// Decides whether to show [OnboardingScreen] or [MainShell] based on
/// whether the shop profile has been set up.
class _AppRoot extends StatelessWidget {
  const _AppRoot();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ShopProfileProvider>();

    if (provider.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return provider.isSetUp ? const MainShell() : const OnboardingScreen();
  }
}
