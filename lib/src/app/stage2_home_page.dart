import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_info.dart';
import '../core/theme/tokens.dart';
import '../core/utils/format_utils.dart';
import '../data/bili/models/bili_models.dart';
import '../data/library/library_models.dart';
import '../features/detail/video_detail_sheet.dart';
import '../features/library/library_page.dart';
import '../features/library/library_providers.dart';
import '../features/login/auth_controller.dart';
import '../features/login/qr_login_page.dart';
import '../features/player/player_page.dart';
import '../features/player/queue_page.dart';
import '../features/profile/profile_view.dart';
import '../features/search/search_controller.dart';
import '../features/settings/settings_page.dart';
import '../player/playback_providers.dart';
import '../widgets/app_navigation.dart';
import '../widgets/aurora_backdrop.dart';
import '../widgets/bili_cover_image.dart';
import '../widgets/mini_player_bar.dart';
import '../widgets/vinyl_artwork.dart';

/// 阶段 6 正式主壳（文件名沿用 stage2_home_page.dart 以保持既有入口 import 不变）。
///
/// - 窄屏（< 900，含 Android 手机与测试默认 800×600 画布）：顶部极光渐变 + 白胶囊搜索 +
///   账号状态卡 + 四枚深绿圆图标快捷入口 + 本地历史/收藏横幅与黑胶卡流；底部参考稿
///   拱形白底导航 + 中央薄荷光环黑胶圆钮，迷你播放条常驻其上。
/// - 宽屏桌面（>= 900，Windows 窗口默认 1280×800）：左侧固定导航边栏 + 右侧限宽主区 +
///   底部全宽桌面播放器控制台；全屏播放、队列、资料库均走独立路由。
/// - 搜索后切换为纯视频稿件结果单列表（无分类 Tab、不做 UP 主搜索、不做时长过滤），
///   完整保留阶段 2–5 分页、下拉刷新、风控与空结果提示逻辑及测试定位 Key。
class Stage2HomePage extends ConsumerStatefulWidget {
  const Stage2HomePage({super.key});

  @override
  ConsumerState<Stage2HomePage> createState() => _Stage2HomePageState();
}

class _Stage2HomePageState extends ConsumerState<Stage2HomePage> {
  bool _showProfile = false;

