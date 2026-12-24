import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/settings_provider.dart';
import '../services/offline_image_store.dart';

Widget _buildOfflinePlaceholder(double errorIconSize) {
  return Icon(
    Icons.catching_pokemon,
    color: Colors.grey,
    size: errorIconSize,
  );
}

Widget buildPokeImage({
  required BuildContext context,
  required String imageUrl,
  String? fallbackUrl,
  double? width,
  double? height,
  BoxFit fit = BoxFit.contain,
  double errorIconSize = 24.0,
  Widget Function(BuildContext, String)? placeholder,
  Widget? errorWidget,
  int? cacheWidth,
  int? cacheHeight,
}) {
  final double pixelRatio = MediaQuery.of(context).devicePixelRatio;

  final int? resolvedCacheWidth =
      cacheWidth ?? (width != null ? (width * pixelRatio).toInt() : null);
  final int? resolvedCacheHeight =
      cacheHeight ?? (height != null ? (height * pixelRatio).toInt() : null);

  // Safety fallback: if no dimensions are given, clamp decoding to max 400x400
  // to prevent uncompressed full-res sprites from causing 1GB RAM spikes.
  final int? effectiveCacheWidth =
      resolvedCacheWidth ?? (resolvedCacheHeight == null ? 400 : null);
  final int? effectiveCacheHeight =
      resolvedCacheHeight ?? (resolvedCacheWidth == null ? 400 : null);

  final store = OfflineImageStore.instance;
  final primaryRel = OfflineImageStore.urlToRelativePath(imageUrl);
  final localFile = store.getLocalFileSync(imageUrl);
  if (localFile != null) {
    return Image.file(
      localFile,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: effectiveCacheWidth,
      cacheHeight: effectiveCacheHeight,
      errorBuilder: (context, error, stackTrace) {
        store.evictMissingPath(imageUrl);
        if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
          final fbFile = store.getLocalFileSync(fallbackUrl);
          if (fbFile != null) {
            return Image.file(
              fbFile,
              width: width,
              height: height,
              fit: fit,
              cacheWidth: effectiveCacheWidth,
              cacheHeight: effectiveCacheHeight,
              errorBuilder: (c, e, s) {
                store.evictMissingPath(fallbackUrl);
                return errorWidget ?? _buildOfflinePlaceholder(errorIconSize);
              },
            );
          }
        }
        return errorWidget ?? _buildOfflinePlaceholder(errorIconSize);
      },
    );
  }

  final localFallback = (fallbackUrl != null && fallbackUrl.isNotEmpty)
      ? store.getLocalFileSync(fallbackUrl)
      : null;

  if (localFallback != null &&
      (SettingsProvider.offlineImagesOnlyMirror ||
          (primaryRel != null && store.isUnavailable(primaryRel)))) {
    return Image.file(
      localFallback,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: effectiveCacheWidth,
      cacheHeight: effectiveCacheHeight,
      errorBuilder: (c, e, s) {
        if (fallbackUrl != null) {
          store.evictMissingPath(fallbackUrl);
        }
        return errorWidget ?? _buildOfflinePlaceholder(errorIconSize);
      },
    );
  }

  if (SettingsProvider.offlineImagesOnlyMirror) {
    return errorWidget ?? _buildOfflinePlaceholder(errorIconSize);
  }

  return CachedNetworkImage(
    imageUrl: imageUrl,
    width: width,
    height: height,
    fit: fit,
    memCacheWidth: effectiveCacheWidth,
    memCacheHeight: effectiveCacheHeight,
    fadeInDuration: const Duration(milliseconds: 200),
    placeholder:
        placeholder ??
        (context, url) => Center(
          child: Icon(
            Icons.catching_pokemon,
            color: Colors.grey.withValues(alpha: 0.2),
            size: errorIconSize,
          ),
        ),
    errorWidget: (context, url, error) {
      if (localFallback != null) {
        return Image.file(
          localFallback,
          width: width,
          height: height,
          fit: fit,
          cacheWidth: effectiveCacheWidth,
          cacheHeight: effectiveCacheHeight,
          errorBuilder: (c, e, s) {
            if (fallbackUrl != null) {
              store.evictMissingPath(fallbackUrl);
            }
            return errorWidget ?? _buildOfflinePlaceholder(errorIconSize);
          },
        );
      }
      if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
        return CachedNetworkImage(
          imageUrl: fallbackUrl,
          width: width,
          height: height,
          fit: fit,
          memCacheWidth: effectiveCacheWidth,
          memCacheHeight: effectiveCacheHeight,
          placeholder:
              placeholder ??
              (context, url) => Center(
                child: Icon(
                  Icons.catching_pokemon,
                  color: Colors.grey.withValues(alpha: 0.2),
                  size: errorIconSize,
                ),
              ),
          errorWidget: (c, e, s) =>
              errorWidget ?? _buildOfflinePlaceholder(errorIconSize),
        );
      }
      return errorWidget ?? _buildOfflinePlaceholder(errorIconSize);
    },
  );
}
