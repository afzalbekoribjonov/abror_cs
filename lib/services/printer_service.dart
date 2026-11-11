import 'dart:async';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/order.dart';
import '../models/receipt_settings.dart';
import '../utils/offline_write.dart';
import '../utils/receipt.dart';
import '../utils/receipt_html.dart';
import 'browser_print.dart';
import 'db_paths.dart';
import 'printer_channel.dart';
import 'workspace.dart';

/// Tanlangan printer.
class SavedPrinter {
  const SavedPrinter({required this.name, required this.mac});

  final String name;
  final String mac;
}

/// Qog'oz eni - chekdagi bir qatorga nechta belgi sig'ishini belgilaydi.
enum PaperWidth {
  mm58('58 mm', 32),
  mm80('80 mm', 48);

  const PaperWidth(this.label, this.chars);

  final String label;
  final int chars;

  PaperSize get paperSize =>
      this == PaperWidth.mm58 ? PaperSize.mm58 : PaperSize.mm80;

  /// Qog'oz eni va uning bosiladigan qismi (mm) - brauzer orqali chop
  /// etishda sahifa o'lchami shundan olinadi.
  double get paperMm => this == PaperWidth.mm58 ? 58 : 80;
  double get printableMm => this == PaperWidth.mm58 ? 48 : 72;
}

/// Chop etish natijasi - har biri uchun foydalanuvchiga tushunarli
/// xabar ko'rsatiladi.
enum PrintOutcome {
  ok,
  noPrinterSelected,
  permissionDenied,
  bluetoothOff,
  connectFailed,
  writeFailed;

  String get message {
    switch (this) {
      case PrintOutcome.ok:
        // Brauzerda chop etishni foydalanuvchi oynada o'zi tasdiqlaydi
        // (yoki bekor qiladi) - "chop etildi" deyish noto'g'ri bo'lardi.
        return kIsWeb ? 'Chop etish oynasi ochildi' : 'Chek chop etildi';
      case PrintOutcome.noPrinterSelected:
        return 'Avval printerni tanlang';
      case PrintOutcome.permissionDenied:
        return 'Bluetooth uchun ruxsat berilmadi';
      case PrintOutcome.bluetoothOff:
        return 'Bluetooth o\'chirilgan - uni yoqing';
      case PrintOutcome.connectFailed:
        return 'Printerga ulanib bo\'lmadi. Yoqilganini tekshiring';
      case PrintOutcome.writeFailed:
        return 'Chek yuborilmadi. Qayta urinib ko\'ring';
    }
  }
}

/// Chek chop etish.
///
///  * **Telefonda** - Bluetooth termoprinter. Ulanishning o'zi Android
///    tarafida bajariladi (BluetoothPrinterChannel.kt) - bu yerda esa
///    sozlama saqlanadi, ruxsat so'raladi va chekning baytlari
///    tayyorlanadi.
///  * **Web versiyada** - brauzerning chop etish oynasi ([usesBrowser]).
///    Brauzer Bluetooth printerga o'zi ulana olmaydi, lekin kompyuterga
///    (yoki telefonga) o'rnatilgan har qanday printerga chiqara oladi.
///
/// Ikkala holatda chek matni bir xil ([receiptLines]).
class PrinterService {
  PrinterService._();

  static final PrinterService instance = PrinterService._();

  /// Chek brauzer orqali chiqadimi (printer tanlash shart emas).
  static bool get usesBrowser => kIsWeb;

  static const _kName = 'printer_name';
  static const _kMac = 'printer_mac';
  static const _kPaper = 'printer_paper';

  static const _channel = PrinterChannel();

  CapabilityProfile? _profile;

  // ---------------------------------------------------------------- sozlama

