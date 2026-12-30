import 'dart:collection';

import 'package:bilisten/src/desktop/smtc/native_smtc_bridge.dart';
import 'package:bilisten/src/desktop/smtc/smtc_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NativeSmtcBridge 启停状态机回归', () {
    test('关闭后再开启必须恢复 pollEvents 事件读取，且二次 stop 真实调用原生停止函数', () {
      var startCalls = 0;
      var stopCalls = 0;
      final enabledHistory = <int>[];
      final nativeQueue = Queue<SmtcEvent>();

      final bridge = NativeSmtcBridge.forTesting(
        onStart: (_) {
          startCalls++;
          // 模拟原生 worker 启动后异步投递 initResult 事件入队
          nativeQueue.add(const SmtcEvent(SmtcEventType.initResult, value: 0));
          return 1;
        },
        onSetEnabled: (v) {
          enabledHistory.add(v);
          return 1;
        },
        onStop: () => stopCalls++,
        onPollEvents: () {
          final out = nativeQueue.toList(growable: false);
          nativeQueue.clear();
          return out;
        },
      );

      // 第一次开启：正常收事件、正常停止
      expect(bridge.start(1234), isTrue);
      expect(bridge.pollEvents().map((e) => e.type), [
        SmtcEventType.initResult,
      ]);
      bridge.stop();
      expect(stopCalls, 1);
      expect(bridge.pollEvents(), isEmpty);

      // 第二次开启（用户在设置/托盘关闭 SMTC 后重新打开）：
      // 修复前 _stopped 恒 true 导致下面两个断言全失败（事件被吞 + 原生线程关不掉）。
      expect(bridge.start(1234), isTrue);
      bridge.setEnabled(true);
      expect(enabledHistory.last, 1);
      final secondEvents = bridge.pollEvents();
      expect(secondEvents.map((e) => e.type), [
        SmtcEventType.initResult,
      ], reason: '二次 start 后 pollEvents 必须能取到原生队列中的事件');

      bridge.stop();
      expect(stopCalls, 2, reason: '二次 stop 必须真实调用原生停止函数释放线程与会话');
      // 幂等：重复 stop 不重复调用原生停止
      bridge.stop();
      expect(stopCalls, 2);
      expect(startCalls, 2);
    });

    test('重新 start 失败时不复活已停止会话，保持安全停止状态', () {
      var allowStart = true;
      var stopCalls = 0;
      final bridge = NativeSmtcBridge.forTesting(
        onStart: (_) => allowStart ? 1 : 0,
        onSetEnabled: (_) => 1,
        onStop: () => stopCalls++,
        onPollEvents: () => [const SmtcEvent(SmtcEventType.initResult)],
      );

      expect(bridge.start(100), isTrue);
      bridge.stop();
      expect(stopCalls, 1);

      allowStart = false;
      expect(bridge.start(100), isFalse);
      expect(bridge.pollEvents(), isEmpty);
      bridge.stop();
      expect(stopCalls, 1);
    });
  });
}
