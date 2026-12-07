import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

Future<List<List<String>>> readPicture(String path) async {
  final recognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );

  try {
    final image = InputImage.fromFilePath(path);

    final result = await recognizer.processImage(image);

    final rows = <List<String>>[];

    for (final block in result.blocks) {
      for (final line in block.lines) {
        final value = line.text.trim();

        if (value.isEmpty) continue;

        rows.add(
          value.split(RegExp(r'\s{2,}|[,;|\t]')),
        );
      }
    }

    return rows;
  } finally {
    await recognizer.close();
  }
}