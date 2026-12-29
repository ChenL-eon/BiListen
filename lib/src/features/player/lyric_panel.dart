import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/lyrics/lyric_models.dart';
import '../../data/lyrics/lrc_parser.dart';
import '../../data/lyrics/lyrics_repository.dart';
import '../../desktop/desktop_shell_providers.dart';
import '../../player/playback_providers.dart';
import 'lyrics_providers.dart';

/// 二期 9C：播放页 LRC 行级歌词面板（极光翡翠风，非逐字歌词）。
///
/// 能力：当前行居中高亮与自动滚动、手动拖动暂停自动跟随并显示「回到当前行」、
/// 点击任意行跳转播放进度、来源与匹配版本展示、手动关键词重搜选词与恢复自动匹配、
/// Windows 桌面悬浮歌词快捷开关与锁定/解锁（鼠标穿透）。
class LyricPanel extends ConsumerStatefulWidget {
  const LyricPanel({super.key});

  @override
  ConsumerState<LyricPanel> createState() => _LyricPanelState();
}

class _LyricPanelState extends ConsumerState<LyricPanel> {
  static const double _itemExtent = 50;

  final ScrollController _scrollController = ScrollController();
  bool _autoFollow = true;
  int _lastScrolledIndex = -999;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _scrollToIndex(int index, {bool animate = true}) async {
    if (!_scrollController.hasClients || index < 0) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final target = (index * _itemExtent).clamp(0.0, maxScroll);
    _lastScrolledIndex = index;
    if (!mounted) return;
    if (animate) {
      await _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  void _pauseAutoFollow() {
    if (!_autoFollow || !mounted) return;
    setState(() => _autoFollow = false);
  }

  void _scheduleCenterIfNeeded(int activeIndex, int itemCount) {
    if (activeIndex < 0 || itemCount == 0) return;
    if (!_autoFollow || activeIndex == _lastScrolledIndex) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_autoFollow) return;
      _scrollToIndex(activeIndex);
    });
  }

  void _openSearchSheet(BuildContext context) {
    ref.read(lyricsControllerProvider.notifier).clearSearchResults();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTokens.canvasBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusXl),
        ),
      ),
      builder: (_) => const _LyricSearchSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lyricState = ref.watch(lyricsControllerProvider);
    final playback =
        ref.watch(playbackStateProvider).asData?.value ??
        ref.watch(playbackServiceProvider).currentState;
    final positionMs = playback.position.inMilliseconds;
    final activeIndex = findActiveLineIndex(lyricState.lines, positionMs);

    if (lyricState.status == LyricsLoadStatus.ready) {
      _scheduleCenterIfNeeded(activeIndex, lyricState.lines.length);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopBar(context, lyricState),
        Expanded(
          child: switch (lyricState.status) {
            LyricsLoadStatus.idle ||
            LyricsLoadStatus.loading => _buildLoading(lyricState),
            LyricsLoadStatus.ready => _buildLyricList(
              context,
              lyricState,
              activeIndex,
            ),
            LyricsLoadStatus.empty || LyricsLoadStatus.candidates =>
              _buildEmptyOrCandidates(context, lyricState),
          },
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppTokens.spaceMd,
            AppTokens.spaceXxs,
            AppTokens.spaceMd,
            AppTokens.spaceXs,
          ),
          child: Text(
            '行级 LRC 歌词（非逐字）· 点击歌词跳转进度 · 音频始终来自 B 站',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppTokens.textMuted),
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar(BuildContext context, LyricsViewState s) {
    final isWindows = Platform.isWindows;
    final desktopPrefs = isWindows
        ? ref.watch(desktopBehaviorPrefsProvider)
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceSm,
        vertical: AppTokens.spaceXxs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.status == LyricsLoadStatus.ready ? s.source.label : '歌词',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppTokens.emeraldDeep,
                  ),
                ),
                if (s.status == LyricsLoadStatus.ready &&
                    s.matchLabel.isNotEmpty)
                  Text(
                    s.matchLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTokens.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (isWindows) ...[
            IconButton(
              key: const Key('lyric_desktop_lyrics_button'),
              tooltip: desktopPrefs!.lyricsEnabled ? '关闭桌面悬浮歌词' : '开启桌面悬浮歌词',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                ref
                    .read(desktopBehaviorPrefsProvider.notifier)
                    .setLyricsEnabled(!desktopPrefs.lyricsEnabled);
              },
              icon: Icon(
                desktopPrefs.lyricsEnabled
                    ? Icons.picture_in_picture_alt_rounded
                    : Icons.picture_in_picture_outlined,
                size: 20,
                color: desktopPrefs.lyricsEnabled
                    ? AppTokens.emerald
                    : AppTokens.iconTertiary,
              ),
            ),
            if (desktopPrefs.lyricsEnabled)
              IconButton(
                key: const Key('lyric_desktop_lock_button'),
                tooltip: desktopPrefs.lyricsLocked
                    ? '解锁桌面歌词（关闭鼠标穿透）'
                    : '锁定桌面歌词（开启鼠标穿透）',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  ref
                      .read(desktopBehaviorPrefsProvider.notifier)
                      .setLyricsLocked(!desktopPrefs.lyricsLocked);
                },
                icon: Icon(
                  desktopPrefs.lyricsLocked
                      ? Icons.lock_rounded
                      : Icons.lock_open_rounded,
                  size: 20,
                  color: desktopPrefs.lyricsLocked
                      ? AppTokens.emerald
                      : AppTokens.iconTertiary,
                ),
              ),
          ],
          TextButton.icon(
            key: const Key('lyric_search_button'),
            onPressed: () => _openSearchSheet(context),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: AppTokens.emeraldDeep,
            ),
            icon: const Icon(Icons.search_rounded, size: 17),
            label: const Text(
              '重搜',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoading(LyricsViewState s) {
    final isIdle = s.status == LyricsLoadStatus.idle;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isIdle)
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppTokens.emerald,
              ),
            ),
          const SizedBox(height: AppTokens.spaceSm),
          Text(
            isIdle ? '播放音乐后自动匹配歌词' : '正在匹配歌词…',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLyricList(
    BuildContext context,
    LyricsViewState s,
    int activeIndex,
  ) {
    final lines = s.lines;
    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final verticalPad = math.max(
              0.0,
              constraints.maxHeight / 2 - _itemExtent / 2,
            );
            return Listener(
              onPointerSignal: (event) {
                // 鼠标滚轮/触控板滚动产生 PointerScrollEvent（程序 animateTo 绝不触发），
                // 修复桌面端仅用 ScrollStartNotification.dragDetails 导致滚轮被自动居中抢回的问题。
                if (event is PointerScrollEvent) {
                  _pauseAutoFollow();
                }
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  // 用户主动拖拽（手指/鼠标按下拖动）时也暂停自动跟随；程序 animateTo 不触发。
                  if (notification is ScrollStartNotification &&
                      notification.dragDetails != null) {
                    _pauseAutoFollow();
                  }
                  return false;
                },
                child: ListView.builder(
                  key: const Key('lyric_line_list'),
                  controller: _scrollController,
                  padding: EdgeInsets.symmetric(vertical: verticalPad),
                  itemExtent: _itemExtent,
                  itemCount: lines.length,
                  itemBuilder: (context, index) {
                    final isActive = index == activeIndex;
                    final line = lines[index];
                    return _LyricLineTile(
                      key: Key('lyric_line_$index'),
                      line: line,
                      isActive: isActive,
                      onTap: () {
                        setState(() => _autoFollow = true);
                        _scrollToIndex(index);
                        ref
                            .read(playbackServiceProvider)
                            .seekTo(Duration(milliseconds: line.timeMs));
                      },
                    );
                  },
                ),
              ),
            );
          },
        ),
        if (!_autoFollow && activeIndex >= 0)
          Positioned(
            right: AppTokens.spaceMd,
            bottom: AppTokens.spaceXs,
            child: FilledButton.tonalIcon(
              key: const Key('lyric_back_to_current_button'),
              onPressed: () {
                setState(() => _autoFollow = true);
                _scrollToIndex(activeIndex);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppTokens.emeraldSoft,
                foregroundColor: AppTokens.emeraldDeep,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.spaceMd,
                  vertical: AppTokens.spaceXs,
                ),
              ),
              icon: const Icon(Icons.my_location_rounded, size: 15),
              label: const Text('回到当前行', style: TextStyle(fontSize: 12)),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyOrCandidates(BuildContext context, LyricsViewState s) {
    final candidates = s.candidates;
    return Column(
      children: [
        const SizedBox(height: AppTokens.spaceSm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceMd),
          child: Text(
            s.message.isEmpty ? '暂未找到匹配的歌词，可手动重搜' : s.message,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: AppTokens.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: AppTokens.spaceXs),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppTokens.spaceSm,
          children: [
            TextButton.icon(
              key: const Key('lyric_retry_button'),
              onPressed: () =>
                  ref.read(lyricsControllerProvider.notifier).retryAuto(),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('自动重试', style: TextStyle(fontSize: 12)),
            ),
            if (s.status == LyricsLoadStatus.candidates)
              TextButton.icon(
                key: const Key('lyric_restore_auto_button'),
                onPressed: () =>
                    ref.read(lyricsControllerProvider.notifier).restoreAuto(),
                icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                label: const Text('清除记忆', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        if (candidates.isNotEmpty)
          Expanded(
            child: ListView.builder(
              key: const Key('lyric_candidates_list'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceMd,
                vertical: AppTokens.spaceXxs,
              ),
              itemCount: candidates.length,
              itemBuilder: (context, index) {
                final c = candidates[index];
                return _CandidateTile(
                  key: Key('lyric_candidate_${c.id}'),
                  candidate: c,
                  compact: true,
                  onTap: () async {
                    final ok = await ref
                        .read(lyricsControllerProvider.notifier)
                        .selectCandidate(c);
                    if (!context.mounted || ok) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ref.read(lyricsControllerProvider).message.isEmpty
                              ? '该候选暂无可用歌词，请换一个试试'
                              : ref.read(lyricsControllerProvider).message,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          )
        else
          const Spacer(),
      ],
    );
  }
}

class _LyricLineTile extends StatelessWidget {
  const _LyricLineTile({
    required this.line,
    required this.isActive,
    required this.onTap,
    super.key,
  });

  final LyricLine line;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceMd),
        child: Material(
          color: isActive ? AppTokens.emeraldSoft : AppTokens.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            child: Container(
              width: double.infinity,
              height: _LyricPanelState._itemExtent - 6,
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceSm,
                vertical: 4,
              ),
              alignment: Alignment.center,
              child: Text(
                line.text,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isActive ? 17 : 14.5,
                  height: 1.25,
                  fontWeight: isActive ? FontWeight.w800 : FontWeight.w500,
                  color: isActive
                      ? AppTokens.emeraldDeep
                      : AppTokens.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({
    required this.candidate,
    required this.onTap,
    this.compact = false,
    super.key,
  });

  final LyricCandidate candidate;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[
      if (candidate.artist.isNotEmpty) candidate.artist,
      candidate.formattedDuration,
      if (!compact && candidate.album != null && candidate.album!.isNotEmpty)
        candidate.album!,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: AppTokens.cardWhite,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceMd,
              vertical: AppTokens.spaceSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        candidate.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.textPrimary,
                        ),
                      ),
                      if (subtitleParts.isNotEmpty)
                        Text(
                          subtitleParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTokens.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppTokens.spaceSm),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppTokens.iconTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LyricSearchSheet extends ConsumerStatefulWidget {
  const _LyricSearchSheet();

  @override
  ConsumerState<_LyricSearchSheet> createState() => _LyricSearchSheetState();
}

class _LyricSearchSheetState extends ConsumerState<_LyricSearchSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final track = ref.read(playbackServiceProvider).currentState.currentTrack;
    final initial = track == null
        ? ''
        : LyricsRepository.cleanKeywordFromTitle(
            track.title,
            partTitle: track.partTitle,
          );
    _controller = TextEditingController(text: initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _doSearch() async {
    FocusScope.of(context).unfocus();
    await ref
        .read(lyricsControllerProvider.notifier)
        .searchManually(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(lyricsControllerProvider);
    final service = ref.watch(playbackServiceProvider);
    final playback =
        ref.watch(playbackStateProvider).asData?.value ?? service.currentState;
    final track = playback.currentTrack ?? service.currentState.currentTrack;
    final realSec = playback.duration.inSeconds;
    final effectiveSec = realSec > 0 ? realSec : (track?.durationSec ?? 0);
    final durationText = effectiveSec <= 0
        ? ''
        : '${effectiveSec ~/ 60}:${(effectiveSec % 60).toString().padLeft(2, '0')}';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.spaceLg,
            AppTokens.spaceLg,
            AppTokens.spaceLg,
            AppTokens.spaceMd,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '手动搜索歌词',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppTokens.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                '仅搜索歌词文本（网易云公开歌词库），不会下载或播放第三方音频。当前曲目时长：${durationText.isEmpty ? '未知' : durationText}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTokens.textSecondary,
                ),
              ),
              const SizedBox(height: AppTokens.spaceMd),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('lyric_search_input'),
                      controller: _controller,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _doSearch(),
                      decoration: InputDecoration(
                        hintText: '输入歌名 / 歌手关键词',
                        filled: true,
                        fillColor: AppTokens.cardWhite,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.spaceMd,
                          vertical: AppTokens.spaceSm + 2,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusMd,
                          ),
                          borderSide: const BorderSide(
                            color: AppTokens.chipBorder,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusMd,
                          ),
                          borderSide: const BorderSide(
                            color: AppTokens.chipBorder,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  FilledButton(
                    key: const Key('lyric_search_submit'),
                    onPressed: s.isSearching ? null : _doSearch,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTokens.emerald,
                      foregroundColor: AppTokens.cardWhite,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.spaceLg,
                        vertical: AppTokens.spaceSm + 4,
                      ),
                    ),
                    child: Text(s.isSearching ? '搜索中' : '搜索'),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.spaceSm),
              Row(
                children: [
                  Text(
                    s.searchResults.isEmpty && !s.isSearching
                        ? (s.searchError.isNotEmpty
                              ? s.searchError
                              : '点「搜索」查找候选版本，或恢复自动匹配')
                        : '共找到 ${s.searchResults.length} 个候选版本',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTokens.textMuted,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    key: const Key('lyric_restore_auto_in_sheet'),
                    onPressed: () async {
                      Navigator.of(context).pop();
                      await ref
                          .read(lyricsControllerProvider.notifier)
                          .restoreAuto();
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('恢复自动匹配', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.spaceXs),
              Flexible(
                child: s.isSearching
                    ? const Padding(
                        padding: EdgeInsets.all(AppTokens.spaceXl),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppTokens.emerald,
                          ),
                        ),
                      )
                    : s.searchResults.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(AppTokens.spaceXl),
                        child: Center(
                          child: Text(
                            s.searchError.isNotEmpty
                                ? s.searchError
                                : '暂无搜索结果（可修改关键词后重试）',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: s.searchError.isNotEmpty
                                  ? AppTokens.coralRed
                                  : AppTokens.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: s.searchResults.length,
                        itemBuilder: (context, index) {
                          final c = s.searchResults[index];
                          return _CandidateTile(
                            key: Key('lyric_search_result_${c.id}'),
                            candidate: c,
                            onTap: () async {
                              final ok = await ref
                                  .read(lyricsControllerProvider.notifier)
                                  .selectCandidate(c);
                              if (!context.mounted) return;
                              if (ok) {
                                Navigator.of(context).pop();
                              } else {
                                final msg = ref
                                    .read(lyricsControllerProvider)
                                    .message;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      msg.isEmpty ? '该候选没有可用歌词，请换其它版本' : msg,
                                    ),
                                  ),
                                );
                              }
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
