import 'package:flutter/services.dart';

class PickedDocumentFile {
  final String name;
  final String mimeType;
  final Uint8List bytes;

  const PickedDocumentFile({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  bool get isPdf =>
      mimeType.toLowerCase().contains('pdf') ||
      name.trim().toLowerCase().endsWith('.pdf');
}

class RenderedPdfPreview {
  final Uint8List pngBytes;
  final int pageCount;

  const RenderedPdfPreview({
    required this.pngBytes,
    required this.pageCount,
  });
}

abstract class DocumentIoBackend {
  Future<PickedDocumentFile?> pickDocumentFile();
  Future<RenderedPdfPreview?> renderPdfFirstPage(Uint8List bytes);
  Future<String?> saveToDownloads({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  });
}

class MethodChannelDocumentIoBackend implements DocumentIoBackend {
  static const MethodChannel _channel = MethodChannel('borderpass/document_io');

  @override
  Future<PickedDocumentFile?> pickDocumentFile() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'pickDocumentFile',
      );
      if (res == null) return null;
      final rawBytes = res['bytes'];
      if (rawBytes is! Uint8List) return null;
      return PickedDocumentFile(
        name: res['name']?.toString() ?? 'certificate',
        mimeType: res['mimeType']?.toString() ?? '',
        bytes: rawBytes,
      );
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<RenderedPdfPreview?> renderPdfFirstPage(Uint8List bytes) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'renderPdfFirstPage',
        {'bytes': bytes},
      );
      if (res == null) return null;
      final png = res['pngBytes'];
      if (png is! Uint8List || png.isEmpty) return null;
      return RenderedPdfPreview(
        pngBytes: png,
        pageCount: (res['pageCount'] is int) ? res['pageCount'] as int : 1,
      );
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String?> saveToDownloads({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    try {
      return await _channel.invokeMethod<String>('saveToDownloads', {
        'fileName': fileName,
        'mimeType': mimeType,
        'bytes': bytes,
      });
    } on MissingPluginException {
      return null;
    }
  }
}

class DocumentIoService {
  static DocumentIoBackend _backend = MethodChannelDocumentIoBackend();

  static void setBackendForTesting(DocumentIoBackend backend) {
    _backend = backend;
  }

  static void resetBackend() {
    _backend = MethodChannelDocumentIoBackend();
  }

  static Future<PickedDocumentFile?> pickDocumentFile() =>
      _backend.pickDocumentFile();

  static Future<RenderedPdfPreview?> renderPdfFirstPage(Uint8List bytes) =>
      _backend.renderPdfFirstPage(bytes);

  static Future<String?> saveToDownloads({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) =>
      _backend.saveToDownloads(
        fileName: fileName,
        mimeType: mimeType,
        bytes: bytes,
      );
}
