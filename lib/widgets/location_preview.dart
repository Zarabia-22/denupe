import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Vista previa estática del mapa centrada en las coordenadas GPS capturadas.
/// Los mosaicos se almacenan en caché para evitar descargarlos repetidamente.
class LocationPreview extends StatelessWidget {
  const LocationPreview({
    super.key,
    this.height = 150,
    this.latitude,
    this.longitude,
  });

  final double height;
  final double? latitude;
  final double? longitude;

  static const int _zoom = 16;
  static const double _tileSize = 256;
  static const double _maxLatitude = 85.05112878;

  @override
  Widget build(BuildContext context) {
    final lat = latitude;
    final lon = longitude;

    if (lat == null || lon == null) {
      return _emptyPreview();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (!width.isFinite || width <= 0) {
            return SizedBox(height: height, child: _emptyPreview());
          }

          final worldSize = _tileSize * math.pow(2, _zoom).toDouble();
          final safeLatitude = lat.clamp(-_maxLatitude, _maxLatitude).toDouble();
          final latitudeRadians = safeLatitude * math.pi / 180;
          final centerX = ((lon + 180) / 360) * worldSize;
          final centerY = (0.5 -
                  math.log(
                        (1 + math.sin(latitudeRadians)) /
                            (1 - math.sin(latitudeRadians)),
                      ) /
                      (4 * math.pi)) *
              worldSize;
          final startX = centerX - width / 2;
          final startY = centerY - height / 2;
          final firstTileX = (startX / _tileSize).floor();
          final lastTileX = ((startX + width) / _tileSize).floor();
          final firstTileY = (startY / _tileSize).floor();
          final lastTileY = ((startY + height) / _tileSize).floor();
          final tilesPerAxis = math.pow(2, _zoom).toInt();
          final tiles = <Widget>[];

          for (var tileY = firstTileY; tileY <= lastTileY; tileY++) {
            if (tileY < 0 || tileY >= tilesPerAxis) continue;
            for (var tileX = firstTileX; tileX <= lastTileX; tileX++) {
              final wrappedX = ((tileX % tilesPerAxis) + tilesPerAxis) %
                  tilesPerAxis;
              final left = tileX * _tileSize - startX;
              final top = tileY * _tileSize - startY;
              final tileUrl =
                  'https://tile.openstreetmap.org/$_zoom/$wrappedX/$tileY.png';

              tiles.add(
                Positioned(
                  left: left,
                  top: top,
                  width: _tileSize,
                  height: _tileSize,
                  child: CachedNetworkImage(
                    imageUrl: tileUrl,
                    fit: BoxFit.cover,
                    httpHeaders: const {
                      'User-Agent': 'DenuPe/1.0 (citizen reporting app)',
                    },
                    placeholder: (context, url) => const ColoredBox(
                      color: Color(0xFFE8EEF3),
                    ),
                    errorWidget: (context, url, error) => const ColoredBox(
                      color: Color(0xFFE8EEF3),
                      child: Center(
                        child: Icon(Icons.map_outlined, color: Colors.grey),
                      ),
                    ),
                  ),
                ),
              );
            }
          }

          return SizedBox(
            height: height,
            width: double.infinity,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                ...tiles,
                Positioned(
                  left: width / 2 - 20,
                  top: height / 2 - 42,
                  child: const Icon(
                    Icons.location_pin,
                    size: 42,
                    color: Color(0xFFD32F2F),
                    shadows: [
                      Shadow(
                        color: Colors.black38,
                        blurRadius: 5,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text(
                          '© OpenStreetMap contributors',
                          style: TextStyle(
                            fontSize: 9,
                            color: Color(0xFF263238),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _emptyPreview() {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Center(
        child: Icon(
          Icons.location_on,
          size: 42,
          color: Color(0xFF1565C0),
        ),
      ),
    );
  }
}
