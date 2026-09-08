import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import 'dart:convert';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const authCallbackUrl = 'com.smallsteps.tododiary://login-callback';

@immutable
class CloudUser {
  const CloudUser({required this.id, this.email, this.displayName});

  final String id;
  final String? email;
  final String? displayName;
}

abstract interface class CloudAccountService {
  CloudUser? get currentUser;
  Stream<CloudUser?> get userChanges;
  Future<void> signInWithGoogle();
  Future<void> signOut();
  Future<void> deleteAccount();
}

/// Optional capability kept separate from account login because Calendar
/// access requires an additional Google consent scope.
abstract interface class GoogleCalendarAuthorizationService {
  bool get isGoogleCalendarConnected;
  Stream<bool> get googleCalendarConnectionChanges;
  Future<void> authorizeGoogleCalendar();
}

@immutable
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.allDay,
    this.location,
    this.googleEventId,
    this.calendarId = 'primary',
    this.calendarName = 'Google Calendar',
    this.calendarColor,
  });

  final String id;
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;
  final bool allDay;
  final String? location;
  final String? googleEventId;
  final String calendarId;
  final String calendarName;
  final String? calendarColor;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'starts_at': startsAt.toIso8601String(),
    'ends_at': endsAt.toIso8601String(),
    'all_day': allDay,
    'location': location,
    'google_event_id': googleEventId,
    'calendar_id': calendarId,
    'calendar_name': calendarName,
    'calendar_color': calendarColor,
  };

  factory CalendarEvent.fromJson(Map<String, dynamic> json) => CalendarEvent(
    id: json['id'] as String,
    title: json['title'] as String,
    startsAt: DateTime.parse(json['starts_at'] as String),
    endsAt: DateTime.parse(json['ends_at'] as String),
    allDay: json['all_day'] as bool? ?? false,
    location: json['location'] as String?,
    googleEventId: json['google_event_id'] as String?,
    calendarId: json['calendar_id'] as String? ?? 'primary',
    calendarName: json['calendar_name'] as String? ?? 'Google Calendar',
    calendarColor: json['calendar_color'] as String?,
  );
}

@immutable
class CalendarSyncResult {
  const CalendarSyncResult({required this.events, required this.calendarCount});

  final List<CalendarEvent> events;
  final int calendarCount;
}

@immutable
class _GoogleCalendar {
  const _GoogleCalendar({required this.id, required this.name, this.color});

  final String id;
  final String name;
  final String? color;
}

abstract interface class CalendarEventService {
  Future<CalendarSyncResult> sync({
    required DateTime timeMin,
    required DateTime timeMax,
    bool verifyLatest = false,
  });
}

class CalendarSyncException implements Exception {
  const CalendarSyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

@visibleForTesting
bool isDefinitiveGoogleRefreshTokenFailure(Object? details) {
  dynamic decoded = details;
  if (details is String) {
    try {
      decoded = jsonDecode(details);
    } catch (_) {
      return false;
    }
  }
  return decoded is Map && decoded['error'] == 'invalid_grant';
}

class SupabaseCloudAccountService
    implements
        CloudAccountService,
        GoogleCalendarAuthorizationService,
        CalendarEventService {
  SupabaseCloudAccountService(
    this._client, {
    this._secureStorage = const FlutterSecureStorage(),
  }) {
    _providerTokenInitialization = _restoreProviderToken();
    _client.auth.onAuthStateChange.listen((event) {
      final token = event.session?.providerToken;
      final refreshToken = event.session?.providerRefreshToken;
      final userId = event.session?.user.id;
      if (token != null && token.isNotEmpty && userId != null) {
        _providerTokenInitialization = _persistProviderTokens(
          userId,
          token,
          refreshToken,
        );
      } else if (userId != null) {
        _providerTokenInitialization = _restoreProviderTokenForUser(userId);
      } else {
        _persistedProviderToken = null;
        _persistedProviderTokenUserId = null;
        _calendarConnectionController.add(false);
      }
    });
  }

  final SupabaseClient _client;
  final FlutterSecureStorage _secureStorage;
  final StreamController<bool> _calendarConnectionController =
      StreamController<bool>.broadcast();
  Future<void> _providerTokenInitialization = Future<void>.value();
  String? _persistedProviderToken;
  String? _persistedProviderTokenUserId;
  String? _persistedProviderRefreshToken;
  Future<String?>? _providerTokenRefreshOperation;
  String? _providerTokenRefreshUserId;
  Future<CalendarSyncResult>? _calendarSyncOperation;

  String _providerTokenKey(String userId) =>
      'small_steps_google_calendar_provider_token_$userId';

  String _providerRefreshTokenKey(String userId) =>
      'small_steps_google_calendar_provider_refresh_token_$userId';

  Future<void> _restoreProviderToken() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _restoreProviderTokenForUser(userId);
  }

