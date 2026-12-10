import 'package:http/http.dart' as http;

import '../../features/auth/data/sources/auth_api_service.dart';
import '../../features/auth/data/sources/auth_session_store.dart';
import '../api/api_client.dart';
import '../auth/session_refresher.dart';
import '../config/app_config.dart';
import '../storage/local_db/local_db.dart';
import '../storage/local_db/local_medication_store.dart';
import '../storage/secure_storage.dart';
import 'sync_engine.dart';

typedef BackgroundApiClientBuilder = ApiClient Function(
    AuthSessionStore store);
typedef BackgroundSyncEngineBuilder = DoseOutboxSyncEngine Function(
    ApiClient client);

/// Xử lý push `sync_request` khi app chạy nền (task 3.19, Android): gửi hàng chờ liều rồi gửi
/// checkpoint theo đúng quy tắc của [DoseOutboxSyncEngine]. Không hiện thông báo, không đọc hay
/// lưu dữ liệu nào khác. Không có phiên hợp lệ thì bỏ qua. Access token hết hạn thì refresh
/// qua store chung; phiên đã chết thì dừng mà không gửi checkpoint và không xóa phiên ở isolate
/// nền (app chính tự xử lý khi mở lại).
Future<bool> runBackgroundSync({
  AuthSessionStore? sessionStore,
  BackgroundApiClientBuilder? buildClient,
  BackgroundSyncEngineBuilder? buildEngine,
  DateTime Function()? now,
}) async {
  final store = sessionStore ?? SecureAuthSessionStore();
  final session = await store.read();
  final at = (now ?? DateTime.now)();
  if (session == null || !at.isBefore(session.refreshExpiresAt)) {
    return false;
  }

  final client = (buildClient ?? _defaultClient)(store);
  final engine = (buildEngine ?? _defaultEngine)(client);
  try {
    return await engine.syncNow();
  } finally {
    await engine.dispose();
  }
}

ApiClient _defaultClient(AuthSessionStore store) =>
    backgroundApiClient(store, Uri.parse(AppConfig.apiBaseUrl),
        AuthApiService(baseUrl: AppConfig.apiBaseUrl).refreshMobileSession);

/// Client đọc token từ store ở mỗi request và refresh qua store đó (không ghi đè phiên
/// mà app chính vừa đổi).
ApiClient backgroundApiClient(
    AuthSessionStore store, Uri baseUrl, RefreshSessionCall refresh,
    {http.Client? httpClient}) {
  final refresher = SessionRefresher(store: store, refresh: refresh);
  return ApiClient(
    baseUrl: baseUrl,
    httpClient: httpClient,
    authTokenProvider: () async => (await store.read())?.accessToken,
    sessionRefresher: (failed) async =>
        (await refresher.refresh(failed))?.accessToken,
  );
}

DoseOutboxSyncEngine _defaultEngine(ApiClient client) => DoseOutboxSyncEngine(
      localStore: SqliteLocalMedicationStore(LocalDb(SecureStorage())),
      remoteDataSource: DoseApiRemoteDataSource(client),
      connectivityMonitor: PollingConnectivityMonitor(),
      checkpointSource: ApiDoseSyncCheckpointSource(client),
    );
