package com.example.pos

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

class UsbPrinterPlugin : FlutterPlugin, MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private var usbManager: UsbManager? = null
    private var connection: android.hardware.usb.UsbDeviceConnection? = null
    private var currentDevice: UsbDevice? = null

    companion object {
        private const val ACTION_USB_PERMISSION = "com.example.pos.USB_PERMISSION"
    }

    private val usbReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (ACTION_USB_PERMISSION == intent.action) {
                synchronized(this) {
                    val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                    }
                    
                    if (intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)) {
                        device?.let {
                            pendingResult?.success(true)
                            pendingResult = null
                        }
                    } else {
                        pendingResult?.error("PERMISSION_DENIED", "USB permission denied", null)
                        pendingResult = null
                    }
                }
            }
        }
    }

    private var pendingResult: Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "usb_printer")
        channel.setMethodCallHandler(this)
        context = binding.applicationContext
        usbManager = context.getSystemService(Context.USB_SERVICE) as UsbManager
        
        val filter = IntentFilter(ACTION_USB_PERMISSION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(usbReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(usbReceiver, filter)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        context.unregisterReceiver(usbReceiver)
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "listDevices" -> listDevices(result)
            "requestPermission" -> requestPermission(call, result)
            "connect" -> connect(call, result)
            "disconnect" -> disconnect(result)
            "write" -> write(call, result)
            else -> result.notImplemented()
        }
    }

    private fun listDevices(result: Result) {
        try {
            val deviceList = usbManager?.deviceList ?: emptyMap()
            val devices = deviceList.values.map { device ->
                mapOf(
                    "deviceId" to device.deviceId,
                    "vendorId" to device.vendorId,
                    "productId" to device.productId,
                    "deviceName" to device.deviceName,
                    "manufacturerName" to (device.manufacturerName ?: "Unknown"),
                    "productName" to (device.productName ?: "Unknown"),
                    "deviceClass" to device.deviceClass
                )
            }
            result.success(devices)
        } catch (e: Exception) {
            result.error("LIST_ERROR", e.message, null)
        }
    }

    private fun requestPermission(call: MethodCall, result: Result) {
        try {
            val deviceId = call.argument<Int>("deviceId")
                ?: return result.error("INVALID_ARGS", "deviceId required", null)

            val device = usbManager?.deviceList?.values?.find { it.deviceId == deviceId }
                ?: return result.error("DEVICE_NOT_FOUND", "Device not found", null)

            if (usbManager?.hasPermission(device) == true) {
                result.success(true)
            } else {
                pendingResult = result
                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    PendingIntent.FLAG_MUTABLE
                } else {
                    0
                }
                val permissionIntent = PendingIntent.getBroadcast(context, 0, 
                    Intent(ACTION_USB_PERMISSION), flags)
                usbManager?.requestPermission(device, permissionIntent)
            }
        } catch (e: Exception) {
            result.error("PERMISSION_ERROR", e.message, null)
        }
    }

    private fun connect(call: MethodCall, result: Result) {
        try {
            val deviceId = call.argument<Int>("deviceId")
                ?: return result.error("INVALID_ARGS", "deviceId required", null)

            val device = usbManager?.deviceList?.values?.find { it.deviceId == deviceId }
                ?: return result.error("DEVICE_NOT_FOUND", "Device not found", null)

            if (usbManager?.hasPermission(device) != true) {
                return result.error("NO_PERMISSION", "USB permission not granted", null)
            }

            connection?.close()
            connection = usbManager?.openDevice(device)
            
            if (connection == null) {
                return result.error("CONNECT_FAILED", "Failed to open USB device", null)
            }

            if (device.interfaceCount > 0) {
                val intf = device.getInterface(0)
                if (!connection!!.claimInterface(intf, true)) {
                    connection?.close()
                    connection = null
                    return result.error("CLAIM_FAILED", "Failed to claim USB interface", null)
                }
            }

            currentDevice = device
            result.success(true)
        } catch (e: Exception) {
            connection?.close()
            connection = null
            result.error("CONNECT_ERROR", e.message, null)
        }
    }

    private fun disconnect(result: Result) {
        try {
            connection?.close()
            connection = null
            currentDevice = null
            result.success(true)
        } catch (e: Exception) {
            result.error("DISCONNECT_ERROR", e.message, null)
        }
    }

    private fun write(call: MethodCall, result: Result) {
        try {
            val data = call.argument<ByteArray>("data")
                ?: return result.error("INVALID_ARGS", "data required", null)

            val conn = connection
                ?: return result.error("NOT_CONNECTED", "USB device not connected", null)

            val device = currentDevice
                ?: return result.error("NO_DEVICE", "No device selected", null)

            if (device.interfaceCount == 0) {
                return result.error("NO_INTERFACE", "Device has no interfaces", null)
            }

            val intf = device.getInterface(0)
            var endpoint: android.hardware.usb.UsbEndpoint? = null
            
            for (i in 0 until intf.endpointCount) {
                val ep = intf.getEndpoint(i)
                if (ep.type == android.hardware.usb.UsbConstants.USB_ENDPOINT_XFER_BULK &&
                    ep.direction == android.hardware.usb.UsbConstants.USB_DIR_OUT) {
                    endpoint = ep
                    break
                }
            }

            if (endpoint == null) {
                return result.error("NO_ENDPOINT", "No bulk OUT endpoint found", null)
            }

            val chunkSize = 512
            var offset = 0
            while (offset < data.size) {
                val length = minOf(chunkSize, data.size - offset)
                val bytesWritten = conn.bulkTransfer(endpoint, data, offset, length, 5000)
                
                if (bytesWritten < 0) {
                    return result.error("WRITE_FAILED", "USB write failed at offset $offset", null)
                }
                offset += bytesWritten
            }

            result.success(true)
        } catch (e: Exception) {
            result.error("WRITE_ERROR", e.message, null)
        }
    }
}
