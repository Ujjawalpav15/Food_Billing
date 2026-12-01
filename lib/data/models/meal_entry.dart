import 'package:hive_ce/hive.dart';
import '../../core/constants/app_constants.dart';

part 'meal_entry.g.dart';

/// Tracks whether a customer had lunch and/or dinner on a given date.
/// lunchPricePaisa and dinnerPricePaisa record the price AT THE TIME of entry.
/// lunchCancelled and dinnerCancelled record explicit cancellations so auto-billing
/// does not re-add cancelled meals.
@HiveType(typeId: AppConstants.mealEntryTypeId)
class MealEntry extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String customerId;

  @HiveField(2)
  DateTime date; // date only (time component should be normalized to midnight)

  @HiveField(3)
  bool hadLunch;

  @HiveField(4)
  bool hadDinner;

  @HiveField(5)
  int lunchPricePaisa; // price at time of recording

  @HiveField(6)
  int dinnerPricePaisa; // price at time of recording

  @HiveField(7)
  String? notes;

  @HiveField(8)
  DateTime createdAt;

  @HiveField(9)
  DateTime updatedAt;

  @HiveField(10)
  bool lunchCancelled;

  @HiveField(11)
  bool dinnerCancelled;

  MealEntry({
    required this.id,
    required this.customerId,
    required this.date,
    required this.hadLunch,
    required this.hadDinner,
    required this.lunchPricePaisa,
    required this.dinnerPricePaisa,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.lunchCancelled = false,
    this.dinnerCancelled = false,
  });

  /// Total charge for this meal entry in paisa.
  int get totalPaisa =>
      (hadLunch ? lunchPricePaisa : 0) +
      (hadDinner ? dinnerPricePaisa : 0);
}
