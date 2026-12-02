import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// ImageKit (rasm saqlash xizmati) sozlamalari.
///
/// Maxfiy kalit repozitoriyga yozilmaydi - yig'ishda beriladi:
///  * telefon: `flutter build apk --dart-define-from-file=config/imagekit.json`
///  * web (Render): `IMAGEKIT_PRIVATE_KEY` muhit o'zgaruvchisi
///    (qarang: tool/render_build.sh).
/// Kalit berilmasa rasm funksiyasi shunchaki o'chiq turadi.
class ImageKitConfig {
  const ImageKitConfig._();

  static const endpoint = 'https://ik.imagekit.io/abrorgilamyuvish';
  static const publicKey = 'public_X0mlttuDJTTWvHtDoqvJfj9nisE=';
  static const privateKey = String.fromEnvironment('IMAGEKIT_PRIVATE_KEY');

  static bool get isConfigured => privateKey.isNotEmpty;
}

class ImageKitException implements Exception {
  const ImageKitException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Yuklangan fayl.
class ImageKitFile {
  const ImageKitFile({
    required this.fileId,
    required this.url,
    this.width = 0,
    this.height = 0,
  });

  final String fileId;
  final String url;
  final int width;
  final int height;
}

/// Rasm manzilining kichraytirilgan (tez yuklanadigan) varianti -
/// ImageKit uni o'zi tayyorlab, keshlaydi.
String imageKitThumb(String url, {int size = 360}) =>
    url.contains('?') ? url : '$url?tr=w-$size,h-$size,c-at_max,q-70';

/// Ko'rish uchun (to'liq ekran) - telefon ekraniga yetarli o'lcham.
String imageKitView(String url) =>
    url.contains('?') ? url : '$url?tr=w-1600,h-1600,c-at_max,q-80';

/// ImageKit bilan to'g'ridan-to'g'ri ishlash: yuklash va o'chirish.
class ImageKitService {
  ImageKitService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _uploadUrl = 'https://upload.imagekit.io/api/v1/files/upload';
  static const _apiBase = 'https://api.imagekit.io/v1/files';

  static String _token() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  /// Yuklash imzosi: HMAC-SHA1(maxfiy kalit, token + muddat).
  static String signature(String token, int expire, {String? key}) =>
      Hmac(sha1, utf8.encode(key ?? ImageKitConfig.privateKey))
          .convert(utf8.encode('$token$expire'))
          .toString();

  Future<ImageKitFile> upload({
    required Uint8List bytes,
    required String fileName,
    required String folder,
    List<String> tags = const [],
  }) async {
    if (!ImageKitConfig.isConfigured) {
      throw const ImageKitException('Rasm xizmati sozlanmagan');
    }
    final expire = DateTime.now()
            .add(const Duration(minutes: 30))
            .millisecondsSinceEpoch ~/
        1000;
    final token = _token();
    final request = http.MultipartRequest('POST', Uri.parse(_uploadUrl))
      ..fields.addAll({
        'fileName': fileName,
        'publicKey': ImageKitConfig.publicKey,
        'signature': signature(token, expire),
        'expire': '$expire',
        'token': token,
        'folder': folder,
        'useUniqueFileName': 'true',
        if (tags.isNotEmpty) 'tags': tags.join(','),
      })
      ..files
          .add(http.MultipartFile.fromBytes('file', bytes, filename: fileName));
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 90)),
      );
    } catch (_) {
      throw const ImageKitException(
          'Rasmni yuklab bo\'lmadi. Internetni tekshiring.');
    }
    if (response.statusCode != 200) {
      throw ImageKitException(
          'Rasmni yuklab bo\'lmadi (${response.statusCode})');
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final fileId = json['fileId'] as String? ?? '';
    final url = json['url'] as String? ?? '';
    if (fileId.isEmpty || url.isEmpty) {
      throw const ImageKitException('Rasm xizmati noto\'g\'ri javob berdi');
    }
    return ImageKitFile(
      fileId: fileId,
      url: url,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, String> get _authHeaders => {
        'Authorization':
            'Basic ${base64Encode(utf8.encode('${ImageKitConfig.privateKey}:'))}',
      };

  /// Bitta faylni o'chiradi. Topilmagan (allaqachon o'chgan) fayl ham
  /// muvaffaqiyat hisoblanadi.
  ///
  /// Brauzerdan ishlamaydi (ImageKit API bunga ruxsat bermaydi) - web
  /// versiyada o'chirish telefon ilovasiga qoldiriladi.
  Future<void> deleteFile(String fileId) async {
    if (!ImageKitConfig.isConfigured) {
      throw const ImageKitException('Rasm xizmati sozlanmagan');
    }
    final response = await _client
        .delete(
          Uri.parse('$_apiBase/${Uri.encodeComponent(fileId)}'),
          headers: _authHeaders,
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 204 &&
        response.statusCode != 200 &&
        response.statusCode != 404) {
      throw ImageKitException(
          'Rasmni o\'chirib bo\'lmadi (${response.statusCode})');
    }
  }

  /// Bir nechta faylni o'chiradi (bir vaqtda 4 tadan). Muvaffaqiyatli
  /// o'chganlari qaytariladi - qolganlari keyingi safar qayta urinadi.
  Future<Set<String>> deleteFiles(List<String> fileIds) async {
    final done = <String>{};
    for (var i = 0; i < fileIds.length; i += 4) {
      final chunk = fileIds.sublist(i, min(i + 4, fileIds.length));
      await Future.wait(chunk.map((id) async {
        try {
          await deleteFile(id);
          done.add(id);
        } catch (_) {
          // Keyingi tozalashda qayta urinadi.
        }
      }));
    }
    return done;
  }
}
