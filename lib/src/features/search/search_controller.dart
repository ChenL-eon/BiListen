import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error/bili_exception.dart';
import '../../data/bili/bili_providers.dart';
import '../../data/bili/models/bili_models.dart';

class SearchState {
  const SearchState({
    required this.keyword,
    required this.items,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasMore,
    required this.currentPage,
    required this.hasSearched,
    this.errorMessage,
  });

  factory SearchState.initial() => const SearchState(
    keyword: '',
    items: [],
    isLoading: false,
    isLoadingMore: false,
    hasMore: false,
    currentPage: 0,
    hasSearched: false,
  );

  final String keyword;
  final List<VideoSearchItem> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int currentPage;
  final bool hasSearched;
  final String? errorMessage;

  SearchState copyWith({
    String? keyword,
    List<VideoSearchItem>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? currentPage,
    bool? hasSearched,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SearchState(
      keyword: keyword ?? this.keyword,
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      hasSearched: hasSearched ?? this.hasSearched,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final searchProvider = NotifierProvider<SearchController, SearchState>(
  SearchController.new,
);

/// 视频搜索状态（仅视频稿件，不做 UP 主搜索，不做时长过滤）。
class SearchController extends Notifier<SearchState> {
  @override
  SearchState build() => SearchState.initial();

  /// 搜索代数令牌：每次新搜索自增，旧请求（慢搜索/旧关键词 loadMore）返回时绝不覆盖新词状态。
  int _searchGeneration = 0;

  Future<void> search(String keyword) async {
    final kw = keyword.trim();
    // 不拦截 isLoading：loading 中用户提交新关键词应直接发起新搜索并令旧请求失效。
    if (kw.isEmpty) return;
    final gen = ++_searchGeneration;
    state = state.copyWith(
      keyword: kw,
      isLoading: true,
      isLoadingMore: false,
      hasSearched: true,
      clearError: true,
    );
    try {
      final result = await ref
          .read(contentRepositoryProvider)
          .searchVideos(kw, page: 1);
      if (!ref.mounted || gen != _searchGeneration) return;
      state = state.copyWith(
        keyword: kw,
        items: result.items,
        isLoading: false,
        hasMore: result.hasMore,
        currentPage: result.page,
        clearError: true,
      );
    } on BiliApiException catch (e) {
      if (!ref.mounted || gen != _searchGeneration) return;
      state = state.copyWith(
        isLoading: false,
        hasMore: false,
        items: const [],
        errorMessage: e.message,
      );
    } catch (_) {
      if (!ref.mounted || gen != _searchGeneration) return;
      state = state.copyWith(
        isLoading: false,
        hasMore: false,
        items: const [],
        errorMessage: '搜索请求异常，请稍后重试',
      );
    }
  }

  Future<void> refresh() async {
    final kw = state.keyword;
    if (kw.isNotEmpty) await search(kw);
  }

  /// 分页加载下一页（带防并发重入锁 + 搜索代数与关键词一致性校验）。
  Future<void> loadMore() async {
    if (state.isLoading ||
        state.isLoadingMore ||
        !state.hasMore ||
        state.keyword.isEmpty) {
      return;
    }
    final gen = _searchGeneration;
    final kw = state.keyword;
    state = state.copyWith(isLoadingMore: true);
    final nextPage = state.currentPage + 1;
    try {
      final result = await ref
          .read(contentRepositoryProvider)
          .searchVideos(kw, page: nextPage);
      // 若加载期间用户换了关键词或触发新搜索，直接丢弃这份旧分页结果。
      if (!ref.mounted || gen != _searchGeneration || state.keyword != kw) {
        return;
      }
      final existingBvids = state.items.map((e) => e.bvid).toSet();
      final merged = [
        ...state.items,
        ...result.items.where((e) => !existingBvids.contains(e.bvid)),
      ];
      state = state.copyWith(
        items: merged,
        isLoadingMore: false,
        hasMore: result.hasMore,
        currentPage: result.page,
        clearError: true,
      );
    } on BiliApiException catch (e) {
      if (!ref.mounted || gen != _searchGeneration || state.keyword != kw) {
        return;
      }
      state = state.copyWith(isLoadingMore: false, errorMessage: e.message);
    } catch (_) {
      if (!ref.mounted || gen != _searchGeneration || state.keyword != kw) {
        return;
      }
      state = state.copyWith(isLoadingMore: false);
    }
  }
}