  Future<void> _restoreProviderTokenForUser(String userId) async {
    _persistedProviderToken = null;
    _persistedProviderTokenUserId = userId;
    final tokens = await Future.wait([
      _secureStorage.read(key: _providerTokenKey(userId)),
      _secureStorage.read(key: _providerRefreshTokenKey(userId)),
    ]);
    if (_client.auth.currentUser?.id != userId) return;
    _persistedProviderToken = tokens[0];
    _persistedProviderRefreshToken = tokens[1];
    _calendarConnectionController.add(isGoogleCalendarConnected);
  }

  Future<void> _persistProviderTokens(
    String userId,
    String token, [
    String? refreshToken,
  ]) async {
    _persistedProviderToken = token;
    _persistedProviderTokenUserId = userId;
    await _secureStorage.write(key: _providerTokenKey(userId), value: token);
    if (refreshToken?.isNotEmpty == true) {
      _persistedProviderRefreshToken = refreshToken;
      await _secureStorage.write(
        key: _providerRefreshTokenKey(userId),
        value: refreshToken,
      );
    }
    _calendarConnectionController.add(true);
  }

  Future<void> _clearProviderToken(String? userId) async {
    _persistedProviderToken = null;
    _persistedProviderTokenUserId = null;
    _persistedProviderRefreshToken = null;
    if (userId != null) {
      await Future.wait([
        _secureStorage.delete(key: _providerTokenKey(userId)),
        _secureStorage.delete(key: _providerRefreshTokenKey(userId)),
      ]);
    }
    _calendarConnectionController.add(false);
  }

  CloudUser? _toCloudUser(User? user) {
    if (user == null) return null;
    final name =
        user.userMetadata?['full_name'] as String? ??
        user.userMetadata?['name'] as String?;
    return CloudUser(id: user.id, email: user.email, displayName: name);
  }

  @override
  CloudUser? get currentUser => _toCloudUser(_client.auth.currentUser);

  @override
  Stream<CloudUser?> get userChanges => _client.auth.onAuthStateChange.map(
    (event) => _toCloudUser(event.session?.user),
  );

  @override
  Future<void> signInWithGoogle() => _client.auth.signInWithOAuth(
    OAuthProvider.google,
    redirectTo: kIsWeb ? null : authCallbackUrl,
    authScreenLaunchMode: kIsWeb
        ? LaunchMode.platformDefault
        : LaunchMode.externalApplication,
  );

  @override
  bool get isGoogleCalendarConnected =>
      _client.auth.currentSession?.providerToken?.isNotEmpty == true ||
      (_persistedProviderTokenUserId == _client.auth.currentUser?.id &&
          _persistedProviderToken?.isNotEmpty == true);

  @override
  Stream<bool> get googleCalendarConnectionChanges =>
      _calendarConnectionController.stream;

  @override
  Future<void> authorizeGoogleCalendar() => _client.auth.signInWithOAuth(
    OAuthProvider.google,
    redirectTo: kIsWeb ? null : authCallbackUrl,
    scopes:
        'https://www.googleapis.com/auth/calendar.events.readonly '
        'https://www.googleapis.com/auth/calendar.calendarlist.readonly',
    queryParams: const {'access_type': 'offline', 'prompt': 'consent'},
    authScreenLaunchMode: kIsWeb
        ? LaunchMode.platformDefault
        : LaunchMode.externalApplication,
  );

