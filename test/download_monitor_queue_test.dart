import 'dart:async';

import 'package:eros_fe/common/controller/download/download_monitor.dart';
import 'package:eros_fe/common/controller/download/download_task_manager.dart'
    as download_tasks;
import 'package:eros_fe/common/controller/download/gallery_slot_manager.dart';
import 'package:eros_fe/common/controller/download_state.dart' as ds;
import 'package:eros_fe/component/quene_task/quene_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('monitor and download_state share unified non-conflicting constants', () {
    expect(kPeriodSeconds, ds.kPeriodSeconds);
    expect(kMaxCount, ds.kMaxCount);
    expect(kCheckMaxCount, ds.kCheckMaxCount);
    expect(kRetryThresholdTime, ds.kRetryThresholdTime);
    expect(kRetryThresholdTime, greaterThanOrEqualTo(30));
    expect(ds.kMaxReDownloadRetries, 1);
    expect(ds.kMaxQuickRestartCount, 3);
  });

  test('clearing one gallery monitor removes all of its progress state', () {
    final state = ds.DownloadState();
    final monitor = DownloadMonitor(state);
    state.downloadCounts
      ..['12_1'] = 100
      ..['12_2'] = 200
      ..['13_1'] = 300;
    state.receivedBytes[12] = 300;
    state.receivedBytes[13] = 300;
    state.lastCounts[12] = [0, 300];
    state.lastCounts[13] = [0, 300];
    state.downloadSpeeds[12] = '100B/s';
    state.noSpeed[12] = 2;
    state.chkTimers[12] = Timer(const Duration(hours: 1), () {});

    monitor.cancelDownloadStateChkTimer(gid: 12);

    expect(state.downloadCounts.keys, contains('13_1'));
    expect(state.downloadCounts.keys, isNot(contains('12_1')));
    expect(state.downloadCounts.keys, isNot(contains('12_2')));
    expect(state.receivedBytes, contains(13));
    expect(state.receivedBytes, isNot(contains(12)));
    expect(state.lastCounts, isNot(contains(12)));
    expect(state.downloadSpeeds, isNot(contains(12)));
    expect(state.noSpeed, isNot(contains(12)));
    expect(state.chkTimers, isNot(contains(12)));
  });

  test('a new download attempt starts speed history at zero with exact window denominator',
      () {
    final state = ds.DownloadState();
    final monitor = DownloadMonitor(state);
    state.receivedBytes[12] = 2048;
    monitor.updateDownloadSpeed(12);

    monitor.cancelDownloadStateChkTimer(gid: 12);
    state.receivedBytes[12] = 64;
    monitor.updateDownloadSpeed(12);

    expect(state.lastCounts[12], [0, 64]);
    // 1 elapsed interval ([0, 64] -> 64 B / 1s), not off-by-one 64 / 2s.
    expect(state.downloadSpeeds[12], '64.00 B');
  });

  test('sliding window trims history and computes accurate steady-state speed', () {
    final state = ds.DownloadState();
    final monitor = DownloadMonitor(state);

    for (var tick = 1; tick <= 20; tick++) {
      state.receivedBytes[99] = tick * 100;
      monitor.updateDownloadSpeed(99);
    }

    // History is bounded to kCheckMaxCount instead of growing unbounded.
    expect(state.lastCounts[99]!.length, kCheckMaxCount);
    // Steady 100 B/s across the 3-second display window (4 samples -> 3 intervals).
    expect(state.downloadSpeeds[99], '100.00 B');
  });

  test('stall detector tolerates brief pauses and triggers only after threshold', () {
    final state = ds.DownloadState();
    final monitor = DownloadMonitor(state);
    final retries = <int>[];

    // Zero bytes for kRetryThresholdTime - 1 ticks must not trigger yet.
    for (var i = 0; i < kRetryThresholdTime - 1; i++) {
      monitor.updateDownloadSpeed(77);
      monitor.checkDownloadStall(77, onRetryNeededCallback: retries.add);
    }
    expect(retries, isEmpty);
    expect(state.noSpeed[77], kRetryThresholdTime - 1);

    // Receiving even a small increment resets the stall counter.
    state.receivedBytes[77] = 16;
    monitor.updateDownloadSpeed(77);
    monitor.checkDownloadStall(77, onRetryNeededCallback: retries.add);
    expect(state.noSpeed[77], 0);
    expect(retries, isEmpty);

    // Clear history and stall for the full threshold -> triggers once and resets.
    monitor.cancelDownloadStateChkTimer(gid: 77);
    for (var i = 0; i < kRetryThresholdTime; i++) {
      monitor.updateDownloadSpeed(77);
      monitor.checkDownloadStall(77, onRetryNeededCallback: retries.add);
    }
    expect(retries, [77]);
    expect(state.noSpeed[77], 0);
  });

  test('stall detector triggers at exact threshold after prior active traffic stops',
      () {
    final state = ds.DownloadState();
    final monitor = DownloadMonitor(state);
    final retries = <int>[];

    // 10 seconds of steady traffic first.
    for (var tick = 1; tick <= 10; tick++) {
      state.receivedBytes[88] = tick * 1024;
      monitor.updateDownloadSpeed(88);
      monitor.checkDownloadStall(88, onRetryNeededCallback: retries.add);
    }
    expect(state.noSpeed[88], 0);
    expect(retries, isEmpty);

    // Traffic stops: first kRetryThresholdTime - 1 ticks do not trigger.
    for (var i = 0; i < kRetryThresholdTime - 1; i++) {
      monitor.updateDownloadSpeed(88);
      monitor.checkDownloadStall(88, onRetryNeededCallback: retries.add);
    }
    expect(retries, isEmpty);
    expect(state.noSpeed[88], kRetryThresholdTime - 1);

    // Exact kRetryThresholdTime-th stalled tick triggers once (not delayed by check window).
    monitor.updateDownloadSpeed(88);
    monitor.checkDownloadStall(88, onRetryNeededCallback: retries.add);
    expect(retries, [88]);
    expect(state.noSpeed[88], 0);
  });

  test(
      'queue awaits async work, continues after an error, and skips cancelled work',
      () async {
    final queue = QueueTask();
    final events = <String>[];
    final secondDone = Completer<void>();
    final cancelledToken = TaskCancelToken()..cancel();

    queue.add(({name}) async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      events.add('first-done');
      throw StateError('expected test error');
    });
    queue.add(({name}) {
      events.add('second-done');
      secondDone.complete();
    });
    queue.add(({name}) {
      events.add('cancelled-ran');
    }, taskCancelToken: cancelledToken);

    await secondDone.future.timeout(const Duration(seconds: 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(events, ['first-done', 'second-done']);
  });

  test('pausing a waiting gallery removes it before the next slot is opened',
      () async {
    final started = <int>[];
    final slotManager = GallerySlotManager(
      maxConcurrentGalleries: 1,
      onStartGallery: (task) => started.add(task.gid),
      onUpdateStatus: (gid, status) async => null,
    );

    GalleryTask task(int gid) => GalleryTask(
          gid: gid,
          token: 'token-$gid',
          title: 'task-$gid',
          dirPath: '/tmp/task-$gid',
          fileCount: 1,
          status: download_tasks.TaskStatus.enqueued.value,
        );

    slotManager.addGalleryTask(task(1));
    slotManager.addGalleryTask(task(2));

    expect(slotManager.isGalleryActive(1), isTrue);
    expect(slotManager.isGalleryWaiting(2), isTrue);

    await slotManager.onGalleryStatusChanged(
      2,
      download_tasks.TaskStatus.paused,
    );
    expect(slotManager.isGalleryWaiting(2), isFalse);

    await slotManager.onGalleryStatusChanged(
      1,
      download_tasks.TaskStatus.failed,
    );

    expect(started, [1]);
    expect(slotManager.isGalleryActive(2), isFalse);
  });
}
