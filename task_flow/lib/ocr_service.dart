import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

/// OCR 서비스
class OcrService {
  final ImagePicker _picker = ImagePicker();

  final TextRecognizer _recognizer = TextRecognizer(
    script: TextRecognitionScript.korean,
  );

  // 이미지 선택
  Future<String?> pickImageAndRecognizeText() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);

    // 취소한 경우
    if (image == null) {
      return null;
    }

    // 텍스트 인식
    final inputImage = InputImage.fromFilePath(image.path);
    final RecognizedText recognizedText = await _recognizer.processImage(
      inputImage,
    );

    return recognizedText.text;
  }

  // OCR 리소스 해제
  void dispose() {
    _recognizer.close();
  }
}
