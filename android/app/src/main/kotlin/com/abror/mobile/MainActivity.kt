package com.abror.mobile

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth (barmoq izi) BiometricPrompt'dan foydalanadi, u esa
// FragmentActivity talab qiladi - shu sabab FlutterActivity emas,
// FlutterFragmentActivity'dan meros olinadi.
class MainActivity : FlutterFragmentActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BluetoothPrinterChannel.CHANNEL,
        ).setMethodCallHandler(BluetoothPrinterChannel())
    }
}
