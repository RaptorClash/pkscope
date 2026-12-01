/// Builds the canonical Pokémon `uniqueId` used across Local API, CLI, and Dex storage.
///
/// When [omitNormalSuffix] is `true` and [form] resolves to `'normal'` without a
/// [gender], returns `'${pokemonId}'` instead of `'${pokemonId}_normal'`.
String buildPokemonUniqueId({
  required int pokemonId,
  String form = 'normal',
  String? gender,
  bool omitNormalSuffix = false,
}) {
  final normForm = form.trim().isEmpty ? 'normal' : form.trim();
  final normGender = gender?.trim();
  if (normGender != null && normGender.isNotEmpty) {
    return '${pokemonId}_${normForm}_$normGender';
  }
  if (omitNormalSuffix && normForm == 'normal') {
    return '$pokemonId';
  }
  return '${pokemonId}_$normForm';
}
