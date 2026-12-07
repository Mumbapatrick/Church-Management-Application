import 'member_ocr_stub.dart'
if (dart.library.io) 'member_ocr_mobile.dart' as platform_ocr;

Future<List<List<String>>> readPicture(String path) {
  return platform_ocr.readPicture(path);
}