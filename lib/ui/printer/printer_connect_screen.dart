// lib/ui/printer/printer_connect_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:decimal/decimal.dart';
import '../../core/constants.dart';
import '../../device/printer/printer_service.dart';
import '../../device/printer/usb_printer_channel.dart';
import '../../domain/entities/entities.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';

class PrinterConnectScreen extends ConsumerStatefulWidget {
  const PrinterConnectScreen({super.key});

  @override
  ConsumerState<PrinterConnectScreen> createState() => _PrinterConnectScreenState();
}

class _PrinterConnectScreenState extends ConsumerState<PrinterConnectScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final printer = ref.watch(printerProvider);
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Printer Connection', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelColor: AppColors.primary,
          unselectedLabelColor: const Color(0xFF64748B),
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.bluetooth_rounded, size: 18), text: 'Bluetooth'),
            Tab(icon: Icon(Icons.usb_rounded, size: 18), text: 'USB'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (printer.isConnected) _ConnectedBanner(printer: printer),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: const [_BluetoothTab(), _UsbTab()],
            ),
          ),
          _HowToHint(),
        ],
      ),
    );
  }
}

// ── Connected Banner ─────────────────────────────────────────

class _ConnectedBanner extends ConsumerWidget {
  final PrinterState printer;
  const _ConnectedBanner({required this.printer});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUsb = printer.isUsb;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.success.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.success.withOpacity(0.35)),
      ),
      child: Row(children: [
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(color: AppColors.success.withOpacity(0.15), shape: BoxShape.circle),
          child: const Icon(Icons.print_rounded, color: AppColors.success, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(printer.deviceName ?? 'Printer',
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
          Row(children: [
            Icon(isUsb ? Icons.usb_rounded : Icons.bluetooth_rounded, size: 11, color: AppColors.success),
            const SizedBox(width: 4),
            Text('${isUsb ? 'USB' : 'Bluetooth'} • Connected',
                style: const TextStyle(color: AppColors.success, fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
        ])),
        GestureDetector(
          onTap: () async {
            if (printer.isUsb) await UsbPrinterService.instance.disconnect();
            else await BluetoothPrinterService.instance.disconnect();
            ref.read(printerProvider.notifier).setDisconnected();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.danger.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.danger.withOpacity(0.3)),
            ),
            child: const Text('Disconnect',
                style: TextStyle(color: AppColors.danger, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  BLUETOOTH TAB
// ══════════════════════════════════════════════════════════════

class _BluetoothTab extends ConsumerStatefulWidget {
  const _BluetoothTab();
  @override
  ConsumerState<_BluetoothTab> createState() => _BluetoothTabState();
}

class _BluetoothTabState extends ConsumerState<_BluetoothTab> {
  List<BluetoothDevice> _devices = [];
  bool _loading = false;
  bool _actionLoading = false;
  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() { super.initState(); unawaited(_load()); }

  Future<bool> _perms() async {
    final c = await Permission.bluetoothConnect.request();
    final s = await Permission.bluetoothScan.request();
    if (!c.isGranted || !s.isGranted) {
      _setStatus('Bluetooth permission denied.', error: true);
      return false;
    }
    return true;
  }

  Future<void> _load() async {
    setState(() { _loading = true; _statusMsg = null; });
    try {
      if (!await _perms()) return;
      final b = await FlutterBluetoothSerial.instance.getBondedDevices();
      b.sort((a, b) => (a.name ?? '').compareTo(b.name ?? ''));
      setState(() => _devices = b);
    } catch (e) { _setStatus('Failed: $e', error: true); }
    finally { setState(() => _loading = false); }
  }

  Future<void> _connect(BluetoothDevice device) async {
    setState(() { _actionLoading = true; _statusMsg = null; });
    try {
      if (!await _perms()) return;
      ref.read(printerProvider.notifier).setConnecting();
      await BluetoothPrinterService.instance.connect(device.address);
      ref.read(printerProvider.notifier).setConnected(device.name ?? 'BT Printer', device.address);
      _setStatus('Connected to ${device.name}', error: false);
    } catch (e) {
      ref.read(printerProvider.notifier).setError('$e');
      _setStatus('Failed: $e', error: true);
    } finally { setState(() => _actionLoading = false); }
  }

  Future<void> _testPrint() async {
    final p = ref.read(printerProvider);
    if (!p.isConnected || p.isUsb || p.deviceAddress == null) {
      _setStatus('Connect a BT printer first.', error: true); return;
    }
    setState(() => _actionLoading = true);
    try {
      ref.read(printerProvider.notifier).setPrinting();
      final result = await BluetoothPrinterService.instance.printOrder(_dummyOrder(), p.deviceAddress!);
      _setStatus(result.success ? '✓ Test print sent!' : 'Failed: ${result.error}', error: !result.success);
      ref.read(printerProvider.notifier).setIdle();
    } catch (e) { _setStatus('Error: $e', error: true); }
    finally { setState(() => _actionLoading = false); }
  }

  void _setStatus(String m, {required bool error}) =>
      setState(() { _statusMsg = m; _statusIsError = error; });

  @override
  Widget build(BuildContext context) {
    final printer = ref.watch(printerProvider);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          _Chip(icon: Icons.refresh_rounded, label: 'Refresh', onTap: _loading ? null : _load),
          const SizedBox(width: 8),
          _Chip(icon: Icons.settings_bluetooth_rounded, label: 'BT Settings',
              onTap: () => FlutterBluetoothSerial.instance.openSettings()),
          if (printer.isConnected && printer.isBluetooth) ...[
            const SizedBox(width: 8),
            _Chip(icon: Icons.print_rounded, label: 'Test Print',
                color: AppColors.primary, onTap: _actionLoading ? null : _testPrint),
          ],
        ]),
      ),
      if (_statusMsg != null) _StatusBanner(message: _statusMsg!, isError: _statusIsError),
      _SectionLabel(
        label: 'PAIRED DEVICES',
        trailing: GestureDetector(
          onTap: () => FlutterBluetoothSerial.instance.openSettings(),
          child: const Text('Pair new →',
              style: TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600)),
        ),
      ),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : _devices.isEmpty
                ? _Empty(icon: Icons.bluetooth_disabled_rounded,
                    message: 'No paired printers.\nPair in phone BT settings first.',
                    btnLabel: 'Open BT Settings',
                    onTap: () => FlutterBluetoothSerial.instance.openSettings())
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: _devices.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final d = _devices[i];
                      final active = printer.isBluetooth && printer.isConnected &&
                          printer.deviceAddress == d.address;
                      return _DeviceTile(
                        name: d.name ?? 'Unknown', subtitle: d.address,
                        icon: Icons.bluetooth_rounded,
                        isConnected: active, isLoading: _actionLoading,
                        onConnect: () => _connect(d),
                      );
                    },
                  ),
      ),
    ]);
  }
}

