import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bili/bili_providers.dart';
import '../../data/lyrics/lyric_models.dart';
import '../../data/lyrics/lyrics_manual_store.dart';
import '../../data/lyrics/lyrics_repository.dart';
import '../../desktop/desktop_shell_providers.dart';
import '../../player/playback_providers.dart';

/// 歌词仓库（B 站 CC 登录态优先 + 网易云公开 LRC 兜底，零 Cookie 外泄）。
final lyricsRepositoryProvider = Provider<LyricsRepository>((ref) {
  return LyricsRepository(
    biliClient: ref.watch(biliClientProvider),
    manualStore: const SharedPreferencesLyricsManualStore(),
    minNeteaseInterval: Platform.environment['FLUTTER_TEST'] == 'true'
        ? Duration.zero
        : null,
  );
});

/// 是否自动在切歌时匹配歌词。
///
/// 生产默认 true；`flutter test` 环境默认 false，防止测试意外发起后台真实网络请求
/// 或留下节流 Timer。歌词 widget 测试可注入假仓库后 override 为 true 验证自动链路。
final lyricsAutoResolveProvider = Provider<bool>((ref) {
  return Platform.environment['FLUTTER_TEST'] != 'true';
});

enum LyricsLoadStatus { idle, loading, ready, empty, candidates }

class LyricsViewState {
  const LyricsViewState({
    this.trackKey = '',
    this.status = LyricsLoadStatus.idle,
    this.lines = const <LyricLine>[],
    this.source = LyricSource.none,
    this.matchLabel = '',
    this.message = '',
    this.candidates = const <LyricCandidate>[],
    this.searchResults = const <LyricCandidate>[],
    this.isSearching = false,
    this.searchError = '',
    this.lastSearchKeyword = '',
  });

  final String trackKey;
  final LyricsLoadStatus status;
  final List<LyricLine> lines;

  /// 命中歌词来源（B 站 CC / AI 字幕 / 网易云歌词）。
  final LyricSource source;

  /// 命中版本补充说明（例如「歌名 · 歌手」），供用户核对版本是否一致。
  final String matchLabel;
  final String message;
  final List<LyricCandidate> candidates;

  /// 手动重搜弹窗内的搜索结果与加载态。
  final List<LyricCandidate> searchResults;
  final bool isSearching;
  final String lastSearchKeyword;

  /// 手动重搜的网络/服务异常提示（真空结果时为空串）。
  final String searchError;

  LyricsViewState copyWith({
    String? trackKey,
    LyricsLoadStatus? status,
    List<LyricLine>? lines,
    LyricSource? source,
    String? matchLabel,
    String? message,
    List<LyricCandidate>? candidates,
    List<LyricCandidate>? searchResults,
    bool? isSearching,
    String? lastSearchKeyword,
    String? searchError,
  }) {
    return LyricsViewState(
      trackKey: trackKey ?? this.trackKey,
      status: status ?? this.status,
      lines: lines ?? this.lines,
      source: source ?? this.source,
      matchLabel: matchLabel ?? this.matchLabel,
      message: message ?? this.message,
      candidates: candidates ?? this.candidates,
      searchResults: searchResults ?? this.searchResults,
      isSearching: isSearching ?? this.isSearching,
      lastSearchKeyword: lastSearchKeyword ?? this.lastSearchKeyword,
      searchError: searchError ?? this.searchError,
    );
  }
}

/// 歌词加载与匹配控制器。
///
/// 只订阅 [PlaybackService.stateStream] 中的「曲目变化」，绝不订阅每秒 position 流
/// （当前高亮行由 UI 用 `findActiveLineIndex(lines, positionMs)` 本地计算，零额外网络开销）。
/// 切歌竞态通过自增 [_loadSeq] 令牌保护，旧请求后返回也不会覆盖新曲歌词（防串词）。
class LyricsController extends Notifier<LyricsViewState> {
  StreamSubscription<PlaybackState>? _sub;
  int _loadSeq = 0;
  int _searchSeq = 0;
  bool _disposed = false;

  /// 曲目切换代数（同 bvid 仅补齐 cid 不递增），用于限制每曲只做一次时长修正重匹配。
  int _trackEpoch = 0;

  /// 已完成「真实播放时长修正重匹配」的曲目代数。
  int _durationAdjustedEpoch = -1;

  /// 最近一次自动匹配实际使用的时长（毫秒）。
  int _lastUsedDurationMs = 0;

