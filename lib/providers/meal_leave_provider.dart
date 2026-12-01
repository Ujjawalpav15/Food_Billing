import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../data/models/models.dart';
import '../data/repositories/meal_leave_repository.dart';
import '../domain/meal_auto_sync_service.dart';

class MealLeaveProvider extends ChangeNotifier {
  final MealLeaveRepository _leaveRepo;
  final MealAutoSyncService? _syncService;
  static const _uuid = Uuid();

  List<MealLeave> _leaves = [];
  bool _isLoading = false;
  String? _errorMessage;

  MealLeaveProvider({
    required MealLeaveRepository leaveRepo,
    MealAutoSyncService? syncService,
  })  : _leaveRepo = leaveRepo,
        _syncService = syncService {
    loadLeaves();
  }

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  List<MealLeave> get allLeaves => List.unmodifiable(_leaves);

  void loadLeaves() {
    try {
      _leaves = _leaveRepo.getAllLeaves();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to load leaves: $e';
    }
    notifyListeners();
  }

  List<MealLeave> getLeavesForCustomer(String customerId) =>
      _leaves.where((l) => l.customerId == customerId).toList();

  MealLeave? getLeaveForMeal(
    String customerId,
    DateTime date, {
    required bool isLunch,
  }) {
    for (final l in _leaves) {
      if (l.customerId != customerId) continue;
      if (!l.coversDate(date)) continue;
      if (isLunch && l.cancelLunch) return l;
      if (!isLunch && l.cancelDinner) return l;
    }
    return null;
  }

  bool isMealOnLeave(
    String customerId,
    DateTime date, {
    required bool isLunch,
  }) =>
      getLeaveForMeal(customerId, date, isLunch: isLunch) != null;

  /// Schedule a leave / vacation date range for a customer.
  Future<bool> addLeave({
    required String customerId,
    required DateTime startDate,
    required DateTime endDate,
    bool cancelLunch = true,
    bool cancelDinner = true,
    String? reason,
  }) async {
    if (!cancelLunch && !cancelDinner) {
      _errorMessage = 'Select at least Lunch or Dinner to cancel.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final normStart =
          DateTime(startDate.year, startDate.month, startDate.day);
      final normEnd = DateTime(endDate.year, endDate.month, endDate.day);
      final effectiveStart = normStart.isAfter(normEnd) ? normEnd : normStart;
      final effectiveEnd = normStart.isAfter(normEnd) ? normStart : normEnd;

      final now = DateTime.now();
      final leave = MealLeave(
        id: _uuid.v4(),
        customerId: customerId,
        startDate: effectiveStart,
        endDate: effectiveEnd,
        cancelLunch: cancelLunch,
        cancelDinner: cancelDinner,
        reason: reason?.trim().isEmpty == true ? null : reason?.trim(),
        createdAt: now,
        updatedAt: now,
      );

      await _leaveRepo.addLeave(leave);
      await _syncService?.applyLeaveToExistingEntries(leave);
      _leaves = _leaveRepo.getAllLeaves();
      return true;
    } catch (e) {
      _errorMessage = 'Failed to save leave: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Delete a scheduled leave and re-sync auto-billed meals if applicable.
  Future<bool> deleteLeave(String leaveId, {DateTime? now}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final existing = _leaveRepo.getLeave(leaveId);
      await _leaveRepo.deleteLeave(leaveId);
      if (existing != null) {
        await _syncService?.clearLeaveAndResync(existing, now: now);
      }
      _leaves = _leaveRepo.getAllLeaves();
      return true;
    } catch (e) {
      _errorMessage = 'Failed to remove leave: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
