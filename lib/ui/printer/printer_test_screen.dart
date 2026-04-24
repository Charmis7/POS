import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:decimal/decimal.dart';

import '../../device/printer/printer_service.dart';
import '../../domain/entities/entities.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';

class PrinterTestScreen extends ConsumerStatefulWidget {
  const PrinterTestScreen({super.key});

  @override
  ConsumerState<PrinterTestScreen> createState() => _PrinterTestScreenState();
}

class _PrinterTestScreenState extends ConsumerState<PrinterTestScreen> {
  bool _loading = false;
  String? _status;
  List<BluetoothDevice> _devices = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_refreshBonded());
  }

  Future<bool> _ensureBtPermissions() async {
    // Android 12+ requires BLUETOOTH_CONNECT/SCAN runtime permissions.
    final connect = await Permission.bluetoothConnect.request();
    final scan = await Permission.bluetoothScan.request();
    return connect.isGranted && scan.isGranted;
  }

  Future<void> _refreshBonded() async {
    setState(() {
      _loading = true;
      _status = null;
    });

    try {
      final ok = await _ensureBtPermissions();
      if (!ok) {
        setState(() {
          _status = 'Bluetooth permission denied. Allow it in Settings and try again.';
          _devices = const [];
        });
        return;
      }

      final bonded = await FlutterBluetoothSerial.instance.getBondedDevices();
      bonded.sort((a, b) => (a.name ?? '').compareTo(b.name ?? ''));
      setState(() => _devices = bonded);
    } catch (e) {
      setState(() {
        _status = 'Failed to load paired devices: $e';
        _devices = const [];
      });
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _connect(BluetoothDevice device) async {
    setState(() {
      _loading = true;
      _status = null;
    });
    try {
      final ok = await _ensureBtPermissions();
      if (!ok) {
        setState(() => _status = 'Bluetooth permission denied.');
        return;
      }

      ref.read(printerProvider.notifier).setConnecting();
      await BluetoothPrinterService.instance.connect(device.address);
      ref.read(printerProvider.notifier).setConnected(device.name ?? 'Printer', device.address);
      setState(() => _status = 'Connected to ${device.name ?? 'Printer'}');
    } catch (e) {
      ref.read(printerProvider.notifier).setError('Connect failed: $e');
      setState(() => _status = 'Connect failed: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _testPrint() async {
    final printer = ref.read(printerProvider);
    if (!printer.isConnected || printer.deviceAddress == null) {
      setState(() => _status = 'Not connected. Select a printer first.');
      return;
    }

    setState(() {
      _loading = true;
      _status = null;
    });

    try {
      ref.read(printerProvider.notifier).setPrinting();
      final dummy = OrderEntity(
        id: 999,
        customerId: null,
        items: [
          OrderItemEntity(
            orderId: 999,
            productId: 1,
            productName: 'Test Item',
            qty: Decimal.parse('1'),
            unitPrice: Decimal.parse('10'),
            lineTotal: Decimal.parse('10'),
          ),
        ],
        subtotal: Decimal.parse('10'),
        taxAmount: Decimal.zero,
        discountTotal: Decimal.zero,
        grandTotal: Decimal.parse('10'),
        paymentMode: 'TEST',
        createdAt: DateTime.now(),
      );

      final result = await BluetoothPrinterService.instance.printOrder(
        dummy,
        printer.deviceAddress!,
        tenderedAmount: Decimal.parse('10'),
        changeAmount: Decimal.zero,
        dueAmount: Decimal.zero,
      );
      if (!mounted) return;
      setState(() => _status = result.success ? 'Printed OK' : (result.error ?? 'Print failed'));
      ref.read(printerProvider.notifier).setIdle();
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Print failed: $e');
      ref.read(printerProvider.notifier).setError('Print failed');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final printer = ref.watch(printerProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        title: const Text('Printer Test'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _refreshBonded,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh paired devices',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Icon(
                    printer.isConnected ? Icons.bluetooth_connected : Icons.bluetooth,
                    color: printer.isConnected ? AppColors.success : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      printer.isConnected
                          ? 'Connected: ${printer.deviceName ?? 'Printer'}'
                          : 'Not connected',
                      style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: _loading ? null : _testPrint,
                    icon: const Icon(Icons.print_rounded, size: 18),
                    label: const Text('Test Print'),
                  ),
                ],
              ),
            ),
            if (_status != null) ...[
              const SizedBox(height: 10),
              Text(_status!, style: const TextStyle(color: AppColors.textSecondary)),
            ],
            const SizedBox(height: 12),
            const Text('Paired printers', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _devices.isEmpty
                      ? const Center(
                          child: Text(
                            'No paired devices.\nPair your printer in Bluetooth settings first.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _devices.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
                          itemBuilder: (_, i) {
                            final d = _devices[i];
                            final isSelected = printer.deviceAddress == d.address && printer.isConnected;
                            return ListTile(
                              leading: Icon(Icons.print_rounded, color: isSelected ? AppColors.success : AppColors.textSecondary),
                              title: Text(d.name ?? 'Unknown', style: const TextStyle(color: AppColors.textPrimary)),
                              subtitle: Text(d.address, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                              trailing: FilledButton(
                                onPressed: _loading ? null : () => _connect(d),
                                child: const Text('Connect'),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

