// lib/ui/printer/printer_connect_screen.dart
// ─────────────────────────────────────────────────────────────
// Full Bluetooth printer connection screen.
// Shows paired devices, lets user connect, disconnect,
// test print, and prints the last order receipt.
// ─────────────────────────────────────────────────────────────

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:decimal/decimal.dart';

import '../../core/constants.dart';
import '../../device/printer/printer_service.dart';
import '../../domain/entities/entities.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';

class PrinterConnectScreen extends ConsumerStatefulWidget {
  const PrinterConnectScreen({super.key});

  @override
  ConsumerState<PrinterConnectScreen> createState() =>
      _PrinterConnectScreenState();
}

class _PrinterConnectScreenState extends ConsumerState<PrinterConnectScreen> {
  List<BluetoothDevice> _pairedDevices = [];
  bool _loadingDevices = false;
  bool _actionLoading  = false;
  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPairedDevices());
  }

  // ── Permissions ───────────────────────────────────────────

  Future<bool> _ensurePermissions() async {
    final connect = await Permission.bluetoothConnect.request();
    final scan    = await Permission.bluetoothScan.request();
    if (!connect.isGranted || !scan.isGranted) {
      _setStatus('Bluetooth permission denied. Enable it in Settings.', isError: true);
      return false;
    }
    return true;
  }

  // ── Load paired devices ───────────────────────────────────

  Future<void> _loadPairedDevices() async {
    setState(() { _loadingDevices = true; _statusMsg = null; });
    try {
      final ok = await _ensurePermissions();
      if (!ok) { setState(() => _loadingDevices = false); return; }

      final bonded = await FlutterBluetoothSerial.instance.getBondedDevices();
      bonded.sort((a, b) => (a.name ?? '').compareTo(b.name ?? ''));
      setState(() => _pairedDevices = bonded);
    } catch (e) {
      _setStatus('Failed to load devices: $e', isError: true);
    } finally {
      setState(() => _loadingDevices = false);
    }
  }

  // ── Connect ───────────────────────────────────────────────

  Future<void> _connect(BluetoothDevice device) async {
    setState(() { _actionLoading = true; _statusMsg = null; });
    try {
      final ok = await _ensurePermissions();
      if (!ok) return;

      ref.read(printerProvider.notifier).setConnecting();
      await BluetoothPrinterService.instance.connect(device.address);
      ref.read(printerProvider.notifier)
          .setConnected(device.name ?? 'Printer', device.address);
      _setStatus('Connected to ${device.name ?? 'Printer'}', isError: false);
    } catch (e) {
      ref.read(printerProvider.notifier).setError('Connect failed: $e');
      _setStatus('Connection failed: $e', isError: true);
    } finally {
      setState(() => _actionLoading = false);
    }
  }

  // ── Disconnect ────────────────────────────────────────────

  Future<void> _disconnect() async {
    setState(() { _actionLoading = true; });
    try {
      await BluetoothPrinterService.instance.disconnect();
      ref.read(printerProvider.notifier).setDisconnected();
      _setStatus('Printer disconnected', isError: false);
    } catch (e) {
      _setStatus('Disconnect error: $e', isError: true);
    } finally {
      setState(() => _actionLoading = false);
    }
  }

  // ── Test print ────────────────────────────────────────────

  Future<void> _testPrint() async {
    final printer = ref.read(printerProvider);
    if (!printer.isConnected || printer.deviceAddress == null) {
      _setStatus('Select and connect a printer first.', isError: true);
      return;
    }

    setState(() { _actionLoading = true; _statusMsg = null; });
    try {
      ref.read(printerProvider.notifier).setPrinting();

      // Build a small dummy order for the test
      final dummy = OrderEntity(
        id: 0,
        customerId: null,
        items: [
          OrderItemEntity(
            orderId: 0,
            productId: 1,
            productName: 'Test Product',
            qty: Decimal.one,
            unitPrice: Decimal.parse('10'),
            lineTotal: Decimal.parse('10'),
          ),
        ],
        subtotal:      Decimal.parse('10'),
        taxAmount:     Decimal.zero,
        discountTotal: Decimal.zero,
        grandTotal:    Decimal.parse('10'),
        paymentMode:   'TEST',
        createdAt:     DateTime.now(),
      );

      final result = await BluetoothPrinterService.instance
          .printOrder(dummy, printer.deviceAddress!);

      _setStatus(
        result.success ? '✓ Test print sent successfully' : 'Print failed: ${result.error}',
        isError: !result.success,
      );
      ref.read(printerProvider.notifier).setIdle();
    } catch (e) {
      _setStatus('Print error: $e', isError: true);
      ref.read(printerProvider.notifier).setError('$e');
    } finally {
      setState(() => _actionLoading = false);
    }
  }

  // ── Helpers ───────────────────────────────────────────────

  void _setStatus(String msg, {required bool isError}) {
    setState(() { _statusMsg = msg; _statusIsError = isError; });
  }

  // ── Open phone BT settings ────────────────────────────────

  Future<void> _openBtSettings() async {
    await FlutterBluetoothSerial.instance.openSettings();
  }

  // ═══════════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final printer = ref.watch(printerProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Bluetooth Printer',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        actions: [
          // Open phone BT settings
          IconButton(
            onPressed: _openBtSettings,
            icon: const Icon(Icons.settings_bluetooth_rounded, size: 20),
            tooltip: 'Phone Bluetooth settings',
          ),
          // Refresh paired list
          IconButton(
            onPressed: _loadingDevices ? null : _loadPairedDevices,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            tooltip: 'Refresh paired devices',
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Current connection card ──────────────────────
          _ConnectionCard(
            printer:        printer,
            actionLoading:  _actionLoading,
            onDisconnect:   _disconnect,
            onTestPrint:    _testPrint,
          ),

          // ── Status message ───────────────────────────────
          if (_statusMsg != null)
            _StatusBanner(message: _statusMsg!, isError: _statusIsError),

          // ── Section header ───────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                const Text(
                  'PAIRED DEVICES',
                  style: TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: _openBtSettings,
                  child: const Text(
                    'Pair new device →',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Paired device list ───────────────────────────
          Expanded(
            child: _loadingDevices
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
                : _pairedDevices.isEmpty
                    ? _EmptyDevices(onOpenSettings: _openBtSettings)
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        itemCount: _pairedDevices.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final device    = _pairedDevices[i];
                          final isActive  = printer.deviceAddress == device.address
                                         && printer.isConnected;
                          return _DeviceTile(
                            device:        device,
                            isConnected:   isActive,
                            isLoading:     _actionLoading,
                            onConnect:     () => _connect(device),
                            onDisconnect:  _disconnect,
                          );
                        },
                      ),
          ),

          // ── How-to hint ──────────────────────────────────
          const _HowToHint(),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  CONNECTION CARD  (shows current printer status prominently)
