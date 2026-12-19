/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hollybike/shared/types/json_map.dart';

import 'expense_sharing.dart';

part 'event_expense.freezed.dart';
part 'event_expense.g.dart';

@freezed
sealed class EventExpense with _$EventExpense {
  const factory EventExpense({
    required int id,
    required String name,
    String? description,
    required DateTime date,
    required int amount,
    String? proof,
    ExpenseSplit? split,
    @JsonKey(name: 'proof_key') String? proofKey,
  }) = _EventExpense;

  factory EventExpense.fromJson(JsonMap json) => _$EventExpenseFromJson(json);
}
