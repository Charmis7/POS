// lib/device/printer/printer_service.dart
// ─────────────────────────────────────────────────────────────
// BT Printer device layer. Never called from UI directly.
// Use via PrinterNotifier (state/providers.dart).
//
// Receipt is built from OrderEntity (not from UI widgets).
// ─────────────────────────────────────────────────────────────

import 'dart:typed_data';
import 'dart:async';
import 'package:decimal/decimal.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import '../../core/constants.dart';
import '../../domain/entities/entities.dart';
import 'package:intl/intl.dart';

// ─────────────────────────────────────────────────────────────
//  Result type — no exceptions bubble up to UI
// ─────────────────────────────────────────────────────────────
class PrintResult {
  final bool success;
  final String? error;
  const PrintResult.ok() : success = true, error = null;
  const PrintResult.fail(this.error) : success = false;
}

// ─────────────────────────────────────────────────────────────
//  Receipt Builder (pure, no BT dependency)
//  Build the ESC/POS byte array from an OrderEntity.
//  This can be tested without any hardware.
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
    final generator = Generator(PaperSize.mm58, profile);
    final bytes = <int>[];

    final dateStr = DateFormat('dd MMM yyyy  hh:mm a').format(order.createdAt);

    // ── Header ──────────────────────────────────────────
    bytes.addAll(generator.text(
      AppConstants.shopName,
      styles: const PosStyles(
        align: PosAlign.center,
        height: PosTextSize.size2,
        width: PosTextSize.size2,
        bold: true,
      ),
    ));
    if (AppConstants.shopAddress.isNotEmpty) {
      bytes.addAll(generator.text(
        AppConstants.shopAddress,
        styles: const PosStyles(align: PosAlign.center),
      ));
    }
    if (AppConstants.shopPhone.isNotEmpty) {
      bytes.addAll(generator.text(
        'Ph: ${AppConstants.shopPhone}',
        styles: const PosStyles(align: PosAlign.center),
      ));
    }
    bytes.addAll(generator.hr());
    bytes.addAll(generator.text('Order #${order.id}',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.text(dateStr,
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.text('Payment: ${order.paymentMode}',
        styles: const PosStyles(align: PosAlign.center)));

    final name = (customerName ?? '').trim();
    final mobile = (customerMobile ?? '').trim();
    if (name.isNotEmpty || mobile.isNotEmpty) {
      final line = name.isNotEmpty && mobile.isNotEmpty
          ? 'Customer: $name ($mobile)'
          : name.isNotEmpty
              ? 'Customer: $name'
              : 'Mobile: $mobile';
      bytes.addAll(generator.text(line, styles: const PosStyles(align: PosAlign.center)));
    }

    final t = tenderedAmount ?? Decimal.zero;
    final c = changeAmount ?? Decimal.zero;
    final d = dueAmount ?? Decimal.zero;
    if (t > Decimal.zero || c > Decimal.zero || d > Decimal.zero) {
      bytes.addAll(generator.text(
        'Tendered: Rs.${t.toStringAsFixed(2)}',
        styles: const PosStyles(align: PosAlign.center),
      ));
      if (c > Decimal.zero) {
        bytes.addAll(generator.text(
          'Change:   Rs.${c.toStringAsFixed(2)}',
          styles: const PosStyles(align: PosAlign.center),
        ));
      }
      if (d > Decimal.zero) {
        bytes.addAll(generator.text(
          'Due:      Rs.${d.toStringAsFixed(2)}',
          styles: const PosStyles(align: PosAlign.center, bold: true),
        ));
      }
    }
    bytes.addAll(generator.hr());

    // ── Column headers ──────────────────────────────────
    bytes.addAll(generator.row([
      PosColumn(text: 'Item',   width: 6, styles: const PosStyles(bold: true)),
      PosColumn(text: 'Qty',    width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
      PosColumn(text: 'Price',  width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
      PosColumn(text: 'Total',  width: 2, styles: const PosStyles(bold: true, align: PosAlign.right)),
    ]));
    bytes.addAll(generator.hr(ch: '-'));

    // ── Items ───────────────────────────────────────────
    for (final item in order.items) {
      // Product name (may wrap on 58mm)
      bytes.addAll(generator.text(
        _truncate(item.productName, 24),
        styles: const PosStyles(),
      ));
      bytes.addAll(generator.row([
        PosColumn(text: '',                                          width: 6),
        PosColumn(text: _fmtQty(item.qty),                          width: 2, styles: const PosStyles(align: PosAlign.right)),
        PosColumn(text: item.unitPrice.toStringAsFixed(0),     width: 2, styles: const PosStyles(align: PosAlign.right)),
        PosColumn(text: item.lineTotal.toStringAsFixed(2),     width: 2, styles: const PosStyles(align: PosAlign.right)),
      ]));
    }

    bytes.addAll(generator.hr());

    // ── Totals ──────────────────────────────────────────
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
      PosColumn(
        text: 'TOTAL',
        width: 6,
        styles: const PosStyles(
          bold: true, height: PosTextSize.size2, width: PosTextSize.size1,
        ),
      ),
      PosColumn(
        text: 'Rs.${order.grandTotal.toStringAsFixed(2)}',
        width: 6,
        styles: const PosStyles(
          bold: true,
          align: PosAlign.right,
          height: PosTextSize.size2,
          width: PosTextSize.size1,
        ),
      ),
    ]));

    bytes.addAll(generator.hr());
    bytes.addAll(generator.text('Thank you!', styles: const PosStyles(align: PosAlign.center, bold: true)));
    bytes.addAll(generator.text('Visit again', styles: const PosStyles(align: PosAlign.center)));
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
//  BT Printer Service
//  NOTE: flutter_bluetooth_serial has platform-specific setup.
//  This class wraps it so the rest of the app never touches BT.
// ─────────────────────────────────────────────────────────────

// We use a conditional import pattern so the app compiles on
// platforms without BT support (e.g. iOS simulator, web preview).
// The actual BT calls are gated inside try/catch blocks.

class BluetoothPrinterService {
  BluetoothPrinterService._();
  static final BluetoothPrinterService instance = BluetoothPrinterService._();

  BluetoothConnection? _connection;

  Future<void> connect(String deviceAddress) async {
    if (kIsWeb) {
      throw UnsupportedError('Bluetooth not supported on web');
    }
    _connection?.dispose();
    _connection = await BluetoothConnection.toAddress(deviceAddress)
        .timeout(const Duration(seconds: 10));
  }

  Future<void> disconnect() async {
    _connection?.dispose();
    _connection = null;
  }

  // ── Print an order receipt ───────────────────────────────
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
      final bytes = await ReceiptBuilder.buildReceipt(
        order,
        customerName: customerName,
        customerMobile: customerMobile,
        tenderedAmount: tenderedAmount,
        changeAmount: changeAmount,
        dueAmount: dueAmount,
      );
      return await _sendToDevice(deviceAddress, Uint8List.fromList(bytes));
    } catch (e) {
      return PrintResult.fail('Receipt build failed: $e');
    }
  }

  Future<PrintResult> _sendToDevice(String address, Uint8List data) async {
    if (kIsWeb) return const PrintResult.fail('Bluetooth not supported on web');

    BluetoothConnection? connection;
    try {
      connection = _connection;
      if (connection == null || connection.isConnected != true) {
        connection = await BluetoothConnection.toAddress(address)
            .timeout(const Duration(seconds: 10));
      }

      connection.output.add(data);
      await connection.output.allSent;
      return const PrintResult.ok();
    } on TimeoutException {
      return const PrintResult.fail('Printer not responding (timeout)');
    } catch (e) {
      return PrintResult.fail('BT error: $e');
    } finally {
      // Keep connection if it's our cached one; otherwise dispose the temp connection.
      if (!identical(connection, _connection)) {
        connection?.dispose();
      }
    }
  }

  // ── Scan for paired BT devices ──────────────────────────────
  Future<List<Map<String, String>>> getPairedDevices() async {
    if (kIsWeb) return [];
    final devices = await FlutterBluetoothSerial.instance.getBondedDevices();
    return devices
        .map((d) => {
              'name': d.name ?? 'Unknown',
              'address': d.address,
            })
        .toList();
  }
}
