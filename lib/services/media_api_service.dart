// lib/services/media_api_service.dart
// ─── Admin media library: upload a file, then attach it to a question ────────
import 'package:http_parser/http_parser.dart' show MediaType;
import 'api_client.dart';
import '../models/models.dart';

class MediaApiService {
  static Future<ApiResponse<Map<String,dynamic>>> upload({
    required String filePath,
    required MediaType contentType,
  }) =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.uploadFile('/media/upload', filePath, contentType),
        okStatus: 201,
        onData: (b) => b,
      );

  static Future<ApiResponse<void>> attach({
    required int questionId,
    required int uploadId,
    required String fileType,
  }) =>
      ApiClient.send<void>(() => ApiClient.post('/media/attach', {
            'question_id': questionId,
            'upload_id': uploadId,
            'file_type': fileType,
          }));
}