  void _openLibrary(int tab) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => LibraryPage(initialTab: tab)),
    );
  }

  void _openQueue() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const QueuePage()));
  }

  void _openSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
  }

  void _openPlayerPage() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PlayerPage()));
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= AppTokens.desktopBreakpoint;
    final service = ref.watch(playbackServiceProvider);
    final playback =
        ref.watch(playbackStateProvider).asData?.value ?? service.currentState;
    final hasPlaying =
        playback.currentTrack != null && playback.status != PlaybackStatus.idle;

    if (isDesktop) {
      return Scaffold(
        backgroundColor: AppTokens.canvasBg,
        bottomNavigationBar: const MiniPlayerBar(),
        body: SafeArea(
          child: Row(
            children: [
              DesktopNavSidebar(
                profileActive: _showProfile,
                onHomeTap: () => setState(() => _showProfile = false),
                onLibraryTap: () => _openLibrary(0),
                onQueueTap: _openQueue,
                onProfileTap: () => setState(() => _showProfile = true),
                onSettingsTap: _openSettings,
              ),
              Expanded(
                child: _showProfile
                    ? const ProfileView()
                    : HomeDiscoverContent(
                        embeddedInDesktop: true,
                        onOpenProfile: () =>
                            setState(() => _showProfile = true),
                      ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTokens.canvasBg,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayerBar(),
          MobileNavBar(
            profileActive: _showProfile,
            currentCoverUrl: playback.currentTrack?.coverUrl,
            hasPlaying: hasPlaying,
            onHomeTap: () => setState(() => _showProfile = false),
            onLibraryTap: () => _openLibrary(0),
            onCenterTap: _openPlayerPage,
            onQueueTap: _openQueue,
            onProfileTap: () => setState(() => _showProfile = true),
          ),
        ],
      ),
      body: _showProfile
          ? const ProfileView()
          : HomeDiscoverContent(
              onOpenProfile: () => setState(() => _showProfile = true),
            ),
    );
  }
}

/// 首页发现与搜索内容视图（窄屏主壳与桌面右侧主区共用）。
class HomeDiscoverContent extends ConsumerStatefulWidget {
  const HomeDiscoverContent({
    this.embeddedInDesktop = false,
    this.onOpenProfile,
    super.key,
  });

  final bool embeddedInDesktop;
  final VoidCallback? onOpenProfile;

  @override
  ConsumerState<HomeDiscoverContent> createState() =>
      _HomeDiscoverContentState();
}

class _HomeDiscoverContentState extends ConsumerState<HomeDiscoverContent> {
  final TextEditingController _keywordController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final PageController _bannerController = PageController();
  int _bannerIndex = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 200) {
      ref.read(searchProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _keywordController.dispose();
    _bannerController.dispose();
    super.dispose();
  }

  void _submitSearch([String? value]) {
    final kw = (value ?? _keywordController.text).trim();
    FocusScope.of(context).unfocus();
    if (kw.isEmpty) return;
    ref.read(searchProvider.notifier).search(kw);
  }

  void _openLibrary(int tab) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => LibraryPage(initialTab: tab)),
    );
  }

  void _openQueue() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const QueuePage()));
  }

  void _openSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final search = ref.watch(searchProvider);
    final favs =
        ref.watch(favoritesProvider).asData?.value ?? const <FavoriteRecord>[];
    final history =
        ref.watch(historyProvider).asData?.value ?? const <HistoryRecord>[];

    final body = SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppTokens.contentMaxWidth,
          ),
          child: Column(
            children: [
              _buildTopBar(),
              _buildSearchRow(search),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.spaceMd,
                  0,
                  AppTokens.spaceMd,
                  AppTokens.spaceSm,
                ),
                child: _AccountStrip(
                  auth: auth,
                  onLoginTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<bool>(
                        builder: (_) => const QrLoginPage(),
                      ),
                    );
                  },
                ),
              ),
              Expanded(
                child: search.hasSearched
                    ? _buildSearchArea(search)
                    : _buildDiscoverArea(favs, history),
              ),
            ],
          ),
        ),
      ),
    );

    return AuroraBackdrop(child: body);
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.spaceMd,
        AppTokens.spaceSm,
        AppTokens.spaceXs,
        AppTokens.spaceXs,
      ),
      child: Row(
        children: [
          if (widget.embeddedInDesktop) ...[
            const Text(
              '发现',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: AppTokens.textPrimary,
              ),
            ),
          ] else ...[
            Text(
              AppInfo.appName,
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: AppTokens.textPrimary,
              ),
            ),
          ],
          const SizedBox(width: AppTokens.spaceXs + 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTokens.mintGlowSoft, AppTokens.auroraMint],
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusPill),
            ),
            child: const Text(
              '阶段 6',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppTokens.emeraldDeep,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            key: const Key('home_favorites_button'),
            tooltip: '本地收藏',
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            onPressed: () => _openLibrary(0),
            icon: const Icon(
              Icons.favorite_border_rounded,
              color: AppTokens.textPrimary,
            ),
          ),
          IconButton(
            key: const Key('home_history_button'),
            tooltip: '播放历史',
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            onPressed: () => _openLibrary(1),
            icon: const Icon(
              Icons.history_rounded,
              color: AppTokens.textPrimary,
            ),
          ),
          IconButton(
            key: const Key('home_settings_button'),
            tooltip: '设置',
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            onPressed: _openSettings,
            icon: const Icon(
              Icons.settings_outlined,
              color: AppTokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchRow(SearchState search) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.spaceMd,
        0,
        AppTokens.spaceMd,
        AppTokens.spaceSm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: AppTokens.cardWhite.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                border: Border.all(color: AppTokens.hairline),
              ),
              child: TextField(
                controller: _keywordController,
                textInputAction: TextInputAction.search,
                onSubmitted: _submitSearch,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppTokens.textPrimary,
                ),
                decoration: const InputDecoration(
                  hintText: '搜索 B 站视频稿件（音乐、翻唱…）',
                  hintStyle: TextStyle(
                    color: AppTokens.textMuted,
                    fontSize: 13,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: AppTokens.spaceMd,
                    vertical: 13,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: AppTokens.iconTertiary,
                  ),
                  prefixIconConstraints: BoxConstraints(
                    minWidth: 38,
                    minHeight: 20,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppTokens.spaceSm),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTokens.emerald,
              foregroundColor: AppTokens.cardWhite,
              elevation: 0,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusPill),
              ),
            ),
            onPressed: search.isLoading ? null : () => _submitSearch(),
            child: const Text(
              '搜索',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscoverArea(
    List<FavoriteRecord> favs,
    List<HistoryRecord> history,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.spaceMd,
        AppTokens.spaceXs,
        AppTokens.spaceMd,
        AppTokens.spaceXxl,
      ),
      children: [
        _buildQuickEntries(),
        const SizedBox(height: AppTokens.spaceMd),
        _buildBanner(favs, history),
        const SizedBox(height: AppTokens.spaceLg),
        _buildSectionHeader(title: '最近播放', onMore: () => _openLibrary(1)),
        const SizedBox(height: AppTokens.spaceXs),
        SizedBox(height: 210, child: _buildRecentVinylStrip(favs, history)),
        const SizedBox(height: AppTokens.spaceLg),
        _buildSectionHeader(title: '我的收藏', onMore: () => _openLibrary(0)),
        const SizedBox(height: AppTokens.spaceXs),
        if (favs.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTokens.spaceLg),
            decoration: BoxDecoration(
              color: AppTokens.cardWhite,
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              border: Border.all(color: AppTokens.hairline),
            ),
            child: const Text(
              '还没有本地收藏\n在搜索结果卡片里点开详情，点亮「收藏本稿件」即可加入',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.55,
                color: AppTokens.textSecondary,
              ),
            ),
          )
        else
          for (final item in favs.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.spaceXs),
              child: _FavoriteAlbumRow(
                item: item,
                onTap: () => _playFavorite(item, favs),
                onUnfavorite: () => ref
                    .read(libraryServiceProvider)
                    .setFavorite(favorite: false, record: item),
              ),
            ),
      ],
    );
  }

  Widget _buildQuickEntries() {
    return Row(
      children: [
        Expanded(
          child: _QuickCircleEntry(
            icon: Icons.library_music_outlined,
            label: '本地收藏',
            onTap: () => _openLibrary(0),
          ),
        ),
        Expanded(
          child: _QuickCircleEntry(
            icon: Icons.history_rounded,
            label: '最近播放',
            onTap: () => _openLibrary(1),
          ),
        ),
        Expanded(
          child: _QuickCircleEntry(
            icon: Icons.queue_music_rounded,
            label: '播放队列',
            onTap: _openQueue,
          ),
        ),
        Expanded(
          child: _QuickCircleEntry(
            icon: Icons.person_outline_rounded,
            label: '个人中心',
            onTap: widget.onOpenProfile ?? () {},
          ),
        ),
      ],
    );
  }

  Widget _buildBanner(List<FavoriteRecord> favs, List<HistoryRecord> history) {
    // 未做推荐流、不拉 B 站热门榜：Banner 仅取本地最近历史或收藏真实数据轮播。
    final pages = <Widget>[];
    if (history.isNotEmpty) {
      for (final item in history.take(3)) {
        pages.add(
          _BannerCard(
            badge: '最近常听 · 点击续播',
            title: item.title,
            subtitle: item.upName ?? '哔哩哔哩音频',
            coverUrl: item.coverUrl,
            startColor: AppTokens.mintGlowSoft,
            endColor: AppTokens.auroraLavender,
            onTap: () => _playHistory(item, history),
          ),
        );
      }
    } else if (favs.isNotEmpty) {
      for (final item in favs.take(3)) {
        pages.add(
          _BannerCard(
            badge: '收藏精选 · 点击播放',
            title: item.title,
            subtitle: item.upName ?? '哔哩哔哩音频',
            coverUrl: item.coverUrl,
            startColor: AppTokens.auroraMint,
            endColor: AppTokens.auroraSky,
            onTap: () => _playFavorite(item, favs),
          ),
        );
      }
    } else {
      pages.add(
        _BannerCard(
          badge: AppInfo.appName,
          title: '把 B 站稿件，听成歌',
          subtitle: '纯音频播放 · 本地收藏 · 断点续播',
          coverUrl: null,
          startColor: AppTokens.mintGlowSoft,
          endColor: AppTokens.auroraLavender,
          onTap: () => FocusScope.of(context).unfocus(),
        ),
      );
    }

    final safeIndex = _bannerIndex.clamp(0, pages.length - 1);
    return Column(
      children: [
        SizedBox(
          height: 138,
          child: PageView(
            controller: _bannerController,
            onPageChanged: (i) => setState(() => _bannerIndex = i),
            children: pages,
          ),
        ),
        const SizedBox(height: AppTokens.spaceSm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < pages.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == safeIndex ? 14 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == safeIndex
                      ? AppTokens.emerald
                      : AppTokens.hairline,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildRecentVinylStrip(
    List<FavoriteRecord> favs,
    List<HistoryRecord> history,
  ) {
    if (history.isNotEmpty) {
      return ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: history.length > 12 ? 12 : history.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppTokens.spaceSm),
        itemBuilder: (context, i) {
          final item = history[i];
          return VinylCoverCard(
            title: item.title,
            subtitle: item.upName ?? formatDurationSec(item.durationSec),
            coverUrl: item.coverUrl,
            onTap: () => _playHistory(item, history),
            onPlayTap: () => _playHistory(item, history),
          );
        },
      );
    }
    if (favs.isNotEmpty) {
      return ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: favs.length > 12 ? 12 : favs.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppTokens.spaceSm),
        itemBuilder: (context, i) {
          final item = favs[i];
          return VinylCoverCard(
            title: item.title,
            subtitle: item.upName ?? '本地收藏',
            coverUrl: item.coverUrl,
            onTap: () => _playFavorite(item, favs),
            onPlayTap: () => _playFavorite(item, favs),
          );
        },
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceLg,
        vertical: AppTokens.spaceMd,
      ),
      decoration: BoxDecoration(
        color: AppTokens.cardWhite.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: AppTokens.hairline),
      ),
      child: Row(
        children: [
          const VinylDisc(size: 88, labelColor: AppTokens.vinylLabelMint),
          const SizedBox(width: AppTokens.spaceMd),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '你的黑胶唱片墙虚位以待',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: AppTokens.spaceXs),
                const Text(
                  '在上方搜索 B 站音乐稿件，点击右侧 ▶ 即可起播；播放过的曲目会自动出现在这里。',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: AppTokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required VoidCallback onMore,
  }) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppTokens.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
        const Spacer(),
        Material(
          color: AppTokens.cardWhite,
          borderRadius: BorderRadius.circular(AppTokens.radiusPill),
          child: InkWell(
            onTap: onMore,
            borderRadius: BorderRadius.circular(AppTokens.radiusPill),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                border: Border.all(color: AppTokens.chipBorder),
              ),
              child: const Text(
                '更多',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTokens.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _playFavorite(FavoriteRecord target, List<FavoriteRecord> all) {
    final queue = [for (final e in all) e.toTrackRef()];
    unawaited(
      ref
          .read(playbackServiceProvider)
          .playTrack(target.toTrackRef(), queue: queue),
    );
  }

  void _playHistory(HistoryRecord target, List<HistoryRecord> all) {
    final queue = [for (final e in all) e.toTrackRef()];
    var pos = target.initialPosition;
    if (target.durationSec > 0 &&
        target.positionSec >= target.durationSec - 3) {
      pos = Duration.zero;
    }
    unawaited(
      ref
          .read(playbackServiceProvider)
          .playTrack(target.toTrackRef(), queue: queue, initialPosition: pos),
    );
  }

  Widget _buildSearchArea(SearchState search) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final crossCount =
        MediaQuery.sizeOf(context).width >= AppTokens.tabletBreakpoint + 200
        ? 2
        : 1;

    Widget list;
    if (search.isLoading && search.items.isEmpty) {
      list = const Center(child: CircularProgressIndicator());
    } else if (search.errorMessage != null && search.items.isEmpty) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined, size: 40, color: scheme.outline),
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                search.errorMessage!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppTokens.spaceMd),
              FilledButton.tonal(
                onPressed: () => _submitSearch(search.keyword),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    } else if (search.items.isEmpty) {
      list = RefreshIndicator(
        onRefresh: () => ref.read(searchProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 120),
            Center(child: Text('没有找到相关视频稿件')),
          ],
        ),
      );
    } else if (crossCount == 1) {
      list = RefreshIndicator(
        onRefresh: () => ref.read(searchProvider.notifier).refresh(),
        child: ListView.builder(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: search.items.length + 1,
          itemBuilder: (context, index) {
            if (index == search.items.length) {
              return _SearchFooter(search: search, ref: ref, theme: theme);
            }
            final item = search.items[index];
            return _SearchItemCard(
              item: item,
              onTap: () => _showDetail(item),
              onQuickPlay: () => _quickPlay(item),
            );
          },
        ),
      );
    } else {
      // 桌面宽屏双列结果网格（仍保持无分类 Tab、触底加载与下拉刷新）。
      list = RefreshIndicator(
        onRefresh: () => ref.read(searchProvider.notifier).refresh(),
        child: GridView.builder(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppTokens.spaceXxl),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: AppTokens.spaceMd,
            mainAxisSpacing: AppTokens.spaceSm,
            mainAxisExtent: 112,
          ),
          itemCount: search.items.length + 1,
          itemBuilder: (context, index) {
            if (index == search.items.length) {
              return Center(
                child: _SearchFooter(search: search, ref: ref, theme: theme),
              );
            }
            final item = search.items[index];
            return _SearchItemCard(
              item: item,
              margin: EdgeInsets.zero,
              onTap: () => _showDetail(item),
              onQuickPlay: () => _quickPlay(item),
            );
          },
        ),
      );
    }

    return Column(
      children: [
        if (search.errorMessage != null && search.items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceMd,
              vertical: AppTokens.spaceXs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    search.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => ref.read(searchProvider.notifier).loadMore(),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        Expanded(child: list),
      ],
    );
  }

  void _quickPlay(VideoSearchItem item) {
    // cid 传空由播放核心自动调用详情接口补齐第一集 cid，再实时解析音频流起播。
    ref
        .read(playbackServiceProvider)
        .playTrack(
          TrackRef(
            bvid: item.bvid,
            title: item.title,
            upName: item.author,
            coverUrl: item.coverUrl,
            durationSec: item.durationSec,
          ),
        );
  }

  void _showDetail(VideoSearchItem item) {
    showVideoDetailSheet(
      context,
      bvid: item.bvid,
      title: item.title,
      upName: item.author,
      coverUrl: item.coverUrl,
      durationSec: item.durationSec,
    );
  }
}

