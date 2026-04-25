import 'dart:typed_data';
import 'package:usb_serial/usb_serial.dart';

class PrintResult {
  final bool success;
  final String? error;

  PrintResult({required this.success, this.error});
}

class UsbPrinterService {
  static final UsbPrinterService instance = UsbPrinterService._();
  UsbPrinterService._();

  UsbDevice? connectedDevice;

  Future<List<UsbDevice>> getDevices() async {
    return await UsbSerial.listDevices();
  }

  Future<bool> connect(UsbDevice device) async {
    connectedDevice = device;
    return true;
  }

  Future<bool> disconnect() async {
    connectedDevice = null;
    return true;
  }

  Future<PrintResult> printOrder(dynamic order) async {
    try {
      // TODO: replace with ESC/POS logic later
      final data = Uint8List.fromList([27, 64]); // ESC @ init printer

      return PrintResult(success: true);
    } catch (e) {
      return PrintResult(success: false, error: e.toString());
    }
  }
}