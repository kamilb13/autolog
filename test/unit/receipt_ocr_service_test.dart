import 'package:autolog/data/services/receipt_ocr_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('google_mlkit_text_recognizer');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;

  setUp(() => calls = []);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('returns receipt data and closes the recognizer', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'vision#startTextRecognizer') {
        return {'text': 'ORLEN\nSUMA PLN 123,45', 'blocks': []};
      }
      return null;
    });
    final service = ReceiptOcrService(picker: _ReceiptImagePicker());

    final result = await service.pickAndScan(source: ImageSource.camera);

    expect(result?.amount, 123.45);
    expect(calls, ['vision#startTextRecognizer', 'vision#closeTextRecognizer']);
  });

  test('propagates native OCR errors and closes the recognizer', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'vision#startTextRecognizer') {
        throw PlatformException(code: 'error', message: 'ML Kit failed');
      }
      return null;
    });
    final service = ReceiptOcrService(picker: _ReceiptImagePicker());

    await expectLater(
      service.pickAndScan(source: ImageSource.gallery),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.message,
          'message',
          'ML Kit failed',
        ),
      ),
    );
    expect(calls, ['vision#startTextRecognizer', 'vision#closeTextRecognizer']);
  });

  test('propagates image picker errors', () async {
    final error = PlatformException(code: 'camera_access_denied');
    final service = ReceiptOcrService(
      picker: _ReceiptImagePicker(error: error),
    );

    await expectLater(
      service.pickAndScan(source: ImageSource.camera),
      throwsA(same(error)),
    );
  });

  test('returns null when the user cancels image selection', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    final service = ReceiptOcrService(
      picker: _ReceiptImagePicker(cancelled: true),
    );

    expect(await service.pickAndScan(source: ImageSource.camera), isNull);
    expect(calls, isEmpty);
  });
}

class _ReceiptImagePicker extends ImagePicker {
  final bool cancelled;
  final PlatformException? error;

  _ReceiptImagePicker({this.cancelled = false, this.error});

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    if (error != null) throw error!;
    return cancelled ? null : XFile('/receipt.jpg');
  }
}
