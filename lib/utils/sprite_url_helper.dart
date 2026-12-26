/// Central pure-Dart helper for transforming PokéAPI sprite URLs between
/// normal and shiny variants (official-artwork, HOME, and HOME female sprites).
class SpriteUrlHelper {
  static const String _officialArtworkBase =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/';

  /// Returns [url] rewritten to its shiny or non-shiny variant based on [isShiny].
  ///
  /// Handles `official-artwork/`, `home/female/`, and `home/` paths idempotently.
  /// Unknown or empty URLs are returned unchanged.
  static String applyShinyVariant(String url, {required bool isShiny}) {
    if (url.isEmpty) return url;
    final isCurrentlyShiny = url.contains('/shiny/');
    if (isShiny && !isCurrentlyShiny) {
      if (url.contains('official-artwork/')) {
        return url.replaceFirst('official-artwork/', 'official-artwork/shiny/');
      } else if (url.contains('home/female/')) {
        return url.replaceFirst('home/female/', 'home/shiny/female/');
      } else if (url.contains('home/')) {
        return url.replaceFirst('home/', 'home/shiny/');
      }
    } else if (!isShiny && isCurrentlyShiny) {
      if (url.contains('/shiny/female/')) {
        return url.replaceFirst('/shiny/female/', '/female/');
      } else {
        return url.replaceFirst('/shiny/', '/');
      }
    }
    return url;
  }

  /// Builds the fallback official-artwork URL for [pokemonId].
  static String buildOfficialArtworkUrl(int pokemonId, {required bool isShiny}) {
    return '$_officialArtworkBase${isShiny ? 'shiny/' : ''}$pokemonId.png';
  }
}
