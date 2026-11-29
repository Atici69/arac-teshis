// Bluetooth dışındaki bağlantı yolları: Wi-Fi (TCP) ve USB kablo (yalnızca Android).
// Her ikisi de ELM327'ye seri port gibi bayt gönderip alır; ObdService bunları
// ortak [ObdLink] arayüzüyle kullanır.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:usb_serial/usb_serial.dart';

/// Adaptöre açılmış ham bayt bağlantısı.
class ObdLink {
  final String name;
  final Stream<List<int>> input;
  final Future<void> Function(List<int> data) write;
  final Future<void> Function() close;

  /// Bağlantı türüne göre ELM327 hızını ayarlamak gibi ek denemeler için (USB).
  final Future<bool> Function(Future<bool> Function() probe)? negotiate;

  ObdLink({required this.name, required this.input, required this.write, required this.close, this.negotiate});
}

// ------------------------------------------------------------------ Wi-Fi

/// Wi-Fi ELM327 adaptörlerinin çoğu bu adreste yayın yapar.
const defaultWifiHost = '192.168.0.10';
const defaultWifiPort = 35000;

Future<ObdLink> openWifiLink(String host, int port) async {
  final socket = await Socket.connect(host, port, timeout: const Duration(seconds: 6));
  socket.setOption(SocketOption.tcpNoDelay, true);
  final input = socket.asBroadcastStream();
  return ObdLink(
    name: 'Wi-Fi adaptör ($host)',
    input: input,
    write: (data) async {
      socket.add(data);
      await socket.flush();
    },
    close: () async => socket.destroy(),
  );
}

// ------------------------------------------------------------------ USB

/// Kablolu bağlantı yalnızca Android'de (USB OTG) mümkün. iPhone bu tür kablolara izin vermez.
bool get usbSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Telefona takılı USB seri cihazlar.
Future<List<UsbDevice>> listUsbDevices() async {
  if (!usbSupported) return const [];
  return UsbSerial.listDevices();
}

String usbDeviceName(UsbDevice d) {
  final parts = [d.manufacturerName, d.productName].whereType<String>().where((s) => s.trim().isNotEmpty);
  return parts.isEmpty ? 'USB cihaz (${d.vid?.toRadixString(16) ?? '?'}:${d.pid?.toRadixString(16) ?? '?'})' : parts.join(' ');
}

/// ELM327 USB kabloları çoğunlukla 38400 baud; bazıları 115200 veya 9600 kullanır.
const _bauds = [38400, 115200, 9600];

Future<ObdLink> openUsbLink(UsbDevice device) async {
  // create() Android'in USB izin penceresini açar.
  final port = await device.create();
  if (port == null) throw const UsbLinkException('USB cihazı açılamadı.');
  if (!await port.open()) throw const UsbLinkException('USB izni verilmedi ya da cihaz açılamadı.');
  await port.setDTR(true);
  await port.setRTS(true);
  await port.setPortParameters(_bauds.first, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE);
  final stream = port.inputStream;
  if (stream == null) {
    await port.close();
    throw const UsbLinkException('USB cihazından veri okunamıyor.');
  }
  return ObdLink(
    name: usbDeviceName(device),
    input: stream.asBroadcastStream(),
    write: (data) => port.write(Uint8List.fromList(data)),
    close: () async {
      await port.close();
    },
    negotiate: (probe) async {
      for (final baud in _bauds) {
        await port.setPortParameters(baud, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE);
        if (await probe()) return true;
      }
      return false;
    },
  );
}

class UsbLinkException implements Exception {
  final String message;
  const UsbLinkException(this.message);
  @override
  String toString() => message;
}
