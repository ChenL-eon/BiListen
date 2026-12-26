import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/app_info.dart';
import '../core/theme/tokens.dart';

/// 仅用于阶段 1 验证 Riverpod 状态的冒烟 Provider（正式页面阶段删除）。
class SmokeCounterNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void increment() => state = state + 1;
}

final smokeCounterProvider = NotifierProvider<SmokeCounterNotifier, int>(
  SmokeCounterNotifier.new,
);

/// 阶段 1 占位首页：证明应用能启动、主题 tokens 生效、Riverpod 状态可驱动 UI。
/// 阶段 6 开发正式页面后替换为真实首页。
class SkeletonHomePage extends ConsumerWidget {
  const SkeletonHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(smokeCounterProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text(AppInfo.appName)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AppInfo.appName, style: theme.textTheme.headlineMedium),
              const SizedBox(height: AppTokens.spaceSm),
              Text('工程骨架 · 阶段 1', style: theme.textTheme.bodyLarge),
              const SizedBox(height: AppTokens.spaceXs),
              Text(
                '版本 ${AppInfo.fullVersion}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppTokens.spaceLg),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppTokens.spaceMd),
                  child: Column(
                    children: [
                      const Text('Riverpod 冒烟测试'),
                      Text('$count', style: theme.textTheme.titleLarge),
                      const SizedBox(height: AppTokens.spaceSm),
                      IconButton.filledTonal(
                        key: const Key('smoke_increment_button'),
                        onPressed: () =>
                            ref.read(smokeCounterProvider.notifier).increment(),
                        icon: const Icon(Icons.add),
                        tooltip: '计数加一',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
