import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bili/bili_providers.dart';
import '../../data/bili/models/cloud_library_models.dart';
import '../login/auth_controller.dart';

/// 阶段 9A 云端资料库状态（只读，不写入本地 SQLite / LibraryService）。
///
/// 登录态直接监听 `authStateProvider`：登录或退出登录时自动重建对应列表；
/// 未登录时 `build` 返回空数据且不发请求，由 UI 显示扫码登录引导。

final cloudFoldersProvider =
    AsyncNotifierProvider<CloudFoldersController, List<CloudFavoriteFolder>>(
      CloudFoldersController.new,
    );

class CloudFoldersController extends AsyncNotifier<List<CloudFavoriteFolder>> {
  @override
  Future<List<CloudFavoriteFolder>> build() async {
    final auth = ref.watch(authStateProvider);
    final mid = auth.profile?.mid ?? 0;
    if (!auth.isLoggedIn || mid <= 0) return const [];
    final repo = ref.watch(cloudLibraryRepositoryProvider);
    return repo.fetchFavoriteFolders(mid);
  }

  Future<void> refresh() async {
    final auth = ref.read(authStateProvider);
    final mid = auth.profile?.mid ?? 0;
    if (!auth.isLoggedIn || mid <= 0) {
      state = const AsyncData([]);
      return;
    }
    final repo = ref.read(cloudLibraryRepositoryProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => repo.fetchFavoriteFolders(mid));
  }
}

/// 云端历史列表不可变状态（区分首屏加载与触底加载更多）。
class CloudHistoryState {
  const CloudHistoryState({
    required this.items,
    required this.hasMore,
    required this.max,
    required this.viewAt,
    required this.business,
    this.isLoadingMore = false,
  });

  factory CloudHistoryState.fromFirstPage(CloudHistoryPage page) {
    return CloudHistoryState(
      items: page.items,
      hasMore: page.hasMore,
      max: page.nextMax,
      viewAt: page.nextViewAt,
      business: page.nextBusiness,
    );
  }

  final List<CloudHistoryItem> items;
  final bool hasMore;
  final int max;
  final int viewAt;
  final String business;
  final bool isLoadingMore;

  CloudHistoryState copyWith({
    List<CloudHistoryItem>? items,
    bool? hasMore,
    int? max,
    int? viewAt,
    String? business,
    bool? isLoadingMore,
  }) {
    return CloudHistoryState(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      max: max ?? this.max,
      viewAt: viewAt ?? this.viewAt,
      business: business ?? this.business,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
}

final cloudHistoryProvider =
    AsyncNotifierProvider<CloudHistoryController, CloudHistoryState>(
      CloudHistoryController.new,
    );

class CloudHistoryController extends AsyncNotifier<CloudHistoryState> {
  int _generation = 0;

  static const CloudHistoryState _empty = CloudHistoryState(
    items: [],
    hasMore: false,
    max: 0,
    viewAt: 0,
    business: '',
  );

  @override
  Future<CloudHistoryState> build() async {
    // 每次 build / rebuild（含登出切换账号）递增代数，作废仍在飞的 refresh / loadMore 迟到结果。
    _generation++;
    // Riverpod 3 下 provider rebuild 会新建 Notifier 实例并先执行旧实例注册的 onDispose 回调：
    // 在 onDispose 中递增本（旧）实例的代数，确保绑定在旧实例上的在飞请求闭包看到 gen != _generation 而丢弃。
    ref.onDispose(() {
      _generation++;
    });
    final auth = ref.watch(authStateProvider);
    if (!auth.isLoggedIn) return _empty;
    final repo = ref.watch(cloudLibraryRepositoryProvider);
    final first = await repo.fetchHistory();
    return CloudHistoryState.fromFirstPage(first);
  }

  Future<void> refresh() async {
    final gen = ++_generation;
    final auth = ref.read(authStateProvider);
    if (!auth.isLoggedIn) {
      if (ref.mounted) state = const AsyncData(_empty);
      return;
    }
    final repo = ref.read(cloudLibraryRepositoryProvider);
    final next = await AsyncValue.guard(
      () async => CloudHistoryState.fromFirstPage(await repo.fetchHistory()),
    );
    // 过期 refresh 结果不覆盖更新的列表。
    if (ref.mounted && gen == _generation) {
      state = next;
    }
  }

  /// 触底加载下一页（游标 `max/view_at/business` 来自上一页响应）。
  /// 抛错由 UI 捕获弹 SnackBar，不把已加载列表清空成整屏错误。
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.isLoadingMore) return;
    final auth = ref.read(authStateProvider);
    if (!auth.isLoggedIn) return;

    final gen = _generation;
    final repo = ref.read(cloudLibraryRepositoryProvider);
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final next = await repo.fetchHistory(
        max: current.max,
        viewAt: current.viewAt,
        business: current.business,
      );
      // 若期间发生了 refresh / rebuild / 登出，当前 state 与游标已不属于本次请求快照，直接丢弃。
      if (!ref.mounted || gen != _generation) return;
      final merged = <CloudHistoryItem>[...current.items];
      final seen = {
        for (final e in current.items) '${e.bvid}|${e.cid}|${e.viewAt}',
      };
      for (final e in next.items) {
        final key = '${e.bvid}|${e.cid}|${e.viewAt}';
        if (seen.add(key)) merged.add(e);
      }
      state = AsyncData(
        CloudHistoryState(
          items: merged,
          hasMore: next.hasMore,
          max: next.nextMax,
          viewAt: next.nextViewAt,
          business: next.nextBusiness,
        ),
      );
    } catch (_) {
      // 过期请求的失败不再把已刷新的新列表回滚成旧快照，也不再抛错弹误导性 SnackBar。
      if (!ref.mounted || gen != _generation) return;
      state = AsyncData(current.copyWith(isLoadingMore: false));
      rethrow;
    }
  }
}
