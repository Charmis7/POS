import 'dart:typed_data';
import 'package:flutter/services.dart';

class UsbPrinterChannel {
  static const MethodChannel _channel = MethodChannel('usb_printer');

  static Future<List<UsbDeviceInfo>> listDevices() async {
    try {
      final List<dynamic> devices = await _channel.invokeMethod('listDevices');
      return devices.map((d) => UsbDeviceInfo.fromMap(Map<String, dynamic>.from(d))).toList();
    } catch (e) {
      throw Exception('Failed to list USB devices: $e');
    }
  }

  static Future<bool> requestPermission(int deviceId) async {
    try {
      final bool granted = await _channel.invokeMethod('requestPermission', {'deviceId': deviceId});
      return granted;
    } catch (e) {
      throw Exception('Failed to request USB permission: $e');
    }
  }

  static Future<void> connect(int deviceId) async {
    try {
      await _channel.invokeMethod('connect', {'deviceId': deviceId});
    } catch (e) {
      throw Exception('Failed to connect USB device: $e');
    }
  }

  static Future<void> disconnect() async {
    try {
      await _channel.invokeMethod('disconnect');
    } catch (e) {
      throw Exception('Failed to disconnect USB device: $e');
    }
  }

  static Future<void> write(Uint8List data) async {
    try {
      await _channel.invokeMethod('write', {'data': data});
    } catch (e) {
      throw Exception('Failed to write to USB device: $e');
    }
  }
}

class UsbDeviceInfo {
  final int deviceId;
  final int vendorId;
  final int productId;
  final String deviceName;
  final String manufacturerName;
  final String productName;
  final int deviceClass;

  UsbDeviceInfo({
    required this.deviceId,
    required this.vendorId,
    required this.productId,
    required this.deviceName,
    required this.manufacturerName,
    required this.productName,
    required this.deviceClass,
  });

  factory UsbDeviceInfo.fromMap(Map<String, dynamic> map) {
    return UsbDeviceInfo(
      deviceId: map['deviceId'] as int,
      vendorId: map['vendorId'] as int,
      productId: map['productId'] as int,
      deviceName: map['deviceName'] as String,
      manufacturerName: map['manufacturerName'] as String,
      productName: map['productName'] as String,
      deviceClass: map['deviceClass'] as int,
    );
  }
}