// ─────────────────────────────────────────────────────────────

class _ConnectionCard extends StatelessWidget {
  final PrinterState printer;
  final bool actionLoading;
  final VoidCallback onDisconnect;
  final VoidCallback onTestPrint;

  const _ConnectionCard({
    required this.printer,
    required this.actionLoading,
    required this.onDisconnect,
    required this.onTestPrint,
  });

  @override
  Widget build(BuildContext context) {
    final connected = printer.isConnected;
    final color     = connected ? AppColors.success : const Color(0xFF64748B);
    final icon      = connected ? Icons.print_rounded : Icons.print_outlined;
    final label     = connected
        ? printer.deviceName ?? 'Printer'
        : printer.status == PrinterStatus.connecting
            ? 'Connecting…'
            : 'No printer connected';
    final sublabel  = connected
        ? printer.deviceAddress ?? ''
        : 'Select a device below to connect';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: connected ? AppColors.success.withOpacity(0.4) : const Color(0xFF334155),
          width: connected ? 1.5 : 1.0,
        ),
        boxShadow: connected
            ? [BoxShadow(color: AppColors.success.withOpacity(0.12), blurRadius: 12)]
            : [],
      ),
      child: Row(
        children: [
          // Status icon
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: printer.status == PrinterStatus.connecting
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: CircularProgressIndicator(color: color, strokeWidth: 2),
                  )
                : Icon(icon, color: color, size: 26),
          ),
          const SizedBox(width: 14),

          // Labels
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: connected ? Colors.white : const Color(0xFF94A3B8),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sublabel,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),

          // Action buttons (only when connected)
          if (connected) ...[
            // Test print
            GestureDetector(
              onTap: actionLoading ? null : onTestPrint,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.primary.withOpacity(0.3)),
                ),
                child: const Text(
                  'Test',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Disconnect
            GestureDetector(
              onTap: actionLoading ? null : onDisconnect,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.danger.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.danger.withOpacity(0.3)),
                ),
                child: const Text(
                  'Disconnect',
                  style: TextStyle(
                    color: AppColors.danger,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  DEVICE TILE
// ─────────────────────────────────────────────────────────────

class _DeviceTile extends StatelessWidget {
  final BluetoothDevice device;
  final bool isConnected;
  final bool isLoading;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  const _DeviceTile({
    required this.device,
    required this.isConnected,
    required this.isLoading,
    required this.onConnect,
    required this.onDisconnect,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isConnected
            ? AppColors.success.withOpacity(0.08)
            : const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isConnected
              ? AppColors.success.withOpacity(0.35)
              : const Color(0xFF334155),
          width: isConnected ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          // Printer icon
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isConnected
                  ? AppColors.success.withOpacity(0.15)
                  : const Color(0xFF334155),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.print_rounded,
              size: 20,
              color: isConnected ? AppColors.success : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(width: 12),

          // Device info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.name ?? 'Unknown Device',
                  style: TextStyle(
                    color: isConnected ? Colors.white : const Color(0xFFCBD5E1),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  device.address,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11,
                    fontFamily: 'Courier',
                  ),
                ),
              ],
            ),
          ),

          // Connected badge or Connect button
          if (isConnected)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.success.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.success.withOpacity(0.4)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_rounded, size: 12, color: AppColors.success),
                  SizedBox(width: 4),
                  Text(
                    'Connected',
                    style: TextStyle(
                      color: AppColors.success,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            )
          else
            GestureDetector(
              onTap: isLoading ? null : onConnect,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isLoading
                      ? AppColors.primary.withOpacity(0.4)
                      : AppColors.primary,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: isLoading
                      ? []
                      : [
                          BoxShadow(
                            color: AppColors.primary.withOpacity(0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                ),
                child: isLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Connect',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  STATUS BANNER
// ─────────────────────────────────────────────────────────────

class _StatusBanner extends StatelessWidget {
  final String message;
  final bool isError;

  const _StatusBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.danger : AppColors.success;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  EMPTY STATE
// ─────────────────────────────────────────────────────────────

class _EmptyDevices extends StatelessWidget {
  final VoidCallback onOpenSettings;
  const _EmptyDevices({required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: const Icon(
                Icons.bluetooth_searching_rounded,
                size: 34,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No paired printers found',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Go to your phone\'s Bluetooth settings,\npair your thermal printer, then come back.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF64748B), fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: onOpenSettings,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.settings_rounded, color: Colors.white, size: 16),
                    SizedBox(width: 8),
                    Text(
                      'Open Bluetooth Settings',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  HOW-TO HINT  (bottom)
// ─────────────────────────────────────────────────────────────

class _HowToHint extends StatelessWidget {
  const _HowToHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFF64748B)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Once connected, receipts print automatically after each sale. '
              'You can also tap "Preview Receipt" in the cart before paying.',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}