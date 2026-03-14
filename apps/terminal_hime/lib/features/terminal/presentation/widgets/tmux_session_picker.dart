import 'dart:convert';

import 'package:flutter/material.dart';

/// Parsed tmux session info.
class TmuxSessionInfo {
  const TmuxSessionInfo({
    required this.name,
    required this.windows,
    required this.attached,
  });
  final String name;
  final int windows;
  final bool attached;
}

/// Shows a bottom sheet listing remote tmux sessions.
///
/// [runCommand] executes a command over the SSH connection and returns stdout.
/// Returns the selected session name, or null if cancelled.
Future<String?> showTmuxSessionPicker(
  BuildContext context, {
  required Future<String> Function(String command) runCommand,
}) async {
  return showModalBottomSheet<String>(
    context: context,
    builder: (_) => _TmuxSessionPickerSheet(runCommand: runCommand),
  );
}

class _TmuxSessionPickerSheet extends StatefulWidget {
  const _TmuxSessionPickerSheet({required this.runCommand});
  final Future<String> Function(String command) runCommand;

  @override
  State<_TmuxSessionPickerSheet> createState() =>
      _TmuxSessionPickerSheetState();
}

class _TmuxSessionPickerSheetState extends State<_TmuxSessionPickerSheet> {
  List<TmuxSessionInfo>? _sessions;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    try {
      final output = await widget.runCommand(
        'tmux list-sessions -F "#{session_name}:#{session_windows}:#{session_attached}" 2>/dev/null || echo "__no_tmux__"',
      );
      if (output.contains('__no_tmux__')) {
        setState(() {
          _sessions = [];
          _loading = false;
        });
        return;
      }
      final sessions = LineSplitter.split(output.trim())
          .where((l) => l.isNotEmpty)
          .map((line) {
            final parts = line.split(':');
            return TmuxSessionInfo(
              name: parts[0],
              windows: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
              attached: parts.length > 2 && parts[2] == '1',
            );
          })
          .toList();
      setState(() {
        _sessions = sessions;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Tmux Sessions',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: CircularProgressIndicator(),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Error: $_error'),
          )
        else if (_sessions != null && _sessions!.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'No tmux sessions found. A new one will be created.',
            ),
          )
        else if (_sessions != null)
          ...ListTile.divideTiles(
            context: context,
            tiles: _sessions!.map(
              (s) => ListTile(
                title: Text(s.name),
                subtitle: Text(
                  '${s.windows} window(s)${s.attached ? ' (attached)' : ''}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, s.name),
              ),
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}