  @override
  LyricsViewState build() {
    final service = ref.watch(playbackServiceProvider);
    _sub = service.stateStream.listen(
      (s) => _onPlaybackStateChanged(s),
      onError: (Object _) {},
    );
    ref.onDispose(() {
      _disposed = true;
      _loadSeq++;
      _searchSeq++;
      unawaited(_sub?.cancel());
      _sub = null;
    });

    final initialTrack = service.currentState.currentTrack;
    final initialKey = initialTrack == null
        ? ''
        : LyricsRepository.trackKeyOf(initialTrack.bvid, initialTrack.cid);
    final initialState = LyricsViewState(trackKey: initialKey);

    if (initialTrack != null && ref.read(lyricsAutoResolveProvider)) {
      // 延后到微任务加载，避免在 build 同步阶段发起 state 变更。
      Future<void>.microtask(() {
        if (!_disposed) _loadTrack(initialTrack, forceRefresh: false);
      });
    }

    // 桌面歌词后开启同步：用户在歌词已加载后开启桌面悬浮歌词开关时，
    // 立即把当前已匹配歌词推送给桌面歌词窗口，无需等待下一次切歌或重新匹配。
    // （非 Windows 端 desktopBehaviorPrefsProvider.lyricsEnabled 恒为 false，不会触发推送。）
    ref.listen(desktopBehaviorPrefsProvider.select((p) => p.lyricsEnabled), (
      previous,
      next,
    ) {
      if (next && !(previous ?? false)) {
        Future<void>.microtask(() {
          if (!_disposed && ref.mounted) {
            _syncToDesktopLyrics(state);
          }
        });
      }
    });
    return initialState;
  }

  String _resolvedCidKey(TrackRef track) =>
      LyricsRepository.trackKeyOf(track.bvid, track.cid);

  void _onPlaybackTrackMaybeChanged(TrackRef? next) {
    if (_disposed) return;
    if (next == null) {
      if (state.trackKey.isNotEmpty) {
        _emit(const LyricsViewState());
      }
      return;
    }

    // 解析当前已记录 key 的 bvid 与 cid（格式 bvid:cid）。
    final currentKey = state.trackKey;
    final sep = currentKey.lastIndexOf(':');
    final currentBvid = sep > 0 ? currentKey.substring(0, sep) : '';
    final currentCid = sep > 0
        ? int.tryParse(currentKey.substring(sep + 1))
        : null;
    final nextCid = next.cid;

    if (currentBvid == next.bvid && currentKey.isNotEmpty) {
      // 同一 bvid：从未知 cid 补齐为真实 cid 时，更新 key 并用真实 cid 重查一次歌词
      // （起播 cid 未知时 B 站 CC 因缺 cid 被跳过只能走网易云兜底；补齐 cid 后重查可命中 CC/AI 字幕）。
      // forceRefresh=false 保证仍优先尊重用户手动选词记忆；_loadTrack 内自增 _loadSeq 自动作废旧 cid=0 在飞请求。
      // 若 cid 从一个有效值切到另一个有效值（多 P 换集）同样重新加载。
      final cidOnlyFilled =
          (currentCid == null || currentCid == 0) &&
          nextCid != null &&
          nextCid > 0;
      if (cidOnlyFilled) {
        final newKey = _resolvedCidKey(next);
        _emit(state.copyWith(trackKey: newKey));
        // 登录态下 B 站 CC/AI 字幕查询依赖真实 cid（未登录本就不查 CC，无需重搜避免起播重复请求）：
        // 若当前因 cid 未知未走 CC 或走了网易云兜底，补齐真实 cid 后自动重查一次命中 CC/AI 字幕。
        final canQueryBiliCc = ref
            .read(biliClientProvider)
            .cookieJar
            .hasSessdata;
        final hasBiliCcAlready =
            state.source == LyricSource.bilibiliCc ||
            state.source == LyricSource.bilibiliAiCc;
        if (canQueryBiliCc &&
            !hasBiliCcAlready &&
            ref.read(lyricsAutoResolveProvider)) {
          unawaited(_loadTrack(next, forceRefresh: false));
        }
        return;
      }
      if (_resolvedCidKey(next) == currentKey) return;
    }

    _trackEpoch++;
    _emit(LyricsViewState(trackKey: _resolvedCidKey(next)));
    if (ref.read(lyricsAutoResolveProvider)) {
      unawaited(_loadTrack(next, forceRefresh: false));
    }
  }

