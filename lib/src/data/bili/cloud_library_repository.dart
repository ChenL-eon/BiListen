import '../../core/constants/bili_constants.dart';
import '../../core/error/bili_exception.dart';
import 'bili_client.dart';
import 'models/cloud_library_models.dart';

/// 云端资料库协议仓库（阶段 9A 新增，只读）：B 站云端收藏夹与云端播放历史。
///
/// 严格红线：
/// - **只发 GET 只读请求**：不调用任何 B 站收藏/历史的写入或删除接口（无需 csrf）；
/// - **不写本地 SQLite**：本地收藏/历史仍由 `LibraryService` 独立维护，互不污染；
/// - **不做业务过滤**（AGENTS 铁律 12）：协议层完整解析 `list`/`medias` 返回全部条目。
class CloudLibraryRepository {
  CloudLibraryRepository(this._client);

  final BiliClient _client;

  /// 拉取用户创建的收藏夹列表（含默认收藏夹），`up_mid` 必须 > 0（需登录）。
  Future<List<CloudFavoriteFolder>> fetchFavoriteFolders(int upMid) async {
    if (upMid <= 0) {
      throw const BiliApiException(-101, '请先登录 B 站账号后查看云端收藏');
    }
    final data = await _client.getApiData(
      '${BiliConstants.apiBase}/x/v3/fav/folder/created/list-all',
      query: {'up_mid': upMid},
    );
    final rawList = data['list'];
    if (rawList is! List) return const [];
    final result = <CloudFavoriteFolder>[];
    for (final e in rawList) {
      if (e is Map) {
        result.add(CloudFavoriteFolder.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return result;
  }

  /// 拉取某个收藏夹内的稿件分页（`media_id` 传收藏夹的 `id` 字段）。
  Future<CloudMediaPage> fetchFolderItems(
    int mediaId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    if (mediaId <= 0) {
      throw const BiliApiException(-400, '收藏夹 media_id 非法');
    }
    final data = await _client.getApiData(
      '${BiliConstants.apiBase}/x/v3/fav/resource/list',
      query: {
        'media_id': mediaId,
        'pn': page,
        'ps': pageSize,
        'platform': 'web',
      },
    );
    final rawMedias = data['medias'];
    final items = <CloudMediaItem>[];
    if (rawMedias is List) {
      for (final e in rawMedias) {
        if (e is Map) {
          items.add(CloudMediaItem.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }
    final rawMore = data['has_more'];
    final hasMore = rawMore is bool
        ? rawMore
        : rawMore is num
        ? rawMore != 0
        : false;
    return CloudMediaPage(
      items: items,
      page: page,
      hasMore: hasMore && items.isNotEmpty,
    );
  }

  /// 拉取云端播放历史游标分页。首次 `max=0, viewAt=0, business=''`。
  Future<CloudHistoryPage> fetchHistory({
    int max = 0,
    int viewAt = 0,
    String business = '',
  }) async {
    final data = await _client.getApiData(
      '${BiliConstants.apiBase}/x/web-interface/history/cursor',
      query: {'max': max, 'view_at': viewAt, 'business': business},
    );
    final rawList = data['list'];
    final items = <CloudHistoryItem>[];
    if (rawList is List) {
      for (final e in rawList) {
        if (e is Map) {
          items.add(CloudHistoryItem.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }

    final rawCursor = data['cursor'];
    final cursor = rawCursor is Map
        ? Map<String, dynamic>.from(rawCursor)
        : const <String, dynamic>{};
    final nextMax = (cursor['max'] as num?)?.toInt() ?? 0;
    final nextViewAt = (cursor['view_at'] as num?)?.toInt() ?? 0;
    final nextBusiness = cursor['business'] as String? ?? '';

    // API.md 5.3：cursor.max == 0 表示没有下一页；首屏空列表也直接视为无更多。
    final hasMore = nextMax != 0 && items.isNotEmpty;
    return CloudHistoryPage(
      items: items,
      hasMore: hasMore,
      nextMax: nextMax,
      nextViewAt: nextViewAt,
      nextBusiness: nextBusiness,
    );
  }
}
