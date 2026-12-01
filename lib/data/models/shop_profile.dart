import 'package:hive_ce/hive.dart';
import '../../core/constants/app_constants.dart';

part 'shop_profile.g.dart';

@HiveType(typeId: AppConstants.shopProfileTypeId)
class ShopProfile extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String ownerName;

  @HiveField(2)
  String shopName;

  @HiveField(3)
  String address;

  @HiveField(4)
  String phoneNumber;

  @HiveField(5)
  String? logoPath; // local file path

  @HiveField(6)
  String currencyCode; // default: NPR

  @HiveField(7)
  String currencySymbol; // default: Rs.

  @HiveField(8)
  int defaultLunchPricePaisa;

  @HiveField(9)
  int defaultDinnerPricePaisa;

  @HiveField(10)
  DateTime createdAt;

  @HiveField(11)
  DateTime updatedAt;

  @HiveField(12)
  int lunchAutoBillHour;

  @HiveField(13)
  int lunchAutoBillMinute;

  @HiveField(14)
  int dinnerAutoBillHour;

  @HiveField(15)
  int dinnerAutoBillMinute;

  @HiveField(16)
  DateTime? autoBillingStartDate;

  ShopProfile({
    required this.id,
    required this.ownerName,
    required this.shopName,
    required this.address,
    required this.phoneNumber,
    this.logoPath,
    this.currencyCode = AppConstants.currencyCode,
    this.currencySymbol = AppConstants.currencySymbol,
    this.defaultLunchPricePaisa = AppConstants.defaultLunchPricePaisa,
    this.defaultDinnerPricePaisa = AppConstants.defaultDinnerPricePaisa,
    required this.createdAt,
    required this.updatedAt,
    this.lunchAutoBillHour = AppConstants.defaultLunchAutoBillHour,
    this.lunchAutoBillMinute = AppConstants.defaultLunchAutoBillMinute,
    this.dinnerAutoBillHour = AppConstants.defaultDinnerAutoBillHour,
    this.dinnerAutoBillMinute = AppConstants.defaultDinnerAutoBillMinute,
    this.autoBillingStartDate,
  });
}
