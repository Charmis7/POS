// lib/device/printer/printer_service.dart
// ─────────────────────────────────────────────────────────────
// Handles BOTH Bluetooth and USB thermal printer connections.
// BT  → flutter_bluetooth_serial
// USB → usb_serial
// ─────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:intl/intl.dart';
import 'package:usb_serial/usb_serial.dart';

import '../../core/constants.dart';
import '../../domain/entities/entities.dart';

// ─────────────────────────────────────────────────────────────
//  Result type
// ─────────────────────────────────────────────────────────────

class PrintResult {
  final bool success;
  final String? error;
  const PrintResult.ok()       : success = true,  error = null;
  const PrintResult.fail(this.error) : success = false;
}

// ─────────────────────────────────────────────────────────────
//  Connection type enum  (shared with providers + UI)
// ─────────────────────────────────────────────────────────────

enum PrinterConnectionType { bluetooth, usb }

// ─────────────────────────────────────────────────────────────
//  Receipt Builder  (pure — no hardware dependency)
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
    final profile   = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm58, profile);
    final bytes     = <int>[];

    final dateStr = DateFormat('dd MMM yyyy  hh:mm a').format(order.createdAt);

    // ── Header ──────────────────────────────────────────────
    bytes.addAll(generator.text(
      AppConstants.shopName.toUpperCase(),
      styles: const PosStyles(
        align: PosAlign.center,
        height: PosTextSize.size2,
        width:  PosTextSize.size2,
        bold:   true,
      ),
    ));
    if (AppConstants.shopAddress.isNotEmpty) {
      bytes.addAll(generator.text(AppConstants.shopAddress,
          styles: const PosStyles(align: PosAlign.center)));
    }
    if (AppConstants.shopPhone.isNotEmpty) {
      bytes.addAll(generator.text('Ph: ${AppConstants.shopPhone}',
          styles: const PosStyles(align: PosAlign.center)));
    }
    if (AppConstants.shopGST.isNotEmpty) {
      bytes.addAll(generator.text('GST: ${AppConstants.shopGST}',
          styles: const PosStyles(align: PosAlign.center)));
    }

    bytes.addAll(generator.hr());

    // ── Order meta ──────────────────────────────────────────
    bytes.addAll(generator.text('Order #${order.id}',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.text(dateStr,
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.text('Payment: ${order.paymentMode}',
        styles: const PosStyles(align: PosAlign.center)));

    // ── Customer ────────────────────────────────────────────
    final name   = (customerName  ?? '').trim();
    final mobile = (customerMobile ?? '').trim();
    if (name.isNotEmpty || mobile.isNotEmpty) {
      final line = name.isNotEmpty && mobile.isNotEmpty
          ? 'Customer: $name ($mobile)'
          : name.isNotEmpty ? 'Customer: $name' : 'Mobile: $mobile';
      bytes.addAll(generator.text(line,
          styles: const PosStyles(align: PosAlign.center)));
    }

    // ── Tendered / Change / Due ─────────────────────────────
    final t = tenderedAmount ?? Decimal.zero;
    final c = changeAmount   ?? Decimal.zero;
    final d = dueAmount      ?? Decimal.zero;
    if (t > Decimal.zero || c > Decimal.zero || d > Decimal.zero) {
      bytes.addAll(generator.text('Tendered: Rs.${t.toStringAsFixed(2)}',
          styles: const PosStyles(align: PosAlign.center)));
      if (c > Decimal.zero) {
        bytes.addAll(generator.text('Change:   Rs.${c.toStringAsFixed(2)}',
            styles: const PosStyles(align: PosAlign.center)));
      }
      if (d > Decimal.zero) {
        bytes.addAll(generator.text('Due:      Rs.${d.toStringAsFixed(2)}',
            styles: const PosStyles(align: PosAlign.center, bold: true)));
      }
    }

    bytes.addAll(generator.hr());

    // ── Column headers ──────────────────────────────────────
    bytes.addAll(generator.row([
      PosColumn(text: 'Item',  width: 6, styles: const PosStyles(bold: true)),
      PosColumn(text: 'Qty',   width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
      PosColumn(text: 'Price', width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
      PosColumn(text: 'Total', width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
    ]));
    bytes.addAll(generator.hr(ch: '-'));

    // ── Line items ──────────────────────────────────────────
    for (final item in order.items) {
      bytes.addAll(generator.text(_truncate(item.productName, 24)));
      bytes.addAll(generator.row([
        PosColumn(text: '',                                width: 6),
        PosColumn(text: _fmtQty(item.qty),                width: 2, styles: const PosStyles(align: PosAlign.right)),
        PosColumn(text: item.unitPrice.toStringAsFixed(0), width: 2, styles: const PosStyles(align: PosAlign.right)),
        PosColumn(text: item.lineTotal.toStringAsFixed(2), width: 2, styles: const PosStyles(align: PosAlign.right)),
      ]));
    }

    bytes.addAll(generator.hr());

    // ── Totals ──────────────────────────────────────────────
    bytes.addAll(generator.row([
      PosColumn(text: 'Subtotal', width: 8),
      PosColumn(text: 'Rs.${order.subtotal.toStringAsFixed(2)}', width: 4,
          styles: const PosStyles(align: PosAlign.right)),
    ]));
    if (order.discountTotal > Decimal.zero) {
      bytes.addAll(generator.row([
        PosColumn(text: 'Discount', width: 8),
        PosColumn(text: '-Rs.${order.discountTotal.toStringAsFixed(2)}', width: 4,
            styles: const PosStyles(align: PosAlign.right)),
      ]));
    }
    if (order.taxAmount > Decimal.zero) {
      bytes.addAll(generator.row([
        PosColumn(text: 'Tax', width: 8),
        PosColumn(text: 'Rs.${order.taxAmount.toStringAsFixed(2)}', width: 4,
            styles: const PosStyles(align: PosAlign.right)),
      ]));
    }

    bytes.addAll(generator.hr());
    bytes.addAll(generator.row([
      PosColumn(text: 'TOTAL', width: 6,
          styles: const PosStyles(bold: true, height: PosTextSize.size2, width: PosTextSize.size1)),
      PosColumn(text: 'Rs.${order.grandTotal.toStringAsFixed(2)}', width: 6,
          styles: const PosStyles(bold: true, align: PosAlign.right,
              height: PosTextSize.size2, width: PosTextSize.size1)),
    ]));

    bytes.addAll(generator.hr());
    bytes.addAll(generator.text('Thank you!',
        styles: const PosStyles(align: PosAlign.center, bold: true)));
    bytes.addAll(generator.text('Visit again',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.feed(3));
    bytes.addAll(generator.cut());

    return bytes;
  }

  static String _truncate(String s, int maxLen) =>
      s.length > maxLen ? '${s.substring(0, maxLen - 1)}…' : s;

  static String _fmtQty(dynamic qty) {
    final d = qty.toString();
    return d.endsWith('.000') ? d.replaceAll('.000', '') : d;
  }
}

// ─────────────────────────────────────────────────────────────
//  BLUETOOTH PRINTER SERVICE  (unchanged from before)
// ─────────────────────────────────────────────────────────────

class BluetoothPrinterService {
  BluetoothPrinterService._();
  static final BluetoothPrinterService instance = BluetoothPrinterService._();

  BluetoothConnection? _connection;

  Future<void> connect(String deviceAddress) async {
    if (kIsWeb) throw UnsupportedError('Bluetooth not supported on web');
    _connection?.dispose();
    _connection = await BluetoothConnection.toAddress(deviceAddress)
        .timeout(const Duration(seconds: 10));
  }

  Future<void> disconnect() async {
    _connection?.dispose();
    _connection = null;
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
      final bytes = await ReceiptBuilder.buildReceipt(order,
          customerName: customerName,
          customerMobile: customerMobile,
          tenderedAmount: tenderedAmount,
          changeAmount: changeAmount,
          dueAmount: dueAmount);
      return await _send(deviceAddress, Uint8List.fromList(bytes));
    } catch (e) {
      return PrintResult.fail('Receipt build failed: $e');
    }
  }

  Future<PrintResult> _send(String address, Uint8List data) async {
    if (kIsWeb) return const PrintResult.fail('BT not supported on web');
    BluetoothConnection? conn;
    try {
      conn = _connection;
      if (conn == null || conn.isConnected != true) {
        conn = await BluetoothConnection.toAddress(address)
            .timeout(const Duration(seconds: 10));
      }
      conn.output.add(data);
      await conn.output.allSent;
      return const PrintResult.ok();
    } on TimeoutException {
      return const PrintResult.fail('Printer not responding (timeout)');
    } catch (e) {
      return PrintResult.fail('BT error: $e');
    } finally {
      if (!identical(conn, _connection)) conn?.dispose();
    }
  }

  Future<List<Map<String, String>>> getPairedDevices() async {
    if (kIsWeb) return [];
    final devices = await FlutterBluetoothSerial.instance.getBondedDevices();
    return devices
        .map((d) => {'name': d.name ?? 'Unknown', 'address': d.address})
        .toList();
  }
}

// ─────────────────────────────────────────────────────────────
//  USB PRINTER SERVICE
//  Uses usb_serial package.
//  Add to pubspec.yaml:
//    usb_serial: ^0.5.1
//  Add to android/app/src/main/AndroidManifest.xml inside <application>:
//    <uses-feature android:name="android.hardware.usb.host" />
// ─────────────────────────────────────────────────────────────

class UsbPrinterService {
  UsbPrinterService._();
  static final UsbPrinterService instance = UsbPrinterService._();

  UsbPort? _port;
  UsbDevice? _connectedDevice;

  /// Lists all connected USB devices that look like a printer.
  Future<List<UsbDevice>> getDevices() async {
    if (kIsWeb) return [];
    try {
      return await UsbSerial.listDevices();
    } catch (_) {
      return [];
    }
  }

  /// Opens a connection to [device].
  Future<void> connect(UsbDevice device) async {
    if (kIsWeb) throw UnsupportedError('USB not supported on web');
    await disconnect();

    final port = await device.create();
    if (port == null) throw Exception('Could not create USB port');

    final opened = await port.open();
    if (!opened) throw Exception('Failed to open USB port');

    // Standard ESC/POS thermal printer settings
    await port.setDTR(true);
    await port.setRTS(true);
    await port.setPortParameters(
      9600,
      UsbPort.DATABITS_8,
      UsbPort.STOPBITS_1,
      UsbPort.PARITY_NONE,
    );

    _port = port;
    _connectedDevice = device;
  }

  /// Disconnects from the current USB printer.
  Future<void> disconnect() async {
    await _port?.close();
    _port = null;
    _connectedDevice = null;
  }

  bool get isConnected => _port != null && _connectedDevice != null;
  UsbDevice? get connectedDevice => _connectedDevice;

  /// Builds and sends a receipt for [order].
  Future<PrintResult> printOrder(
    OrderEntity order, {
    String? customerName,
    String? customerMobile,
    Decimal? tenderedAmount,
    Decimal? changeAmount,
    Decimal? dueAmount,
  }) async {
    if (_port == null) {
      return const PrintResult.fail('USB printer not connected');
    }
    try {
      final bytes = await ReceiptBuilder.buildReceipt(order,
          customerName: customerName,
          customerMobile: customerMobile,
          tenderedAmount: tenderedAmount,
          changeAmount: changeAmount,
          dueAmount: dueAmount);
      return await _send(Uint8List.fromList(bytes));
    } catch (e) {
      return PrintResult.fail('Receipt build failed: $e');
    }
  }

  Future<PrintResult> _send(Uint8List data) async {
    try {
      await _port!.write(data);
      return const PrintResult.ok();
    } catch (e) {
      return PrintResult.fail('USB write error: $e');
    }
  }
}