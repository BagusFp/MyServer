import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/ops_models.dart';
import 'remote_file_service.dart';

/// Antrean transfer SFTP global.
///
/// Job dijalankan satu per satu supaya tidak menghabiskan channel SSH
/// (OpenSSH membatasi jumlah sesi bersamaan). Progres, batal, jeda, dan
/// lanjutkan tetap tersedia per job.
class TransferQueue extends ChangeNotifier {
  TransferQueue._();

  static final TransferQueue instance = TransferQueue._();

  RemoteFileService? _files;
  final List<TransferJob> _jobs = [];
  bool _running = false;
  int _sequence = 0;
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  List<TransferJob> get jobs => List.unmodifiable(_jobs);

  RemoteFileService? get files => _files;

  bool get isRunning => _running;

  int get activeCount =>
      _jobs.where((job) => job.status.active).length;

  int get queuedCount =>
      _jobs.where((job) => job.status == TransferStatus.queued).length;

  void attach(RemoteFileService files) {
    _files = files;
  }

  void detach() {
    _files = null;
  }

  String _nextId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  static String _baseName(String path) =>
      path.split(RegExp(r'[\\/]')).last;

  Future<TransferJob> enqueueUpload(String localPath, String remoteDir) async {
    final name = _baseName(localPath);
    final dir = remoteDir.trim().isEmpty ? '/' : remoteDir.trim();
    final remotePath = dir == '/' ? '/$name' : '$dir/$name';
    int total = 0;
    try {
      total = await File(localPath).length();
    } catch (_) {}
    final job = TransferJob(
      id: _nextId(),
      direction: TransferDirection.upload,
      name: name,
      localPath: localPath,
      remotePath: remotePath,
      totalBytes: total,
      createdAt: DateTime.now(),
    );
    _jobs.insert(0, job);
    notifyListeners();
    _pump();
    return job;
  }

  Future<TransferJob> enqueueDownload(
    String remotePath,
    String localPath,
  ) async {
    int total = 0;
    try {
      final info = await _files?.stat(remotePath);
      total = info?.size ?? 0;
    } catch (_) {}
    final job = TransferJob(
      id: _nextId(),
      direction: TransferDirection.download,
      name: _baseName(remotePath),
      localPath: localPath,
      remotePath: remotePath,
      totalBytes: total,
      createdAt: DateTime.now(),
    );
    _jobs.insert(0, job);
    notifyListeners();
    _pump();
    return job;
  }

  void pause(String id) {
    final job = _job(id);
    if (job == null || !job.status.active) return;
    job.pauseRequested = true;
    if (job.status == TransferStatus.queued) {
      job.status = TransferStatus.paused;
      notifyListeners();
    }
  }

  void cancel(String id) {
    final job = _job(id);
    if (job == null) return;
    job.cancelRequested = true;
    if (job.status == TransferStatus.queued ||
        job.status == TransferStatus.paused) {
      job.status = TransferStatus.canceled;
      job.finishedAt = DateTime.now();
      notifyListeners();
    }
  }

  void resume(String id) {
    final job = _job(id);
    if (job == null) return;
    if (job.status != TransferStatus.paused &&
        job.status != TransferStatus.failed) {
      return;
    }
    job
      ..status = TransferStatus.queued
      ..cancelRequested = false
      ..pauseRequested = false
      ..error = null;
    notifyListeners();
    _pump();
  }

  void retry(String id) => resume(id);

  void retryAllFailed() {
    for (final job in _jobs) {
      if (job.status == TransferStatus.failed) {
        job
          ..status = TransferStatus.queued
          ..cancelRequested = false
          ..pauseRequested = false
          ..error = null;
      }
    }
    notifyListeners();
    _pump();
  }

  void remove(String id) {
    final job = _job(id);
    if (job == null) return;
    if (job.status.active) cancel(id);
    _jobs.removeWhere((item) => item.id == id);
    notifyListeners();
  }

  void clearFinished() {
    _jobs.removeWhere((job) => job.status.finished);
    notifyListeners();
  }

  TransferJob? _job(String id) {
    for (final job in _jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  void _pump() {
    if (_running) return;
    final next = _jobs
        .where((job) => job.status == TransferStatus.queued)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (next.isEmpty) return;
    _running = true;
    _drain();
  }

  Future<void> _drain() async {
    try {
      while (true) {
        final next = _jobs
            .where((job) => job.status == TransferStatus.queued)
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        if (next.isEmpty) break;
        await _run(next.first);
      }
    } finally {
      _running = false;
      notifyListeners();
    }
  }

  void _progress(TransferJob job, int bytes) {
    job.transferredBytes = bytes.clamp(0, job.totalBytes > 0 ? job.totalBytes : bytes);
    final now = DateTime.now();
    if (now.difference(_lastNotify).inMilliseconds >= 120) {
      _lastNotify = now;
      notifyListeners();
    }
  }

  Future<void> _run(TransferJob job) async {
    final files = _files;
    if (files == null) {
      job
        ..status = TransferStatus.failed
        ..error = 'Koneksi SFTP belum siap.'
        ..finishedAt = DateTime.now();
      notifyListeners();
      return;
    }
    job
      ..status = TransferStatus.running
      ..cancelRequested = false
      ..pauseRequested = false
      ..error = null
      ..attempts += 1;
    notifyListeners();

    try {
      if (job.direction == TransferDirection.upload) {
        var offset = 0;
        if (job.attempts > 1) {
          try {
            final info = await files.stat(job.remotePath);
            offset = info.size ?? 0;
            if (offset > job.totalBytes) offset = 0;
          } catch (_) {
            offset = 0;
          }
        }
        job.transferredBytes = offset;
        notifyListeners();
        await files.uploadStream(
          job.localPath,
          job.remotePath,
          offset: offset,
          onProgress: (bytes) => _progress(job, bytes),
          canceled: () => job.cancelRequested || job.pauseRequested,
        );
      } else {
        var offset = 0;
        if (job.attempts > 1) {
          try {
            final local = File(job.localPath);
            if (await local.exists()) {
              offset = await local.length();
            }
          } catch (_) {
            offset = 0;
          }
        }
        if (offset > job.totalBytes) offset = 0;
        job.transferredBytes = offset;
        notifyListeners();
        await files.downloadStream(
          job.remotePath,
          job.localPath,
          offset: offset,
          onProgress: (bytes) => _progress(job, bytes),
          canceled: () => job.cancelRequested || job.pauseRequested,
        );
      }

      if (job.pauseRequested) {
        job
          ..status = TransferStatus.paused
          ..pauseRequested = false;
      } else if (job.cancelRequested) {
        job
          ..status = TransferStatus.canceled
          ..finishedAt = DateTime.now();
      } else {
        job
          ..status = TransferStatus.done
          ..transferredBytes =
              job.totalBytes > 0 ? job.totalBytes : job.transferredBytes
          ..finishedAt = DateTime.now();
      }
    } catch (e) {
      if (job.pauseRequested) {
        job
          ..status = TransferStatus.paused
          ..pauseRequested = false;
      } else if (job.cancelRequested) {
        job
          ..status = TransferStatus.canceled
          ..finishedAt = DateTime.now();
      } else {
        job
          ..status = TransferStatus.failed
          ..error = '$e'
          ..finishedAt = DateTime.now();
      }
    }
    notifyListeners();
  }
}
