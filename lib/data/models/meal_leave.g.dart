// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'meal_leave.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class MealLeaveAdapter extends TypeAdapter<MealLeave> {
  @override
  final typeId = 14;

  @override
  MealLeave read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return MealLeave(
      id: fields[0] as String,
      customerId: fields[1] as String,
      startDate: fields[2] as DateTime,
      endDate: fields[3] as DateTime,
      cancelLunch: fields[4] == null ? true : fields[4] as bool,
      cancelDinner: fields[5] == null ? true : fields[5] as bool,
      reason: fields[6] as String?,
      createdAt: fields[7] as DateTime,
      updatedAt: fields[8] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, MealLeave obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.customerId)
      ..writeByte(2)
      ..write(obj.startDate)
      ..writeByte(3)
      ..write(obj.endDate)
      ..writeByte(4)
      ..write(obj.cancelLunch)
      ..writeByte(5)
      ..write(obj.cancelDinner)
      ..writeByte(6)
      ..write(obj.reason)
      ..writeByte(7)
      ..write(obj.createdAt)
      ..writeByte(8)
      ..write(obj.updatedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MealLeaveAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
