// "Abror" logotipidan ilova ikonkasi va ichki logotip rasmlarini yasaydi.
//
// Manba (assets/branding/abror_source.png) - 556x375 o'lchamli rasm: ko'k
// fon, yashil-sariq "A" belgisi va oq "ABROR / gilam yuvish korxonasi"
// yozuvi. Rasm kichik, oddiy kattalashtirilsa xira chiqardi. Logotip esa
// faqat bir nechta tekis rangdan iborat - shu sabab har bir rang alohida
// "niqob" sifatida ajratiladi, kattalashtiriladi, silliqlanadi va chegarasi
// qaytadan o'tkirlashtiriladi. Natija istalgan o'lchamda toza chiqadi.
//
// Ishga tushirish (loyiha ildizidan):
//   dart run tool/make_app_icon.dart
//   dart run flutter_launcher_icons
//
// Natija:
//   assets/branding/abror_mark.png                - "A" belgisi (shaffof fon)
//   assets/branding/abror_logo.png                - to'liq logotip (shaffof fon)
//   assets/icon/app_icon.png                      - to'liq ikonka (eski Android)
//   assets/icon/app_icon_foreground.png           - adaptiv ikonka old qatlami
//   android/.../drawable-xxxhdpi/launch_image.png - ochilish ekrani
//   web/favicon.png, web/icons/*.png              - veb ikonkalar

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

typedef Rgb = ({int r, int g, int b});

/// Logotip ranglari (manba rasmdan o'lchab olingan).
const Rgb brandBlue = (r: 0x1E, g: 0x4D, b: 0xFF);
const Rgb brandLime = (r: 0xD4, g: 0xFF, b: 0x3A);
const Rgb _white = (r: 255, g: 255, b: 255);

/// Ikonka fonining gradienti - logotip ko'ki atrofida.
const Rgb _bgLight = (r: 0x2E, g: 0x5B, b: 0xFF);
const Rgb _bgDark = (r: 0x16, g: 0x3F, b: 0xEA);

/// Manbadagi elementlar chegarasi.
const _markBox = (x0: 210, y0: 71, x1: 333, y1: 181);
const _logoBox = (x0: 137, y0: 71, x1: 395, y1: 275);

void main() {
  final source = img
      .decodePng(File('assets/branding/abror_source.png').readAsBytesSync())!;

  // "A" belgisi - 8 barobar kattalashtirib, toza qirrali qilib olinadi.
  final markMasks = _extract(source, _markBox, pad: 6);
  final mark = _render([
    (_sharpen(_upscale(markMasks.lime, 8), 8), brandLime),
  ]);
  final markTrim = _trim(mark);
  _save(_fitHeight(markTrim, 512), 'assets/branding/abror_mark.png');

  // To'liq logotip (belgi + yozuv) - ochilish va kirish ekranlari uchun.
  final logoMasks = _extract(source, _logoBox, pad: 6);
  final logo = _render([
    (_sharpen(_upscale(logoMasks.white, 4), 4), _white),
    (_sharpen(_upscale(logoMasks.lime, 4), 4), brandLime),
  ]);
  _save(_fitWidth(_trim(logo), 900), 'assets/branding/abror_logo.png');

  // To'liq ikonka: ko'k gradient fon + o'rtada belgi.
  final full = _gradient(1024);
  _place(full, markTrim, height: 600);
  _save(full, 'assets/icon/app_icon.png');

  // Adaptiv ikonkaning old qatlami. Launcher uni har tomondan 16%
  // ichkariga suradi va o'zi shakl (doira/kvadrat) beradi - belgi xavfsiz
  // zonadan chiqmasligi kerak.
  final fg = img.Image(width: 1024, height: 1024, numChannels: 4);
  _place(fg, markTrim, height: 620);
  _save(fg, 'assets/icon/app_icon_foreground.png');

  // Ochilish ekrani: fon - logotip ko'ki (colors.xml), ustida belgi.
  // xxxhdpi (4x) - 384 nuqta ekranda 96 dp.
  final launch = img.Image(width: 384, height: 384, numChannels: 4);
  _place(launch, markTrim, height: 300);
  _save(launch, 'android/app/src/main/res/drawable-xxxhdpi/launch_image.png');

  // Veb ikonkalar.
  _save(
      img.copyResize(full,
          width: 512, height: 512, interpolation: img.Interpolation.average),
      'web/icons/Icon-512.png');
  _save(
      img.copyResize(full,
          width: 192, height: 192, interpolation: img.Interpolation.average),
      'web/icons/Icon-192.png');
  final maskable = _gradient(1024);
  _place(maskable, markTrim, height: 520);
  _save(
      img.copyResize(maskable,
          width: 512, height: 512, interpolation: img.Interpolation.average),
      'web/icons/Icon-maskable-512.png');
  _save(
      img.copyResize(maskable,
          width: 192, height: 192, interpolation: img.Interpolation.average),
      'web/icons/Icon-maskable-192.png');
  _save(
      img.copyResize(full,
          width: 32, height: 32, interpolation: img.Interpolation.average),
      'web/favicon.png');

  stdout.writeln('Tayyor. Endi: dart run flutter_launcher_icons');
}

