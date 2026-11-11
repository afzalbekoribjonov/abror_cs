import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

class LocationFailure implements Exception {
  LocationFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Dastavchik "Olib kelish" manzilini GPS orqali saqlashi va keyinchalik
/// "Yo'lga chiqish" tugmasi bilan xaritada ochishi uchun.
class LocationService {
  /// Joriy joylashuv. Har qanday muvaffaqiyatsizlik [LocationFailure]
  /// bo'lib chiqadi - chaqiruvchi faqat shuni ushlaydi.
  ///
  /// Brauzerda ruxsat so'rovi va xatolar telefondagidan boshqacha keladi
  /// (masalan ruxsat rad etilsa to'g'ridan-to'g'ri istisno otiladi), shu
  /// sabab hammasi shu yerda bitta ko'rinishga keltiriladi. Javob
  /// kelmasa cheksiz kutilmaydi.
  Future<Position> getCurrentLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw LocationFailure(
          'Joylashuv xizmati (GPS) o\'chirilgan. Uni yoqib qayta urining.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw LocationFailure('Joylashuvga ruxsat berilmadi.');
      }
      if (permission == LocationPermission.deniedForever) {
        throw LocationFailure(
          'Joylashuvga ruxsat butunlay rad etilgan. Sozlamalardan yoqing.',
        );
      }

      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 25),
      );
    } on LocationFailure {
      rethrow;
    } on PermissionDeniedException {
      throw LocationFailure('Joylashuvga ruxsat berilmadi.');
    } on LocationServiceDisabledException {
      throw LocationFailure(
        'Joylashuv xizmati (GPS) o\'chirilgan. Uni yoqib qayta urining.',
      );
    } catch (_) {
      // Vaqt tugadi, brauzer joylashuvni bera olmadi va hokazo.
      throw LocationFailure(
        'Joylashuvni aniqlab bo\'lmadi. Qayta urinib ko\'ring.',
      );
    }
  }

  Future<void> openDirections(double latitude, double longitude) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude',
    );
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      throw LocationFailure('Xaritani ochib bo\'lmadi.');
    }
  }

  /// Bir nechta manzilni bitta marshrut qilib xaritada ochadi.
  ///
  /// Nuqtalar qaysi tartibda berilsa, xarita ham shu tartibda boradi -
  /// ro'yxat allaqachon eng yaqinidan saralangan bo'ladi. Google havolasi
  /// oraliq nuqtalar sonini cheklaydi, shu sabab birinchi 9 tasi olinadi:
  /// bir aylanish uchun bu yetarli.
  static const maxRoutePoints = 10;

  Future<void> openRoute(List<({double lat, double lng})> points) async {
    if (points.isEmpty) {
      throw LocationFailure('Manzili saqlangan buyurtma yo\'q.');
    }
    final limited = points.length > maxRoutePoints
        ? points.sublist(0, maxRoutePoints)
        : points;

    final destination = limited.last;
    final waypoints = limited.sublist(0, limited.length - 1);
    final query = <String, String>{
      'api': '1',
      'destination': '${destination.lat},${destination.lng}',
      'travelmode': 'driving',
      if (waypoints.isNotEmpty)
        'waypoints': waypoints.map((p) => '${p.lat},${p.lng}').join('|'),
    };

    final uri = Uri.https('www.google.com', '/maps/dir/', query);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      throw LocationFailure('Xaritani ochib bo\'lmadi.');
    }
  }
}
