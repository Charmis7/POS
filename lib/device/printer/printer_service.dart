// lib/device/printer/printer_service.dart
// ─────────────────────────────────────────────────────────────
// Single file for BOTH Bluetooth and USB thermal printer.
// Both services use ReceiptBuilder so output is identical.
// ─────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:intl/intl.dart';
import 'usb_printer_channel.dart';

import '../../core/constants.dart';
import '../../domain/entities/entities.dart';

// ─────────────────────────────────────────────────────────────
//  PRINT RESULT
// ─────────────────────────────────────────────────────────────

class PrintResult {
  final bool success;
  final String? error;
  const PrintResult.ok()         : success = true,  error = null;
  const PrintResult.fail(this.error) : success = false;
}

// ─────────────────────────────────────────────────────────────
//  RECEIPT BUILDER  (shared by BT + USB)
// ─────────────────────────────────────────────────────────────

class ReceiptBuilder {
  ReceiptBuilder._();

  static Future<List<int>> buildReceipt(
    OrderEntity order, {
    String? customerName,
    String? customerMobile,
    Decimal? tenderedAmount,
    Decimal? changeAmount,
    Decimal? dueAmount,
  }) async {
    final profile = await CapabilityProfile.load();
    final gen     = Generator(PaperSize.mm58, profile);
    final bytes   = <int>[];
    final dateStr = DateFormat('dd/MM/yy hh:mm a').format(order.createdAt);

    // ── Header ──────────────────────────────────────────────
    bytes.addAll(gen.text(
      AppConstants.shopName.toUpperCase(),
      styles: const PosStyles(
        align: PosAlign.center, bold: true,
        height: PosTextSize.size2, width: PosTextSize.size2,
      ),
    ));
    if (AppConstants.shopAddress.isNotEmpty) {
      bytes.addAll(gen.text(AppConstants.shopAddress,
          styles: const PosStyles(align: PosAlign.center)));
    }
    if (AppConstants.shopPhone.isNotEmpty) {
      bytes.addAll(gen.text('Ph: ${AppConstants.shopPhone}',
          styles: const PosStyles(align: PosAlign.center)));
    }
    if (AppConstants.shopGST.isNotEmpty) {
      bytes.addAll(gen.text('GST: ${AppConstants.shopGST}',
          styles: const PosStyles(align: PosAlign.center)));
    }
    bytes.addAll(gen.hr());

    // ── Order meta ──────────────────────────────────────────
    bytes.addAll(gen.row([
      PosColumn(text: 'Order #${order.id}', width: 6, styles: const PosStyles(bold: true)),
      PosColumn(text: dateStr, width: 6, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(gen.text('Payment: ${order.paymentMode}',
        styles: const PosStyles(align: PosAlign.center, bold: true)));

    // ── Customer ────────────────────────────────────────────
    final name   = (customerName  ?? '').trim();
    final mobile = (customerMobile ?? '').trim();
    if (name.isNotEmpty) {
      bytes.addAll(gen.text('Customer: $name',
          styles: const PosStyles(align: PosAlign.center)));
    }
    if (mobile.isNotEmpty) {
      bytes.addAll(gen.text('Mobile: $mobile',
          styles: const PosStyles(align: PosAlign.center)));
    }

    bytes.addAll(gen.hr());

    // ── Column headers ──────────────────────────────────────
    bytes.addAll(gen.row([
      PosColumn(text: 'Item', width: 4, styles: const PosStyles(bold: true)),
      PosColumn(text: 'Qty', width: 2, styles: const PosStyles(bold: true, align: PosAlign.center)),
      PosColumn(text: 'Price', width: 3, styles: const PosStyles(bold: true, align: PosAlign.center)),
      PosColumn(text: 'Total', width: 3, styles: const PosStyles(bold: true, align: PosAlign.right)),
    ]));
    bytes.addAll(gen.hr(ch: '-'));

    // ── Items (2-row format) ────────────────────────────────
    for (final item in order.items) {
      final itemName = _cleanText(item.productName);
      final qty = _fmtQty(item.qty);
      final price = item.unitPrice.toStringAsFixed(2);
      final total = item.lineTotal.toStringAsFixed(2);
      
      // Row 1: Full product name
      bytes.addAll(gen.text(itemName));
      
      // Row 2: Qty, Price, Total in separate columns
      bytes.addAll(gen.row([
        PosColumn(text: '', width: 4),
        PosColumn(text: qty, width: 2, styles: const PosStyles(align: PosAlign.center)),
        PosColumn(text: price, width: 3, styles: const PosStyles(align: PosAlign.center)),
        PosColumn(text: total, width: 3, styles: const PosStyles(align: PosAlign.right)),
      ]));
    }

    bytes.addAll(gen.hr());

    // ── Totals ──────────────────────────────────────────────
    bytes.addAll(gen.row([
      PosColumn(text: 'Subtotal', width: 6),
      PosColumn(text: 'Rs.${order.subtotal.toStringAsFixed(2)}', width: 6,
          styles: const PosStyles(align: PosAlign.right)),
    ]));
    if (order.discountTotal > Decimal.zero) {
      bytes.addAll(gen.row([
        PosColumn(text: 'Discount', width: 6),
        PosColumn(text: '-Rs.${order.discountTotal.toStringAsFixed(2)}', width: 6,
            styles: const PosStyles(align: PosAlign.right)),
      ]));
    }
    if (order.taxAmount > Decimal.zero) {
      bytes.addAll(gen.row([
        PosColumn(text: 'Tax', width: 6),
        PosColumn(text: 'Rs.${order.taxAmount.toStringAsFixed(2)}', width: 6,
            styles: const PosStyles(align: PosAlign.right)),
      ]));
    }
    bytes.addAll(gen.hr());
    bytes.addAll(gen.row([
      PosColumn(text: 'TOTAL', width: 6,
          styles: const PosStyles(bold: true, height: PosTextSize.size2, width: PosTextSize.size1)),
      PosColumn(text: 'Rs.${order.grandTotal.toStringAsFixed(2)}', width: 6,
          styles: const PosStyles(bold: true, align: PosAlign.right,
              height: PosTextSize.size2, width: PosTextSize.size1)),
    ]));
    
    // ── Tendered / Change / Due ─────────────────────────────
    final t = tenderedAmount ?? Decimal.zero;
    final c = changeAmount   ?? Decimal.zero;
    final d = dueAmount      ?? Decimal.zero;
    if (t > Decimal.zero) {
      bytes.addAll(gen.hr(ch: '-'));
      bytes.addAll(gen.row([
        PosColumn(text: 'Tendered', width: 6),
        PosColumn(text: 'Rs.${t.toStringAsFixed(2)}', width: 6,
            styles: const PosStyles(align: PosAlign.right)),
      ]));
      if (c > Decimal.zero) {
        bytes.addAll(gen.row([
          PosColumn(text: 'Change', width: 6, styles: const PosStyles(bold: true)),
          PosColumn(text: 'Rs.${c.toStringAsFixed(2)}', width: 6,
              styles: const PosStyles(align: PosAlign.right, bold: true)),
        ]));
      }
      if (d > Decimal.zero) {
        bytes.addAll(gen.row([
          PosColumn(text: 'Due', width: 6, styles: const PosStyles(bold: true)),
          PosColumn(text: 'Rs.${d.toStringAsFixed(2)}', width: 6,
              styles: const PosStyles(align: PosAlign.right, bold: true)),
        ]));
      }
    }
    
    bytes.addAll(gen.hr());
    bytes.addAll(gen.text('Thank you for your business!',
        styles: const PosStyles(align: PosAlign.center, bold: true)));
    bytes.addAll(gen.text('Visit again',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(gen.feed(3));
    bytes.addAll(gen.cut());
    return bytes;
  }

  static String _cleanText(String s) {
    // Remove non-ASCII characters that thermal printers can't handle
    return s.replaceAll(RegExp(r'[^\x20-\x7E]'), '');
  }

  static List<String> _wrapText(String text, int maxWidth) {
    final words = text.split(' ');
    final lines = <String>[];
    String currentLine = '';
    
    for (final word in words) {
      if (currentLine.isEmpty) {
        currentLine = word;
      } else if ((currentLine.length + 1 + word.length) <= maxWidth) {
        currentLine += ' $word';
      } else {
        lines.add(currentLine);
        currentLine = word;
      }
    }
    if (currentLine.isNotEmpty) lines.add(currentLine);
    return lines;
  }

  static String _fmtQty(dynamic qty) {
    final d = qty.toString();
    return d.endsWith('.000') ? d.replaceAll('.000', '') : d;
  }
}

// ─────────────────────────────────────────────────────────────
//  BLUETOOTH PRINTER SERVICE
// ─────────────────────────────────────────────────────────────

class BluetoothPrinterService {
  BluetoothPrinterService._();
  static final BluetoothPrinterService instance = BluetoothPrinterService._();

  BluetoothConnection? _connection;
  String? _connectedAddress;

  Future<void> connect(String address) async {
    if (kIsWeb) throw UnsupportedError('BT not supported on web');
    if (address.isEmpty) throw Exception('Empty BT address');
    await disconnect();
    _connection = await BluetoothConnection.toAddress(address)
        .timeout(const Duration(seconds: 10));
    _connectedAddress = address;
  }

  Future<void> disconnect() async {
    try { _connection?.dispose(); } finally {
      _connection = null;
      _connectedAddress = null;
    }
  }

  Future<PrintResult> printOrder(
    OrderEntity order,
    String deviceAddress, {
    String? customerName,
    String? customerMobile,
    Decimal? tenderedAmount,
    Decimal? changeAmount,
    Decimal? dueAmount,
  }) async {
    try {
      if (deviceAddress.isEmpty) return const PrintResult.fail('Missing BT address');
      final bytes = await ReceiptBuilder.buildReceipt(order,
          customerName: customerName, customerMobile: customerMobile,
          tenderedAmount: tenderedAmount, changeAmount: changeAmount, dueAmount: dueAmount);
      return await _send(deviceAddress, Uint8List.fromList(bytes));
    } catch (e) {
      return PrintResult.fail('BT print error: $e');
    }
  }

  Future<PrintResult> _send(String address, Uint8List data) async {
    try {
      if (_connection == null || _connection!.isConnected != true || _connectedAddress != address) {
        _connection = await BluetoothConnection.toAddress(address)
            .timeout(const Duration(seconds: 10));
        _connectedAddress = address;
      }
      _connection!.output.add(data);
      await _connection!.output.allSent;
      return const PrintResult.ok();
    } on TimeoutException {
      return const PrintResult.fail('Printer not responding (timeout)');
    } catch (e) {
      return PrintResult.fail('BT send error: $e');
    }
  }

  Future<List<Map<String, String>>> getPairedDevices() async {
    if (kIsWeb) return [];
    final devices = await FlutterBluetoothSerial.instance.getBondedDevices();
    return devices.map((d) => {'name': d.name ?? 'Unknown', 'address': d.address}).toList();
  }
}

// ─────────────────────────────────────────────────────────────
//  USB PRINTER SERVICE
//  Requires in pubspec.yaml:   usb_serial: ^0.5.1
//  Requires in AndroidManifest.xml (inside <manifest>):
//    <uses-feature android:name="android.hardware.usb.host" />
//  Requires usb_device_filter.xml in res/xml/ and intent-filter
//  in MainActivity (see setup docs).
// ─────────────────────────────────────────────────────────────

class UsbPrinterService {
  UsbPrinterService._();
  static final UsbPrinterService instance = UsbPrinterService._();

  UsbDeviceInfo? _connectedDevice;

  bool get isConnected => _connectedDevice != null;
  UsbDeviceInfo? get connectedDevice => _connectedDevice;

  Future<List<UsbDeviceInfo>> getDevices() async {
    if (kIsWeb) return [];
    try { return await UsbPrinterChannel.listDevices(); } catch (_) { return []; }
  }

  Future<void> connect(UsbDeviceInfo device) async {
    if (kIsWeb) throw UnsupportedError('USB not supported on web');
    await disconnect();
    
    // Request permission (shows Android permission dialog)
    final hasPermission = await UsbPrinterChannel.requestPermission(device.deviceId);
    if (!hasPermission) {
      throw Exception('USB permission denied by user');
    }
    
    // Connect to device
    try {
      await UsbPrinterChannel.connect(device.deviceId);
      _connectedDevice = device;
    } catch (e) {
      throw Exception('Failed to connect USB printer: $e');
    }
  }

  Future<void> disconnect() async {
    try {
      await UsbPrinterChannel.disconnect();
    } catch (_) {}
    _connectedDevice = null;
  }

  Future<PrintResult> printOrder(
    OrderEntity order, {
    String? customerName,
    String? customerMobile,
    Decimal? tenderedAmount,
    Decimal? changeAmount,
    Decimal? dueAmount,
  }) async {
    if (_connectedDevice == null) return const PrintResult.fail('USB printer not connected');
    try {
      final bytes = await ReceiptBuilder.buildReceipt(order,
          customerName: customerName, customerMobile: customerMobile,
          tenderedAmount: tenderedAmount, changeAmount: changeAmount, dueAmount: dueAmount);
      await UsbPrinterChannel.write(Uint8List.fromList(bytes));
      return const PrintResult.ok();
    } catch (e) {
      return PrintResult.fail('USB print error: $e');
    }
  }
}