  /// 状态流入口：先判断曲目切换，再处理「首帧整稿估值时长 → 引擎真实分集时长」自动修正。
  ///
  /// 背景（9C Windows 实机抓到的真实 bug）：多 P / 合集稿件 `TrackRef.durationSec` 是整稿总时长
  /// （如实测 11732s），起播首帧 `_state.duration` 被填成该估值，直接用于歌词时长优选会导致所有
  /// 4 分钟单曲偏差上万秒、排序退化成「歌越长排越前」并落入超容差候选列表。底层引擎（libmpv /
  /// just_audio）解析出当前分集真实流时长后才会发非 loading 态的 `duration`，此时若与上次匹配
  /// 时长偏差 >3s 则绕开内存会话缓存重匹配一次（仍优先尊重用户手动选词记忆，每曲最多一次）。
  void _onPlaybackStateChanged(PlaybackState s) {
    if (_disposed) return;
    _onPlaybackTrackMaybeChanged(s.currentTrack);

    final next = s.currentTrack;
    if (next == null || _disposed || !ref.mounted) return;
    if (!ref.read(lyricsAutoResolveProvider)) return;
    if (s.status == PlaybackStatus.loading) return;
    final realMs = s.duration.inMilliseconds;
    if (realMs <= 0 || _lastUsedDurationMs <= 0) return;
    if ((realMs - _lastUsedDurationMs).abs() <= 3000) return;
    if (_durationAdjustedEpoch == _trackEpoch) return;

    final cur = ref.read(playbackServiceProvider).currentState.currentTrack;
    if (cur == null || cur.bvid != next.bvid) return;
    _durationAdjustedEpoch = _trackEpoch;
    unawaited(_loadTrack(cur, forceRefresh: false, ignoreSessionCache: true));
  }

  Future<void> _loadTrack(
    TrackRef track, {
    required bool forceRefresh,
    bool ignoreSessionCache = false,
  }) async {
    final seq = ++_loadSeq;
    final repo = ref.read(lyricsRepositoryProvider);
    final realDurMs = ref
        .read(playbackServiceProvider)
        .currentState
        .duration
        .inMilliseconds;
    final durationMs = realDurMs > 0 ? realDurMs : track.durationSec * 1000;
    _lastUsedDurationMs = durationMs;
    final res = await repo.resolveLyrics(
      bvid: track.bvid,
      cid: track.cid,
      title: track.title,
      partTitle: track.partTitle,
      upName: track.upName,
      durationMs: durationMs,
      forceRefresh: forceRefresh,
      ignoreSessionCache: ignoreSessionCache,
      // 切歌后立即作废排队中的网易云搜索/拉词任务，不再空发请求也不占节流配额。
      shouldSkip: () => _disposed || seq != _loadSeq,
    );
    if (_disposed || seq != _loadSeq || !ref.mounted) return;
    // 二次核对当前播放曲目仍是发起请求时的同一首，防止乱序覆盖。
    final nowTrack = ref
        .read(playbackServiceProvider)
        .currentState
        .currentTrack;
    if (nowTrack == null || nowTrack.bvid != track.bvid) return;
    _applyResolveResult(res, keepTrackKey: state.trackKey);
  }

  void _applyResolveResult(
    LyricResolveResult res, {
    required String keepTrackKey,
  }) {
    switch (res.type) {
      case LyricResolveType.bundle:
        final b = res.bundle!;
        _emit(
          LyricsViewState(
            trackKey: keepTrackKey,
            status: LyricsLoadStatus.ready,
            lines: b.lines,
            source: b.source,
            matchLabel: b.sourceLabel,
            message: '',
          ),
        );
      case LyricResolveType.empty:
        _emit(
          LyricsViewState(
            trackKey: keepTrackKey,
            status: LyricsLoadStatus.empty,
            message: res.message.isEmpty
                ? '暂未找到匹配的歌词，可点击「重搜」手动选择版本'
                : res.message,
            candidates: res.candidates,
          ),
        );
      case LyricResolveType.candidates:
        _emit(
          LyricsViewState(
            trackKey: keepTrackKey,
            status: LyricsLoadStatus.candidates,
            message: res.message,
            candidates: res.candidates,
          ),
        );
    }
  }

  void _emit(LyricsViewState next) {
    if (_disposed || !ref.mounted) return;
    state = next;
    _syncToDesktopLyrics(next);
  }

