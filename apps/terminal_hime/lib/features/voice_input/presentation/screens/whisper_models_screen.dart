import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/whisper_model_info.dart';
import '../../providers/whisper_models_provider.dart';

class WhisperModelsScreen extends ConsumerWidget {
  const WhisperModelsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final models = ref.watch(whisperModelsProvider);
    final activeModel = ref.watch(activeWhisperModelProvider);
    final activeModelName = activeModel.valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Whisper Models')),
      body: ListView.separated(
        itemCount: models.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final model = models[index];
          return _WhisperModelTile(
            model: model,
            isActive: model.name == activeModelName,
          );
        },
      ),
    );
  }
}

class _WhisperModelTile extends ConsumerWidget {
  const _WhisperModelTile({required this.model, required this.isActive});

  final WhisperModelInfo model;
  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: _buildLeading(context),
      title: Text(model.displayName),
      subtitle: _buildSubtitle(),
      trailing: _buildTrailing(context, ref),
      onTap: model.state == ModelDownloadState.downloaded
          ? () {
              ref
                  .read(whisperModelsProvider.notifier)
                  .setActiveModel(model.name);
              ref.invalidate(activeWhisperModelProvider);
            }
          : null,
    );
  }

  Widget _buildLeading(BuildContext context) {
    if (model.state == ModelDownloadState.downloading) {
      return SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          value: model.downloadProgress > 0 ? model.downloadProgress : null,
          strokeWidth: 2.5,
        ),
      );
    }
    if (model.state == ModelDownloadState.downloaded) {
      return Icon(
        isActive ? Icons.check_circle : Icons.check_circle_outline,
        color: isActive
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.onSurfaceVariant,
      );
    }
    if (model.state == ModelDownloadState.error) {
      return Icon(
        Icons.error_outline,
        color: Theme.of(context).colorScheme.error,
      );
    }
    return const Icon(Icons.cloud_download_outlined);
  }

  Widget? _buildSubtitle() {
    if (model.state == ModelDownloadState.downloading) {
      return LinearProgressIndicator(
        value: model.downloadProgress > 0 ? model.downloadProgress : null,
      );
    }
    if (model.state == ModelDownloadState.downloaded && isActive) {
      return const Text('Active');
    }
    return null;
  }

  Widget _buildTrailing(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(whisperModelsProvider.notifier);

    switch (model.state) {
      case ModelDownloadState.notDownloaded:
      case ModelDownloadState.error:
        return TextButton(
          onPressed: () => notifier.downloadModel(model.name),
          child: const Text('Download'),
        );
      case ModelDownloadState.downloading:
        return const SizedBox.shrink();
      case ModelDownloadState.downloaded:
        return IconButton(
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _confirmDelete(context, ref),
        );
    }
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Model'),
        content: Text('Delete ${model.displayName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              ref.read(whisperModelsProvider.notifier).deleteModel(model.name);
              ref.invalidate(activeWhisperModelProvider);
              Navigator.pop(ctx);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
