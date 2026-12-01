import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/meal_auto_sync_service.dart';
import '../providers/daily_entry_provider.dart';
import '../providers/monthly_bill_provider.dart';
import '../providers/payment_provider.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/daily_entry/daily_entry_screen.dart';
import '../screens/customers/customers_screen.dart';
import '../screens/billing/billing_screen.dart';
import '../screens/settings/settings_screen.dart';

/// The main shell widget containing the bottom navigation bar.
/// Uses [IndexedStack] to preserve widget state across tab switches.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  Timer? _autoSyncTimer;

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.dashboard_outlined),
      selectedIcon: Icon(Icons.dashboard),
      label: 'Dashboard',
    ),
    NavigationDestination(
      icon: Icon(Icons.edit_calendar_outlined),
      selectedIcon: Icon(Icons.edit_calendar),
      label: 'Daily Entry',
    ),
    NavigationDestination(
      icon: Icon(Icons.people_outlined),
      selectedIcon: Icon(Icons.people),
      label: 'Customers',
    ),
    NavigationDestination(
      icon: Icon(Icons.receipt_long_outlined),
      selectedIcon: Icon(Icons.receipt_long),
      label: 'Bills',
    ),
    NavigationDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: 'Settings',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _autoSyncTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _runAutoSync(),
    );
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _runAutoSync();
    }
  }

  T? _tryRead<T>() {
    try {
      return Provider.of<T>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _runAutoSync() async {
    if (!mounted) return;
    final syncService = _tryRead<MealAutoSyncService>();
    if (syncService == null) return;
    final changed = await syncService.syncMeals();
    if (!mounted || !changed) return;

    await _tryRead<DailyEntryProvider>()?.reload();
    _tryRead<MonthlyBillProvider>()?.loadBills();
    _tryRead<PaymentProvider>()?.loadPayments();
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      DashboardScreen(
        onNavigateToTab: (index) {
          setState(() => _selectedIndex = index);
        },
      ),
      const DailyEntryScreen(),
      const CustomersScreen(),
      const BillingScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
          _runAutoSync();
        },
        destinations: _destinations,
      ),
    );
  }
}
