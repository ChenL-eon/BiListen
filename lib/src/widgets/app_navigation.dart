import 'package:material_ui/material_ui.dart';

import '../core/theme/tokens.dart';
import 'bili_cover_image.dart';
import 'vinyl_artwork.dart';

/// 手机底部导航（参考稿白色圆角底栏 + 中央凸起薄荷光环黑胶大圆钮）。
///
/// 五槽排布：首页 | 资料库 | [中央黑胶圆钮] | 队列 | 我的。
class MobileNavBar extends StatelessWidget {
  const MobileNavBar({
    required this.profileActive,
    required this.currentCoverUrl,
    required this.hasPlaying,
    required this.onHomeTap,
    required this.onLibraryTap,
    required this.onCenterTap,
    required this.onQueueTap,
    required this.onProfileTap,
    super.key,
  });

  /// true 表示当前处于「我的」主壳视图，false 表示首页发现视图。
  final bool profileActive;
  final String? currentCoverUrl;
  final bool hasPlaying;

  final VoidCallback onHomeTap;
  final VoidCallback onLibraryTap;
  final VoidCallback onCenterTap;
  final VoidCallback onQueueTap;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 82,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // 底栏白色主体。
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: 64,
              decoration: BoxDecoration(
                color: AppTokens.cardWhite,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppTokens.radiusXxl),
                ),
                border: const Border(
                  top: BorderSide(color: AppTokens.hairline),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTokens.textPrimary.withValues(alpha: 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
            ),
          ),
          // 五个槽位（第三槽留给中央凸起黑胶圆钮）。
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 64,
            child: Row(
              children: [
                Expanded(
                  child: _NavCell(
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                    label: '首页',
                    selected: !profileActive,
                    onTap: onHomeTap,
                  ),
                ),
                Expanded(
                  child: _NavCell(
                    icon: Icons.library_music_outlined,
                    activeIcon: Icons.library_music_rounded,
                    label: '收藏',
                    selected: false,
                    onTap: onLibraryTap,
                  ),
                ),
                const Expanded(child: SizedBox.shrink()),
                Expanded(
                  child: _NavCell(
                    icon: Icons.queue_music_outlined,
                    activeIcon: Icons.queue_music_rounded,
                    label: '队列',
                    selected: false,
                    onTap: onQueueTap,
                  ),
                ),
                Expanded(
                  child: _NavCell(
                    icon: Icons.person_outline_rounded,
                    activeIcon: Icons.person_rounded,
                    label: '我的',
                    selected: profileActive,
                    onTap: onProfileTap,
                  ),
                ),
              ],
            ),
          ),
          // 中央向上凸起的白托 + 荧光薄荷绿发光环黑胶播放球。
          Positioned(
            bottom: 20,
            child: GestureDetector(
              onTap: onCenterTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 86,
                height: 86,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppTokens.cardWhite,
                  shape: BoxShape.circle,
                ),
                child: Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: AppTokens.mintGlowShadows,
                    border: Border.all(color: AppTokens.mintGlow, width: 3),
                  ),
                  child: VinylDisc(
                    size: 66,
                    centerChild: hasPlaying && currentCoverUrl != null
                        ? BiliCoverImage(
                            url: currentCoverUrl,
                            borderRadius: AppTokens.radiusPill,
                            iconSize: 20,
                          )
                        : _fallbackCenter(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallbackCenter() {
    return Container(
      color: AppTokens.emerald,
      alignment: Alignment.center,
      child: const Icon(
        Icons.music_note_rounded,
        color: AppTokens.cardWhite,
        size: 22,
      ),
    );
  }
}

class _NavCell extends StatelessWidget {
  const _NavCell({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppTokens.emerald : AppTokens.iconTertiary;
    return Material(
      color: AppTokens.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? activeIcon : icon, color: color, size: 23),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppTokens.emerald : AppTokens.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 4.5,
              height: 4.5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? AppTokens.mintGlow : AppTokens.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Windows 宽屏桌面左侧竖向导航栏（延续同一极光白卡与翡翠绿胶囊选中态）。
class DesktopNavSidebar extends StatelessWidget {
  const DesktopNavSidebar({
    required this.profileActive,
    required this.onHomeTap,
    required this.onLibraryTap,
    required this.onQueueTap,
    required this.onProfileTap,
    required this.onSettingsTap,
    super.key,
  });

  final bool profileActive;
  final VoidCallback onHomeTap;
  final VoidCallback onLibraryTap;
  final VoidCallback onQueueTap;
  final VoidCallback onProfileTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      decoration: const BoxDecoration(
        color: AppTokens.cardWhite,
        border: Border(right: BorderSide(color: AppTokens.hairline)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceLg,
                AppTokens.spaceLg,
                AppTokens.spaceLg,
                AppTokens.spaceXl,
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppTokens.emerald,
                      borderRadius: BorderRadius.circular(
                        AppTokens.radiusSmPlus,
                      ),
                    ),
                    child: const Icon(
                      Icons.music_note_rounded,
                      color: AppTokens.cardWhite,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  const Expanded(
                    child: Text(
                      'BiTing',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: AppTokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _SideItem(
              icon: Icons.home_outlined,
              activeIcon: Icons.home_rounded,
              label: '首页',
              selected: !profileActive,
              onTap: onHomeTap,
            ),
            _SideItem(
              icon: Icons.library_music_outlined,
              activeIcon: Icons.library_music_rounded,
              label: '收藏',
              selected: false,
              onTap: onLibraryTap,
            ),
            _SideItem(
              icon: Icons.queue_music_outlined,
              activeIcon: Icons.queue_music_rounded,
              label: '播放队列',
              selected: false,
              onTap: onQueueTap,
            ),
            _SideItem(
              icon: Icons.person_outline_rounded,
              activeIcon: Icons.person_rounded,
              label: '我的',
              selected: profileActive,
              onTap: onProfileTap,
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceMd,
                0,
                AppTokens.spaceMd,
                AppTokens.spaceMd,
              ),
              child: Container(
                padding: const EdgeInsets.all(AppTokens.spaceMd),
                decoration: BoxDecoration(
                  color: AppTokens.emeraldSoft,
                  borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.headphones_rounded,
                          size: 18,
                          color: AppTokens.emeraldDeep,
                        ),
                        SizedBox(width: AppTokens.spaceXs),
                        Text(
                          '纯音频 · 纯净听',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTokens.emeraldDeep,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: AppTokens.spaceXs),
                    Text(
                      '收藏与历史仅存本机，不拉热门榜、不做冗余社交。',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.45,
                        color: AppTokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _SideItem(
              icon: Icons.settings_outlined,
              activeIcon: Icons.settings_rounded,
              label: '偏好设置',
              selected: false,
              onTap: onSettingsTap,
            ),
            const SizedBox(height: AppTokens.spaceMd),
          ],
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceMd,
        vertical: AppTokens.spaceXxs,
      ),
      child: Material(
        color: selected ? AppTokens.emeraldSoft : AppTokens.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusPill),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceMd,
              vertical: AppTokens.spaceSm + 2,
            ),
            child: Row(
              children: [
                Icon(
                  selected ? activeIcon : icon,
                  size: 20,
                  color: selected ? AppTokens.emerald : AppTokens.iconTertiary,
                ),
                const SizedBox(width: AppTokens.spaceSm + 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? AppTokens.emeraldDeep
                        : AppTokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
