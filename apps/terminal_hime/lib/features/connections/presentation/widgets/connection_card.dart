import 'package:connection_manager/connection_manager.dart';
import 'package:flutter/material.dart';

import '../../models/saved_connection.dart';

class ConnectionCard extends StatelessWidget {
  const ConnectionCard({
    super.key,
    required this.connection,
    required this.onTap,
    required this.onNewSession,
    required this.onEdit,
    required this.onDelete,
  });

  final SavedConnection connection;
  final void Function(Rect sourceRect) onTap;
  final void Function(Rect sourceRect) onNewSession;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: Icon(
          connection.protocol == ConnectionProtocol.ssh
              ? Icons.terminal
              : Icons.wifi_tethering,
        ),
        title: Text(connection.label),
        subtitle: Text(
          '${connection.username}@${connection.host}:${connection.port}',
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'new_session') {
              _captureRectAndCall(context, onNewSession);
            }
            if (value == 'edit') onEdit();
            if (value == 'delete') onDelete();
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'new_session', child: Text('New Session')),
            PopupMenuItem(value: 'edit', child: Text('Edit')),
            PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
        onTap: () => _captureRectAndCall(context, onTap),
      ),
    );
  }

  void _captureRectAndCall(
    BuildContext context,
    void Function(Rect) callback,
  ) {
    final box = context.findRenderObject() as RenderBox?;
    if (box != null) {
      final position = box.localToGlobal(Offset.zero);
      callback(position & box.size);
    }
  }
}