class _AccountStrip extends StatelessWidget {
  const _AccountStrip({required this.auth, required this.onLoginTap});

  final AuthState auth;
  final VoidCallback onLoginTap;

  @override
  Widget build(BuildContext context) {
    final profile = auth.profile;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceSm + 4,
        vertical: AppTokens.spaceSm,
      ),
      decoration: BoxDecoration(
        color: AppTokens.cardWhite.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: AppTokens.hairline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              BiliAvatar(
                url: profile?.faceUrl,
                name: profile?.uname ?? '游客',
                size: 42,
              ),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: auth.isInitializing
                    ? const Text(
                        '正在初始化登录状态…',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    : profile != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            profile.uname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppTokens.textPrimary,
                            ),
                          ),
                          Text(
                            '已登录 · UID ${profile.mid}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTokens.textSecondary,
                            ),
                          ),
                        ],
                      )
                    : const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '当前：游客模式',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppTokens.textPrimary,
                            ),
                          ),
                          Text(
                            '登录解锁更高音质 · 收藏与历史仅存本机',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
              ),
              if (!auth.isInitializing)
                profile != null
                    ? _LogoutButton()
                    : FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTokens.emeraldSoft,
                          foregroundColor: AppTokens.emeraldDeep,
                          elevation: 0,
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusPill,
                            ),
                          ),
                        ),
                        onPressed: onLoginTap,
                        child: const Text(
                          '扫码登录',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
            ],
          ),
          if (auth.notice != null && auth.notice!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceXs),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  auth.notice!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTokens.textMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LogoutButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: AppTokens.textSecondary,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceSm),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: () => ref.read(authStateProvider.notifier).logout(),
      child: const Text('退出登录', style: TextStyle(fontSize: 12.5)),
    );
  }
}

