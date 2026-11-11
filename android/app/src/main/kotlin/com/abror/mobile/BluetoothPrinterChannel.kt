package com.abror.mobile

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Chek printeriga Bluetooth (SPP) orqali ulanish.
 *
 * Tayyor paket o'rniga o'zimizniki yozilgan, chunki mavjud paketlarda
 * uchta muammo bor edi:
 *
 *  1. Bluetooth soketiga havola saqlanmas va u hech qachon yopilmas edi -
 *     printer esa bir vaqtda faqat bitta ulanishni qabul qiladi, shu
 *     sabab ikkinchi urinishdan ulanib bo'lmay qolardi.
 *  2. Ulanish uchun faqat standart usul ishlatilardi. Arzon termoprinterlar
 *     ko'pincha unga javob bermaydi va zaxira usul kerak bo'ladi.
 *  3. Ruxsat berilmagan bo'lsa chaqiruvga umuman javob qaytarilmas, ilova
 *     esa javob kutib muzlab qolardi.
 */
class BluetoothPrinterChannel : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "gilam_yuvish/printer"
        private const val TAG = "GilamPrinter"

        /** Ketma-ket port (SPP) xizmatining standart identifikatori. */
        private val SPP_UUID: UUID =
            UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

        /** Bir marta yuboriladigan eng katta bo'lak. */
        private const val CHUNK = 1024
    }

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private var socket: BluetoothSocket? = null
    private var output: OutputStream? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isBluetoothOn" -> result.success(adapter()?.isEnabled == true)

            "pairedDevices" -> runAsync(result) { pairedDevices() }

            "connect" -> {
                val mac = call.argument<String>("mac")
                if (mac.isNullOrEmpty()) {
                    result.success("failed")
                } else {
                    runAsync(result) { connect(mac) }
                }
            }

            "write" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null) {
                    result.success(false)
                } else {
                    runAsync(result) { write(bytes) }
                }
            }

            "disconnect" -> runAsync(result) {
                closeQuietly()
                true
            }

            else -> result.notImplemented()
        }
    }

    /**
     * Bluetooth amallari asosiy oqimni to'sib qo'ymasligi kerak - ular
     * alohida oqimda bajarilib, javob asosiy oqimga qaytariladi.
     */
    private fun runAsync(result: MethodChannel.Result, action: () -> Any?) {
        worker.execute {
            val value = try {
                action()
            } catch (e: Exception) {
                Log.w(TAG, "Amal bajarilmadi: ${e.message}")
                null
            }
            // Javob HAR DOIM qaytariladi - aks holda Dart tarafi kutib qoladi.
            main.post { result.success(value) }
        }
    }

    private fun adapter(): BluetoothAdapter? = BluetoothAdapter.getDefaultAdapter()

    private fun pairedDevices(): List<Map<String, String>> {
        val adapter = adapter() ?: return emptyList()
        return try {
            adapter.bondedDevices.orEmpty().map {
                mapOf("name" to (it.name ?: "Nomsiz"), "mac" to it.address)
            }
        } catch (e: SecurityException) {
            // Ruxsat berilmagan - bo'sh ro'yxat qaytadi, ilova to'xtamaydi.
            Log.w(TAG, "Ulangan qurilmalarni o'qib bo'lmadi: ${e.message}")
            emptyList()
        }
    }

    /**
     * Natija: "ok" | "bt_off" | "not_paired" | "failed".
     */
    private fun connect(mac: String): String {
        val adapter = adapter() ?: return "bt_off"
        if (!adapter.isEnabled) return "bt_off"

        // Eski ulanish albatta yopiladi - printer bittadan ortiq ulanishni
        // qabul qilmaydi.
        closeQuietly()

        val device = try {
            adapter.getRemoteDevice(mac)
        } catch (e: Exception) {
            Log.w(TAG, "Qurilma topilmadi: ${e.message}")
            return "not_paired"
        }

        // Qidiruv ochiq bo'lsa ulanish sekinlashadi yoki uziladi.
        try {
            adapter.cancelDiscovery()
        } catch (e: SecurityException) {
            Log.w(TAG, "cancelDiscovery: ${e.message}")
        }

        // 1-usul: standart. Ko'pchilik qurilmalar shu bilan ulanadi.
        if (open { device.createRfcommSocketToServiceRecord(SPP_UUID) }) return "ok"

        // 2-usul: arzon termoprinterlarning katta qismi faqat shu bilan
        // ulanadi - ular xizmat ro'yxatini to'g'ri e'lon qilmaydi.
        if (open { fallbackSocket(device) }) return "ok"

        return "failed"
    }

    private fun open(factory: () -> BluetoothSocket?): Boolean {
        var candidate: BluetoothSocket? = null
        return try {
            candidate = factory() ?: return false
            candidate.connect()
            socket = candidate
            output = candidate.outputStream
            true
        } catch (e: Exception) {
            Log.w(TAG, "Ulanib bo'lmadi: ${e.message}")
            try {
                candidate?.close()
            } catch (_: Exception) {
            }
            socket = null
            output = null
            false
        }
    }

    /** Yashirin `createRfcommSocket(1)` usuli - 1-kanal orqali to'g'ridan-to'g'ri. */
    private fun fallbackSocket(device: BluetoothDevice): BluetoothSocket? {
        return try {
            val method = device.javaClass
                .getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
            method.invoke(device, 1) as BluetoothSocket
        } catch (e: Exception) {
            Log.w(TAG, "Zaxira usul ishlamadi: ${e.message}")
            null
        }
    }

    private fun write(bytes: ByteArray): Boolean {
        val stream = output ?: return false
        return try {
            // Katta ma'lumot bir zarbda yuborilsa ba'zi printerlar
            // qatorlarni tushirib qoldiradi - bo'laklab yuboriladi.
            var offset = 0
            while (offset < bytes.size) {
                val end = minOf(offset + CHUNK, bytes.size)
                stream.write(bytes, offset, end - offset)
                stream.flush()
                offset = end
            }
            true
        } catch (e: Exception) {
            Log.w(TAG, "Yozib bo'lmadi: ${e.message}")
            // Aloqa uzilgan - keyingi urinish toza ulanishdan boshlansin.
            closeQuietly()
            false
        }
    }

    private fun closeQuietly() {
        try {
            output?.flush()
        } catch (_: Exception) {
        }
        try {
            output?.close()
        } catch (_: Exception) {
        }
        try {
            socket?.close()
        } catch (_: Exception) {
        }
        output = null
        socket = null
    }
}
