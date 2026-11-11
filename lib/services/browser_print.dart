/// Brauzerning chop etish oynasi orqali hujjat chiqarish.
///
/// Faqat web versiyada ishlaydi; telefonda chek Bluetooth printerga
/// to'g'ridan-to'g'ri yuboriladi (qarang: `PrinterService`), shu sabab
/// u yerda bu funksiya hech narsa qilmaydi va `false` qaytaradi.
library;

export 'browser_print_stub.dart'
    if (dart.library.js_interop) 'browser_print_web.dart';