  Future<SavedPrinter?> savedPrinter() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mac = prefs.getString(_kMac);
      if (mac == null || mac.isEmpty) return null;
      return SavedPrinter(name: prefs.getString(_kName) ?? 'Printer', mac: mac);
    } catch (e) {
      debugPrint('Printer sozlamasini o\'qib bo\'lmadi: $e');
      return null;
    }
  }

  Future<void> savePrinter(SavedPrinter printer) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kName, printer.name);
    await prefs.setString(_kMac, printer.mac);
  }

  Future<void> forgetPrinter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kName);
    await prefs.remove(_kMac);
  }

  Future<PaperWidth> paperWidth() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_kPaper) == PaperWidth.mm80.name
          ? PaperWidth.mm80
          : PaperWidth.mm58;
    } catch (_) {
      return PaperWidth.mm58;
    }
  }

  Future<void> setPaperWidth(PaperWidth width) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPaper, width.name);
  }

  /// Har bir filialning oxirgi ma'lum chek sozlamasi.
  final _receiptCache = <String, ReceiptSettings>{};
  final _receiptSubs = <String, StreamSubscription<DatabaseEvent>>{};

  DatabaseReference _receiptRef(String branchId) =>
      BranchDb(FirebaseDatabase.instance, branchId).settings.child('receipt');

  /// Joriy filialning chek ko'rinishi.
  ///
  /// Sozlama bazada, filial bo'yicha turadi: filialning barcha
  /// telefonlarida chek bir xil chiqadi va uni boshqaruvchi bir joyda
  /// o'zgartiradi. Birinchi so'rovda tinglovchi ochiladi va keyin
  /// xotirada yangilanib turadi - chek chiqarishda tarmoqni kutilmaydi,
  /// internet bo'lmasa ham Firebase keshidagi oxirgi holat ishlatiladi.
  Future<ReceiptSettings> receiptSettings() async {
    final branchId = Workspace.instance.branchId;
    final cached = _receiptCache[branchId];
    if (cached != null) return cached;

    final ref = _receiptRef(branchId);
    final first = Completer<ReceiptSettings>();
    _receiptSubs[branchId] ??= ref.onValue.listen(
      (event) {
        final raw = event.snapshot.value;
        final settings =
            raw is Map ? ReceiptSettings.fromMap(raw) : const ReceiptSettings();
        _receiptCache[branchId] = settings;
        if (!first.isCompleted) first.complete(settings);
      },
      onError: (Object e) {
        debugPrint('Chek sozlamasini o\'qib bo\'lmadi: $e');
        if (!first.isCompleted) first.complete(const ReceiptSettings());
        _receiptSubs.remove(branchId);
      },
    );
    try {
      return await first.future.timeout(const Duration(seconds: 6));
    } on TimeoutException {
      return _receiptCache[branchId] ?? const ReceiptSettings();
    }
  }

  /// Chek ko'rinishini saqlaydi (faqat boshqaruvchi). Xotiradagi nusxa
  /// darhol yangilanadi - namuna va keyingi chek kutmasdan yangisini
  /// ishlatadi.
  Future<void> saveReceiptSettings(ReceiptSettings settings) async {
    final branchId = Workspace.instance.branchId;
    _receiptCache[branchId] = settings;
    await awaitOrQueue(_receiptRef(branchId).set(settings.toMap()));
  }

  /// Tizimdan chiqishda - boshqa foydalanuvchiga eski filial sozlamasi
  /// qolmasligi uchun.
  Future<void> resetReceiptCache() async {
    for (final sub in _receiptSubs.values) {
      await sub.cancel();
    }
    _receiptSubs.clear();
    _receiptCache.clear();
  }

  // ---------------------------------------------------------------- ulanish

  /// Android 12+ da "Yaqin atrofdagi qurilmalar" ruxsati kerak.
  Future<bool> ensurePermission() async {
    try {
      final status = await Permission.bluetoothConnect.request();
      return status.isGranted;
    } catch (e) {
      debugPrint('Bluetooth ruxsatini so\'rab bo\'lmadi: $e');
      return false;
    }
  }

  Future<bool> bluetoothEnabled() => _channel.isBluetoothOn();

  /// Telefonga ulangan (juftlashtirilgan) Bluetooth qurilmalar.
  Future<List<SavedPrinter>> pairedPrinters() async {
    final devices = await _channel.pairedDevices();
    return [
      for (final device in devices)
        SavedPrinter(name: device.name, mac: device.mac),
    ];
  }

  // ---------------------------------------------------------------- chop etish

  Future<PrintOutcome> printReceipt(Order order) async {
    final settings = await receiptSettings();
    return printReceiptData(Receipt.fromOrder(order, settings));
  }

  /// Tayyor chekni chop etadi - sozlamalar ekranidagi namuna ham shu
  /// orqali chiqadi, ya'ni ko'rinish bilan natija bir xil bo'ladi.
  Future<PrintOutcome> printReceiptData(Receipt receipt) {
    if (usesBrowser) {
      return _printInBrowser(
        (width) => receiptLines(receipt, width: width),
        feedLines: receipt.settings.feedLines,
        title: 'Chek',
      );
    }
    return _print(
        (generator, width) => receiptBytes(generator, width, receipt));
  }

  /// Tayyor qatorlarni chop etadi - kunlik hisobot shu orqali chiqadi.
  ///
  /// Qatorlar [width] ga qarab oldindan tayyorlanishi kerak, shu sabab
  /// ularni qurish funksiyasi uzatiladi.
  Future<PrintOutcome> printLines(
    List<ReceiptPrintLine> Function(int width) build, {
    required ReceiptSettings settings,
  }) {
    if (usesBrowser) {
      return _printInBrowser(build,
          feedLines: settings.feedLines, title: 'Hisobot');
    }
    return _print((generator, width) => linesToBytes(
          generator,
          build(width),
          feedLines: settings.feedLines,
        ));
  }

  /// Chop etishda ishlatiladigan qog'oz eni (belgilar soni).
  Future<int> paperChars() async => (await paperWidth()).chars;

  /// Web: qatorlarni HTML hujjatga aylantirib, brauzerning chop etish
  /// oynasiga beradi.
  Future<PrintOutcome> _printInBrowser(
    List<ReceiptPrintLine> Function(int width) build, {
    required int feedLines,
    required String title,
  }) async {
    final paper = await paperWidth();
    final opened = await printHtmlDocument(receiptHtml(
      build(paper.chars),
      width: paper.chars,
      paperMm: paper.paperMm,
      printableMm: paper.printableMm,
      feedLines: feedLines,
      title: title,
    ));
    return opened ? PrintOutcome.ok : PrintOutcome.writeFailed;
  }

  /// Sozlamadagi "Sinov cheki" - printer to'g'ri ulanganini tekshirish.
  Future<PrintOutcome> printTest() {
    if (usesBrowser) {
      return _printInBrowser(
        (width) => [
          const ReceiptPrintLine('Sinov cheki',
              scale: ReceiptTextScale.large, bold: true),
          ReceiptPrintLine('-' * width),
          const ReceiptPrintLine('Chop etish ishlayapti.'),
          ReceiptPrintLine('Qog\'oz eni: $width belgi'),
        ],
        feedLines: 4,
        title: 'Sinov cheki',
      );
    }
    return _printTestBluetooth();
  }

  Future<PrintOutcome> _printTestBluetooth() => _print((generator, width) {
        final bytes = <int>[
          ...generator.text(
            'Sinov cheki',
            styles: const PosStyles(
              align: PosAlign.center,
              bold: true,
              height: PosTextSize.size2,
              width: PosTextSize.size2,
            ),
          ),
          ...generator.hr(len: width),
          ...generator.text('Printer to\'g\'ri ulangan.'),
          ...generator.text('Qog\'oz eni: $width belgi'),
          ...generator.feed(4),
        ];
        return bytes;
      });

  Future<PrintOutcome> _print(
    List<int> Function(Generator generator, int width) build,
  ) async {
    final printer = await savedPrinter();
    if (printer == null) return PrintOutcome.noPrinterSelected;

    if (!await ensurePermission()) return PrintOutcome.permissionDenied;
    if (!await bluetoothEnabled()) return PrintOutcome.bluetoothOff;

    final paper = await paperWidth();
    _profile ??= await _loadProfile();
    final profile = _profile;
    if (profile == null) return PrintOutcome.writeFailed;

    final generator = Generator(paper.paperSize, profile);
    final bytes = [
      ...generator.reset(),
      ...build(generator, paper.chars),
    ];

    // Har bir chek uchun ulanish qaytadan ochiladi va oxirida yopiladi -
    // printer bir vaqtda faqat BITTA ulanishni qabul qiladi, shu sabab
    // ochiq qolgan ulanish keyingisini to'sib qo'yadi.
    try {
      if (!await _connect(printer.mac)) return PrintOutcome.connectFailed;
      if (await _write(bytes)) return PrintOutcome.ok;

      // Bir marta qayta urinib ko'ramiz - printer uyqudan uyg'onayotgan
      // bo'lishi mumkin.
      await _disconnect();
      if (!await _connect(printer.mac)) return PrintOutcome.connectFailed;
      return await _write(bytes) ? PrintOutcome.ok : PrintOutcome.writeFailed;
    } finally {
      await _disconnect();
    }
  }

  Future<CapabilityProfile?> _loadProfile() async {
    try {
      return await CapabilityProfile.load()
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('Printer profilini yuklab bo\'lmadi: $e');
      return null;
    }
  }

  Future<bool> _write(List<int> bytes) => _channel.write(bytes);

  Future<bool> _connect(String mac) async {
    await _disconnect();
    final result = await _channel.connect(mac);
    return result == ConnectResult.ok;
  }

  Future<void> _disconnect() async {
    await _channel.disconnect();
    // Printerga o'z tomonidagi ulanishni bo'shatishga vaqt kerak - darhol
    // qayta ulansak, u hali band bo'lib turadi.
    await Future<void>.delayed(const Duration(milliseconds: 600));
  }
}