class _QuickCircleEntry extends StatelessWidget {
  const _QuickCircleEntry({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceXs),
        child: Column(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTokens.emerald,
                boxShadow: [
                  BoxShadow(
                    color: AppTokens.emerald.withValues(alpha: 0.22),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Icon(icon, color: AppTokens.cardWhite, size: 25),
            ),
            const SizedBox(height: AppTokens.spaceXs + 1),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.coverUrl,
    required this.startColor,
    required this.endColor,
    required this.onTap,
  });

  final String badge;
  final String title;
  final String subtitle;
  final String? coverUrl;
  final Color startColor;
  final Color endColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceXxs),
      child: Material(
        color: AppTokens.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  startColor.withValues(alpha: 0.78),
                  endColor.withValues(alpha: 0.72),
                  AppTokens.cardWhite.withValues(alpha: 0.85),
                ],
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              border: Border.all(
                color: AppTokens.cardWhite.withValues(alpha: 0.8),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.spaceMd),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTokens.cardWhite.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusPill,
                            ),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppTokens.emeraldDeep,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceSm),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            color: AppTokens.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceXs),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  coverUrl != null
                      ? SizedBox(
                          width: 108,
                          height: 104,
                          child: Stack(
                            children: [
                              const Positioned(
                                right: 0,
                                top: 10,
                                child: VinylDisc(size: 84),
                              ),
                              Positioned(
                                left: 0,
                                top: 4,
                                child: BiliCoverImage(
                                  url: coverUrl,
                                  width: 88,
                                  height: 88,
                                  borderRadius: AppTokens.radiusMd,
                                ),
                              ),
                            ],
                          ),
                        )
                      : const VinylDisc(size: 104),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FavoriteAlbumRow extends StatelessWidget {
  const _FavoriteAlbumRow({
    required this.item,
    required this.onTap,
    required this.onUnfavorite,
  });

  final FavoriteRecord item;
  final VoidCallback onTap;
  final VoidCallback onUnfavorite;

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[
      if (item.upName != null && item.upName!.isNotEmpty) item.upName!,
      if (item.partTitle != null && item.partTitle!.isNotEmpty) item.partTitle!,
      if (item.durationSec > 0) formatDurationSec(item.durationSec),
    ];
    return Material(
      color: AppTokens.cardWhite,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: const BorderSide(color: AppTokens.hairline),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceMd,
          vertical: AppTokens.spaceXs,
        ),
        leading: BiliCoverImage(
          url: item.coverUrl,
          width: 52,
          height: 52,
          borderRadius: AppTokens.radiusSmPlus,
        ),
        title: Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppTokens.textPrimary,
          ),
        ),
        subtitle: Text(
          subtitleParts.join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: '取消收藏',
              visualDensity: VisualDensity.compact,
              onPressed: onUnfavorite,
              icon: const Icon(
                Icons.favorite_rounded,
                color: AppTokens.coralRed,
                size: 20,
              ),
            ),
            const Icon(
              Icons.play_circle_outline_rounded,
              color: AppTokens.emerald,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchItemCard extends StatelessWidget {
  const _SearchItemCard({
    required this.item,
    required this.onTap,
    this.onQuickPlay,
    this.margin = const EdgeInsets.symmetric(
      horizontal: AppTokens.spaceMd,
      vertical: AppTokens.spaceXs,
    ),
  });

  final VideoSearchItem item;
  final VoidCallback onTap;
  final VoidCallback? onQuickPlay;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: AppTokens.cardWhite,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: AppTokens.hairline),
        boxShadow: AppTokens.cardShadow,
      ),
      child: Material(
        color: AppTokens.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.spaceSm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                BiliCoverImage(
                  url: item.coverUrl,
                  width: 104,
                  height: 64,
                  borderRadius: AppTokens.radiusMd,
                  iconSize: 24,
                ),
                const SizedBox(width: AppTokens.spaceSm + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                          color: AppTokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.author.isNotEmpty ? item.author : '未知 UP 主',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTokens.textSecondary,
                        ),
                      ),
                      Text(
                        '时长 ${formatDurationSec(item.durationSec)} · 播放 ${formatPlayCount(item.playCount)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppTokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onQuickPlay != null)
                  IconButton(
                    key: Key('quick_play_${item.bvid}'),
                    tooltip: '立即播放首集',
                    style: IconButton.styleFrom(
                      backgroundColor: AppTokens.emerald,
                      foregroundColor: AppTokens.cardWhite,
                      minimumSize: const Size(36, 36),
                      maximumSize: const Size(36, 36),
                      padding: EdgeInsets.zero,
                      shape: const CircleBorder(),
                    ),
                    onPressed: onQuickPlay,
                    icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchFooter extends StatelessWidget {
  const _SearchFooter({
    required this.search,
    required this.ref,
    required this.theme,
  });

  final SearchState search;
  final WidgetRef ref;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      child: Center(
        child: search.isLoadingMore
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : search.hasMore
            ? TextButton(
                onPressed: () => ref.read(searchProvider.notifier).loadMore(),
                child: const Text('加载更多'),
              )
            : Text(
                '已展示当前结果（共 ${search.items.length} 条）',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTokens.textMuted,
                ),
              ),
      ),
    );
  }
}
