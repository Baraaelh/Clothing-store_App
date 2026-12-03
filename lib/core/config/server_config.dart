import 'api_config.dart';

/// عنوان سيرفر الـ API: السيرفر الرسمي دائمًا.
///
/// للتطوير على مشروع محلي فقط: `flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1`.
class ServerConfig {
  ServerConfig() : _url = ApiConfig.isConfigured ? ApiConfig.baseUrl : productionUrl;

  /// للاختبارات: عنوان ثابت.
  ServerConfig.fixed(String url) : _url = url;

  static const productionUrl = 'https://es.dr-moh-opt.site/api/v1';

  final String _url;

  String get url => _url;

  bool get isConfigured => _url.isNotEmpty;
}
