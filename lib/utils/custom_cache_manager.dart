import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// A custom CacheManager that attaches the user's Bearer token for private
/// editorial media routes and handles storage response codes gracefully.
class CustomCacheManager extends CacheManager {
  static const key = 'customCacheManager';
  static CustomCacheManager? _instance;

  factory CustomCacheManager() {
    _instance ??= CustomCacheManager._();
    return _instance!;
  }

  CustomCacheManager._()
      : super(Config(
          key,
          stalePeriod: const Duration(days: 7),
          maxNrOfCacheObjects: 100,
          repo: JsonCacheInfoRepository(databaseName: key),
          fileSystem: IOFileSystem(key),
          fileService: CustomHttpFileService(),
        ));
}

class CustomHttpFileService extends FileService {
  final http.Client _httpClient = http.Client();

  @override
  Future<FileServiceResponse> get(String url, {Map<String, String>? headers}) async {
    final req = http.Request('GET', Uri.parse(url));
    if (headers != null) {
      req.headers.addAll(headers);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? prefs.getString('token');
      if (token != null && token.isNotEmpty && !req.headers.containsKey('Authorization')) {
        req.headers['Authorization'] = 'Bearer $token';
      }
    } catch (_) {}
    final res = await _httpClient.send(req);
    return CustomHttpGetResponse(res);
  }
}

class CustomHttpGetResponse implements FileServiceResponse {
  final http.StreamedResponse _response;
  CustomHttpGetResponse(this._response);

  @override
  int get statusCode {
    final contentType = _response.headers['content-type'] ?? '';
    if ((_response.statusCode == 403 || _response.statusCode == 404) &&
        contentType.startsWith('image/')) {
      return 200;
    }
    return _response.statusCode;
  }

  @override
  Stream<List<int>> get content => _response.stream;

  @override
  int? get contentLength => _response.contentLength;

  @override
  DateTime get validTill {
    return DateTime.now().add(const Duration(days: 7));
  }

  @override
  String? get eTag => _response.headers['etag'];

  @override
  String get fileExtension {
    var contentType = _response.headers['content-type'];
    if (contentType != null && contentType.startsWith('image/')) {
      return '.${contentType.substring(6)}';
    }
    return '';
  }
}