/// Chekni ESC/POS baytlariga aylantiradi.
///
/// Matn qatorlari [receiptLines] dan olinadi - ya'ni ekrandagi ko'rinish
/// bilan chop etilgan chek bir xil bo'ladi. Faqat oxiridagi bo'sh joy
/// alohida qo'shiladi.
List<int> receiptBytes(
  Generator generator,
  int width,
  Receipt receipt,
) =>
    linesToBytes(
      generator,
      receiptLines(receipt, width: width),
      feedLines: receipt.settings.feedLines,
    );

/// Tayyor qatorlarni ESC/POS baytlariga aylantiradi.
List<int> linesToBytes(
  Generator generator,
  List<ReceiptPrintLine> lines, {
  required int feedLines,
}) {
  final bytes = <int>[];

  for (final line in lines) {
    // Matn allaqachon kerakli kenglikka keltirilgan - printer uni
    // qaytadan tekislamasligi uchun har doim chapdan boshlanadi.
    bytes.addAll(generator.text(
      line.text.isEmpty ? ' ' : line.text,
      styles: PosStyles(
        bold: line.bold,
        width: _posSize(line.scale.widthScale),
        height: _posSize(line.scale.heightScale),
      ),
    ));
  }

  // Oxirgi qator kattalashtirilgan bo'lsa, bo'sh joy ham shuncha katta
  // chiqib ketmasligi uchun o'lcham oddiy holatga qaytariladi.
  bytes.addAll(generator.setStyles(const PosStyles()));

  // Qog'ozni yirtib olish uchun bo'sh joy. Kesuvchisi yo'q printerlar
  // ham bor, shu sabab kesish buyrug'i yuborilmaydi.
  bytes.addAll(generator.feed(feedLines));
  return bytes;
}

PosTextSize _posSize(int scale) =>
    scale >= 2 ? PosTextSize.size2 : PosTextSize.size1;
