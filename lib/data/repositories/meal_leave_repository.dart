import 'package:hive_ce_flutter/hive_flutter.dart';
import '../models/models.dart';
import '../../core/constants/app_constants.dart';

class MealLeaveRepository {
  Box<MealLeave> get _box => Hive.box<MealLeave>(AppConstants.mealLeaveBox);

  Future<void> addLeave(MealLeave leave) async {
    await _box.put(leave.id, leave);
  }

  Future<void> updateLeave(MealLeave leave) async {
    leave.updatedAt = DateTime.now();
    await _box.put(leave.id, leave);
  }

  Future<void> deleteLeave(String id) async {
    await _box.delete(id);
  }

  MealLeave? getLeave(String id) => _box.get(id);

  List<MealLeave> getAllLeaves() => _box.values.toList()
    ..sort((a, b) => b.startDate.compareTo(a.startDate));

  /// Get all leave records for a customer, sorted newest first.
  List<MealLeave> getLeavesForCustomer(String customerId) =>
      _box.values.where((l) => l.customerId == customerId).toList()
        ..sort((a, b) => b.startDate.compareTo(a.startDate));

  /// Get all leave records that cover [date].
  List<MealLeave> getLeavesForDate(DateTime date) =>
      _box.values.where((l) => l.coversDate(date)).toList();

  /// Returns the matching [MealLeave] if [customerId] has leave covering [date]
  /// for the specified meal ([isLunch] == true for Lunch, false for Dinner).
  MealLeave? getLeaveForMeal(
    String customerId,
    DateTime date, {
    required bool isLunch,
  }) {
    for (final l in _box.values) {
      if (l.customerId != customerId) continue;
      if (!l.coversDate(date)) continue;
      if (isLunch && l.cancelLunch) return l;
      if (!isLunch && l.cancelDinner) return l;
    }
    return null;
  }

  /// Returns true if [customerId] is on leave for the specified meal on [date].
  bool isMealOnLeave(
    String customerId,
    DateTime date, {
    required bool isLunch,
  }) =>
      getLeaveForMeal(customerId, date, isLunch: isLunch) != null;

  Stream<BoxEvent> watchAll() => _box.watch();
}