  /// 将匹配到的歌词同步给 Windows 桌面悬浮歌词（用户未开播放页时同样实时有词）。
  void _syncToDesktopLyrics(LyricsViewState s) {
    try {
      final desktop = ref.read(desktopShellServiceProvider)?.lyricsController;
      if (desktop == null) return;
      final statusText = switch (s.status) {
        LyricsLoadStatus.loading => '正在匹配歌词…',
        LyricsLoadStatus.empty ||
        LyricsLoadStatus.candidates => '暂无歌词 · 可在 BiListen 手动重搜',
        _ => 'BiListen 桌面歌词 · 播放音乐自动匹配',
      };
      desktop.setLyricLines(s.lines, statusText: statusText);
    } on Object {
      // 桌面歌词同步失败不影响面板歌词展示。
    }
  }

  /// 手动重搜关键词（保留在 state.searchResults 供弹窗展示）。
  Future<void> searchManually(String keyword) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return;
    final seq = ++_searchSeq;
    _emit(
      state.copyWith(
        isSearching: true,
        lastSearchKeyword: kw,
        searchResults: const <LyricCandidate>[],
        searchError: '',
      ),
    );
    final repo = ref.read(lyricsRepositoryProvider);
    List<LyricCandidate>? results;
    try {
      // 仓库层 searchCandidates 已内置「超时重试一次 + 干净连接」，此处不再嵌套重试，
      // 避免 2x2 放大请求次数。
      results = await repo.searchCandidates(kw, limit: 10, throwOnError: true);
    } on LyricsSearchException {
      results = null;
    } on Object {
      results = null;
    }
    if (_disposed || seq != _searchSeq || !ref.mounted) return;
    if (results == null) {
      _emit(
        state.copyWith(
          isSearching: false,
          searchResults: const <LyricCandidate>[],
          searchError: '歌词搜索超时或网络异常，请检查网络后点「搜索」重试',
        ),
      );
      return;
    }
    _emit(
      state.copyWith(
        isSearching: false,
        searchResults: results,
        searchError: '',
      ),
    );
  }

  void clearSearchResults() {
    _searchSeq++;
    if (state.searchResults.isEmpty &&
        !state.isSearching &&
        state.searchError.isEmpty) {
      return;
    }
    _emit(
      state.copyWith(
        searchResults: const <LyricCandidate>[],
        isSearching: false,
        searchError: '',
      ),
    );
  }

  /// 手动点选候选歌词（成功后持久化该 `bvid:cid` 的记忆版本并返回 true）。
  Future<bool> selectCandidate(LyricCandidate candidate) async {
    final track = ref.read(playbackServiceProvider).currentState.currentTrack;
    if (track == null) return false;
    final seq = ++_loadSeq;
    final res = await ref
        .read(lyricsRepositoryProvider)
        .loadFromCandidate(
          bvid: track.bvid,
          cid: track.cid,
          candidate: candidate,
          remember: true,
        );
    if (_disposed || seq != _loadSeq || !ref.mounted) return false;
    final ok = res.type == LyricResolveType.bundle;
    if (ok) {
      _durationAdjustedEpoch = _trackEpoch;
      _applyResolveResult(res, keepTrackKey: state.trackKey);
    } else {
      _emit(state.copyWith(message: res.message));
    }
    return ok;
  }

  /// 手动重试自动匹配（强制忽略会话缓存，清除旧错配）。
  Future<void> retryAuto() async {
    final track = ref.read(playbackServiceProvider).currentState.currentTrack;
    if (track == null) return;
    _emit(
      LyricsViewState(
        trackKey: _resolvedCidKey(track),
        status: LyricsLoadStatus.loading,
      ),
    );
    await _loadTrack(track, forceRefresh: true);
  }

  /// 清除本曲手动匹配记忆并恢复全自动匹配。
  Future<void> restoreAuto() async {
    final track = ref.read(playbackServiceProvider).currentState.currentTrack;
    if (track == null) return;
    final seq = ++_loadSeq;
    final realDurMs = ref
        .read(playbackServiceProvider)
        .currentState
        .duration
        .inMilliseconds;
    final durationMs = realDurMs > 0 ? realDurMs : track.durationSec * 1000;
    _lastUsedDurationMs = durationMs;
    _emit(
      LyricsViewState(
        trackKey: _resolvedCidKey(track),
        status: LyricsLoadStatus.loading,
      ),
    );
    final res = await ref
        .read(lyricsRepositoryProvider)
        .restoreAutoForTrack(
          bvid: track.bvid,
          cid: track.cid,
          title: track.title,
          partTitle: track.partTitle,
          upName: track.upName,
          durationMs: durationMs,
        );
    if (_disposed || seq != _loadSeq || !ref.mounted) return;
    _applyResolveResult(res, keepTrackKey: state.trackKey);
  }
}

final lyricsControllerProvider =
    NotifierProvider<LyricsController, LyricsViewState>(LyricsController.new);
