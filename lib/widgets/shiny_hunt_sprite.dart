import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/shiny_hunt_sprite_helper.dart';
import 'universal_poke_image.dart';

/// Displays one, two (e.g. male & female side-by-side), or a compact stack of
/// sprites (with a `+N` overflow badge) for Shiny Hunts.
class ShinyHuntSprite extends StatelessWidget {
  final List<ShinyHuntSpriteDescriptor> sprites;
  final double size;
  final int maxVisible;

  const ShinyHuntSprite({
    super.key,
    required this.sprites,
    this.size = 50,
    this.maxVisible = 3,
  });

  @override
  Widget build(BuildContext context) {
    if (sprites.isEmpty) {
      return SizedBox(width: size, height: size);
    }
    if (sprites.length == 1) {
      final s = sprites.first;
      return UniversalPokeImage(
        imageUrl: s.primaryUrl,
        fallbackUrl: s.fallbackUrl,
        width: size,
        height: size,
      );
    }
    if (sprites.length == 2) {
      final itemSize = size >= 96 ? size * 0.65 : size * 0.72;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          UniversalPokeImage(
            imageUrl: sprites[0].primaryUrl,
            fallbackUrl: sprites[0].fallbackUrl,
            width: itemSize,
            height: itemSize,
          ),
          UniversalPokeImage(
            imageUrl: sprites[1].primaryUrl,
            fallbackUrl: sprites[1].fallbackUrl,
            width: itemSize,
            height: itemSize,
          ),
        ],
      );
    }

    final visibleCount = math.min(maxVisible, sprites.length);
    final overflow = sprites.length - visibleCount;
    final itemSize = size * 0.72;
    final step = itemSize * 0.56;
    final badgeExtra = overflow > 0 ? 18.0 : 0.0;
    final totalWidth = itemSize + step * (visibleCount - 1) + badgeExtra;

    return SizedBox(
      width: totalWidth,
      height: size,
      child: Stack(
        alignment: Alignment.centerLeft,
        clipBehavior: Clip.none,
        children: [
          for (int i = 0; i < visibleCount; i++)
            Positioned(
              left: i * step,
              child: UniversalPokeImage(
                imageUrl: sprites[i].primaryUrl,
                fallbackUrl: sprites[i].fallbackUrl,
                width: itemSize,
                height: itemSize,
              ),
            ),
          if (overflow > 0)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.amber.shade700,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '+$overflow',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
