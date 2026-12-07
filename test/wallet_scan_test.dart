import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:membership_hub/wallet_scan.dart';

void main() {
  test('scan normalizes UPC-A and deduplicates equivalent EAN-13 results', () {
    final scans = supportedWalletScans(const [
      Barcode(format: BarcodeFormat.upcA, rawValue: '036000291452'),
      Barcode(format: BarcodeFormat.ean13, rawValue: '0036000291452'),
      Barcode(format: BarcodeFormat.ean8, rawValue: '96385074'),
      Barcode(format: BarcodeFormat.code128, rawValue: '001234'),
    ]);
    expect(scans, {
      (format: 'EAN13', data: '0036000291452'),
      (format: 'EAN8', data: '96385074'),
      (format: 'Code128', data: '001234'),
    });
  });

  test('scan rejects non-wallet formats and invalid payloads', () {
    expect(supportedWalletScans(const [
      Barcode(format: BarcodeFormat.pdf417, rawValue: 'AB123'),
      Barcode(format: BarcodeFormat.ean13, rawValue: '4006381333932'),
      Barcode(format: BarcodeFormat.qrCode, rawValue: 'line\nbreak'),
      Barcode(format: BarcodeFormat.qrCode),
    ]), isEmpty);
    expect(supportedWalletScans(const [
      Barcode(format: BarcodeFormat.qrCode, rawValue: '0001'),
      Barcode(format: BarcodeFormat.qrCode, rawValue: '0002'),
    ]), hasLength(2));
  });

  test('duplicate warning excludes the card being edited', () {
    const original = WalletCard(id: 'first', name: 'A', format: 'Code128', data: '0123');
    const copy = WalletCard(id: 'second', name: 'B', format: 'Code128', data: '0123');
    const differentFormat = WalletCard(id: 'third', name: 'C', format: 'QR Code', data: '0123');
    expect(hasDuplicateWalletCode([original], original), isFalse);
    expect(hasDuplicateWalletCode([original], copy), isTrue);
    expect(hasDuplicateWalletCode([original], differentFormat), isFalse);
  });
}