// ---------------------------------------------------------------- niqoblar

class _Mask {
  _Mask(this.w, this.h) : data = Float64List(w * h);

  final int w;
  final int h;
  final Float64List data;

  double at(int x, int y) {
    if (x < 0 || y < 0 || x >= w || y >= h) return 0;
    return data[y * w + x];
  }
}

/// Har bir pikselni "fon + t × (rang − fon)" ko'rinishida yoyadi va
/// eng mos keladigan rangning ulushini (t) o'sha rang niqobiga yozadi.
({_Mask lime, _Mask white}) _extract(
  img.Image src,
  ({int x0, int y0, int x1, int y1}) box, {
  required int pad,
}) {
  final w = box.x1 - box.x0 + 1 + pad * 2;
  final h = box.y1 - box.y0 + 1 + pad * 2;
  final lime = _Mask(w, h);
  final white = _Mask(w, h);

  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final sx = box.x0 - pad + x;
      final sy = box.y0 - pad + y;
      if (sx < 0 || sy < 0 || sx >= src.width || sy >= src.height) continue;
      final p = src.getPixel(sx, sy);
      final pr = p.r.toDouble(), pg = p.g.toDouble(), pb = p.b.toDouble();

      (double, double) fit(Rgb c) {
        final cr = (c.r - brandBlue.r).toDouble();
        final cg = (c.g - brandBlue.g).toDouble();
        final cb = (c.b - brandBlue.b).toDouble();
        final dr = pr - brandBlue.r,
            dg = pg - brandBlue.g,
            db = pb - brandBlue.b;
        final t =
            ((dr * cr + dg * cg + db * cb) / (cr * cr + cg * cg + cb * cb))
                .clamp(0.0, 1.0);
        final er = dr - t * cr, eg = dg - t * cg, eb = db - t * cb;
        return (t, er * er + eg * eg + eb * eb);
      }

      final (tl, el) = fit(brandLime);
      final (tw, ew) = fit(_white);
      if (el <= ew) {
        lime.data[y * w + x] = tl;
      } else {
        white.data[y * w + x] = tw;
      }
    }
  }
  return (lime: lime, white: white);
}

/// Catmull-Rom (bicubic) kattalashtirish.
_Mask _upscale(_Mask m, int s) {
  final out = _Mask(m.w * s, m.h * s);
  List<double> weights(double t) {
    final t2 = t * t, t3 = t2 * t;
    return [
      -0.5 * t3 + t2 - 0.5 * t,
      1.5 * t3 - 2.5 * t2 + 1,
      -1.5 * t3 + 2 * t2 + 0.5 * t,
      0.5 * t3 - 0.5 * t2,
    ];
  }

  for (var y = 0; y < out.h; y++) {
    final v = (y + 0.5) / s - 0.5;
    final iy = v.floor();
    final wy = weights(v - iy);
    for (var x = 0; x < out.w; x++) {
      final u = (x + 0.5) / s - 0.5;
      final ix = u.floor();
      final wx = weights(u - ix);
      var sum = 0.0;
      for (var j = 0; j < 4; j++) {
        var row = 0.0;
        for (var i = 0; i < 4; i++) {
          row += wx[i] * m.at(ix - 1 + i, iy - 1 + j);
        }
        sum += wy[j] * row;
      }
      out.data[y * out.w + x] = sum.clamp(0.0, 1.0);
    }
  }
  return out;
}

