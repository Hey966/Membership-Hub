import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'help_center.dart';
import 'wallet_data.dart';

typedef WalletScan = ({String format, String data});

const scanFormats = [
  BarcodeFormat.code128, BarcodeFormat.code39, BarcodeFormat.ean13,
  BarcodeFormat.ean8, BarcodeFormat.qrCode, BarcodeFormat.upcA,
];

Set<WalletScan> supportedWalletScans(Iterable<Barcode> barcodes) {
  final scans = <WalletScan>{};
  for (final barcode in barcodes) {
    final raw = barcode.rawValue;
    if (raw == null) continue;
    final format = switch (barcode.format) {
      BarcodeFormat.code128 => 'Code128',
      BarcodeFormat.code39 => 'Code39',
      BarcodeFormat.ean13 || BarcodeFormat.upcA => 'EAN13',
      BarcodeFormat.ean8 => 'EAN8',
      BarcodeFormat.qrCode => 'QR Code',
      _ => null,
    };
    final data = barcode.format == BarcodeFormat.upcA && raw.length == 12 ? '0$raw' : raw;
    if (format != null && validWalletBarcode(format, data)) {
      scans.add((format: format, data: data));
    }
  }
  return scans;
}

const _maxImageBytes = 12 * 1024 * 1024;
const _maxImagePixels = 20000000;

Future<Set<WalletScan>?> scanWalletImage() async {
  final source = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
  );
  if (source == null) return null;

  final directory = await Directory.systemTemp.createTemp('membership-scan-');
  final controller = MobileScannerController(autoStart: false);
  try {
    final image = File('${directory.path}/scan-image');
    final writer = await image.open(mode: FileMode.write);
    try {
      var bytes = 0;
      await for (final chunk in source.readAsByteStream()) {
        bytes += chunk.length;
        if (bytes > _maxImageBytes) throw const FormatException('image size');
        await writer.writeFrom(chunk);
      }
    } finally {
      await writer.close();
    }
    final buffer = await ui.ImmutableBuffer.fromFilePath(image.path);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (descriptor.width * descriptor.height > _maxImagePixels) {
          throw const FormatException('image size');
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
    final capture = await controller.analyzeImage(image.path, formats: scanFormats);
    return supportedWalletScans(capture?.barcodes ?? const []);
  } finally {
    try {
      await controller.dispose();
    } finally {
      await directory.delete(recursive: true);
    }
  }
}

class WalletCameraPage extends StatefulWidget {
  const WalletCameraPage({super.key});

  @override
  State<WalletCameraPage> createState() => _WalletCameraPageState();
}

class _WalletCameraPageState extends State<WalletCameraPage> {
  bool _returning = false;

  void _detect(BarcodeCapture capture) {
    if (!mounted || _returning || ModalRoute.of(context)?.isCurrent != true ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final scans = supportedWalletScans(capture.barcodes);
    if (scans.length == 1) {
      _returning = true;
      Navigator.pop(context, scans.single);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(bi('掃描會員條碼', 'Scan a membership barcode'))),
    body: SafeArea(child: Column(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text(bi('將單一靜態會員條碼對準鏡頭。辨識後會回到編輯畫面。',
          'Point the camera at one static membership barcode. The result opens in the card editor.')),
      ),
      Expanded(child: MobileScanner(
        onDetect: _detect,
        errorBuilder: (context, error) => Center(child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(bi('無法開啟相機。請確認相機權限，或改用圖片辨識或手動輸入。',
            'Camera unavailable. Check camera permissions, scan an image, or enter the code manually.')),
        )),
      )),
    ])),
  );
}
