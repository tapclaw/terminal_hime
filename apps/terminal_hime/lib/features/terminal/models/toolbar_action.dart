import 'package:freezed_annotation/freezed_annotation.dart';

part 'toolbar_action.freezed.dart';
part 'toolbar_action.g.dart';

@freezed
abstract class ToolbarAction with _$ToolbarAction {
  const factory ToolbarAction({
    required String id,
    required String label,
    required String command,
    @Default(true) bool sendEnter,
  }) = _ToolbarAction;

  factory ToolbarAction.fromJson(Map<String, dynamic> json) =>
      _$ToolbarActionFromJson(json);
}

const kPresetToolbarActions = [
  ToolbarAction(id: 'claude', label: 'claude', command: 'claude'),
  ToolbarAction(id: 'opencode', label: 'opencode', command: 'opencode'),
  ToolbarAction(id: 'ls', label: 'ls -la', command: 'ls -la'),
  ToolbarAction(id: 'htop', label: 'htop', command: 'htop'),
  ToolbarAction(id: 'vim', label: 'vim', command: 'vim'),
];
