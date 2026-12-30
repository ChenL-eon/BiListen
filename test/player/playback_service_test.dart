import 'package:bilisten/src/player/playback_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlaybackService 契约模型', () {
    test('initial 状态为 idle 且无当前曲目', () {
      final s = PlaybackState.initial();
      expect(s.status, PlaybackStatus.idle);
      expect(s.currentTrack, isNull);
      expect(s.queue, isEmpty);
      expect(s.quality, AudioQuality.auto);
      expect(s.volume, closeTo(1.0, 1e-9));
    });

    test('TrackRef.key 在 cid 已知与未知时区分正确', () {
      const unknownCid = TrackRef(bvid: 'BV1xx', title: 'demo');
      const knownCid = TrackRef(bvid: 'BV1xx', cid: 42, title: 'demo');
      expect(unknownCid.key, 'BV1xx:0');
      expect(knownCid.key, 'BV1xx:42');
    });

    test('StreamInfo.isExpiredAt 计入安全余量', () {
      final now = DateTime(2026, 12, 26, 23, 0, 0);
      final fresh = StreamInfo(
        url: 'https://example.invalid/a.m4s',
        headers: const {},
        expiresAt: now.add(const Duration(hours: 2)),
      );
      final expiringSoon = StreamInfo(
        url: 'https://example.invalid/b.m4s',
        headers: const {},
        expiresAt: now.add(const Duration(minutes: 3)),
      );
      expect(fresh.isExpiredAt(now), isFalse);
      expect(expiringSoon.isExpiredAt(now), isTrue);
    });

    test('copyWith clearError 能清空错误信息', () {
      const s = PlaybackState(
        status: PlaybackStatus.error,
        errorMessage: '403',
      );
      expect(s.copyWith(clearError: true).errorMessage, isNull);
    });
  });
}
