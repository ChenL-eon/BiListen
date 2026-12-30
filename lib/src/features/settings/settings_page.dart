import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_info.dart';
import '../../core/theme/tokens.dart';
import '../../data/settings/app_settings.dart';
import '../../desktop/desktop_shell_providers.dart';
import '../../player/playback_providers.dart';
import '../../widgets/aurora_backdrop.dart';
import 'settings_providers.dart';

/// 设置页（PRD 第 10 节 + 阶段 5 已验收功能）：
/// 默认音质、默认循环模式（重启保留）+ 队列与缓存说明 + 关于信息。
/// 严格遵守红线：不出现未实现功能入口；业务与持久化调用原样保留。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(appSettingsControllerProvider).asData?.value ??
        const AppSettingsData();
    final desktopPrefs = ref.watch(desktopBehaviorPrefsProvider);

    return Scaffold(
      backgroundColor: AppTokens.canvasBg,
      appBar: AppBar(
        title: const Text('设置', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: AuroraBackdrop(
        topHeight: 260,
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              // 保持根 ListView（与测试 dragUntilVisible 的 ListView 查找器一致）。
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.spaceMd,
                  AppTokens.spaceSm,
                  AppTokens.spaceMd,
                  AppTokens.spaceXl,
                ),
                children: [
                  const _SectionHeader('默认音质'),
                  _WhiteCard(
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
                                      .read(
                                        appSettingsControllerProvider.notifier,
                                      )
                                      .setDefaultQuality(q);
                                  ref
                                      .read(playbackServiceProvider)
                                      .setQuality(q);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: AppTokens.spaceSm),
                        const Text(
                          '本地记忆，重启后自动应用；部分音质需大会员或登录账号支持，以 B 站实际返回为准。',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTokens.spaceLg),
                  const _SectionHeader('默认循环模式'),
                  _WhiteCard(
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
                                      .read(
                                        appSettingsControllerProvider.notifier,
                                      )
                                      .setLoopMode(m);
                                  ref
                                      .read(playbackServiceProvider)
                                      .setLoopMode(m);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: AppTokens.spaceSm),
                        const Text(
                          '无论在这里还是播放页切换，都会记住下次启动使用。',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTokens.spaceLg),
                  const _SectionHeader('队列与缓存说明'),
                  const _WhiteCard(
                    padding: EdgeInsets.symmetric(vertical: AppTokens.spaceXs),
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(
                            Icons.queue_music_rounded,
                            color: AppTokens.emerald,
                          ),
                          title: Text('播放队列'),
                          subtitle: Text(
                            '队列仅保存在内存中，杀进程后清空；可通过「资料库」里的历史或收藏重新起播。',
                            style: TextStyle(
                              color: AppTokens.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        ListTile(
                          leading: Icon(
                            Icons.flash_on_outlined,
                            color: AppTokens.emerald,
                          ),
                          title: Text('音频直链缓存'),
                          subtitle: Text(
                            '解析出的 B 站音频直链有时效性，仅在内存短暂缓存以加速切集与预取，不做离线下载或磁盘音频缓存。',
                            style: TextStyle(
                              color: AppTokens.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTokens.spaceLg),
                  const _SectionHeader('关于'),
                  _WhiteCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppTokens.spaceXs,
                    ),
                    child: Column(
                      children: [
                        const ListTile(
                          key: Key('settings_about_version'),
                          leading: Icon(
                            Icons.info_outline_rounded,
                            color: AppTokens.emerald,
                          ),
                          title: Text('版本'),
                          subtitle: Text(AppInfo.fullVersion),
                        ),
                        const ListTile(
                          leading: Icon(
                            Icons.android_rounded,
                            color: AppTokens.emerald,
                          ),
                          title: Text('应用与包名'),
                          subtitle: Text(
                            '${AppInfo.appName}（Android：com.bilisten.app）',
                          ),
                        ),
                        const ListTile(
                          leading: Icon(
                            Icons.graphic_eq_rounded,
                            color: AppTokens.emerald,
                          ),
                          title: Text('音源'),
                          subtitle: Text(
                            '哔哩哔哩稿件音频流（BV 号稿件 bvid + cid），不支持 AU 号音频区（已停运）。',
                            style: TextStyle(
                              color: AppTokens.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const ListTile(
                          leading: Icon(
                            Icons.code_rounded,
                            color: AppTokens.emerald,
                          ),
                          title: Text('开源参考与声明'),
                          subtitle: Text(
                            'B 站协议与接口实现参考开源项目 BiliPod（https://github.com/ChenL-eon/BiliPod），仅参考协议实现，未复制其 UI。本项目仅供个人学习交流，请支持正版与 UP 主创作。',
                            style: TextStyle(
                              color: AppTokens.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const ListTile(
                          key: Key('settings_project_url'),
                          leading: Icon(
                            Icons.link_rounded,
                            color: AppTokens.emerald,
                          ),
                          title: Text('项目地址'),
                          subtitle: SelectableText(
                            'https://github.com/ChenL-eon/BiListen',
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (Platform.isWindows) ...[
                    const SizedBox(height: AppTokens.spaceLg),
                    const _SectionHeader('桌面行为（Windows）'),
                    _WhiteCard(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppTokens.spaceXs,
                      ),
                      child: Column(
                        children: [
                          SwitchListTile(
                            key: const Key('settings_close_to_tray_switch'),
                            title: const Text('关闭按钮最小化到托盘'),
                            subtitle: const Text(
                              '点击右上角 × 隐藏到系统托盘继续运行；在托盘右键菜单选择「退出 BiListen」可彻底退出。',
                              style: TextStyle(
                                color: AppTokens.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                            value: desktopPrefs.closeToTray,
                            onChanged: (v) {
                              ref
                                  .read(desktopBehaviorPrefsProvider.notifier)
                                  .setCloseToTray(v);
                            },
                          ),
                          SwitchListTile(
                            key: const Key('settings_minimize_to_tray_switch'),
                            title: const Text('最小化到系统托盘'),
                            subtitle: const Text(
                              '默认关闭（点击最小化按钮缩到任务栏）。开启后点击最小化按钮直接隐藏到系统托盘。',
                              style: TextStyle(
                                color: AppTokens.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                            value: desktopPrefs.minimizeToTray,
                            onChanged: (v) {
                              ref
                                  .read(desktopBehaviorPrefsProvider.notifier)
                                  .setMinimizeToTray(v);
                            },
                          ),
                          SwitchListTile(
                            key: const Key('settings_desktop_lyrics_switch'),
                            title: const Text('桌面悬浮歌词'),
                            subtitle: const Text(
                              '在桌面置顶显示半透明圆角双行歌词。未锁定时按住正文拖动位置、滚轮缩放字号；也支持系统托盘右键菜单开关。',
                              style: TextStyle(
                                color: AppTokens.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                            value: desktopPrefs.lyricsEnabled,
                            onChanged: (v) {
                              ref
                                  .read(desktopBehaviorPrefsProvider.notifier)
                                  .setLyricsEnabled(v);
                            },
                          ),
                          SwitchListTile(
                            key: const Key(
                              'settings_desktop_lyrics_lock_switch',
                            ),
                            title: const Text('锁定桌面歌词（鼠标穿透）'),
                            subtitle: const Text(
                              '锁定后歌词窗鼠标穿透，点击不会挡住下方软件。解锁方式：本设置开关、系统托盘右键「解锁桌面歌词」或播放页歌词面板锁定按钮。',
                              style: TextStyle(
                                color: AppTokens.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                            value: desktopPrefs.lyricsLocked,
                            onChanged: (v) {
                              ref
                                  .read(desktopBehaviorPrefsProvider.notifier)
                                  .setLyricsLocked(v);
                            },
                          ),
                          SwitchListTile(
                            key: const Key('settings_smtc_switch'),
                            title: const Text('Windows 系统媒体面板（SMTC）'),
                            subtitle: const Text(
                              '在音量弹窗媒体卡 / 系统媒体中心展示封面、UP 主与播放进度，支持面板按键与拖动进度。开启后物理媒体键交由系统面板接管（防跳两首），Ctrl+Alt 备用快捷键始终保留；关闭 SMTC 则恢复键盘媒体键热键。',
                              style: TextStyle(
                                color: AppTokens.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                            value: desktopPrefs.smtcEnabled,
                            onChanged: (v) {
                              ref
                                  .read(desktopBehaviorPrefsProvider.notifier)
                                  .setSmtcEnabled(v);
                            },
                          ),
                          const Padding(
                            padding: EdgeInsets.fromLTRB(
                              AppTokens.spaceMd,
                              0,
                              AppTokens.spaceMd,
                              AppTokens.spaceMd,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '全局快捷键：键盘媒体键（播放/暂停、上一首、下一首），备用组合 Ctrl+Alt+P / Ctrl+Alt+← / Ctrl+Alt+→（即使媒体键被其他软件占用也可用）。',
                                style: TextStyle(
                                  color: AppTokens.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WhiteCard extends StatelessWidget {
  const _WhiteCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppTokens.spaceMd),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTokens.cardWhite,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: const BorderSide(color: AppTokens.hairline),
      ),
      child: Padding(padding: padding, child: child),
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
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppTokens.emeraldDeep,
        ),
      ),
    );
  }
}
