import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const _goldenDir = 'test/design/components/goldens/linux';

const _scale200Goldens = <String>[
  'components_tile_scale200_ios.png',
  'components_key_scale200_ios.png',
  'components_cta_scale200_ios.png',
  'components_text_button_scale200_ios.png',
  'components_field_scale200_ios.png',
  'components_search_scale200_ios.png',
  'components_segmented_scale200_ios.png',
  'components_stepper_scale200_ios.png',
  'components_amount_keypad_scale200_ios.png',
  'components_avatar_scale200_ios.png',
  'components_group_tile_scale200_ios.png',
  'components_category_tile_scale200_ios.png',
  'components_balance_chip_scale200_ios.png',
  'components_sync_pill_scale200_ios.png',
  'components_offline_strip_scale200_ios.png',
  'components_notice_toast_scale200_ios.png',
  'components_empty_card_scale200_ios.png',
  'components_banner_scale200_ios.png',
  'components_sheet_ios_scale200_ios.png',
  'components_sheet_android_scale200_android.png',
  'components_hsheet_ios_scale200_ios.png',
  'components_hsheet_android_scale200_android.png',
  'components_ios_nav_scale200_ios.png',
  'components_android_nav_scale200_android.png',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'text-scale 200% goldens are present and contain visible content',
    () async {
      for (final name in _scale200Goldens) {
        final file = File('$_goldenDir/$name');
        expect(file.existsSync(), isTrue, reason: 'missing golden $name');
        final image = await _decode(file);
        final bright = _brightPixelCount(image.pixels);
        expect(
          bright,
          greaterThan(100),
          reason: '$name appears blank (only $bright bright pixels)',
        );
      }
    },
  );

  test('skeleton phase goldens differ across t=0, t=0.5 and t=1', () async {
    final t0 = await _decode(
      File('$_goldenDir/components_skeleton_ios_t0.png'),
    );
    final mid = await _decode(
      File('$_goldenDir/components_skeleton_ios_t0.5.png'),
    );
    final t1 = await _decode(
      File('$_goldenDir/components_skeleton_ios_t1.png'),
    );
    expect(_differentPixels(t0.pixels, mid.pixels), greaterThan(2000));
    expect(_differentPixels(mid.pixels, t1.pixels), greaterThan(2000));
    expect(_differentPixels(t0.pixels, t1.pixels), greaterThan(2000));
  });
}

class _Decoded {
  const new(this.width, this.height, this.pixels);

  final int width;
  final int height;
  final Uint8List pixels;
}

Future<_Decoded> _decode(File file) async {
  final bytes = await file.readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = await image.toByteData();
  final pixels = Uint8List.fromList(
    data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  final result = _Decoded(image.width, image.height, pixels);
  image.dispose();
  codec.dispose();
  return result;
}

int _brightPixelCount(Uint8List pixels) {
  var count = 0;
  for (var i = 0; i + 3 < pixels.length; i += 4) {
    final maxChannel = [
      pixels[i],
      pixels[i + 1],
      pixels[i + 2],
    ].reduce((a, b) => a > b ? a : b);
    if (maxChannel > 100) {
      count++;
    }
  }
  return count;
}

int _differentPixels(Uint8List a, Uint8List b) {
  var count = 0;
  for (var i = 0; i + 3 < a.length && i + 3 < b.length; i += 4) {
    final dr = (a[i] - b[i]).abs();
    final dg = (a[i + 1] - b[i + 1]).abs();
    final db = (a[i + 2] - b[i + 2]).abs();
    if (dr > 8 || dg > 8 || db > 8) {
      count++;
    }
  }
  return count;
}
