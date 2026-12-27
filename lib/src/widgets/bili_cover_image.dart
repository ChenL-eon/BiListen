import 'package:material_ui/material_ui.dart';

import '../core/constants/bili_constants.dart';
import '../core/theme/tokens.dart';
import '../core/utils/format_utils.dart';

const Map<String, String> _imageHeaders = {
  'Referer': BiliConstants.referer,
  'User-Agent': BiliConstants.ua,
};

/// 统一的 B 站封面图组件：规范化 URL、携带 Referer/UA 防盗链请求头、加载中/失败静态占位兜底。
///
/// 占位不启动无限动画 ProgressIndicator，避免测试 pump 与低端机空耗。
class BiliCoverImage extends StatelessWidget {
  const BiliCoverImage({
    required this.url,
    this.width,
    this.height,
    this.borderRadius = AppTokens.radiusMd,
    this.iconSize = 24,
    this.fit = BoxFit.cover,
    super.key,
  });

  final String? url;
  final double? width;
  final double? height;
  final double borderRadius;
  final double iconSize;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final normalized = normalizeImageUrl(url);
    Widget child = _CoverPlaceholder(
      width: width,
      height: height,
      iconSize: iconSize,
    );

    if (normalized.isNotEmpty) {
      child = Image.network(
        normalized,
        width: width,
        height: height,
        fit: fit,
        headers: _imageHeaders,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) =>
            _CoverPlaceholder(width: width, height: height, iconSize: iconSize),
        loadingBuilder: (context, imageWidget, loadingProgress) {
          if (loadingProgress == null) return imageWidget;
          return _CoverPlaceholder(
            width: width,
            height: height,
            iconSize: iconSize,
          );
        },
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(width: width, height: height, child: child),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder({this.width, this.height, required this.iconSize});

  final double? width;
  final double? height;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width ?? double.infinity,
      height: height ?? double.infinity,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTokens.emeraldSoft, AppTokens.surfaceSoft],
        ),
      ),
      child: Icon(
        Icons.music_note_rounded,
        size: iconSize,
        color: AppTokens.emerald.withValues(alpha: 0.55),
      ),
    );
  }
}

/// 圆形用户头像（带占位首字与防盗链兜底）。
class BiliAvatar extends StatelessWidget {
  const BiliAvatar({
    required this.url,
    required this.name,
    this.size = 44,
    super.key,
  });

  final String? url;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final normalized = normalizeImageUrl(url);
    final fallback = _AvatarFallback(name: name, size: size);

    Widget inner = fallback;
    if (normalized.isNotEmpty) {
      inner = Image.network(
        normalized,
        width: size,
        height: size,
        fit: BoxFit.cover,
        headers: _imageHeaders,
        errorBuilder: (context, error, stackTrace) => fallback,
        loadingBuilder: (context, imageWidget, progress) =>
            progress == null ? imageWidget : fallback,
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppTokens.cardWhite, width: 2),
        boxShadow: AppTokens.cardShadow,
      ),
      child: ClipOval(child: inner),
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isNotEmpty
        ? String.fromCharCode(name.trim().runes.first)
        : 'B';
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTokens.mintGlowSoft, AppTokens.auroraMint],
        ),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: AppTokens.emeraldDeep,
          fontSize: size * 0.4,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
