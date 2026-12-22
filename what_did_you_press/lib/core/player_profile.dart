import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Only these display fields are shared with the other player.
class PlayerProfile {
  const PlayerProfile(this.name, [this.photo]);
  final String name;
  final Uint8List? photo;

  // A 64px square PNG fits the DataChannel budget even after base64 encoding.
  static Future<PlayerProfile> create(String name, String? encoded) async {
    if (encoded == null) return PlayerProfile(name);
    try {
      final codec = await ui.instantiateImageCodec(base64Decode(encoded));
      try {
        final image = (await codec.getNextFrame()).image;
        try {
          final recorder = ui.PictureRecorder();
          final size = ui.Size(image.width.toDouble(), image.height.toDouble());
          final source = ui.Rect.fromCenter(
            center: size.center(ui.Offset.zero),
            width: size.shortestSide,
            height: size.shortestSide,
          );
          ui.Canvas(recorder).drawImageRect(
            image,
            source,
            const ui.Rect.fromLTWH(0, 0, 64, 64),
            ui.Paint()..filterQuality = ui.FilterQuality.medium,
          );
          final picture = recorder.endRecording();
          final thumb = await picture.toImage(64, 64);
          picture.dispose();
          final data = await thumb.toByteData(format: ui.ImageByteFormat.png);
          thumb.dispose();
          if (data != null && data.lengthInBytes <= 22000) {
            return PlayerProfile(name, Uint8List.sublistView(data));
          }
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      // A damaged local photo must not prevent joining a room.
    }
    return PlayerProfile(name);
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    if (photo != null) 'photo': base64Encode(photo!),
  };

  static PlayerProfile? parse(Map<String, dynamic> data) {
    final name = data['name'];
    if (name is! String || name.trim().isEmpty || name.length > 24) return null;
    final photo = data['photo'];
    if (photo is String && photo.length <= 30000) {
      try {
        final bytes = base64Decode(photo);
        if (bytes.length >= 24) {
          final header = ByteData.sublistView(bytes);
          if (header.getUint32(0) == 0x89504e47 &&
              header.getUint32(16) == 64 &&
              header.getUint32(20) == 64) {
            return PlayerProfile(name, bytes);
          }
        }
      } on FormatException {
        // Keep the name even if the image is malformed.
      }
    }
    return PlayerProfile(name);
  }
}
