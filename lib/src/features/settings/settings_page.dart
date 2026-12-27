import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_info.dart';
import '../../data/settings/app_settings.dart';
import '../../core/theme/tokens.dart';
import '../../player/playback_providers.dart';
import 'settings_providers.dart';

/// 设置页（PRD 第 10 节 + 阶段 5 计划）：
/// 默认音质、默认循环模式（重启保留）+ 队列与缓存说明 + 关于信息。
/// 严格遵守红线：不出现歌词、倍速、定时关闭、下载、UP 搜索、SMTC、云同步等项。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(appSettingsControllerProvider).asData?.value ??
        const AppSettingsData();

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppTokens.spaceMd),
          children: [
            const _SectionHeader('默认音质'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppTokens.spaceSm,
                      runSpacing: AppTokens.spaceSm,
                      children: [
                        for (final q in AudioQuality.values)
                          ChoiceChip(
                            key: Key('settings_quality_${q.name}'),
                            label: Text(q.label),
                            selected: settings.defaultQuality == q,
                            onSelected: (_) {
                              ref
                                  .read(appSettingsControllerProvider.notifier)
                                  .setDefaultQuality(q);
                              ref.read(playbackServiceProvider).setQuality(q);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.spaceSm),
                    Text(
                      '本地记忆，重启后自动应用；部分音质需大会员或登录账号支持，以 B 站实际返回为准。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppTokens.spaceLg),
            const _SectionHeader('默认循环模式'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppTokens.spaceSm,
                      runSpacing: AppTokens.spaceSm,
                      children: [
                        for (final m in LoopMode.values)
                          ChoiceChip(
                            key: Key('settings_loop_${m.name}'),
                            label: Text(m.label),
                            selected: settings.loopMode == m,
                            onSelected: (_) {
                              ref
                                  .read(appSettingsControllerProvider.notifier)
                                  .setLoopMode(m);
                              ref.read(playbackServiceProvider).setLoopMode(m);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.spaceSm),
                    Text(
                      '无论在这里还是播放页切换，都会记住下次启动使用。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppTokens.spaceLg),
            const _SectionHeader('队列与缓存说明'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.queue_music),
                    title: const Text('播放队列'),
                    subtitle: Text(
                      '队列仅保存在内存中，杀进程后清空；可通过「资料库」里的历史或收藏重新起播。',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.flash_on_outlined),
                    title: const Text('音频直链缓存'),
                    subtitle: Text(
                      '解析出的 B 站音频直链有时效性，仅在内存短暂缓存以加速切集与预取，不做离线下载或磁盘音频缓存。',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTokens.spaceLg),
            const _SectionHeader('关于'),
            Card(
              child: Column(
                children: [
                  const ListTile(
                    key: Key('settings_about_version'),
                    leading: Icon(Icons.info_outline),
                    title: Text('版本'),
                    subtitle: Text(AppInfo.fullVersion),
                  ),
                  ListTile(
                    leading: const Icon(Icons.android),
                    title: const Text('应用与包名'),
                    subtitle: Text(
                      '${AppInfo.appName}（Android：com.biting.app）',
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.graphic_eq),
                    title: const Text('音源'),
                    subtitle: Text(
                      '哔哩哔哩稿件音频流（BV 号稿件 bvid + cid），不支持 AU 号音频区（已停运）。',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.code),
                    title: const Text('开源参考与声明'),
                    subtitle: Text(
                      'B 站协议与接口实现参考开源项目 BiliPod（https://github.com/ChenL-eon/BiliPod），仅参考协议实现，未复制其 UI。本项目仅供个人学习交流，请支持正版与 UP 主创作。',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  ListTile(
                    key: const Key('settings_project_url'),
                    leading: const Icon(Icons.link),
                    title: const Text('项目地址'),
                    subtitle: const SelectableText(
                      'https://github.com/ChenL-eon/BiListen',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppTokens.spaceXs,
        bottom: AppTokens.spaceSm,
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
