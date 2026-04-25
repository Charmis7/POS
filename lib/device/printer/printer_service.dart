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
import 'package:usb_serial/usb_serial.dart';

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
    final dateStr = DateFormat('dd MMM yyyy  hh:mm a').format(order.createdAt);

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
    bytes.addAll(gen.text('Order #${order.id}',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(gen.text(dateStr,
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(gen.text('Payment: ${order.paymentMode}',
        styles: const PosStyles(align: PosAlign.center)));

    // ── Customer ────────────────────────────────────────────
    final name   = (customerName  ?? '').trim();
    final mobile = (customerMobile ?? '').trim();
    if (name.isNotEmpty || mobile.isNotEmpty) {
      final line = name.isNotEmpty && mobile.isNotEmpty
          ? 'Customer: $name ($mobile)'
          : name.isNotEmpty ? 'Customer: $name' : 'Mobile: $mobile';
      bytes.addAll(gen.text(line, styles: const PosStyles(align: PosAlign.center)));
    }

    // ── Tendered / Change / Due ─────────────────────────────
    final t = tenderedAmount ?? Decimal.zero;
    final c = changeAmount   ?? Decimal.zero;
    final d = dueAmount      ?? Decimal.zero;
    if (t > Decimal.zero || c > Decimal.zero || d > Decimal.zero) {
      bytes.addAll(gen.text('Tendered: Rs.${t.toStringAsFixed(2)}',
          styles: const PosStyles(align: PosAlign.center)));
      if (c > Decimal.zero) bytes.addAll(gen.text('Change: Rs.${c.toStringAsFixed(2)}',
          styles: const PosStyles(align: PosAlign.center)));
      if (d > Decimal.zero) bytes.addAll(gen.text('Due: Rs.${d.toStringAsFixed(2)}',
          styles: const PosStyles(align: PosAlign.center, bold: true)));
    }

    bytes.addAll(gen.hr());

    // ── Column headers ──────────────────────────────────────
    bytes.addAll(gen.row([
      PosColumn(text: 'Item',  width: 6, styles: const PosStyles(bold: true)),
      PosColumn(text: 'Qty',   width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
      PosColumn(text: 'Price', width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
      PosColumn(text: 'Total', width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
    ]));
    bytes.addAll(gen.hr(ch: '-'));

    // ── Items ───────────────────────────────────────────────
    for (final item in order.items) {
      bytes.addAll(gen.text(_trunc(item.productName, 24)));
      bytes.addAll(gen.row([
        PosColumn(text: '',                                width: 6),
        PosColumn(text: _fmtQty(item.qty),                width: 2, styles: const PosStyles(align: PosAlign.right)),
        PosColumn(text: item.unitPrice.toStringAsFixed(0), width: 2, styles: const PosStyles(align: PosAlign.right)),
        PosColumn(text: item.lineTotal.toStringAsFixed(2), width: 2, styles: const PosStyles(align: PosAlign.right)),
      ]));
    }

    bytes.addAll(gen.hr());

    // ── Totals ──────────────────────────────────────────────
    bytes.addAll(gen.row([
      PosColumn(text: 'Subtotal', width: 8),
      PosColumn(text: 'Rs.${order.subtotal.toStringAsFixed(2)}', width: 4,
          styles: const PosStyles(align: PosAlign.right)),
    ]));
    if (order.discountTotal > Decimal.zero) {
      bytes.addAll(gen.row([
        PosColumn(text: 'Discount', width: 8),
        PosColumn(text: '-Rs.${order.discountTotal.toStringAsFixed(2)}', width: 4,
            styles: const PosStyles(align: PosAlign.right)),
      ]));
    }
    if (order.taxAmount > Decimal.zero) {
      bytes.addAll(gen.row([
        PosColumn(text: 'Tax', width: 8),
        PosColumn(text: 'Rs.${order.taxAmount.toStringAsFixed(2)}', width: 4,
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
    bytes.addAll(gen.hr());
    bytes.addAll(gen.text('Thank you!',
        styles: const PosStyles(align: PosAlign.center, bold: true)));
    bytes.addAll(gen.text('Visit again',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(gen.feed(3));
    bytes.addAll(gen.cut());
    return bytes;
  }

  static String _trunc(String s, int max) =>
      s.length > max ? '${s.substring(0, max - 1)}…' : s;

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

  UsbPort?   _port;
  UsbDevice? _connectedDevice;

  bool get isConnected => _port != null && _connectedDevice != null;
  UsbDevice? get connectedDevice => _connectedDevice;

  Future<List<UsbDevice>> getDevices() async {
    if (kIsWeb) return [];
    try { return await UsbSerial.listDevices(); } catch (_) { return []; }
  }

  Future<void> connect(UsbDevice device) async {
    if (kIsWeb) throw UnsupportedError('USB not supported on web');
    await disconnect();
    final port = await device.create();
    if (port == null) throw Exception('Could not create USB port');
    final opened = await port.open();
    if (!opened) throw Exception('Failed to open USB port');
    await port.setDTR(true);
    await port.setRTS(true);
    await port.setPortParameters(
      9600, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE,
    );
    _port = port;
    _connectedDevice = device;
  }

  Future<void> disconnect() async {
    await _port?.close();
    _port = null;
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
    if (_port == null) return const PrintResult.fail('USB printer not connected');
    try {
      final bytes = await ReceiptBuilder.buildReceipt(order,
          customerName: customerName, customerMobile: customerMobile,
          tenderedAmount: tenderedAmount, changeAmount: changeAmount, dueAmount: dueAmount);
      await _port!.write(Uint8List.fromList(bytes));
      return const PrintResult.ok();
    } catch (e) {
      return PrintResult.fail('USB print error: $e');
    }
  }
}