  @override
  Future<CalendarSyncResult> sync({
    required DateTime timeMin,
    required DateTime timeMax,
    bool verifyLatest = false,
  }) {
    final activeOperation = _calendarSyncOperation;
    if (activeOperation != null) return activeOperation;
    late final Future<CalendarSyncResult> operation;
    operation =
        _runSync(
          timeMin: timeMin,
          timeMax: timeMax,
          verifyLatest: verifyLatest,
        ).whenComplete(() {
          if (identical(_calendarSyncOperation, operation)) {
            _calendarSyncOperation = null;
          }
        });
    _calendarSyncOperation = operation;
    return operation;
  }

  Future<CalendarSyncResult> _runSync({
    required DateTime timeMin,
    required DateTime timeMax,
    required bool verifyLatest,
  }) async {
    await _providerTokenInitialization;
    final session = _client.auth.currentSession;
    final user = session?.user;
    final sessionProviderToken = session?.providerToken;
    if (user != null && sessionProviderToken?.isNotEmpty == true) {
      await _persistProviderTokens(
        user.id,
        sessionProviderToken!,
        session?.providerRefreshToken,
      );
    }
    final providerToken = sessionProviderToken?.isNotEmpty == true
        ? sessionProviderToken
        : _persistedProviderTokenUserId == user?.id
        ? _persistedProviderToken
        : null;
    if (user == null) {
      throw const AuthException('Google Calendar permission is required.');
    }
    if (providerToken == null || providerToken.isEmpty) {
      throw const AuthException('Google Calendar permission is required.');
    }
    final calendars = await _fetchSelectedCalendars(providerToken);
    var eventsById = <String, CalendarEvent>{};
    final attempts = verifyLatest ? 3 : 1;
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(seconds: attempt == 1 ? 2 : 3));
      }
      final refreshedEventsById = <String, CalendarEvent>{};
      final calendarEventGroups = await Future.wait(
        calendars.map(
          (calendar) => _fetchCalendarEvents(
            providerToken: providerToken,
            calendar: calendar,
            timeMin: timeMin,
            timeMax: timeMax,
          ),
        ),
      );
      for (final calendarEvents in calendarEventGroups) {
        for (final event in calendarEvents) {
          refreshedEventsById[event.id] = event;
        }
      }
      eventsById = refreshedEventsById;
    }
    final events = eventsById.values.toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return CalendarSyncResult(events: events, calendarCount: calendars.length);
  }

  Future<List<_GoogleCalendar>> _fetchSelectedCalendars(String token) async {
    final calendars = <_GoogleCalendar>[];
    String? pageToken;
    do {
      final parameters = <String, String>{
        'maxResults': '250',
        'showDeleted': 'false',
        'showHidden': 'false',
        'minAccessRole': 'reader',
        'pageToken': ?pageToken,
      };
      final body = await _getGoogleJson(
        Uri.https(
          'www.googleapis.com',
          '/calendar/v3/users/me/calendarList',
          parameters,
        ),
        token,
      );
      for (final raw in body['items'] as List<dynamic>? ?? const []) {
        final item = raw as Map<String, dynamic>;
        if (item['deleted'] == true || item['hidden'] == true) continue;
        if (item['selected'] != true && item['primary'] != true) continue;
        final id = item['id'] as String?;
        if (id == null || id.isEmpty) continue;
        calendars.add(
          _GoogleCalendar(
            id: id,
            name:
                (item['summaryOverride'] as String?)?.trim().isNotEmpty == true
                ? item['summaryOverride'] as String
                : (item['summary'] as String?) ?? 'Google Calendar',
            color: item['backgroundColor'] as String?,
          ),
        );
      }
      pageToken = body['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    if (calendars.isEmpty) {
      calendars.add(const _GoogleCalendar(id: 'primary', name: '기본 캘린더'));
    }
    return calendars;
  }

  Future<List<CalendarEvent>> _fetchCalendarEvents({
    required String providerToken,
    required _GoogleCalendar calendar,
    required DateTime timeMin,
    required DateTime timeMax,
  }) async {
    final events = <CalendarEvent>[];
    String? pageToken;
    do {
      final parameters = <String, String>{
        'singleEvents': 'true',
        'orderBy': 'startTime',
        'timeMin': timeMin.toUtc().toIso8601String(),
        'timeMax': timeMax.toUtc().toIso8601String(),
        'maxResults': '2500',
        'pageToken': ?pageToken,
      };
      final uri = Uri(
        scheme: 'https',
        host: 'www.googleapis.com',
        pathSegments: ['calendar', 'v3', 'calendars', calendar.id, 'events'],
        queryParameters: parameters,
      );
      final body = await _getGoogleJson(uri, providerToken);
      for (final raw in body['items'] as List<dynamic>? ?? const []) {
        final item = raw as Map<String, dynamic>;
        if (item['status'] == 'cancelled') continue;
        final googleEventId = item['id'] as String?;
        final start = item['start'] as Map<String, dynamic>? ?? const {};
        final end = item['end'] as Map<String, dynamic>? ?? const {};
        final startValue = start['dateTime'] ?? start['date'];
        final endValue = end['dateTime'] ?? end['date'];
        if (googleEventId == null || startValue == null || endValue == null) {
          continue;
        }
        final allDay = start['dateTime'] == null;
        final startsAt = DateTime.parse(
          allDay ? '${startValue}T00:00:00' : startValue as String,
        );
        final endsAt = DateTime.parse(
          allDay ? '${endValue}T00:00:00' : endValue as String,
        );
        events.add(
          CalendarEvent(
            id: _eventKey(calendar.id, googleEventId),
            googleEventId: googleEventId,
            calendarId: calendar.id,
            calendarName: calendar.name,
            calendarColor: calendar.color,
            title: (item['summary'] as String?)?.trim().isNotEmpty == true
                ? item['summary'] as String
                : '(제목 없음)',
            startsAt: startsAt,
            endsAt: endsAt,
            allDay: allDay,
            location: item['location'] as String?,
          ),
        );
      }
      pageToken = body['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    return events;
  }

  Future<Map<String, dynamic>> _getGoogleJson(Uri uri, String token) async {
    final userId = _client.auth.currentUser?.id;
    final latestPersistedToken = _persistedProviderTokenUserId == userId
        ? _persistedProviderToken
        : null;
    final effectiveToken = latestPersistedToken?.isNotEmpty == true
        ? latestPersistedToken!
        : token;
    late final http.Response response;
    try {
      response = await http
          .get(uri, headers: {'Authorization': 'Bearer $effectiveToken'})
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const CalendarSyncException(
        'Google Calendar 응답이 지연되고 있습니다. 잠시 후 다시 시도해 주세요.',
      );
    }
    if (response.statusCode == 401) {
      final refreshedToken = await _refreshGoogleProviderToken();
      if (refreshedToken != null) {
        late final http.Response retried;
        try {
          retried = await http
              .get(uri, headers: {'Authorization': 'Bearer $refreshedToken'})
              .timeout(const Duration(seconds: 20));
        } on TimeoutException {
          throw const CalendarSyncException(
            'Google Calendar 응답이 지연되고 있습니다. 잠시 후 다시 시도해 주세요.',
          );
        }
        if (retried.statusCode >= 200 && retried.statusCode < 300) {
          return jsonDecode(retried.body) as Map<String, dynamic>;
        }
        if (retried.statusCode == 403) {
          throw CalendarSyncException(_googleForbiddenMessage(retried.body));
        }
        if (retried.statusCode != 401) {
          throw CalendarSyncException(
            'Google Calendar 요청에 실패했습니다 (${retried.statusCode}). 잠시 후 다시 시도해 주세요.',
          );
        }
      }
      if (_persistedProviderToken == effectiveToken &&
          _persistedProviderTokenUserId == userId) {
        await _clearProviderToken(userId);
      }
      throw const CalendarSyncException(
        'Google 로그인 토큰이 만료되었습니다. Google Calendar를 다시 연결해 주세요.',
      );
    }
    if (response.statusCode == 403) {
      throw CalendarSyncException(_googleForbiddenMessage(response.body));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CalendarSyncException(
        'Google Calendar 요청에 실패했습니다 (${response.statusCode}).',
      );
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<String?> _refreshGoogleProviderToken() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final activeOperation = _providerTokenRefreshOperation;
    if (activeOperation != null && _providerTokenRefreshUserId == userId) {
      return activeOperation;
    }
    late final Future<String?> operation;
    operation = _runGoogleProviderTokenRefresh().whenComplete(() {
      if (identical(_providerTokenRefreshOperation, operation)) {
        _providerTokenRefreshOperation = null;
        _providerTokenRefreshUserId = null;
      }
    });
    _providerTokenRefreshOperation = operation;
    _providerTokenRefreshUserId = userId;
    return operation;
  }

  Future<String?> _runGoogleProviderTokenRefresh() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    var refreshToken = _persistedProviderRefreshToken;
    if (refreshToken?.isNotEmpty != true) {
      refreshToken = await _secureStorage.read(
        key: _providerRefreshTokenKey(user.id),
      );
    }
    if (refreshToken?.isNotEmpty != true) return null;
    try {
      final response = await _client.functions.invoke(
        'refresh-google-token',
        body: {'refresh_token': refreshToken},
      );
      final data = response.data;
      if (data is! Map) return null;
      final accessToken = data['access_token'] as String?;
      if (accessToken?.isNotEmpty != true) return null;
      if (_client.auth.currentUser?.id != user.id) return null;
      await _persistProviderTokens(user.id, accessToken!, refreshToken);
      return accessToken;
    } on FunctionException catch (error) {
      if (isDefinitiveGoogleRefreshTokenFailure(error.details)) return null;
      throw const CalendarSyncException(
        'Google Calendar 연결을 자동으로 갱신하지 못했습니다. 잠시 후 다시 시도해 주세요.',
      );
    } catch (_) {
      throw const CalendarSyncException(
        'Google Calendar 연결을 자동으로 갱신하지 못했습니다. 인터넷 연결을 확인한 뒤 다시 시도해 주세요.',
      );
    }
  }

  String _eventKey(String calendarId, String googleEventId) =>
      '${Uri.encodeComponent(calendarId)}::$googleEventId';

  String _googleForbiddenMessage(String responseBody) {
    final normalized = responseBody.toLowerCase();
    if (normalized.contains('accessnotconfigured') ||
        normalized.contains('service_disabled') ||
        normalized.contains('has not been used') ||
        normalized.contains('is disabled')) {
      return 'Google Cloud에서 Google Calendar API가 활성화되지 않았습니다. API를 활성화한 뒤 다시 시도해 주세요.';
    }
    if (normalized.contains('insufficientpermissions') ||
        normalized.contains('insufficient authentication scopes')) {
      return '캘린더 읽기 권한이 승인되지 않았습니다. Google Calendar를 다시 연결하고 권한을 허용해 주세요.';
    }
    if (normalized.contains('ratelimitexceeded') ||
        normalized.contains('userratelimitexceeded') ||
        normalized.contains('quotaexceeded')) {
      return 'Google Calendar 요청 한도를 초과했습니다. 잠시 후 다시 시도해 주세요.';
    }
    try {
      final decoded = jsonDecode(responseBody) as Map<String, dynamic>;
      final error = decoded['error'] as Map<String, dynamic>?;
      final message = error?['message'] as String?;
      if (message?.trim().isNotEmpty == true) {
        return 'Google Calendar 접근이 거부되었습니다: ${message!.trim()}';
      }
    } catch (_) {
      // Fall back to a safe message when Google returns a non-JSON body.
    }
    return 'Google Calendar 접근이 거부되었습니다. API 활성화와 캘린더 읽기 권한을 확인해 주세요.';
  }

  @override
  Future<void> signOut() async {
    final userId = _client.auth.currentUser?.id;
    await _clearProviderToken(userId);
    await _client.auth.signOut();
  }

  @override
  Future<void> deleteAccount() async {
    final userId = _client.auth.currentUser?.id;
    await _client.functions.invoke('delete-account');
    await _clearProviderToken(userId);
    await _client.auth.signOut(scope: SignOutScope.local);
  }
}