/// Kattalashtirishdan qolgan "zinapoya"ni yumshoq xiralashtirish bilan
/// tekislab, keyin chegarani ~2 pikselli silliq o'tishga qaytaradi.
_Mask _sharpen(_Mask m, int s) {
  final blurred = _blur(m, s * 0.45);
  final w = 0.9 / s;
  for (var i = 0; i < blurred.data.length; i++) {
    final t = ((blurred.data[i] - (0.5 - w)) / (2 * w)).clamp(0.0, 1.0);
    blurred.data[i] = t * t * (3 - 2 * t);
  }
  return blurred;
}

_Mask _blur(_Mask m, double sigma) {
  final r = (sigma * 3).ceil();
  final kernel = [
    for (var i = -r; i <= r; i++) math.exp(-(i * i) / (2 * sigma * sigma)),
  ];
  final total = kernel.reduce((a, b) => a + b);
  for (var i = 0; i < kernel.length; i++) {
    kernel[i] /= total;
  }
  final tmp = _Mask(m.w, m.h);
  for (var y = 0; y < m.h; y++) {
    for (var x = 0; x < m.w; x++) {
      var sum = 0.0;
      for (var k = -r; k <= r; k++) {
        sum += kernel[k + r] * m.at(x + k, y);
      }
      tmp.data[y * m.w + x] = sum;
    }
  }
  final out = _Mask(m.w, m.h);
  for (var y = 0; y < m.h; y++) {
    for (var x = 0; x < m.w; x++) {
      var sum = 0.0;
      for (var k = -r; k <= r; k++) {
        sum += kernel[k + r] * tmp.at(x, y + k);
      }
      out.data[y * m.w + x] = sum;
    }
  }
  return out;
}

/// Niqoblarni rangli, shaffof fonli rasmga aylantiradi (ketma-ket ustma-ust).
img.Image _render(List<(_Mask, Rgb)> layers) {
  final first = layers.first.$1;
  final out = img.Image(width: first.w, height: first.h, numChannels: 4);
  for (final (mask, color) in layers) {
    for (var y = 0; y < mask.h; y++) {
      for (var x = 0; x < mask.w; x++) {
        final a = mask.data[y * mask.w + x];
        if (a <= 0) continue;
        final prev = out.getPixel(x, y);
        final pa = prev.a / 255;
        final outA = a + pa * (1 - a);
        int mix(int c, num p) =>
            ((c * a + p * pa * (1 - a)) / outA).round().clamp(0, 255);
        out.setPixelRgba(x, y, mix(color.r, prev.r), mix(color.g, prev.g),
            mix(color.b, prev.b), (outA * 255).round());
      }
    }
  }
  return out;
}

// ------------------------------------------------------------- tuzish

/// Shaffof chetlarni kesib tashlaydi.
img.Image _trim(img.Image src) {
  var x0 = src.width, y0 = src.height, x1 = -1, y1 = -1;
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      if (src.getPixel(x, y).a < 8) continue;
      if (x < x0) x0 = x;
      if (y < y0) y0 = y;
      if (x > x1) x1 = x;
      if (y > y1) y1 = y;
    }
  }
  return img.copyCrop(src,
      x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1);
}

img.Image _fitHeight(img.Image src, int height) => img.copyResize(src,
    height: height, interpolation: img.Interpolation.average);

img.Image _fitWidth(img.Image src, int width) =>
    img.copyResize(src, width: width, interpolation: img.Interpolation.average);

/// Yuqori chapdan pastki o'ngga ochiqroqdan to'qroqqa o'tuvchi ko'k fon.
img.Image _gradient(int size) {
  final out = img.Image(width: size, height: size, numChannels: 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final t = (x + y) / (2 * (size - 1));
      int mix(int a, int b) => (a + (b - a) * t).round();
      out.setPixelRgba(x, y, mix(_bgLight.r, _bgDark.r),
          mix(_bgLight.g, _bgDark.g), mix(_bgLight.b, _bgDark.b), 255);
    }
  }
  return out;
}

/// Belgini [height] balandlikda markazga joylaydi.
void _place(img.Image dst, img.Image mark, {required int height}) {
  final scaled = _fitHeight(mark, height);
  final x = (dst.width - scaled.width) ~/ 2;
  final y = (dst.height - scaled.height) ~/ 2;
  img.compositeImage(dst, scaled, dstX: x, dstY: y);
}

void _save(img.Image image, String path) {
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(image));
  stdout.writeln('  $path (${image.width}x${image.height})');
}
