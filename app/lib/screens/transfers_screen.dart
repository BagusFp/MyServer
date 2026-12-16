import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/transfer_service.dart';

class TransfersScreen extends StatelessWidget {
  const TransfersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TransferQueue.instance,
      builder: (context, _) {
        final queue = TransferQueue.instance;
        final jobs = queue.jobs;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Antrean transfer'),
            actions: [
              IconButton(
                tooltip: 'Coba lagi yang gagal',
                onPressed: jobs.any((j) => j.status == TransferStatus.failed)
                    ? queue.retryAllFailed
                    : null,
                icon: const Icon(Icons.refresh_rounded),
              ),
              IconButton(
                tooltip: 'Bersihkan yang selesai',
                onPressed: jobs.any((j) => j.status.finished)
                    ? queue.clearFinished
                    : null,
                icon: const Icon(Icons.cleaning_services_rounded),
              ),
            ],
          ),
          body: jobs.isEmpty
              ? const EmptyState(
                  icon: Icons.swap_vert_rounded,
                  title: 'Belum ada transfer',
                  body: 'Unggah atau unduh file dari File Manager untuk '
                      'melihat progres di sini.',
                  color: Palette.sky,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
                  itemCount: jobs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) =>
                      _TransferCard(job: jobs[index], queue: queue),
                ),
        );
      },
    );
  }
}

class _TransferCard extends StatelessWidget {
  final TransferJob job;
  final TransferQueue queue;

  const _TransferCard({required this.job, required this.queue});

  Color _color(BuildContext context) => switch (job.status) {
        TransferStatus.queued => Palette.sky,
        TransferStatus.running => Palette.tangerine,
        TransferStatus.paused => Palette.lavender,
        TransferStatus.done => Palette.pine,
        TransferStatus.failed => Palette.rose,
        TransferStatus.canceled => context.textSoft,
      };

  String get _statusText => switch (job.status) {
        TransferStatus.queued => 'Menunggu',
        TransferStatus.running => 'Berjalan',
        TransferStatus.paused => 'Dijeda',
        TransferStatus.done => 'Selesai',
        TransferStatus.failed => 'Gagal',
        TransferStatus.canceled => 'Dibatalkan',
      };

  @override
  Widget build(BuildContext context) {
    final upload = job.direction == TransferDirection.upload;
    final color = _color(context);
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: upload
                    ? Icons.upload_file_rounded
                    : Icons.download_rounded,
                color: color,
                size: 44,
                radius: 14,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${upload ? 'Unggah' : 'Unduh'} • $_statusText • ${job.sizeText}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              _StatusDot(color: color),
            ],
          ),
          if (job.status == TransferStatus.running ||
              job.status == TransferStatus.paused ||
              job.status == TransferStatus.queued) ...[
            const SizedBox(height: 12),
            MeterBar(job.progress * 100, color),
          ],
          if (job.error != null) ...[
            const SizedBox(height: 8),
            Text(
              job.error!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Palette.rose, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  job.remotePath,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              if (job.status == TransferStatus.running)
                IconButton(
                  tooltip: 'Jeda',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => queue.pause(job.id),
                  icon: const Icon(Icons.pause_circle_outline_rounded),
                ),
              if (job.status == TransferStatus.paused ||
                  job.status == TransferStatus.failed)
                IconButton(
                  tooltip: 'Lanjutkan',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => queue.resume(job.id),
                  icon: const Icon(Icons.play_circle_outline_rounded),
                ),
              if (job.status.active)
                IconButton(
                  tooltip: 'Batalkan',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => queue.cancel(job.id),
                  icon: const Icon(Icons.cancel_outlined,
                      color: Palette.rose),
                ),
              if (job.status.finished)
                IconButton(
                  tooltip: 'Hapus dari daftar',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => queue.remove(job.id),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final Color color;

  const _StatusDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