// ══════════════════════════════════════════════════════════════
//  USB TAB
// ══════════════════════════════════════════════════════════════

class _UsbTab extends ConsumerStatefulWidget {
  const _UsbTab();
  @override
  ConsumerState<_UsbTab> createState() => _UsbTabState();
}

class _UsbTabState extends ConsumerState<_UsbTab> {
  List<UsbDeviceInfo> _devices = [];
  bool _loading = false;
  bool _actionLoading = false;
  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() { super.initState(); unawaited(_load()); }

  Future<void> _load() async {
    setState(() { _loading = true; _statusMsg = null; });
    try {
      final devs = await UsbPrinterService.instance.getDevices();
      setState(() => _devices = devs);
    } catch (e) { _setStatus('Failed: $e', error: true); }
    finally { setState(() => _loading = false); }
  }

  Future<void> _connect(UsbDeviceInfo device) async {
    setState(() { _actionLoading = true; _statusMsg = null; });
    try {
      ref.read(printerProvider.notifier).setConnecting();
      await UsbPrinterService.instance.connect(device);
      final name = device.productName.isNotEmpty ? device.productName : device.manufacturerName;
      ref.read(printerProvider.notifier).setConnectedUsb(name);
      _setStatus('Connected to $name', error: false);
    } catch (e) {
      ref.read(printerProvider.notifier).setError('$e');
      _setStatus('USB connect failed: $e', error: true);
    } finally { setState(() => _actionLoading = false); }
  }

  Future<void> _testPrint() async {
    final p = ref.read(printerProvider);
    if (!p.isConnected || !p.isUsb) {
      _setStatus('Connect a USB printer first.', error: true); return;
    }
    setState(() => _actionLoading = true);
    try {
      ref.read(printerProvider.notifier).setPrinting();
      final result = await UsbPrinterService.instance.printOrder(_dummyOrder());
      _setStatus(result.success ? '✓ Test print sent!' : 'Failed: ${result.error}', error: !result.success);
      ref.read(printerProvider.notifier).setIdle();
    } catch (e) { _setStatus('Error: $e', error: true); }
    finally { setState(() => _actionLoading = false); }
  }

  void _setStatus(String m, {required bool error}) =>
      setState(() { _statusMsg = m; _statusIsError = error; });

  @override
  Widget build(BuildContext context) {
    final printer = ref.watch(printerProvider);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          _Chip(icon: Icons.refresh_rounded, label: 'Refresh', onTap: _loading ? null : _load),
          if (printer.isConnected && printer.isUsb) ...[
            const SizedBox(width: 8),
            _Chip(icon: Icons.print_rounded, label: 'Test Print',
                color: AppColors.primary, onTap: _actionLoading ? null : _testPrint),
          ],
        ]),
      ),
      if (_statusMsg != null) _StatusBanner(message: _statusMsg!, isError: _statusIsError),
      const _SectionLabel(label: 'USB DEVICES'),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : _devices.isEmpty
                ? _Empty(icon: Icons.usb_off_rounded,
                    message: 'No USB devices found.\nPlug printer via OTG cable,\nthen tap Refresh.',
                    btnLabel: 'Refresh', onTap: _load)
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: _devices.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final d = _devices[i];
                      final name = d.productName.isNotEmpty ? d.productName : d.manufacturerName;
                      final sub  = 'VID:${d.vendorId}  PID:${d.productId}';
                      final active = printer.isUsb && printer.isConnected &&
                          UsbPrinterService.instance.connectedDevice?.deviceId == d.deviceId;
                      return _DeviceTile(
                        name: name, subtitle: sub,
                        icon: Icons.usb_rounded,
                        isConnected: active, isLoading: _actionLoading,
                        onConnect: () => _connect(d),
                      );
                    },
                  ),
      ),
    ]);
  }
}

