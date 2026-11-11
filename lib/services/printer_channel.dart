import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Ulanish urinishining natijasi.
enum ConnectResult {
  ok,
  bluetoothOff,
  notPaired,
  failed;

  static ConnectResult fromCode(String? code) {
    switch (code) {
      case 'ok':
        return ConnectResult.ok;
      case 'bt_off':
        return ConnectResult.bluetoothOff;
      case 'not_paired':
        return ConnectResult.notPaired;
      default:
        return ConnectResult.failed;
    }
  }
}

/// Bluetooth qurilma (nomi + manzili).
class BluetoothDeviceInfo {
  const BluetoothDeviceInfo({required this.name, required this.mac});

  final String name;
  final String mac;
}

/// Android tarafidagi [BluetoothPrinterChannel] bilan bog'lovchi qatlam.
///
/// Har bir chaqiruv vaqt chegarasi bilan o'ralgan: Bluetooth amallari
/// qurilmaga bog'liq va ba'zan javob umuman kelmaydi - ilova bunday
/// holatda ham muzlab qolmasligi kerak.
class PrinterChannel {
  const PrinterChannel();

  static const _channel = MethodChannel('gilam_yuvish/printer');

  Future<T> _call<T>(
    String method, {
    Map<String, Object?>? args,
    required T fallback,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      final value =
          await _channel.invokeMethod<T>(method, args).timeout(timeout);
      return value ?? fallback;
    } catch (e) {
      debugPrint('Printer amali bajarilmadi ($method): $e');
      return fallback;
    }
  }

  Future<bool> isBluetoothOn() => _call<bool>('isBluetoothOn',
      fallback: false, timeout: const Duration(seconds: 5));

  Future<List<BluetoothDeviceInfo>> pairedDevices() async {
    final raw = await _call<List<Object?>>(
      'pairedDevices',
      fallback: const [],
      timeout: const Duration(seconds: 10),
    );
    return [
      for (final entry in raw)
        if (entry is Map)
          BluetoothDeviceInfo(
            name: entry['name']?.toString() ?? 'Nomsiz',
            mac: entry['mac']?.toString() ?? '',
          ),
    ].where((d) => d.mac.isNotEmpty).toList();
  }

  Future<ConnectResult> connect(String mac) async {
    final code = await _call<String>(
      'connect',
      args: {'mac': mac},
      fallback: 'failed',
      // Ikki xil ulanish usuli ketma-ket sinaladi, shu sabab uzoqroq.
      timeout: const Duration(seconds: 25),
    );
    return ConnectResult.fromCode(code);
  }

  Future<bool> write(List<int> bytes) => _call<bool>(
        'write',
        args: {'bytes': Uint8List.fromList(bytes)},
        fallback: false,
        timeout: const Duration(seconds: 20),
      );

  Future<void> disconnect() => _call<bool>('disconnect',
      fallback: true, timeout: const Duration(seconds: 5));
}
