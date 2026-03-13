import 'dart:convert';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/toolbar_action.dart';

part 'toolbar_actions_provider.g.dart';

const _kToolbarActions = 'toolbar_custom_actions';

@Riverpod(keepAlive: true)
class ToolbarActions extends _$ToolbarActions {
  SharedPreferences? _prefs;

  @override
  List<ToolbarAction> build() {
    Future.microtask(_load);
    return [];
  }

  Future<void> _load() async {
    _prefs = await SharedPreferences.getInstance();
    final json = _prefs!.getString(_kToolbarActions);
    if (json != null) {
      final list = jsonDecode(json) as List;
      state = list
          .map((e) => ToolbarAction.fromJson(e as Map<String, dynamic>))
          .toList();
    }
  }

  Future<void> _save() async {
    _prefs ??= await SharedPreferences.getInstance();
    final json = jsonEncode(state.map((e) => e.toJson()).toList());
    await _prefs!.setString(_kToolbarActions, json);
  }

  Future<void> addAction(ToolbarAction action) async {
    // Don't add duplicates
    if (state.any((a) => a.id == action.id)) return;
    state = [...state, action];
    await _save();
  }

  Future<void> removeAction(String id) async {
    state = state.where((a) => a.id != id).toList();
    await _save();
  }
}