// ── Shared small widgets ──────────────────────────────────────

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;
  const _Chip({required this.icon, required this.label, this.onTap,
      this.color = const Color(0xFF475569)});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: onTap == null ? color.withOpacity(0.4) : color),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(
            color: onTap == null ? color.withOpacity(0.4) : color,
            fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    ),
  );
}

class _SectionLabel extends StatelessWidget {
  final String label;
  final Widget? trailing;
  const _SectionLabel({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: Row(children: [
      Text(label, style: const TextStyle(color: Color(0xFF64748B),
          fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
      const Spacer(),
      if (trailing != null) trailing!,
    ]),
  );
}

class _DeviceTile extends StatelessWidget {
  final String name, subtitle;
  final IconData icon;
  final bool isConnected, isLoading;
  final VoidCallback onConnect;

  const _DeviceTile({required this.name, required this.subtitle, required this.icon,
      required this.isConnected, required this.isLoading, required this.onConnect});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: isConnected ? AppColors.success.withOpacity(0.08) : const Color(0xFF1E293B),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: isConnected ? AppColors.success.withOpacity(0.35) : const Color(0xFF334155),
        width: isConnected ? 1.5 : 1.0,
      ),
    ),
    child: Row(children: [
      Container(
        width: 40, height: 40,
        decoration: BoxDecoration(
          color: isConnected ? AppColors.success.withOpacity(0.15) : const Color(0xFF334155),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: isConnected ? AppColors.success : const Color(0xFF64748B)),
      ),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, style: TextStyle(
            color: isConnected ? Colors.white : const Color(0xFFCBD5E1),
            fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(subtitle, style: const TextStyle(
            color: Color(0xFF64748B), fontSize: 10, fontFamily: 'Courier'),
            maxLines: 1, overflow: TextOverflow.ellipsis),
      ])),
      if (isConnected)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.success.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.success.withOpacity(0.4)),
          ),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.check_circle_rounded, size: 12, color: AppColors.success),
            SizedBox(width: 4),
            Text('Connected', style: TextStyle(
                color: AppColors.success, fontSize: 11, fontWeight: FontWeight.w700)),
          ]),
        )
      else
        GestureDetector(
          onTap: isLoading ? null : onConnect,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isLoading ? AppColors.primary.withOpacity(0.4) : AppColors.primary,
              borderRadius: BorderRadius.circular(8),
              boxShadow: isLoading ? [] : [
                BoxShadow(color: AppColors.primary.withOpacity(0.35), blurRadius: 8, offset: const Offset(0, 3)),
              ],
            ),
            child: isLoading
                ? const SizedBox(width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Connect', style: TextStyle(
                    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ),
    ]),
  );
}

class _StatusBanner extends StatelessWidget {
  final String message;
  final bool isError;
  const _StatusBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.danger : AppColors.success;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(children: [
        Icon(isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: color, size: 16),
        const SizedBox(width: 8),
        Expanded(child: Text(message,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String message, btnLabel;
  final VoidCallback onTap;
  const _Empty({required this.icon, required this.message,
      required this.btnLabel, required this.onTap});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: 72, height: 72,
          decoration: BoxDecoration(color: const Color(0xFF1E293B), shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF334155))),
          child: Icon(icon, size: 34, color: const Color(0xFF475569)),
        ),
        const SizedBox(height: 16),
        Text(message, textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13, height: 1.6)),
        const SizedBox(height: 20),
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.primary, borderRadius: BorderRadius.circular(10),
              boxShadow: [BoxShadow(color: AppColors.primary.withOpacity(0.35),
                  blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Text(btnLabel, style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ),
      ]),
    ),
  );
}

class _HowToHint extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFF334155)),
    ),
    child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFF64748B)),
      SizedBox(width: 8),
      Expanded(child: Text(
        'Bluetooth: pair printer in phone settings first, then connect here.\n'
        'USB: plug printer into tablet via OTG cable, tap Refresh, then Connect.',
        style: TextStyle(color: Color(0xFF64748B), fontSize: 11, height: 1.5),
      )),
    ]),
  );
}

// ── Dummy order for test prints ──────────────────────────────

OrderEntity _dummyOrder() => OrderEntity(
  id: 0, customerId: null,
  items: [OrderItemEntity(orderId: 0, productId: 1, productName: 'Test Product',
      qty: Decimal.one, unitPrice: Decimal.parse('10'), lineTotal: Decimal.parse('10'))],
  subtotal: Decimal.parse('10'), taxAmount: Decimal.zero,
  discountTotal: Decimal.zero, grandTotal: Decimal.parse('10'),
  paymentMode: 'TEST', createdAt: DateTime.now(),
);