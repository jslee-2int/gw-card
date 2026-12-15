import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image_picker/image_picker.dart';

/// 서버 비교 결과(2026-12-15): 긴 변 1568px · JPEG 85가 정확도와 용량(평균 ~130KB)의 균형점.
const receiptMaxSide = 1568;
const receiptJpegQuality = 85;

class CapturedReceipt {
  final Uint8List jpeg;
  CapturedReceipt(this.jpeg);
}

class ReceiptCapture {
  final ImagePicker _picker = ImagePicker();

  /// 문서 스캐너(테두리 자동 인식·원근 보정)로 촬영. 스캐너를 쓸 수 없는 기기면 일반 카메라로 대체.
  /// 사용자가 취소하면 null.
  Future<CapturedReceipt?> scan() async {
    if (!kIsWeb && Platform.isAndroid) {
      final scanner = DocumentScanner(
        options: DocumentScannerOptions(
          documentFormats: const {DocumentFormat.jpeg},
          mode: ScannerMode.full,
          pageLimit: 1,
          isGalleryImport: false,
        ),
      );
      try {
        final result = await scanner.scanDocument();
        final images = result.images ?? const <String>[];
        if (images.isEmpty) return null;
        return await _prepare(await File(images.first).readAsBytes());
      } on PlatformException catch (e) {
        // 사용자가 스캐너를 닫으면 취소로 처리
        if ((e.message ?? '').toLowerCase().contains('cancel')) return null;
        debugPrint('Document scanner unavailable, falling back to camera: $e');
      } finally {
        scanner.close();
      }
    }
    return _pick(ImageSource.camera);
  }

  /// 갤러리에서 영수증 사진 선택.
  Future<CapturedReceipt?> pickFromGallery() => _pick(ImageSource.gallery);

  Future<CapturedReceipt?> _pick(ImageSource source) async {
    final file = await _picker.pickImage(
      source: source,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    return _prepare(await file.readAsBytes());
  }

  /// 긴 변을 receiptMaxSide로 줄이고 JPEG로 다시 압축 (EXIF 회전 반영, 위치 등 메타데이터 제거).
  Future<CapturedReceipt> _prepare(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final w = descriptor.width, h = descriptor.height;
    descriptor.dispose();
    buffer.dispose();

    final longSide = w > h ? w : h;
    final shortSide = w > h ? h : w;
    final scale = longSide > receiptMaxSide ? receiptMaxSide / longSide : 1.0;
    // EXIF 회전 전/후 가로·세로가 바뀌어도 같은 배율이 되도록 짧은 변 기준 값을 양쪽에 준다
    final target = (shortSide * scale).round();
    final out = await FlutterImageCompress.compressWithList(
      bytes,
      minWidth: target,
      minHeight: target,
      quality: receiptJpegQuality,
      format: CompressFormat.jpeg,
      keepExif: false,
      autoCorrectionAngle: true,
    );
    return CapturedReceipt(out);
  }
}
