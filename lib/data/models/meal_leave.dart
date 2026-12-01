import 'package:hive_ce/hive.dart';
import '../../core/constants/app_constants.dart';

part 'meal_leave.g.dart';

/// Represents a scheduled vacation/leave date range for a customer
/// during which Lunch and/or Dinner should not be auto-billed.
@HiveType(typeId: AppConstants.mealLeaveTypeId)
class MealLeave extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String customerId;

  @HiveField(2)
  DateTime startDate; // normalized to midnight

  @HiveField(3)
  DateTime endDate; // normalized to midnight (inclusive)

  @HiveField(4)
  bool cancelLunch;

  @HiveField(5)
  bool cancelDinner;

  @HiveField(6)
  String? reason;

  @HiveField(7)
  DateTime createdAt;

  @HiveField(8)
  DateTime updatedAt;

  MealLeave({
    required this.id,
    required this.customerId,
    required this.startDate,
    required this.endDate,
    this.cancelLunch = true,
    this.cancelDinner = true,
    this.reason,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Returns true if [date] (compared as date-only) falls within [startDate..endDate] inclusive.
  bool coversDate(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    final s = DateTime(startDate.year, startDate.month, startDate.day);
    final e = DateTime(endDate.year, endDate.month, endDate.day);
    return !d.isBefore(s) && !d.isAfter(e);
  }
}
