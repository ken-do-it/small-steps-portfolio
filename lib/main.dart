import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:small_steps/cloud_account.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _googleCalendarBetaEnabled = true;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );
  runApp(
    SmallStepsApp(
      accountService: SupabaseCloudAccountService(Supabase.instance.client),
      cloudTodoStore: SupabaseTodoStore(Supabase.instance.client),
    ),
  );
}

class SmallStepsApp extends StatefulWidget {
  const SmallStepsApp({super.key, this.accountService, this.cloudTodoStore});

  final CloudAccountService? accountService;
  final TodoStore? cloudTodoStore;

  static Locale? selectedLocaleOf(BuildContext context) =>
      context.findAncestorStateOfType<_SmallStepsAppState>()!._locale;

  static void changeLocale(BuildContext context, Locale? locale) {
    context.findAncestorStateOfType<_SmallStepsAppState>()!.setLocale(locale);
  }

  @override
  State<SmallStepsApp> createState() => _SmallStepsAppState();
}

class _SmallStepsAppState extends State<SmallStepsApp> {
  static const _localeKey = 'small_steps_locale';
  Locale? _locale;

  @override
  void initState() {
    super.initState();
    _loadLocale();
  }

  Future<void> _loadLocale() async {
    final preferences = await SharedPreferences.getInstance();
    final code = preferences.getString(_localeKey);
    if (!mounted || code == null) return;
    setState(() => _locale = Locale(code));
  }

  Future<void> setLocale(Locale? locale) async {
    setState(() => _locale = locale);
    final preferences = await SharedPreferences.getInstance();
    if (locale == null) {
      await preferences.remove(_localeKey);
    } else {
      await preferences.setString(_localeKey, locale.languageCode);
    }
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF40382E);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => context.tr('작은 발자국'),
      locale: _locale,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [
        Locale('ko'),
        Locale('en'),
        Locale('ja'),
        Locale('es'),
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B7457),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFB8A17E),
        fontFamily: 'serif',
        textTheme: ThemeData.light().textTheme.apply(
          bodyColor: ink,
          displayColor: ink,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Color(0xFFF8F0DD),
          border: OutlineInputBorder(),
        ),
      ),
      home: DiaryPage(
        accountService: widget.accountService,
        cloudTodoStore: widget.cloudTodoStore,
      ),
    );
  }
}

extension AppTranslations on BuildContext {
  String tr(String korean) {
    final language = Localizations.localeOf(this).languageCode;
    return _translations[language]?[korean] ?? korean;
  }

  String taskCount(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '$count件',
        'es' => '$count tareas',
        'en' => '$count tasks',
        _ => '$count개',
      };

  String recordSummary(int completed, int scheduled) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '$scheduled件中$completed件完了',
        'es' => '$completed completadas / $scheduled programadas',
        'en' => '$completed completed / $scheduled scheduled',
        _ => '$completed개 완료 / $scheduled개 예정',
      };

  String completedOf(int completed, int scheduled) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '$scheduled件中$completed件完了',
        'es' => '$completed/$scheduled completadas',
        'en' => '$completed/$scheduled completed',
        _ => '$completed/$scheduled 완료',
      };

  String _relativeSyncTime(DateTime syncedAt) {
    final now = DateTime.now();
    final local = syncedAt.toLocal();
    final difference = now.isAfter(local)
        ? now.difference(local)
        : Duration.zero;
    return switch (Localizations.localeOf(this).languageCode) {
      'ja' when difference.inMinutes < 1 => 'たった今',
      'ja' when difference.inHours < 1 => '${difference.inMinutes}分前',
      'ja' when difference.inDays < 1 => '${difference.inHours}時間前',
      'es' when difference.inMinutes < 1 => 'ahora',
      'es' when difference.inHours < 1 => 'hace ${difference.inMinutes} min',
      'es' when difference.inDays < 1 => 'hace ${difference.inHours} h',
      'en' when difference.inMinutes < 1 => 'just now',
      'en' when difference.inHours < 1 => '${difference.inMinutes} min ago',
      'en' when difference.inDays < 1 => '${difference.inHours} hr ago',
      _ when difference.inMinutes < 1 => '방금 전',
      _ when difference.inHours < 1 => '${difference.inMinutes}분 전',
      _ when difference.inDays < 1 => '${difference.inHours}시간 전',
      _ =>
        '${MaterialLocalizations.of(this).formatShortDate(local)} '
            '${MaterialLocalizations.of(this).formatTimeOfDay(TimeOfDay.fromDateTime(local))}',
    };
  }

  String lastSyncLabel(DateTime syncedAt) {
    final relative = _relativeSyncTime(syncedAt);
    return switch (Localizations.localeOf(this).languageCode) {
      'ja' => '最終同期：$relative',
      'es' => 'Última sincronización: $relative',
      'en' => 'Last synced: $relative',
      _ => '최근 동기화: $relative',
    };
  }

  String lastCloudCheckLabel(DateTime syncedAt) {
    final relative = _relativeSyncTime(syncedAt);
    return switch (Localizations.localeOf(this).languageCode) {
      'ja' => '最終自動確認：$relative',
      'es' => 'Última comprobación automática: $relative',
      'en' => 'Last automatic check: $relative',
      _ => '최근 자동 확인: $relative',
    };
  }

  String calendarInitialSync(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => 'Google Calendarから予定を$count件読み込みました。',
        'es' => 'Se importaron $count eventos de Google Calendar.',
        'en' => 'Imported $count events from Google Calendar.',
        _ => 'Google Calendar에서 일정 $count개를 가져왔습니다.',
      };

  String calendarEventCount(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '予定$count件',
        'es' => '$count eventos',
        'en' => '$count events',
        _ => '일정 $count개',
      };

  String moreCalendarEvents(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '他$count件の予定',
        'es' => '$count eventos más',
        'en' => '$count more events',
        _ => '일정 $count개 더',
      };

  String calendarChangeSummary({
    required int added,
    required int updated,
    required int deleted,
  }) => switch (Localizations.localeOf(this).languageCode) {
    'ja' => '同期完了 · 追加 $added件 · 更新 $updated件 · 削除 $deleted件',
    'es' =>
      'Sincronización completa · $added añadidos · $updated modificados · $deleted eliminados',
    'en' =>
      'Sync complete · $added added · $updated updated · $deleted deleted',
    _ => '동기화 완료 · 추가 $added개 · 수정 $updated개 · 삭제 $deleted개',
  };

  String journeyCondition(String condition) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '今回の2週間：$condition',
        'es' => 'Estas 2 semanas: $condition',
        'en' => 'This fortnight: $condition',
        _ => '이번 2주 컨디션: $condition',
      };

  String journeyDistance(int percent) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '目的地まで$percent%',
        'es' => '$percent% del trayecto al destino',
        'en' => '$percent% of the way to the destination',
        _ => '목적지까지 $percent% 이동',
      };

  String totalCompleted(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '累計$count件完了',
        'es' => '$count completadas en total',
        'en' => '$count completed in total',
        _ => '누적 완료 $count개',
      };

  String footprintPoints(int points) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '足あと $points個',
        'es' => '$points pasos',
        'en' => '$points footprints',
        _ => '발자국 $points개',
      };

  String footprintChange({required bool earned, int points = 10}) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => earned ? '足あとを$points個獲得しました！' : '完了を取り消しました · 足あと -$points',
        'es' =>
          earned
              ? '¡Has ganado $points pasos!'
              : 'Tarea reabierta · $points pasos menos',
        'en' =>
          earned
              ? 'You earned $points footprints!'
              : 'Task reopened · -$points footprints',
        _ => earned ? '발자국 $points개를 얻었어요!' : '완료 취소 · 발자국 -$points개',
      };

  String untilNextFootprints(
    int points, {
    required bool season,
  }) => switch (Localizations.localeOf(this).languageCode) {
    'ja' => '${season ? '次の季節の旅' : '次の成長'}まで足あと$points個',
    'es' =>
      '$points pasos para ${season ? 'el próximo viaje estacional' : 'el próximo crecimiento'}',
    'en' =>
      '$points footprints until ${season ? 'the next seasonal journey' : 'the next growth'}',
    _ => '${season ? '다음 계절 여행' : '다음 성장'}까지 발자국 $points개',
  };

  String weeks(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '$count週間',
        'es' => '$count semanas',
        'en' => '$count weeks',
        _ => '$count주',
      };

  String weeksView(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '$count週間表示',
        'es' => 'Vista de $count semanas',
        'en' => '$count-week view',
        _ => '$count주 보기',
      };

  String repeatEvery(int interval, RepeatRule rule) {
    final unit = switch (rule) {
      RepeatRule.monthly => ['개월', 'months', 'か月', 'meses'],
      RepeatRule.weekly => ['주', 'weeks', '週間', 'semanas'],
      _ => ['일', 'days', '日', 'días'],
    };
    return switch (Localizations.localeOf(this).languageCode) {
      'ja' => '$interval${unit[2]}ごと',
      'es' => 'Cada $interval ${unit[3]}',
      'en' => 'Every $interval ${unit[1]}',
      _ => '$interval${unit[0]}마다',
    };
  }

  String repeatCount(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '合計$count回',
        'es' => '$count veces en total',
        'en' => '$count times total',
        _ => '총 $count회',
      };

  String weekdayCadence(int interval) {
    if (interval == 1) return tr('평일 매일');
    return switch (Localizations.localeOf(this).languageCode) {
      'ja' => '$interval週間ごとの平日',
      'es' => 'Días laborables cada $interval semanas',
      'en' => 'Weekdays every $interval weeks',
      _ => '$interval주마다 평일',
    };
  }

  String moreTasks(int count) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '他$count件',
        'es' => 'Ver $count más',
        'en' => 'View $count more',
        _ => '+$count개 더 보기',
      };

  String repeatScopeTitle(bool deleting) =>
      switch (Localizations.localeOf(this).languageCode) {
        'ja' => '繰り返し予定を${deleting ? '削除' : '編集'}',
        'es' => '${deleting ? 'Eliminar' : 'Editar'} evento recurrente',
        'en' => '${deleting ? 'Delete' : 'Edit'} recurring event',
        _ => '반복 일정 ${deleting ? '삭제' : '수정'} 범위',
      };

  String repeatScopePrompt(bool deleting) => switch (Localizations.localeOf(
    this,
  ).languageCode) {
    'ja' => '${deleting ? '削除' : '編集'}する予定の範囲を選択してください。',
    'es' => 'Elige qué eventos quieres ${deleting ? 'eliminar' : 'editar'}.',
    'en' => 'Choose which events to ${deleting ? 'delete' : 'edit'}.',
    _ => '${deleting ? '삭제' : '수정'}할 일정의 범위를 선택해 주세요.',
  };
}

const _translations = <String, Map<String, String>>{
  'en': {
    '작은 발자국': 'Small Steps',
    '언어': 'Language',
    '기기 설정': 'Device language',
    '계정 및 클라우드 기능': 'Account & cloud features',
    '로그인하지 않아도 지금처럼 모든 기본 기능을 사용할 수 있으며, 할 일은 기기에 저장됩니다.':
        'You can use all core features without signing in. Tasks stay on this device.',
    '로그인하면 앞으로 Google 캘린더 연동, 외부 AI 일정 등록, 공동 챌린지와 클라우드 동기화를 사용할 수 있습니다.':
        'Signing in will enable Google Calendar, external AI task entry, shared challenges, and cloud sync as they become available.',
    '현재 일정은 계속 기기에 저장됩니다. 클라우드 동기화는 다음 단계에서 연결합니다.':
        'Tasks currently remain on this device. Cloud sync will be connected in the next step.',
    'Google로 로그인': 'Sign in with Google',
    'Google 로그인을 시작하지 못했습니다.': 'Could not start Google sign-in.',
    '로그인됨': 'Signed in',
    '로그아웃': 'Sign out',
    '현재 일정은 기기에 저장됩니다. 원할 때 클라우드 동기화를 시작할 수 있습니다.':
        'Tasks currently stay on this device. You can start cloud sync whenever you choose.',
    '클라우드 동기화 시작': 'Start cloud sync',
    '클라우드 동기화 사용 중': 'Cloud sync is on',
    '동기화 준비 중': 'Preparing to sync',
    '마지막 동기화: 방금 전': 'Last synced: just now',
    '클라우드 동기화를 시작했습니다.': 'Cloud sync has started.',
    '클라우드 연결을 확인하지 못했습니다.': 'Could not connect to the cloud.',
    '클라우드에 기존 일정이 있어 자동으로 덮어쓰지 않았습니다.':
        'Existing cloud tasks were found, so nothing was overwritten automatically.',
    '기기에는 저장했지만 클라우드 동기화에 실패했습니다.':
        'Saved on this device, but cloud sync failed.',
    '기기에 저장됨 · 동기화 대기': 'Saved on device · Waiting to sync',
    '인터넷 연결 시 다시 동기화합니다.': 'Sync will retry when connected.',
    '지금 동기화': 'Sync now',
    '할 일 동기화': 'Sync tasks',
    '앱 할 일 동기화': 'Sync app tasks',
    'Google 일정 새로고침': 'Refresh Google events',
    'Supabase 할 일 동기화': 'Sync tasks with Supabase',
    '클라우드 백업 및 기기 간 동기화': 'Cloud backup and device sync',
    '할 일 클라우드 동기화': 'Sync tasks to cloud',
    'Google Calendar 동기화': 'Sync Google Calendar',
    'Google Calendar 동기화 중입니다.': 'Syncing Google Calendar…',
    '최신 상태입니다. 변경된 일정이 없습니다.':
        'Everything is up to date. No calendar events changed.',
    '아직 동기화하지 않음': 'Not synced yet',
    '다른 캘린더 앱에서 만든 일정은 Google Calendar에 반영되기까지 시간이 걸릴 수 있습니다. 일정이 보이지 않으면 Google Calendar 앱에서 먼저 확인한 뒤 잠시 후 다시 동기화해 주세요.':
        'Events created in another calendar app may take time to reach Google Calendar. If an event is missing, confirm it in the Google Calendar app and sync again shortly.',
    'Calendar 연결됨': 'Calendar connected',
    'Calendar 연결 필요': 'Calendar connection required',
    'Google Calendar 다시 연결': 'Reconnect Google Calendar',
    '할 일 동기화는 이 앱의 할 일과 완료 상태를 클라우드에 저장하고 다른 기기와 맞춥니다. Google Calendar 일정은 가져오지 않습니다.':
        'Task sync saves this app\'s tasks and completion status to the cloud and keeps them consistent across devices. It does not import Google Calendar events.',
    '할 일 동기화는 이 앱의 할 일과 완료 상태를 Supabase에 저장하고 다른 기기와 맞춥니다. Google Calendar 일정과는 별개입니다.':
        'Task sync stores this app\'s tasks and completion status in Supabase and keeps them consistent across devices. It is separate from Google Calendar.',
    '할 일 동기화를 완료했습니다. Google Calendar 일정은 ‘캘린더 일정 불러오기’를 이용해 주세요.':
        'Task sync is complete. Use “Import calendar events” for Google Calendar events.',
    '휴대폰 캘린더 앱이 위에 표시된 Google 계정의 일정을 보여주는지 먼저 확인해 주세요.':
        'First, make sure your phone calendar is showing events from the Google account displayed above.',
    '연동된 일정은 Google Calendar에서 삭제한 뒤 ‘캘린더 일정 불러오기’를 다시 누르면 앱에서도 사라집니다.':
        'Delete a linked event in Google Calendar, then tap “Import calendar events” again to remove it from this app.',
    'Google 일정은 앱을 열 때 자동으로 다시 표시됩니다. 미션으로 추가한 항목만 성장 기록과 완료 체크에 반영됩니다.':
        'Google events reappear automatically when you open the app. Only events added as missions count toward completion and growth.',
    '일정을 미션으로 추가하면 독립된 할 일이 됩니다. 이후 Google 일정을 삭제해도 미션은 유지되며 앱에서 수정하거나 삭제할 수 있습니다.':
        'When an event is added as a mission, it becomes an independent task. It stays after the Google event is deleted and can be edited or deleted here.',
    'Google Calendar': 'Google Calendar',
    '할 일을 Google Calendar로 보내려면 별도의 캘린더 권한이 필요합니다.':
        'Separate Calendar permission is required to send tasks to Google Calendar.',
    'Google Calendar 연결': 'Connect Google Calendar',
    'Google Calendar 권한 화면을 열었습니다.':
        'Opened the Google Calendar permission screen.',
    'Google Calendar 연결을 시작하지 못했습니다.':
        'Could not start Google Calendar connection.',
    'Google Calendar 연결이 필요합니다.': 'Google Calendar connection is required.',
    '종일': 'All day',
    '오늘의 미션': "Today's missions",
    '오늘의 일정': "Today's events",
    '연결된 미션': 'Linked missions',
    '제목 없는 미션': 'Untitled mission',
    '이미 미션으로 추가된 일정입니다.': 'This event has already been added as a mission.',
    '일정을 미션으로 추가했습니다.': 'Event added as a mission.',
    '계정 삭제': 'Delete account',
    '계정을 삭제할까요?': 'Delete your account?',
    '클라우드 계정과 클라우드 일정이 영구 삭제됩니다. 이 기기에 저장된 일정은 유지됩니다.':
        'Your cloud account and cloud tasks will be permanently deleted. Tasks saved on this device will remain.',
    '계정 삭제를 완료하지 못했습니다.': 'Could not delete the account.',
    '동기화를 완료했습니다.': 'Sync complete.',
    '동기화를 완료하지 못했습니다. 다시 시도해 주세요.':
        'Could not complete sync. Please try again.',
    '한국어': 'Korean',
    '영어': 'English',
    '일본어': 'Japanese',
    '스페인어': 'Spanish',
    '주 시작 요일': 'First day of week',
    '일요일 시작': 'Start on Sunday',
    '월요일 시작': 'Start on Monday',
    '달력 보기 기간': 'Calendar range',
    '오늘': 'Today',
    '취소': 'Cancel',
    '닫기': 'Close',
    '추가': 'Add',
    '저장': 'Save',
    '이전': 'Previous',
    '다음': 'Next',
    '소리 끄기': 'Mute',
    '소리 켜기': 'Sound on',
    '날짜 찾아가기': 'Go to date',
    '2주': '2 weeks',
    '월': 'Month',
    '12개월': '12 months',
    '연도': 'Year',
    '선택': 'Select',
    '적용': 'Apply',
    '삭제': 'Delete',
    '수정': 'Edit',
    '할 일 추가': 'Add task',
    '할 일 수정': 'Edit task',
    '무엇을 시도해 볼까요?': 'What would you like to try?',
    '조금 더 구체적으로 만들어 볼까요?': 'Would you like to make it more specific?',
    '작은 행동으로 바꾸면 시작하기 쉬워요. 제안을 선택하거나 그대로 저장할 수 있어요.':
        'A smaller action can be easier to start. Choose a suggestion or save it as written.',
    '중요도': 'Priority',
    '일반': 'Normal',
    '중요': 'Important',
    '긴급': 'Urgent',
    '반복': 'Repeat',
    '반복 없음': 'No repeat',
    '매일': 'Daily',
    '평일': 'Weekdays',
    '매주': 'Weekly',
    '매월': 'Monthly',
    '반복 상세 설정': 'Repeat settings',
    '반복 간격': 'Repeat interval',
    '반복할 요일': 'Repeat on',
    '반복 종료': 'Ends',
    '계속': 'Never',
    '횟수': 'Count',
    '날짜': 'Date',
    '종료 날짜 없이 계속 반복됩니다.': 'Repeats without an end date.',
    '총 반복 횟수': 'Total occurrences',
    '종료 날짜': 'End date',
    '종료 날짜 미선택': 'No end date selected',
    '종료 없음': 'No end',
    '평일 매일': 'Every weekday',
    '이번 일정만': 'This event only',
    '이번 및 이후': 'This and following',
    '모든 반복 일정': 'All events in series',
    '선택한 날짜 한 번에만 적용': 'Apply only to the selected date',
    '선택한 날짜부터 앞으로 적용': 'Apply from the selected date onward',
    '과거와 미래 전체에 적용': 'Apply to all past and future events',
    '나의 기록': 'My records',
    '아직 기록이 없습니다.': 'No records yet.',
    '기록 없음': 'No records',
    '일': 'Day',
    '주': 'Week',
    '년': 'Year',
    '최근 7일': 'Last 7 days',
    '최근 8주': 'Last 8 weeks',
    '최근 12개월': 'Last 12 months',
    '최근 5년': 'Last 5 years',
    '달력으로 돌아가기': 'Back to calendar',
    '달성률은 해당 기간에 예정된 할 일 중 완료한 비율입니다. 할 일이 없는 기간은 기록 없음으로 표시됩니다.':
        'Completion rate is the percentage of scheduled tasks completed. Periods without tasks show no records.',
    '나의 성장 여행': 'My growth journey',
    '성장과 여행 보기': 'View growth journey',
    '목적지': 'Destination',
    '여행 준비 중': 'Preparing for the journey',
    '잠시 숨 고르는 중': 'Taking a short break',
    '천천히 출발하는 중': 'Starting slowly',
    '힘차게 걷는 중': 'Moving forward strongly',
    '목표에 가까워지는 중': 'Getting closer to the goal',
    '최상의 컨디션': 'In top condition',
    '출발': 'Start',
    '정글 입구': 'Jungle entrance',
    '깊은 정글': 'Deep jungle',
    '잊힌 유적': 'Forgotten ruins',
    '빛의 신전': 'Temple of light',
    '월요일': 'Monday',
    '화요일': 'Tuesday',
    '수요일': 'Wednesday',
    '목요일': 'Thursday',
    '금요일': 'Friday',
    '토요일': 'Saturday',
    '일요일': 'Sunday',
    '이번 주': 'This week',
    '이번 달': 'This month',
    '올해': 'This year',
    '일마다': 'days',
    '주마다': 'weeks',
    '개월마다': 'months',
    '개인정보처리방침': 'Privacy policy',
    '로그인하지 않으면 할 일과 설정은 기기 내부에만 저장됩니다. Google 로그인을 선택하면 인증에 필요한 계정 정보가 Supabase와 Google에 전송되며, 클라우드 동기화를 시작하면 일정이 Supabase에 저장됩니다.':
        'Without signing in, tasks and settings stay on your device. Google sign-in sends the account data needed for authentication to Supabase and Google. Starting cloud sync also stores your tasks in Supabase.',
    '확인': 'OK',
    '원문 보기': 'View full policy',
    '더보기': 'More options',
    '날짜 선택': 'Select date',
    '이전 주': 'Previous week',
    '다음 주': 'Next week',
    '할 일을 추가해 보세요.': 'Add a task to begin.',
    '하루': 'Day',
    '1주': '1 week',
    '2주 보기': '2-week view',
    '한 달': 'Month',
    '하루 보기': 'Day view',
    '1주 보기': 'Week view',
    '한 달 보기': 'Month view',
  },
  'ja': {
    '작은 발자국': '小さな足あと',
    '언어': '言語',
    '기기 설정': '端末の言語',
    '계정 및 클라우드 기능': 'アカウントとクラウド機能',
    '로그인하지 않아도 지금처럼 모든 기본 기능을 사용할 수 있으며, 할 일은 기기에 저장됩니다.':
        'ログインしなくても基本機能を利用でき、タスクは端末に保存されます。',
    '로그인하면 앞으로 Google 캘린더 연동, 외부 AI 일정 등록, 공동 챌린지와 클라우드 동기화를 사용할 수 있습니다.':
        'ログインすると、今後Googleカレンダー連携、外部AIからの予定登録、共同チャレンジ、クラウド同期を利用できます。',
    '현재 일정은 계속 기기에 저장됩니다. 클라우드 동기화는 다음 단계에서 연결합니다.':
        '現在のタスクは引き続き端末に保存されます。クラウド同期は次の段階で接続します。',
    'Google로 로그인': 'Googleでログイン',
    'Google 로그인을 시작하지 못했습니다.': 'Googleログインを開始できませんでした。',
    '로그인됨': 'ログイン済み',
    '로그아웃': 'ログアウト',
    '현재 일정은 기기에 저장됩니다. 원할 때 클라우드 동기화를 시작할 수 있습니다.':
        '現在のタスクは端末に保存されています。必要なときにクラウド同期を開始できます。',
    '클라우드 동기화 시작': 'クラウド同期を開始',
    '클라우드 동기화 사용 중': 'クラウド同期中',
    '동기화 준비 중': '同期の準備中',
    '마지막 동기화: 방금 전': '最終同期：たった今',
    '클라우드 동기화를 시작했습니다.': 'クラウド同期を開始しました。',
    '클라우드 연결을 확인하지 못했습니다.': 'クラウド接続を確認できませんでした。',
    '클라우드에 기존 일정이 있어 자동으로 덮어쓰지 않았습니다.': 'クラウドに既存のタスクがあるため、自動的に上書きしませんでした。',
    '기기에는 저장했지만 클라우드 동기화에 실패했습니다.': '端末には保存しましたが、クラウド同期に失敗しました。',
    '기기에 저장됨 · 동기화 대기': '端末に保存済み・同期待ち',
    '인터넷 연결 시 다시 동기화합니다.': '接続時に同期を再試行します。',
    '지금 동기화': '今すぐ同期',
    '할 일 동기화': 'タスクを同期',
    '앱 할 일 동기화': 'アプリのタスクを同期',
    'Google 일정 새로고침': 'Googleの予定を更新',
    'Supabase 할 일 동기화': 'Supabaseとタスクを同期',
    '클라우드 백업 및 기기 간 동기화': 'クラウド保存・端末間同期',
    '할 일 클라우드 동기화': 'タスクをクラウド同期',
    'Google Calendar 동기화': 'Google Calendarを同期',
    'Google Calendar 동기화 중입니다.': 'Google Calendarを同期しています…',
    '최신 상태입니다. 변경된 일정이 없습니다.': '最新の状態です。変更された予定はありません。',
    '아직 동기화하지 않음': 'まだ同期していません',
    '다른 캘린더 앱에서 만든 일정은 Google Calendar에 반영되기까지 시간이 걸릴 수 있습니다. 일정이 보이지 않으면 Google Calendar 앱에서 먼저 확인한 뒤 잠시 후 다시 동기화해 주세요.':
        '他のカレンダーアプリで作成した予定は、Google Calendarへの反映に時間がかかる場合があります。表示されない場合はGoogle Calendarアプリで確認し、しばらくしてから再同期してください。',
    'Calendar 연결됨': 'カレンダー接続済み',
    'Calendar 연결 필요': 'カレンダー接続が必要',
    'Google Calendar 다시 연결': 'Google Calendarを再接続',
    '할 일 동기화는 이 앱의 할 일과 완료 상태를 클라우드에 저장하고 다른 기기와 맞춥니다. Google Calendar 일정은 가져오지 않습니다.':
        'タスク同期は、このアプリのタスクと完了状態をクラウドに保存し、他の端末と同期します。Google Calendarの予定は読み込みません。',
    '할 일 동기화는 이 앱의 할 일과 완료 상태를 Supabase에 저장하고 다른 기기와 맞춥니다. Google Calendar 일정과는 별개입니다.':
        'タスク同期は、このアプリのタスクと完了状態をSupabaseに保存し、他の端末と同期します。Google Calendarとは別の機能です。',
    '할 일 동기화를 완료했습니다. Google Calendar 일정은 ‘캘린더 일정 불러오기’를 이용해 주세요.':
        'タスク同期が完了しました。Google Calendarの予定は「カレンダー予定を読み込む」を使用してください。',
    '휴대폰 캘린더 앱이 위에 표시된 Google 계정의 일정을 보여주는지 먼저 확인해 주세요.':
        '端末のカレンダーが、上に表示されたGoogleアカウントの予定を表示しているか確認してください。',
    '연동된 일정은 Google Calendar에서 삭제한 뒤 ‘캘린더 일정 불러오기’를 다시 누르면 앱에서도 사라집니다.':
        '連携した予定はGoogle Calendarで削除し、「カレンダー予定を読み込む」を再度押すとアプリからも消えます。',
    'Google 일정은 앱을 열 때 자동으로 다시 표시됩니다. 미션으로 추가한 항목만 성장 기록과 완료 체크에 반영됩니다.':
        'Googleの予定はアプリを開くと自動的に再表示されます。完了チェックと成長記録に反映されるのは、ミッションに追加した予定だけです。',
    '일정을 미션으로 추가하면 독립된 할 일이 됩니다. 이후 Google 일정을 삭제해도 미션은 유지되며 앱에서 수정하거나 삭제할 수 있습니다.':
        '予定をミッションに追加すると独立したタスクになります。Googleの予定を削除しても残り、アプリで編集・削除できます。',
    'Google Calendar': 'Google Calendar',
    'Google Calendar 권한 화면을 열었습니다.': 'Google Calendarの権限画面を開きました。',
    'Google Calendar 연결을 시작하지 못했습니다.': 'Google Calendarへの接続を開始できませんでした。',
    'Google Calendar 연결이 필요합니다.': 'Google Calendarへの接続が必要です。',
    '종일': '終日',
    '오늘의 미션': '今日のミッション',
    '오늘의 일정': '今日の予定',
    '연결된 미션': '連携済みミッション',
    '제목 없는 미션': '無題のミッション',
    '이미 미션으로 추가된 일정입니다.': 'この予定はすでにミッションに追加されています。',
    '일정을 미션으로 추가했습니다.': '予定をミッションに追加しました。',
    '계정 삭제': 'アカウントを削除',
    '계정을 삭제할까요?': 'アカウントを削除しますか？',
    '클라우드 계정과 클라우드 일정이 영구 삭제됩니다. 이 기기에 저장된 일정은 유지됩니다.':
        'クラウドアカウントとクラウドのタスクは完全に削除されます。端末に保存されたタスクは残ります。',
    '계정 삭제를 완료하지 못했습니다.': 'アカウントを削除できませんでした。',
    '동기화를 완료했습니다.': '同期が完了しました。',
    '동기화를 완료하지 못했습니다. 다시 시도해 주세요.': '同期を完了できませんでした。もう一度お試しください。',
    '한국어': '韓国語',
    '영어': '英語',
    '일본어': '日本語',
    '스페인어': 'スペイン語',
    '주 시작 요일': '週の開始曜日',
    '일요일 시작': '日曜日から',
    '월요일 시작': '月曜日から',
    '달력 보기 기간': 'カレンダーの表示期間',
    '오늘': '今日',
    '취소': 'キャンセル',
    '닫기': '閉じる',
    '추가': '追加',
    '저장': '保存',
    '이전': '前へ',
    '다음': '次へ',
    '소리 끄기': 'ミュート',
    '소리 켜기': 'サウンドをオン',
    '날짜 찾아가기': '日付へ移動',
    '2주': '2週間',
    '월': '月',
    '12개월': '12か月',
    '연도': '年',
    '선택': '選択',
    '적용': '適用',
    '삭제': '削除',
    '수정': '編集',
    '할 일 추가': 'タスクを追加',
    '할 일 수정': 'タスクを編集',
    '무엇을 시도해 볼까요?': '何に挑戦しますか？',
    '조금 더 구체적으로 만들어 볼까요?': 'もう少し具体的にしてみませんか？',
    '작은 행동으로 바꾸면 시작하기 쉬워요. 제안을 선택하거나 그대로 저장할 수 있어요.':
        '小さな行動にすると始めやすくなります。提案を選ぶか、そのまま保存できます。',
    '중요도': '優先度',
    '일반': '通常',
    '중요': '重要',
    '긴급': '緊急',
    '반복': '繰り返し',
    '반복 없음': '繰り返さない',
    '매일': '毎日',
    '평일': '平日',
    '매주': '毎週',
    '매월': '毎月',
    '반복 상세 설정': '繰り返しの詳細設定',
    '반복 간격': '繰り返し間隔',
    '반복할 요일': '繰り返す曜日',
    '반복 종료': '繰り返し終了',
    '계속': '継続',
    '횟수': '回数',
    '날짜': '日付',
    '종료 날짜 없이 계속 반복됩니다.': '終了日なしで繰り返します。',
    '총 반복 횟수': '合計回数',
    '종료 날짜': '終了日',
    '종료 날짜 미선택': '終了日未選択',
    '종료 없음': '終了なし',
    '평일 매일': '平日毎日',
    '이번 일정만': 'この予定のみ',
    '이번 및 이후': 'この予定以降',
    '모든 반복 일정': 'すべての繰り返し予定',
    '선택한 날짜 한 번에만 적용': '選択した日付のみに適用',
    '선택한 날짜부터 앞으로 적용': '選択した日付以降に適用',
    '과거와 미래 전체에 적용': '過去と未来のすべてに適用',
    '나의 기록': '記録',
    '아직 기록이 없습니다.': 'まだ記録がありません。',
    '기록 없음': '記録なし',
    '일': '日',
    '주': '週',
    '년': '年',
    '최근 7일': '最近7日',
    '최근 8주': '最近8週間',
    '최근 12개월': '最近12か月',
    '최근 5년': '最近5年',
    '달력으로 돌아가기': 'カレンダーに戻る',
    '달성률은 해당 기간에 예정된 할 일 중 완료한 비율입니다. 할 일이 없는 기간은 기록 없음으로 표시됩니다.':
        '達成率は、その期間に予定されたタスクのうち完了した割合です。タスクがない期間は記録なしと表示されます。',
    '나의 성장 여행': '成長の旅',
    '성장과 여행 보기': '成長の旅を見る',
    '목적지': '目的地',
    '여행 준비 중': '旅の準備中',
    '잠시 숨 고르는 중': 'ひと休み中',
    '천천히 출발하는 중': 'ゆっくり出発中',
    '힘차게 걷는 중': '力強く前進中',
    '목표에 가까워지는 중': '目標に近づいています',
    '최상의 컨디션': '最高のコンディション',
    '출발': '出発',
    '정글 입구': 'ジャングルの入口',
    '깊은 정글': '深いジャングル',
    '잊힌 유적': '忘れられた遺跡',
    '빛의 신전': '光の神殿',
    '월요일': '月曜日',
    '화요일': '火曜日',
    '수요일': '水曜日',
    '목요일': '木曜日',
    '금요일': '金曜日',
    '토요일': '土曜日',
    '일요일': '日曜日',
    '이번 주': '今週',
    '이번 달': '今月',
    '올해': '今年',
    '일마다': '日ごと',
    '주마다': '週ごと',
    '개월마다': 'か月ごと',
    '개인정보처리방침': 'プライバシーポリシー',
    '로그인하지 않으면 할 일과 설정은 기기 내부에만 저장됩니다. Google 로그인을 선택하면 인증에 필요한 계정 정보가 Supabase와 Google에 전송되며, 클라우드 동기화를 시작하면 일정이 Supabase에 저장됩니다.':
        'ログインしない場合、タスクと設定は端末内に保存されます。Googleログインでは認証に必要な情報がSupabaseとGoogleへ送信され、クラウド同期を開始するとタスクがSupabaseに保存されます。',
    '확인': '確認',
    '원문 보기': '全文を見る',
    '더보기': 'その他',
    '날짜 선택': '日付を選択',
    '이전 주': '前の週',
    '다음 주': '次の週',
    '할 일을 추가해 보세요.': 'タスクを追加してみましょう。',
    '하루': '日',
    '1주': '1週間',
    '2주 보기': '2週間表示',
    '한 달': '月',
    '하루 보기': '日表示',
    '1주 보기': '週表示',
    '한 달 보기': '月表示',
  },
  'es': {
    '작은 발자국': 'Pequeños Pasos',
    '언어': 'Idioma',
    '기기 설정': 'Idioma del dispositivo',
    '계정 및 클라우드 기능': 'Cuenta y funciones en la nube',
    '로그인하지 않아도 지금처럼 모든 기본 기능을 사용할 수 있으며, 할 일은 기기에 저장됩니다.':
        'Puedes usar todas las funciones básicas sin iniciar sesión. Las tareas se guardan en este dispositivo.',
    '로그인하면 앞으로 Google 캘린더 연동, 외부 AI 일정 등록, 공동 챌린지와 클라우드 동기화를 사용할 수 있습니다.':
        'Al iniciar sesión podrás usar Google Calendar, registro desde IA externa, retos compartidos y sincronización en la nube cuando estén disponibles.',
    '현재 일정은 계속 기기에 저장됩니다. 클라우드 동기화는 다음 단계에서 연결합니다.':
        'Las tareas actuales siguen guardadas en este dispositivo. La sincronización se conectará en el siguiente paso.',
    'Google로 로그인': 'Iniciar sesión con Google',
    'Google 로그인을 시작하지 못했습니다.': 'No se pudo iniciar sesión con Google.',
    '로그인됨': 'Sesión iniciada',
    '로그아웃': 'Cerrar sesión',
    '현재 일정은 기기에 저장됩니다. 원할 때 클라우드 동기화를 시작할 수 있습니다.':
        'Las tareas se guardan en este dispositivo. Puedes iniciar la sincronización cuando quieras.',
    '클라우드 동기화 시작': 'Iniciar sincronización',
    '클라우드 동기화 사용 중': 'Sincronización activada',
    '동기화 준비 중': 'Preparando la sincronización',
    '마지막 동기화: 방금 전': 'Última sincronización: ahora',
    '클라우드 동기화를 시작했습니다.': 'Se inició la sincronización.',
    '클라우드 연결을 확인하지 못했습니다.': 'No se pudo conectar con la nube.',
    '클라우드에 기존 일정이 있어 자동으로 덮어쓰지 않았습니다.':
        'Ya hay tareas en la nube, por lo que no se sobrescribió nada automáticamente.',
    '기기에는 저장했지만 클라우드 동기화에 실패했습니다.':
        'Se guardó en el dispositivo, pero falló la sincronización.',
    '기기에 저장됨 · 동기화 대기': 'Guardado en el dispositivo · Pendiente',
    '인터넷 연결 시 다시 동기화합니다.': 'Se volverá a sincronizar cuando haya conexión.',
    '지금 동기화': 'Sincronizar ahora',
    '할 일 동기화': 'Sincronizar tareas',
    '앱 할 일 동기화': 'Sincronizar tareas de la app',
    'Google 일정 새로고침': 'Actualizar eventos de Google',
    'Supabase 할 일 동기화': 'Sincronizar tareas con Supabase',
    '클라우드 백업 및 기기 간 동기화':
        'Copia en la nube y sincronización entre dispositivos',
    '할 일 클라우드 동기화': 'Sincronizar tareas en la nube',
    'Google Calendar 동기화': 'Sincronizar Google Calendar',
    'Google Calendar 동기화 중입니다.': 'Sincronizando Google Calendar…',
    '최신 상태입니다. 변경된 일정이 없습니다.':
        'Todo está actualizado. No hay eventos modificados.',
    '아직 동기화하지 않음': 'Aún no se ha sincronizado',
    '다른 캘린더 앱에서 만든 일정은 Google Calendar에 반영되기까지 시간이 걸릴 수 있습니다. 일정이 보이지 않으면 Google Calendar 앱에서 먼저 확인한 뒤 잠시 후 다시 동기화해 주세요.':
        'Los eventos creados en otra aplicación pueden tardar en llegar a Google Calendar. Si falta alguno, compruébalo en Google Calendar y vuelve a sincronizar después.',
    'Calendar 연결됨': 'Calendario conectado',
    'Calendar 연결 필요': 'Se requiere conectar el calendario',
    'Google Calendar 다시 연결': 'Volver a conectar Google Calendar',
    '할 일 동기화는 이 앱의 할 일과 완료 상태를 클라우드에 저장하고 다른 기기와 맞춥니다. Google Calendar 일정은 가져오지 않습니다.':
        'La sincronización guarda las tareas y su estado de finalización en la nube y los mantiene iguales en otros dispositivos. No importa eventos de Google Calendar.',
    '할 일 동기화는 이 앱의 할 일과 완료 상태를 Supabase에 저장하고 다른 기기와 맞춥니다. Google Calendar 일정과는 별개입니다.':
        'La sincronización guarda las tareas y su estado en Supabase y las mantiene iguales en otros dispositivos. Es independiente de Google Calendar.',
    '할 일 동기화를 완료했습니다. Google Calendar 일정은 ‘캘린더 일정 불러오기’를 이용해 주세요.':
        'La sincronización de tareas terminó. Usa “Importar eventos” para los eventos de Google Calendar.',
    '휴대폰 캘린더 앱이 위에 표시된 Google 계정의 일정을 보여주는지 먼저 확인해 주세요.':
        'Primero comprueba que el calendario del teléfono muestre los eventos de la cuenta de Google indicada arriba.',
    '연동된 일정은 Google Calendar에서 삭제한 뒤 ‘캘린더 일정 불러오기’를 다시 누르면 앱에서도 사라집니다.':
        'Elimina el evento en Google Calendar y vuelve a pulsar “Importar eventos” para quitarlo de la aplicación.',
    'Google 일정은 앱을 열 때 자동으로 다시 표시됩니다. 미션으로 추가한 항목만 성장 기록과 완료 체크에 반영됩니다.':
        'Los eventos de Google reaparecen automáticamente al abrir la app. Solo los eventos añadidos como misiones cuentan para completar tareas y progresar.',
    '일정을 미션으로 추가하면 독립된 할 일이 됩니다. 이후 Google 일정을 삭제해도 미션은 유지되며 앱에서 수정하거나 삭제할 수 있습니다.':
        'Al añadir un evento como misión se convierte en una tarea independiente. Permanece aunque elimines el evento de Google y puedes editarla o borrarla aquí.',
    'Google Calendar': 'Google Calendar',
    'Google Calendar 권한 화면을 열었습니다.':
        'Se abrió la pantalla de permisos de Google Calendar.',
    'Google Calendar 연결을 시작하지 못했습니다.':
        'No se pudo iniciar la conexión con Google Calendar.',
    'Google Calendar 연결이 필요합니다.': 'Es necesario conectar Google Calendar.',
    '종일': 'Todo el día',
    '오늘의 미션': 'Misiones de hoy',
    '오늘의 일정': 'Eventos de hoy',
    '연결된 미션': 'Misiones vinculadas',
    '제목 없는 미션': 'Misión sin título',
    '이미 미션으로 추가된 일정입니다.': 'Este evento ya se añadió como misión.',
    '일정을 미션으로 추가했습니다.': 'Evento añadido como misión.',
    '계정 삭제': 'Eliminar cuenta',
    '계정을 삭제할까요?': '¿Quieres eliminar tu cuenta?',
    '클라우드 계정과 클라우드 일정이 영구 삭제됩니다. 이 기기에 저장된 일정은 유지됩니다.':
        'Tu cuenta y tus tareas en la nube se eliminarán permanentemente. Las tareas guardadas en este dispositivo permanecerán.',
    '계정 삭제를 완료하지 못했습니다.': 'No se pudo eliminar la cuenta.',
    '동기화를 완료했습니다.': 'Sincronización completada.',
    '동기화를 완료하지 못했습니다. 다시 시도해 주세요.':
        'No se pudo completar la sincronización. Inténtalo de nuevo.',
    '한국어': 'Coreano',
    '영어': 'Inglés',
    '일본어': 'Japonés',
    '스페인어': 'Español',
    '주 시작 요일': 'Primer día de la semana',
    '일요일 시작': 'Comenzar el domingo',
    '월요일 시작': 'Comenzar el lunes',
    '달력 보기 기간': 'Rango del calendario',
    '오늘': 'Hoy',
    '취소': 'Cancelar',
    '닫기': 'Cerrar',
    '추가': 'Añadir',
    '저장': 'Guardar',
    '이전': 'Anterior',
    '다음': 'Siguiente',
    '소리 끄기': 'Silenciar',
    '소리 켜기': 'Activar sonido',
    '날짜 찾아가기': 'Ir a una fecha',
    '2주': '2 semanas',
    '월': 'Mes',
    '12개월': '12 meses',
    '연도': 'Año',
    '선택': 'Seleccionar',
    '적용': 'Aplicar',
    '삭제': 'Eliminar',
    '수정': 'Editar',
    '할 일 추가': 'Añadir tarea',
    '할 일 수정': 'Editar tarea',
    '무엇을 시도해 볼까요?': '¿Qué quieres intentar?',
    '조금 더 구체적으로 만들어 볼까요?': '¿Quieres hacerlo un poco más específico?',
    '작은 행동으로 바꾸면 시작하기 쉬워요. 제안을 선택하거나 그대로 저장할 수 있어요.':
        'Una acción pequeña puede ser más fácil de empezar. Elige una sugerencia o guárdala tal como está.',
    '중요도': 'Prioridad',
    '일반': 'Normal',
    '중요': 'Importante',
    '긴급': 'Urgente',
    '반복': 'Repetir',
    '반복 없음': 'No repetir',
    '매일': 'Diariamente',
    '평일': 'Días laborables',
    '매주': 'Semanalmente',
    '매월': 'Mensualmente',
    '반복 상세 설정': 'Configuración de repetición',
    '반복 간격': 'Intervalo de repetición',
    '반복할 요일': 'Repetir los días',
    '반복 종료': 'Finaliza',
    '계속': 'Nunca',
    '횟수': 'Cantidad',
    '날짜': 'Fecha',
    '종료 날짜 없이 계속 반복됩니다.': 'Se repite sin fecha de finalización.',
    '총 반복 횟수': 'Número total',
    '종료 날짜': 'Fecha de finalización',
    '종료 날짜 미선택': 'Sin fecha de finalización',
    '종료 없음': 'Sin finalización',
    '평일 매일': 'Cada día laborable',
    '이번 일정만': 'Solo este evento',
    '이번 및 이후': 'Este y los siguientes',
    '모든 반복 일정': 'Todos los eventos de la serie',
    '선택한 날짜 한 번에만 적용': 'Aplicar solo a la fecha seleccionada',
    '선택한 날짜부터 앞으로 적용': 'Aplicar desde la fecha seleccionada',
    '과거와 미래 전체에 적용': 'Aplicar a todos los eventos pasados y futuros',
    '나의 기록': 'Mis registros',
    '아직 기록이 없습니다.': 'Aún no hay registros.',
    '기록 없음': 'Sin registros',
    '일': 'Día',
    '주': 'Semana',
    '년': 'Año',
    '최근 7일': 'Últimos 7 días',
    '최근 8주': 'Últimas 8 semanas',
    '최근 12개월': 'Últimos 12 meses',
    '최근 5년': 'Últimos 5 años',
    '달력으로 돌아가기': 'Volver al calendario',
    '달성률은 해당 기간에 예정된 할 일 중 완료한 비율입니다. 할 일이 없는 기간은 기록 없음으로 표시됩니다.':
        'La tasa de finalización es el porcentaje de tareas programadas completadas. Los períodos sin tareas se muestran sin registros.',
    '나의 성장 여행': 'Mi viaje de crecimiento',
    '성장과 여행 보기': 'Ver el viaje de crecimiento',
    '목적지': 'Destino',
    '여행 준비 중': 'Preparando el viaje',
    '잠시 숨 고르는 중': 'Tomando un breve descanso',
    '천천히 출발하는 중': 'Empezando poco a poco',
    '힘차게 걷는 중': 'Avanzando con fuerza',
    '목표에 가까워지는 중': 'Acercándose al objetivo',
    '최상의 컨디션': 'En excelente condición',
    '출발': 'Inicio',
    '정글 입구': 'Entrada de la selva',
    '깊은 정글': 'Selva profunda',
    '잊힌 유적': 'Ruinas olvidadas',
    '빛의 신전': 'Templo de la luz',
    '월요일': 'Lunes',
    '화요일': 'Martes',
    '수요일': 'Miércoles',
    '목요일': 'Jueves',
    '금요일': 'Viernes',
    '토요일': 'Sábado',
    '일요일': 'Domingo',
    '이번 주': 'Esta semana',
    '이번 달': 'Este mes',
    '올해': 'Este año',
    '일마다': 'días',
    '주마다': 'semanas',
    '개월마다': 'meses',
    '개인정보처리방침': 'Política de privacidad',
    '로그인하지 않으면 할 일과 설정은 기기 내부에만 저장됩니다. Google 로그인을 선택하면 인증에 필요한 계정 정보가 Supabase와 Google에 전송되며, 클라우드 동기화를 시작하면 일정이 Supabase에 저장됩니다.':
        'Sin iniciar sesión, las tareas y los ajustes quedan en el dispositivo. Google recibe los datos necesarios para autenticarte y, al iniciar la sincronización, las tareas se guardan en Supabase.',
    '확인': 'Aceptar',
    '원문 보기': 'Ver política completa',
    '더보기': 'Más opciones',
    '날짜 선택': 'Seleccionar fecha',
    '이전 주': 'Semana anterior',
    '다음 주': 'Semana siguiente',
    '할 일을 추가해 보세요.': 'Añade una tarea para comenzar.',
    '하루': 'Día',
    '1주': '1 semana',
    '2주 보기': 'Vista de 2 semanas',
    '한 달': 'Mes',
    '하루 보기': 'Vista diaria',
    '1주 보기': 'Vista semanal',
    '한 달 보기': 'Vista mensual',
  },
};

enum Priority { normal, important, urgent }

enum RepeatRule { none, daily, weekdays, weekly, monthly }

enum RepeatEndType { never, count, date }

enum RepeatEditScope { single, following, all }

enum DateNavigationLevel { fortnight, month, months, year }

enum RecordRange { day, week, month, year }

enum PortraitCalendarView { day, week, twoWeeks, month }

class _PeriodStat {
  const _PeriodStat({
    required this.label,
    required this.scheduled,
    required this.completed,
    this.isCurrent = false,
  });

  final String label;
  final int scheduled;
  final int completed;
  final bool isCurrent;

  double? get rate => scheduled == 0 ? null : completed / scheduled;
}

class TodoItem {
  TodoItem({
    required this.id,
    required this.title,
    required this.date,
    this.done = false,
    this.priority = Priority.normal,
    this.repeatRule = RepeatRule.none,
    this.seriesId,
    this.repeatInterval = 1,
    Set<int>? repeatWeekdays,
    this.repeatEndType = RepeatEndType.never,
    this.repeatCount,
    this.repeatEndDate,
    Set<String>? completedDates,
    Set<String>? excludedDates,
    this.templateId,
    this.dynamicRecurrence = false,
    this.calendarEventId,
    DateTime? updatedAt,
    Map<String, dynamic>? dateChanges,
  }) : repeatWeekdays = repeatWeekdays ?? <int>{},
       completedDates = completedDates ?? <String>{},
       excludedDates = excludedDates ?? <String>{},
       updatedAt = (updatedAt ?? DateTime.now()).toUtc(),
       dateChanges = dateChanges ?? {};

  final String id;
  String title;
  DateTime date;
  bool done;
  Priority priority;
  RepeatRule repeatRule;
  String? seriesId;
  int repeatInterval;
  Set<int> repeatWeekdays;
  RepeatEndType repeatEndType;
  int? repeatCount;
  DateTime? repeatEndDate;
  Set<String> completedDates;
  Set<String> excludedDates;
  String? templateId;
  bool dynamicRecurrence;
  String? calendarEventId;
  DateTime updatedAt;
  Map<String, dynamic> dateChanges;

  bool get isRecurringTemplate => dynamicRecurrence && templateId == null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'date': date.toIso8601String(),
    'done': done,
    'priority': priority.name,
    'repeatRule': repeatRule.name,
    'seriesId': seriesId,
    'repeatInterval': repeatInterval,
    'repeatWeekdays': repeatWeekdays.toList(),
    'repeatEndType': repeatEndType.name,
    'repeatCount': repeatCount,
    'repeatEndDate': repeatEndDate?.toIso8601String(),
    'completedDates': completedDates.toList(),
    'excludedDates': excludedDates.toList(),
    'templateId': templateId,
    'dynamicRecurrence': dynamicRecurrence,
    'calendarEventId': calendarEventId,
    'updatedAt': updatedAt.toIso8601String(),
    'dateChanges': dateChanges,
  };

  factory TodoItem.fromJson(Map<String, dynamic> json) => TodoItem(
    id: json['id'] as String,
    title: json['title'] as String,
    date: DateTime.parse(json['date'] as String),
    done: json['done'] as bool? ?? false,
    priority: Priority.values.firstWhere(
      (value) => value.name == json['priority'],
      orElse: () => Priority.normal,
    ),
    repeatRule: RepeatRule.values.firstWhere(
      (value) => value.name == json['repeatRule'],
      orElse: () => RepeatRule.none,
    ),
    seriesId: json['seriesId'] as String?,
    repeatInterval: json['repeatInterval'] as int? ?? 1,
    repeatWeekdays: (json['repeatWeekdays'] as List<dynamic>? ?? const [])
        .cast<int>()
        .toSet(),
    repeatEndType: RepeatEndType.values.firstWhere(
      (value) => value.name == json['repeatEndType'],
      orElse: () => RepeatEndType.never,
    ),
    repeatCount: json['repeatCount'] as int?,
    repeatEndDate: json['repeatEndDate'] == null
        ? null
        : DateTime.parse(json['repeatEndDate'] as String),
    completedDates: (json['completedDates'] as List<dynamic>? ?? const [])
        .cast<String>()
        .toSet(),
    excludedDates: (json['excludedDates'] as List<dynamic>? ?? const [])
        .cast<String>()
        .toSet(),
    templateId: json['templateId'] as String?,
    dynamicRecurrence: json['dynamicRecurrence'] as bool? ?? false,
    calendarEventId: json['calendarEventId'] as String?,
    updatedAt: json['updatedAt'] == null
        ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
        : DateTime.parse(json['updatedAt'] as String),
    dateChanges: Map<String, dynamic>.from(json['dateChanges'] as Map? ?? {}),
  );
}

int _calendarDayDistance(DateTime start, DateTime end) => DateTime.utc(
  end.year,
  end.month,
  end.day,
).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

int _daysInCalendarMonth(int year, int month) =>
    DateTime.utc(year, month + 1, 0).day;

int _matchingDaysInPartialWeek(
  DateTime blockStart,
  DateTime candidate,
  Set<int> weekdays,
) {
  var count = 0;
  final days = _calendarDayDistance(blockStart, candidate);
  for (var offset = 0; offset <= days; offset++) {
    final weekday = DateTime.utc(
      blockStart.year,
      blockStart.month,
      blockStart.day + offset,
    ).weekday;
    if (weekdays.contains(weekday)) count++;
  }
  return count;
}

int? _recurrenceOccurrenceNumber(
  TodoItem template,
  DateTime date,
  DateTime start,
) {
  final interval = math.max(1, template.repeatInterval);
  final days = _calendarDayDistance(start, date);
  return switch (template.repeatRule) {
    RepeatRule.none => _sameCalendarDay(start, date) ? 1 : null,
    RepeatRule.daily => days % interval == 0 ? days ~/ interval + 1 : null,
    RepeatRule.weekdays => () {
      final block = days ~/ 7;
      if (date.weekday > DateTime.friday || block % interval != 0) {
        return null;
      }
      final priorActiveBlocks = block ~/ interval;
      final blockStart = DateTime.utc(
        start.year,
        start.month,
        start.day + block * 7,
      );
      return priorActiveBlocks * 5 +
          _matchingDaysInPartialWeek(blockStart, date, const {
            DateTime.monday,
            DateTime.tuesday,
            DateTime.wednesday,
            DateTime.thursday,
            DateTime.friday,
          });
    }(),
    RepeatRule.weekly => () {
      final block = days ~/ 7;
      if (block % interval != 0) return null;
      final weekdays = template.repeatWeekdays.isEmpty
          ? {start.weekday}
          : template.repeatWeekdays;
      if (!weekdays.contains(date.weekday)) return null;
      final priorActiveBlocks = block ~/ interval;
      final blockStart = DateTime.utc(
        start.year,
        start.month,
        start.day + block * 7,
      );
      return priorActiveBlocks * weekdays.length +
          _matchingDaysInPartialWeek(blockStart, date, weekdays);
    }(),
    RepeatRule.monthly => () {
      final months = (date.year - start.year) * 12 + date.month - start.month;
      if (months % interval != 0 ||
          date.day !=
              math.min(
                start.day,
                _daysInCalendarMonth(date.year, date.month),
              )) {
        return null;
      }
      return months ~/ interval + 1;
    }(),
  };
}

bool _sameCalendarDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

@visibleForTesting
bool todoOccursOn(TodoItem template, DateTime candidate) {
  final date = DateTime.utc(candidate.year, candidate.month, candidate.day);
  final start = DateTime.utc(
    template.date.year,
    template.date.month,
    template.date.day,
  );
  if (date.isBefore(start) ||
      template.excludedDates.contains(
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}',
      )) {
    return false;
  }
  final endDate = template.repeatEndDate;
  if (template.repeatEndType == RepeatEndType.date &&
      endDate != null &&
      date.isAfter(DateTime.utc(endDate.year, endDate.month, endDate.day))) {
    return false;
  }

  final occurrence = _recurrenceOccurrenceNumber(template, date, start);
  if (occurrence == null) return false;
  return template.repeatEndType != RepeatEndType.count ||
      template.repeatCount == null ||
      occurrence <= template.repeatCount!;
}

abstract interface class TodoStore {
  Future<List<TodoItem>> load();

  Future<void> save(List<TodoItem> items);
}

abstract interface class MergeCapableTodoStore implements TodoStore {
  Future<void> mergeLocalChanges(
    List<TodoItem> localItems, {
    List<TodoTombstone> tombstones = const [],
  });
}

@immutable
class TodoTombstone {
  const TodoTombstone({
    required this.id,
    required this.deletedAt,
    this.syncedToServer = false,
  });

  final String id;
  final DateTime deletedAt;
  final bool syncedToServer;

  Map<String, dynamic> toJson() => {
    'id': id,
    'deletedAt': deletedAt.toUtc().toIso8601String(),
    'syncedToServer': syncedToServer,
  };

  factory TodoTombstone.fromJson(Map<String, dynamic> json) => TodoTombstone(
    id: json['id'] as String,
    deletedAt: DateTime.parse(json['deletedAt'] as String),
    syncedToServer: json['syncedToServer'] as bool? ?? false,
  );

  TodoTombstone markSynced() =>
      TodoTombstone(id: id, deletedAt: deletedAt, syncedToServer: true);
}

List<TodoItem> mergeTodoItemsWithTombstones({
  required List<TodoItem> remoteItems,
  required List<TodoItem> localItems,
  List<TodoTombstone> tombstones = const [],
}) {
  final remoteById = {for (final item in remoteItems) item.id: item};
  final localById = {for (final item in localItems) item.id: item};
  final tombstoneById = {for (final item in tombstones) item.id: item};
  final ids = {...remoteById.keys, ...localById.keys};
  final merged = <TodoItem>[];

  for (final id in ids) {
    final remote = remoteById[id];
    final local = localById[id];
    final newestItemTime = [
      if (remote != null) remote.updatedAt,
      if (local != null) local.updatedAt,
    ].reduce((a, b) => a.isAfter(b) ? a : b);
    final tombstone = tombstoneById[id];
    if (tombstone != null && !tombstone.deletedAt.isBefore(newestItemTime)) {
      continue;
    }
    if (remote == null) {
      merged.add(local!);
      continue;
    }
    if (local == null) {
      merged.add(remote);
      continue;
    }

    final newest = TodoItem.fromJson(
      (local.updatedAt.isAfter(remote.updatedAt) ? local : remote).toJson(),
    );
    newest.dateChanges = {...remote.dateChanges};
    for (final entry in local.dateChanges.entries) {
      final old = newest.dateChanges[entry.key] as Map?;
      final next = entry.value as Map;
      final nextTime = DateTime.parse(next['at'] as String);
      final oldTime = old == null ? null : DateTime.parse(old['at'] as String);
      if (old == null ||
          nextTime.isAfter(oldTime!) ||
          (nextTime.isAtSameMomentAs(oldTime) && next['value'] == false)) {
        newest.dateChanges[entry.key] = next;
      }
    }
    newest.completedDates = {...remote.completedDates, ...local.completedDates};
    newest.excludedDates = {...remote.excludedDates, ...local.excludedDates};
    for (final entry in newest.dateChanges.entries) {
      final target = entry.key.startsWith('c:')
          ? newest.completedDates
          : newest.excludedDates;
      final day = entry.key.substring(2);
      if ((entry.value as Map)['value'] == true) {
        target.add(day);
      } else {
        target.remove(day);
      }
    }
    merged.add(newest);
  }
  return merged;
}

Object? _canonicalJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final key in keys) key: _canonicalJson(value[key])};
  }
  if (value is List) return value.map(_canonicalJson).toList();
  return value;
}

@visibleForTesting
String todoContentFingerprint(TodoItem item) => _todoContentFingerprint(item);

String _todoContentFingerprint(TodoItem item) {
  final repeatWeekdays = item.repeatWeekdays.toList()..sort();
  final completedDates = item.completedDates.toList()..sort();
  final excludedDates = item.excludedDates.toList()..sort();
  final json = Map<String, dynamic>.from(item.toJson())
    ..remove('updatedAt')
    ..['repeatWeekdays'] = repeatWeekdays
    ..['completedDates'] = completedDates
    ..['excludedDates'] = excludedDates;
  return jsonEncode(_canonicalJson(json));
}

/// Identity, never title, determines whether two records are the same task.
/// Reuse conflict resolution so duplicate copies do not discard date toggles.
List<TodoItem> normalizeTodoIdentities(Iterable<TodoItem> items) {
  final byId = <String, TodoItem>{};
  for (final item in items) {
    final previous = byId[item.id];
    byId[item.id] = previous == null
        ? item
        : mergeTodoItemsWithTombstones(
            remoteItems: [previous],
            localItems: [item],
          ).single;
  }
  return byId.values.toList();
}

class LocalTodoStore implements TodoStore {
  static const _key = 'small_steps_todos_v1';
  static const duplicateBackupKey = 'small_steps_todos_duplicate_backup_v1';

  @override
  Future<List<TodoItem>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => TodoItem.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> save(List<TodoItem> items) async {
    final preferences = await SharedPreferences.getInstance();
    // Retain the first on-device duplicate payload before replacing it. This
    // backup stays local and is never uploaded as a task or logged.
    final raw = preferences.getString(_key);
    if (raw != null && !preferences.containsKey(duplicateBackupKey)) {
      try {
        final old = (jsonDecode(raw) as List).cast<Map>();
        if (old.map((row) => row['id']).toSet().length != old.length) {
          await preferences.setString(duplicateBackupKey, raw);
        }
      } on FormatException {
        // An unreadable payload is not evidence of duplicate identities.
      } on TypeError {
        // Ignore legacy payload shapes when checking for a backup.
      }
    }
    await preferences.setString(
      _key,
      jsonEncode(
        normalizeTodoIdentities(items).map((item) => item.toJson()).toList(),
      ),
    );
  }
}

class SupabaseTodoStore implements MergeCapableTodoStore {
  SupabaseTodoStore(this._client);

  final SupabaseClient _client;
  final Map<String, String> _knownFingerprints = {};
  final Map<String, TodoTombstone> _remoteTombstones = {};
  String? _fingerprintUserId;
  static const _requestTimeout = Duration(seconds: 15);

  String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AuthException('Sign-in is required.');
    return id;
  }

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> _toRow(TodoItem item) => {
    'user_id': _userId,
    'id': item.id,
    'title': item.title,
    'scheduled_date': _date(item.date),
    'done': item.done,
    'priority': item.priority.name,
    'repeat_rule': item.repeatRule.name,
    'series_id': item.seriesId,
    'repeat_interval': item.repeatInterval,
    'repeat_weekdays': item.repeatWeekdays.toList()..sort(),
    'repeat_end_type': item.repeatEndType.name,
    'repeat_count': item.repeatCount,
    'repeat_end_date': item.repeatEndDate == null
        ? null
        : _date(item.repeatEndDate!),
    'completed_dates': item.completedDates.toList()..sort(),
    'excluded_dates': item.excludedDates.toList()..sort(),
    'template_id': item.templateId,
    'dynamic_recurrence': item.dynamicRecurrence,
    if (item.calendarEventId != null) 'calendar_event_id': item.calendarEventId,
    'updated_at': item.updatedAt.toIso8601String(),
    'deleted_at': null,
    'date_changes': item.dateChanges,
  };

  String _fingerprint(Map<String, dynamic> row) {
    final comparable = Map<String, dynamic>.from(row)
      ..remove('user_id')
      ..remove('deleted_at');
    return jsonEncode(_canonicalJson(comparable));
  }

  TodoItem _fromRow(Map<String, dynamic> row) => TodoItem(
    id: row['id'] as String,
    title: row['title'] as String,
    date: DateTime.parse(row['scheduled_date'] as String),
    done: row['done'] as bool? ?? false,
    priority: Priority.values.firstWhere(
      (value) => value.name == row['priority'],
      orElse: () => Priority.normal,
    ),
    repeatRule: RepeatRule.values.firstWhere(
      (value) => value.name == row['repeat_rule'],
      orElse: () => RepeatRule.none,
    ),
    seriesId: row['series_id'] as String?,
    repeatInterval: row['repeat_interval'] as int? ?? 1,
    repeatWeekdays: (row['repeat_weekdays'] as List<dynamic>? ?? const [])
        .map((value) => value as int)
        .toSet(),
    repeatEndType: RepeatEndType.values.firstWhere(
      (value) => value.name == row['repeat_end_type'],
      orElse: () => RepeatEndType.never,
    ),
    repeatCount: row['repeat_count'] as int?,
    repeatEndDate: row['repeat_end_date'] == null
        ? null
        : DateTime.parse(row['repeat_end_date'] as String),
    completedDates: (row['completed_dates'] as List<dynamic>? ?? const [])
        .cast<String>()
        .toSet(),
    excludedDates: (row['excluded_dates'] as List<dynamic>? ?? const [])
        .cast<String>()
        .toSet(),
    templateId: row['template_id'] as String?,
    dynamicRecurrence: row['dynamic_recurrence'] as bool? ?? false,
    calendarEventId: row['calendar_event_id'] as String?,
    updatedAt: DateTime.parse(row['updated_at'] as String),
    dateChanges: Map<String, dynamic>.from(row['date_changes'] as Map? ?? {}),
  );

  @override
  Future<List<TodoItem>> load() async {
    final userId = _userId;
    final rows = <Map<String, dynamic>>[];
    String? afterId;
    while (true) {
      var query = _client.from('todos').select().eq('user_id', userId);
      if (afterId != null) query = query.gt('id', afterId);
      final page = await query.order('id').limit(200).timeout(_requestTimeout);
      if (_userId != userId) throw const AuthException('Account changed.');
      rows.addAll(page);
      if (page.isEmpty) break;
      afterId = page.last['id'] as String;
    }
    _fingerprintUserId = userId;
    _remoteTombstones.clear();
    for (final row in rows) {
      if (row['deleted_at'] != null) {
        _remoteTombstones[row['id'] as String] = TodoTombstone(
          id: row['id'] as String,
          deletedAt: DateTime.parse(row['deleted_at'] as String),
          syncedToServer: true,
        );
      }
    }
    final items = rows
        .where((row) => row['deleted_at'] == null)
        .map<TodoItem>((row) => _fromRow(row))
        .toList();
    _knownFingerprints
      ..clear()
      ..addEntries(
        items.map((item) {
          final row = _toRow(item);
          return MapEntry(item.id, _fingerprint(row));
        }),
      );
    return items;
  }

  @override
  Future<void> save(List<TodoItem> items) async {
    final userId = _userId;
    if (_fingerprintUserId != userId) _knownFingerprints.clear();
    final currentRows = {for (final item in items) item.id: _toRow(item)};
    final changedRows = currentRows.entries
        .where(
          (entry) => _knownFingerprints[entry.key] != _fingerprint(entry.value),
        )
        .map((entry) => entry.value)
        .toList();

    if (changedRows.isNotEmpty) {
      await _client
          .from('todos')
          .upsert(changedRows, onConflict: 'user_id,id')
          .timeout(_requestTimeout);
    }
    if (_userId != userId) throw const AuthException('Account changed.');
    _fingerprintUserId = userId;
    _knownFingerprints
      ..clear()
      ..addEntries(
        currentRows.entries.map(
          (entry) => MapEntry(entry.key, _fingerprint(entry.value)),
        ),
      );
  }

  @override
  Future<void> mergeLocalChanges(
    List<TodoItem> localItems, {
    List<TodoTombstone> tombstones = const [],
  }) async {
    final userId = _userId;
    final remoteItems = await load();
    final deletions = {..._remoteTombstones};
    for (final tombstone in tombstones) {
      final old = deletions[tombstone.id];
      if (old == null || tombstone.deletedAt.isAfter(old.deletedAt)) {
        deletions[tombstone.id] = tombstone;
      }
    }
    final merged = mergeTodoItemsWithTombstones(
      remoteItems: remoteItems,
      localItems: localItems,
      tombstones: deletions.values.toList(),
    );
    if (tombstones.isNotEmpty) {
      await _client
          .from('todos')
          .upsert([
            for (final tombstone in tombstones)
              {
                'user_id': _userId,
                'id': tombstone.id,
                'title': 'Deleted todo',
                'scheduled_date': '1970-01-01',
                'updated_at': tombstone.deletedAt.toUtc().toIso8601String(),
                'deleted_at': tombstone.deletedAt.toUtc().toIso8601String(),
              },
          ], onConflict: 'user_id,id')
          .timeout(_requestTimeout);
    }
    if (_userId != userId) throw const AuthException('Account changed.');
    await save(merged);
  }
}

enum TodoMigrationStatus { nothingToMigrate, migrated, destinationNotEmpty }

class TodoMigrationResult {
  const TodoMigrationResult(this.status, {this.itemCount = 0});

  final TodoMigrationStatus status;
  final int itemCount;
}

class _CalendarChanges {
  const _CalendarChanges({
    required this.added,
    required this.updated,
    required this.deleted,
  });

  final int added;
  final int updated;
  final int deleted;

  bool get hasChanges => added > 0 || updated > 0 || deleted > 0;
}

/// Imports the device's existing records when cloud sync is enabled for the
/// first time. Existing destination data is never overwritten automatically.
class TodoStoreMigrator {
  const TodoStoreMigrator();

  Future<TodoMigrationResult> migrateIfDestinationIsEmpty({
    required TodoStore source,
    required TodoStore destination,
  }) async {
    final destinationItems = await destination.load();
    if (destinationItems.isNotEmpty) {
      return TodoMigrationResult(
        TodoMigrationStatus.destinationNotEmpty,
        itemCount: destinationItems.length,
      );
    }

    final sourceItems = await source.load();
    if (sourceItems.isEmpty) {
      return const TodoMigrationResult(TodoMigrationStatus.nothingToMigrate);
    }

    await destination.save(sourceItems);
    return TodoMigrationResult(
      TodoMigrationStatus.migrated,
      itemCount: sourceItems.length,
    );
  }
}

class DiaryPage extends StatefulWidget {
  const DiaryPage({
    super.key,
    this.todoStore,
    this.accountService,
    this.cloudTodoStore,
  });

  final TodoStore? todoStore;
  final CloudAccountService? accountService;
  final TodoStore? cloudTodoStore;

  @override
  State<DiaryPage> createState() => _DiaryPageState();
}

class _DiaryPageState extends State<DiaryPage> with WidgetsBindingObserver {
  static const paper = Color(0xFFF5ECD7);
  static const ink = Color(0xFF40382E);
  static const line = Color(0xFFB8A98C);
  static const _weekStartKey = 'small_steps_week_starts_monday';
  static const _viewWeeksKey = 'small_steps_view_weeks';
  static const _portraitViewKey = 'small_steps_portrait_view';
  static const _cloudSyncKeyPrefix = 'small_steps_cloud_sync_';
  static const _cloudPendingKeyPrefix = 'small_steps_cloud_pending_';
  static const _calendarCacheKeyPrefix = 'small_steps_calendar_events_';
  static const _cloudLastSyncKeyPrefix = 'small_steps_cloud_last_sync_';
  static const _calendarLastSyncKeyPrefix = 'small_steps_calendar_last_sync_';
  static const _todoTombstonesKeyPrefix = 'small_steps_todo_tombstones_';
  static const _tombstoneRetention = Duration(days: 30);

  late final TodoStore _todoStore;
  StreamSubscription<CloudUser?>? _accountSubscription;
  StreamSubscription<bool>? _calendarConnectionSubscription;
  final List<TodoItem> _todos = [];
  final List<CalendarEvent> _calendarEvents = [];
  late DateTime _pageStart;
  late DateTime _portraitSelectedDate;
  bool _loading = true;
  Future<void> _todoOperation = Future<void>.value();
  int _editRevision = 0;

  Future<T> _serializeTodos<T>(Future<T> Function() action) {
    final result = _todoOperation.then((_) => action());
    _todoOperation = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  bool _soundEnabled = true;
  bool _weekStartsMonday = false;
  bool _pageTransitioning = false;
  int _viewWeeks = 2;
  PortraitCalendarView _portraitView = PortraitCalendarView.day;
  double _dragDistance = 0;
  double _horizontalDragDistance = 0;
  CloudUser? _cloudUser;
  bool _cloudSyncEnabled = false;
  bool _cloudSyncing = false;
  bool _cloudSyncPending = false;
  final ValueNotifier<bool> _calendarSyncing = ValueNotifier<bool>(false);
  Future<void>? _calendarSyncOperation;
  DateTime? _lastCloudSyncAt;
  DateTime? _lastCalendarSyncAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _todoStore = widget.todoStore ?? LocalTodoStore();
    _cloudUser = widget.accountService?.currentUser;
    final accountService = widget.accountService;
    if (accountService
        case final GoogleCalendarAuthorizationService calendarService) {
      _calendarConnectionSubscription = calendarService
          .googleCalendarConnectionChanges
          .listen((_) {
            if (mounted) setState(() {});
          });
    }
    _accountSubscription = widget.accountService?.userChanges.listen((user) {
      if (!mounted) return;
      setState(() {
        _cloudUser = user;
        if (user == null) {
          _cloudSyncEnabled = false;
          _cloudSyncPending = false;
          _calendarEvents.clear();
        }
      });
      if (user != null) {
        _restoreCloudSync(user);
        // An OAuth callback emits an auth event. Restore the cached display,
        // but let the user's explicit sync button start the first import so
        // it cannot collide with a hidden background sync.
        _restoreCalendarEvents(user, refreshFromGoogle: false);
      }
    });
    _pageStart = _startOfWeek(DateTime.now());
    _portraitSelectedDate = DateTime.now();
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accountSubscription?.cancel();
    _calendarConnectionSubscription?.cancel();
    _calendarSyncing.dispose();
    super.dispose();
  }

  String _accountMenuLabel(BuildContext context) {
    final user = _cloudUser;
    if (user == null) return context.tr('계정 및 클라우드 기능');
    final name = user.displayName?.trim();
    final identity = name?.isNotEmpty == true ? name! : user.email;
    if (identity == null || identity.isEmpty) return context.tr('로그인됨');
    return '$identity · ${context.tr('로그인됨')}';
  }

  String _cloudSyncPreferenceKey(String userId) =>
      '$_cloudSyncKeyPrefix$userId';

  String _cloudPendingPreferenceKey(String userId) =>
      '$_cloudPendingKeyPrefix$userId';

  String _calendarCacheKey(String userId) => '$_calendarCacheKeyPrefix$userId';

  String _cloudLastSyncKey(String userId) => '$_cloudLastSyncKeyPrefix$userId';

  String _calendarLastSyncKey(String userId) =>
      '$_calendarLastSyncKeyPrefix$userId';

  String _todoTombstonesKey(String userId) =>
      '$_todoTombstonesKeyPrefix$userId';

  List<TodoTombstone> _readTodoTombstones(
    SharedPreferences preferences,
    String userId,
  ) {
    final raw = preferences.getString(_todoTombstonesKey(userId));
    if (raw == null) return const [];
    try {
      final cutoff = DateTime.now().toUtc().subtract(_tombstoneRetention);
      return (jsonDecode(raw) as List<dynamic>)
          .map((item) => TodoTombstone.fromJson(item as Map<String, dynamic>))
          .where(
            (tombstone) =>
                !tombstone.syncedToServer ||
                tombstone.deletedAt.isAfter(cutoff),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writeTodoTombstones(
    SharedPreferences preferences,
    String userId,
    List<TodoTombstone> tombstones,
  ) async {
    await preferences.setString(
      _todoTombstonesKey(userId),
      jsonEncode(tombstones.map((tombstone) => tombstone.toJson()).toList()),
    );
  }

  Future<List<TodoTombstone>> _recordTodoDeletions(
    SharedPreferences preferences,
    String userId,
    Iterable<String> removedIds, {
    DateTime? deletedAt,
  }) async {
    final existing = _readTodoTombstones(preferences, userId);
    final byId = {for (final tombstone in existing) tombstone.id: tombstone};
    final deletionTime = deletedAt ?? DateTime.now().toUtc();
    for (final id in removedIds) {
      byId[id] = TodoTombstone(id: id, deletedAt: deletionTime);
    }
    final result = byId.values.toList();
    await _writeTodoTombstones(preferences, userId, result);
    return result;
  }

  Future<void> _markTodoTombstonesSynced(
    SharedPreferences preferences,
    String userId,
    List<TodoTombstone> tombstones,
  ) async {
    final confirmed = {
      for (final tombstone in tombstones) tombstone.id: tombstone.deletedAt,
    };
    await _writeTodoTombstones(
      preferences,
      userId,
      _readTodoTombstones(preferences, userId)
          .map(
            (tombstone) => confirmed[tombstone.id] == tombstone.deletedAt
                ? tombstone.markSynced()
                : tombstone,
          )
          .toList(),
    );
  }

  DateTime? _readSyncTime(SharedPreferences preferences, String key) {
    final raw = preferences.getString(key);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<DateTime> _recordSyncTime(
    SharedPreferences preferences,
    String key,
  ) async {
    final syncedAt = DateTime.now();
    await preferences.setString(key, syncedAt.toUtc().toIso8601String());
    return syncedAt;
  }

  Future<void> _restoreCalendarEvents(
    CloudUser user, {
    bool refreshFromGoogle = true,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final lastSyncAt = _readSyncTime(
      preferences,
      _calendarLastSyncKey(user.id),
    );
    if (mounted && _cloudUser?.id == user.id) {
      setState(() => _lastCalendarSyncAt = lastSyncAt);
    }
    final raw = preferences.getString(_calendarCacheKey(user.id));
    if (raw != null) {
      try {
        final events = (jsonDecode(raw) as List<dynamic>)
            .map((item) => CalendarEvent.fromJson(item as Map<String, dynamic>))
            .toList();
        if (mounted && _cloudUser?.id == user.id) {
          setState(() {
            _calendarEvents
              ..clear()
              ..addAll(events);
          });
        }
      } catch (_) {
        await preferences.remove(_calendarCacheKey(user.id));
      }
    }
    final accountService = widget.accountService;
    final calendarAuthorizationService =
        accountService is GoogleCalendarAuthorizationService
        ? accountService as GoogleCalendarAuthorizationService
        : null;
    final canRefreshGoogleCalendar =
        calendarAuthorizationService?.isGoogleCalendarConnected == true;
    if (refreshFromGoogle &&
        mounted &&
        _cloudUser?.id == user.id &&
        canRefreshGoogleCalendar) {
      await _syncCalendar(silent: true);
    }
  }

  Future<void> _saveCalendarEvents(
    String userId,
    List<CalendarEvent> events,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _calendarCacheKey(userId),
      jsonEncode(events.map((event) => event.toJson()).toList()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _cloudSyncEnabled) {
      _refreshFromCloud();
    }
  }

  List<CalendarEvent> _calendarEventsFor(DateTime date) =>
      _calendarEvents.where((event) {
        final start = DateTime(
          event.startsAt.toLocal().year,
          event.startsAt.toLocal().month,
          event.startsAt.toLocal().day,
        );
        final localEnd = event.endsAt.toLocal().subtract(
          const Duration(microseconds: 1),
        );
        final end = DateTime(localEnd.year, localEnd.month, localEnd.day);
        final target = DateTime(date.year, date.month, date.day);
        return !target.isBefore(start) && !target.isAfter(end);
      }).toList()..sort((a, b) {
        if (a.allDay != b.allDay) return a.allDay ? 1 : -1;
        return a.startsAt.compareTo(b.startsAt);
      });

  List<CalendarEvent> _visibleCalendarEventsFor(DateTime date) {
    final linkedIds = _todos
        .map((todo) => todo.calendarEventId)
        .whereType<String>()
        .toSet();
    return _calendarEventsFor(date)
        .where(
          (event) =>
              !linkedIds.contains(event.id) &&
              !linkedIds.contains(event.googleEventId),
        )
        .toList();
  }

  CalendarEvent? _calendarEventForTodo(TodoItem todo) {
    final eventId = todo.calendarEventId;
    if (eventId == null) return null;
    for (final event in _calendarEvents) {
      if (event.id == eventId || event.googleEventId == eventId) return event;
    }
    return null;
  }

  String _calendarMissionSourceLabel(CalendarEvent event) {
    final localStart = event.startsAt.toLocal();
    final time = event.allDay
        ? context.tr('종일')
        : MaterialLocalizations.of(
            context,
          ).formatTimeOfDay(TimeOfDay.fromDateTime(localStart));
    return [
      event.calendarName,
      time,
      if (event.location?.trim().isNotEmpty == true) event.location!.trim(),
    ].join(' · ');
  }

  Future<void> _syncCalendar({bool silent = false}) {
    final service = widget.accountService;
    if (_cloudUser == null || service is! CalendarEventService) {
      return Future<void>.value();
    }
    final activeOperation = _calendarSyncOperation;
    if (activeOperation != null) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Google Calendar 동기화 중입니다.'))),
        );
      }
      return activeOperation;
    }
    late final Future<void> operation;
    operation =
        _runCalendarSync(
          service as CalendarEventService,
          silent: silent,
        ).whenComplete(() {
          if (identical(_calendarSyncOperation, operation)) {
            _calendarSyncOperation = null;
          }
        });
    _calendarSyncOperation = operation;
    return operation;
  }

  Future<void> _runCalendarSync(
    CalendarEventService calendarService, {
    required bool silent,
  }) async {
    final syncingUserId = _cloudUser?.id;
    if (syncingUserId == null) return;
    if (mounted) {
      _calendarSyncing.value = true;
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 45),
            content: Text(context.tr('Google Calendar 동기화 중입니다.')),
          ),
        );
      }
    }
    try {
      final now = DateTime.now();
      final result = await calendarService
          .sync(
            timeMin: DateTime(now.year, now.month - 2, 1),
            timeMax: DateTime(now.year, now.month + 13, 1),
            verifyLatest: !silent,
          )
          .timeout(
            const Duration(seconds: 45),
            onTimeout: () => throw const CalendarSyncException(
              'Google Calendar 응답이 지연되고 있습니다. 잠시 후 다시 시도해 주세요.',
            ),
          );
      final events = result.events;
      if (!mounted || _cloudUser?.id != syncingUserId) return;
      final userId = syncingUserId;
      final previousEvents = List<CalendarEvent>.of(_calendarEvents);
      final isFirstSync = _lastCalendarSyncAt == null;
      final changes = _compareCalendarEvents(previousEvents, events);
      await _saveCalendarEvents(userId, events);
      final preferences = await SharedPreferences.getInstance();
      final syncedAt = await _recordSyncTime(
        preferences,
        _calendarLastSyncKey(userId),
      );
      if (!mounted) return;
      setState(() {
        _calendarEvents
          ..clear()
          ..addAll(events);
        _lastCalendarSyncAt = syncedAt;
      });
      if (!silent) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              isFirstSync
                  ? context.calendarInitialSync(events.length)
                  : changes.hasChanges
                  ? context.calendarChangeSummary(
                      added: changes.added,
                      updated: changes.updated,
                      deleted: changes.deleted,
                    )
                  : context.tr('최신 상태입니다. 변경된 일정이 없습니다.'),
            ),
          ),
        );
      }
    } catch (error) {
      if (!silent && mounted) {
        final message = error is CalendarSyncException
            ? error.message
            : error is AuthException
            ? context.tr('Google Calendar 연결이 필요합니다.')
            : context.tr('동기화를 완료하지 못했습니다. 다시 시도해 주세요.');
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) _calendarSyncing.value = false;
    }
  }

  _CalendarChanges _compareCalendarEvents(
    List<CalendarEvent> previous,
    List<CalendarEvent> current,
  ) {
    final previousById = {for (final event in previous) event.id: event};
    final currentById = {for (final event in current) event.id: event};
    final added = currentById.keys
        .where((id) => !previousById.containsKey(id))
        .length;
    final deleted = previousById.keys
        .where((id) => !currentById.containsKey(id))
        .length;
    final updated = currentById.entries.where((entry) {
      final old = previousById[entry.key];
      return old != null &&
          _calendarEventFingerprint(old) !=
              _calendarEventFingerprint(entry.value);
    }).length;
    return _CalendarChanges(added: added, updated: updated, deleted: deleted);
  }

  String _calendarEventFingerprint(CalendarEvent event) => jsonEncode({
    'title': event.title,
    'startsAt': event.startsAt.toUtc().toIso8601String(),
    'endsAt': event.endsAt.toUtc().toIso8601String(),
    'allDay': event.allDay,
    'calendarName': event.calendarName,
    'calendarColor': event.calendarColor,
    'location': event.location,
  });

  Future<void> _addMissionFromCalendarEvent(CalendarEvent event) async {
    if (_todos.any(
      (todo) =>
          todo.calendarEventId == event.id ||
          todo.calendarEventId == event.googleEventId,
    )) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('이미 미션으로 추가된 일정입니다.'))));
      return;
    }
    final localStart = event.startsAt.toLocal();
    final mission = TodoItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: event.title.trim().isEmpty ? context.tr('제목 없는 미션') : event.title,
      date: DateTime(localStart.year, localStart.month, localStart.day),
      calendarEventId: event.id,
    );
    setState(() => _todos.add(mission));
    await _persist();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr('일정을 미션으로 추가했습니다.'))));
  }

  Future<void> _restoreCloudSync(CloudUser user) async {
    final preferences = await SharedPreferences.getInstance();
    final enabled =
        preferences.getBool(_cloudSyncPreferenceKey(user.id)) ?? false;
    final pending =
        preferences.getBool(_cloudPendingPreferenceKey(user.id)) ?? false;
    final lastSyncAt = _readSyncTime(preferences, _cloudLastSyncKey(user.id));
    if (!mounted || _cloudUser?.id != user.id) return;
    setState(() {
      _cloudSyncEnabled = enabled;
      _cloudSyncPending = pending;
      _lastCloudSyncAt = lastSyncAt;
    });
    if (enabled) await _refreshFromCloud();
  }

  Future<void> _load() async {
    final preferences = await SharedPreferences.getInstance();
    var items = await _todoStore.load();
    final user = _cloudUser;
    final cloudStore = widget.cloudTodoStore;
    final syncEnabled =
        user != null &&
        (preferences.getBool(_cloudSyncPreferenceKey(user.id)) ?? false);
    final syncPending =
        user != null &&
        (preferences.getBool(_cloudPendingPreferenceKey(user.id)) ?? false);
    _lastCloudSyncAt = user == null
        ? null
        : _readSyncTime(preferences, _cloudLastSyncKey(user.id));
    if (syncEnabled && !syncPending && cloudStore != null) {
      try {
        final cloudItems = await cloudStore.load();
        // Empty is authoritative too: another device may have deleted all items.
        items = cloudItems;
        await _todoStore.save(items);
        _lastCloudSyncAt = await _recordSyncTime(
          preferences,
          _cloudLastSyncKey(user.id),
        );
      } catch (_) {
        // Keep the device copy available when the network is unavailable.
      }
    }
    if (!mounted) return;
    setState(() {
      _weekStartsMonday = preferences.getBool(_weekStartKey) ?? false;
      _viewWeeks = preferences.getInt(_viewWeeksKey) ?? 2;
      final savedPortraitView = preferences.getString(_portraitViewKey);
      _portraitView = PortraitCalendarView.values.firstWhere(
        (view) => view.name == savedPortraitView,
        orElse: () => PortraitCalendarView.day,
      );
      _pageStart = _startOfWeek(DateTime.now());
      _portraitSelectedDate = DateTime.now();
      _todos
        ..clear()
        ..addAll(normalizeTodoIdentities(items));
      _cloudSyncEnabled = syncEnabled;
      _cloudSyncPending = syncPending;
      _loading = false;
    });
    if (syncEnabled && syncPending) await _refreshFromCloud();
    if (user != null) await _restoreCalendarEvents(user);
  }

  DateTime _startOfWeek(DateTime value) {
    final date = DateTime(value.year, value.month, value.day);
    final daysFromStart = _weekStartsMonday
        ? date.weekday - DateTime.monday
        : date.weekday % 7;
    return date.subtract(Duration(days: daysFromStart));
  }

  Future<void> _setWeekStart(bool startsMonday) async {
    if (_weekStartsMonday == startsMonday) return;
    setState(() {
      _weekStartsMonday = startsMonday;
      _pageStart = _pageStart.add(Duration(days: startsMonday ? 1 : -1));
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_weekStartKey, startsMonday);
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  TodoItem? _todoById(String? id) {
    if (id == null) return null;
    for (final todo in _todos) {
      if (todo.id == id) return todo;
    }
    return null;
  }

  List<TodoItem> _itemsFor(DateTime date) {
    final result = <TodoItem>[
      ..._todos.where(
        (todo) => !todo.isRecurringTemplate && _sameDay(todo.date, date),
      ),
      for (final template in _todos.where((todo) => todo.isRecurringTemplate))
        if (_occursOn(template, date)) _occurrenceFor(template, date),
    ];
    result.sort((a, b) {
      final priority = b.priority.index.compareTo(a.priority.index);
      if (priority != 0) return priority;
      return a.id.compareTo(b.id);
    });
    return result;
  }

  TodoItem _occurrenceFor(TodoItem template, DateTime date) => TodoItem(
    id: '${template.id}@${_dateKey(date)}',
    title: template.title,
    date: date,
    done: template.completedDates.contains(_dateKey(date)),
    priority: template.priority,
    repeatRule: template.repeatRule,
    seriesId: template.id,
    templateId: template.id,
    repeatInterval: template.repeatInterval,
    repeatWeekdays: template.repeatWeekdays,
    repeatEndType: template.repeatEndType,
    repeatCount: template.repeatCount,
    repeatEndDate: template.repeatEndDate,
  );

  bool _occursOn(TodoItem template, DateTime candidate) =>
      todoOccursOn(template, candidate);

  Future<void> _persist() {
    final revision = ++_editRevision;
    final snapshot = normalizeTodoIdentities(
      _todos,
    ).map((item) => TodoItem.fromJson(item.toJson())).toList();
    final userId = _cloudUser?.id;
    final changedAt = DateTime.now().toUtc();
    return _serializeTodos(
      () => _persistSnapshot(snapshot, revision, userId, changedAt),
    );
  }

  Future<void> _persistSnapshot(
    List<TodoItem> snapshot,
    int revision,
    String? userId,
    DateTime changedAt,
  ) async {
    if (_cloudUser?.id != userId) return;
    final previousItems = await _todoStore.load();
    final previousById = {for (final item in previousItems) item.id: item};
    for (final item in snapshot) {
      final previous = previousById[item.id];
      item.dateChanges = {...?previous?.dateChanges, ...item.dateChanges};
      for (final kind in ['c', 'e']) {
        final before = kind == 'c'
            ? previous?.completedDates ?? <String>{}
            : previous?.excludedDates ?? <String>{};
        final after = kind == 'c' ? item.completedDates : item.excludedDates;
        for (final day in {...before, ...after}) {
          if (before.contains(day) != after.contains(day)) {
            item.dateChanges['$kind:$day'] = {
              'at': changedAt.toIso8601String(),
              'value': after.contains(day),
            };
          }
        }
      }
      if (previous == null ||
          _todoContentFingerprint(previous) != _todoContentFingerprint(item)) {
        item.updatedAt = changedAt;
      } else {
        item.updatedAt = previous.updatedAt;
      }
    }
    final currentIds = snapshot.map((todo) => todo.id).toSet();
    final removedIds = previousItems
        .map((todo) => todo.id)
        .where((id) => !currentIds.contains(id))
        .toList();
    await _todoStore.save(snapshot);
    if (mounted && _editRevision == revision && _cloudUser?.id == userId) {
      setState(() {
        _todos
          ..clear()
          ..addAll(snapshot);
      });
    }
    final user = _cloudUser;
    if (!_cloudSyncEnabled || user == null || widget.cloudTodoStore == null) {
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    final retainedTombstones = removedIds.isEmpty
        ? _readTodoTombstones(preferences, user.id)
        : await _recordTodoDeletions(
            preferences,
            user.id,
            removedIds,
            deletedAt: changedAt,
          );
    final tombstones = retainedTombstones
        .where((tombstone) => !tombstone.syncedToServer)
        .toList();
    await preferences.setBool(_cloudPendingPreferenceKey(user.id), true);
    if (mounted) setState(() => _cloudSyncPending = true);
    try {
      final cloudStore = widget.cloudTodoStore!;
      if (tombstones.isNotEmpty && cloudStore is MergeCapableTodoStore) {
        await cloudStore.mergeLocalChanges(snapshot, tombstones: tombstones);
        await _markTodoTombstonesSynced(preferences, user.id, tombstones);
      } else {
        await cloudStore.save(snapshot);
      }
      await preferences.setBool(_cloudPendingPreferenceKey(user.id), false);
      final syncedAt = await _recordSyncTime(
        preferences,
        _cloudLastSyncKey(user.id),
      );
      if (!mounted) return;
      setState(() {
        _cloudSyncPending = false;
        _lastCloudSyncAt = syncedAt;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('기기에는 저장했지만 클라우드 동기화에 실패했습니다.'))),
      );
    }
  }

  Future<bool> _refreshFromCloud() =>
      _serializeTodos(_refreshFromCloudSerialized);

  Future<bool> _refreshFromCloudSerialized() async {
    final revision = _editRevision;
    final cloudStore = widget.cloudTodoStore;
    final user = _cloudUser;
    if (cloudStore == null || user == null || _cloudSyncing || _loading) {
      return false;
    }
    setState(() => _cloudSyncing = true);
    try {
      final preferences = await SharedPreferences.getInstance();
      final pending =
          _cloudSyncPending ||
          (preferences.getBool(_cloudPendingPreferenceKey(user.id)) ?? false);
      if (pending) {
        final localItems = await _todoStore.load();
        if (cloudStore is MergeCapableTodoStore) {
          final tombstones = _readTodoTombstones(preferences, user.id);
          await cloudStore.mergeLocalChanges(
            localItems,
            tombstones: tombstones,
          );
          if (tombstones.isNotEmpty) {
            await _markTodoTombstonesSynced(preferences, user.id, tombstones);
          }
        } else {
          await cloudStore.save(localItems);
        }
        await preferences.setBool(_cloudPendingPreferenceKey(user.id), false);
      }
      var cloudItems = await cloudStore.load();
      final retainedTombstones = _readTodoTombstones(preferences, user.id);
      if (retainedTombstones.isNotEmpty) {
        final tombstoneById = {
          for (final tombstone in retainedTombstones) tombstone.id: tombstone,
        };
        final filteredItems = cloudItems.where((item) {
          final tombstone = tombstoneById[item.id];
          return tombstone == null ||
              tombstone.deletedAt.isBefore(item.updatedAt);
        }).toList();
        if (filteredItems.length != cloudItems.length) {
          if (cloudStore is MergeCapableTodoStore) {
            await cloudStore.mergeLocalChanges(
              filteredItems,
              tombstones: retainedTombstones,
            );
          } else {
            await cloudStore.save(filteredItems);
          }
          cloudItems = filteredItems;
          await _markTodoTombstonesSynced(
            preferences,
            user.id,
            retainedTombstones,
          );
        }
      }
      if (!mounted || _cloudUser?.id != user.id || _editRevision != revision) {
        return false;
      }
      await _todoStore.save(cloudItems);
      final syncedAt = await _recordSyncTime(
        preferences,
        _cloudLastSyncKey(user.id),
      );
      if (!mounted || _cloudUser?.id != user.id || _editRevision != revision) {
        return false;
      }
      setState(() {
        _todos
          ..clear()
          ..addAll(normalizeTodoIdentities(cloudItems));
        _cloudSyncPending = false;
        _lastCloudSyncAt = syncedAt;
      });
      return true;
    } catch (_) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('동기화를 완료하지 못했습니다. 다시 시도해 주세요.'))),
      );
      return false;
    } finally {
      if (mounted) setState(() => _cloudSyncing = false);
    }
  }

  Future<void> _enableCloudSync(BuildContext dialogContext) async {
    final user = _cloudUser;
    final cloudStore = widget.cloudTodoStore;
    if (user == null || cloudStore == null || _cloudSyncing) return;
    setState(() => _cloudSyncing = true);
    try {
      final localItems = await _todoStore.load();
      final cloudItems = await cloudStore.load();
      if (localItems.isNotEmpty && cloudItems.isNotEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('클라우드에 기존 일정이 있어 자동으로 덮어쓰지 않았습니다.')),
          ),
        );
        return;
      }
      if (cloudItems.isEmpty && localItems.isNotEmpty) {
        await cloudStore.save(localItems);
      } else if (localItems.isEmpty && cloudItems.isNotEmpty) {
        await _todoStore.save(cloudItems);
        if (!mounted) return;
        setState(() {
          _todos
            ..clear()
            ..addAll(normalizeTodoIdentities(cloudItems));
        });
      }
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_cloudSyncPreferenceKey(user.id), true);
      await preferences.setBool(_cloudPendingPreferenceKey(user.id), false);
      final syncedAt = await _recordSyncTime(
        preferences,
        _cloudLastSyncKey(user.id),
      );
      if (!mounted) return;
      setState(() {
        _cloudSyncEnabled = true;
        _cloudSyncPending = false;
        _lastCloudSyncAt = syncedAt;
      });
      if (dialogContext.mounted) Navigator.pop(dialogContext);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('클라우드 동기화를 시작했습니다.'))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('클라우드 연결을 확인하지 못했습니다.'))),
      );
    } finally {
      if (mounted) setState(() => _cloudSyncing = false);
    }
  }

  Future<void> _syncNow(BuildContext dialogContext) async {
    if (dialogContext.mounted) Navigator.pop(dialogContext);
    final synced = await _refreshFromCloud();
    if (!mounted || !synced || _cloudSyncPending) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr(
            '할 일 동기화를 완료했습니다. Google Calendar 일정은 ‘캘린더 일정 불러오기’를 이용해 주세요.',
          ),
        ),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  int get _completedCount =>
      _todos.where((todo) => !todo.isRecurringTemplate && todo.done).length +
      _todos
          .where((todo) => todo.isRecurringTemplate)
          .fold(0, (total, todo) => total + todo.completedDates.length);
  int get _level => 1 + (_completedCount ~/ 10);
  int get _levelProgress => (_completedCount % 10) * 10;
  int get _footprintPoints => _completedCount * 10;

  List<TodoItem> get _pageTodos {
    final end = _pageStart.add(Duration(days: 7 * _viewWeeks));
    return _itemsInRange(_pageStart, end);
  }

  List<TodoItem> _itemsInRange(DateTime start, DateTime end) {
    final result = <TodoItem>[];
    for (
      var date = start;
      date.isBefore(end);
      date = date.add(const Duration(days: 1))
    ) {
      result.addAll(_itemsFor(date));
    }
    return result;
  }

  double? get _pageSuccessRate => _eligiblePageTodos.isEmpty
      ? null
      : _eligiblePageTodos.where((todo) => todo.done).length /
            _eligiblePageTodos.length;

  List<TodoItem> get _eligiblePageTodos {
    final today = DateTime.now();
    final endOfToday = DateTime(today.year, today.month, today.day, 23, 59, 59);
    return _pageTodos.where((todo) => !todo.date.isAfter(endOfToday)).toList();
  }

  String get _conditionLabel {
    final rate = _pageSuccessRate;
    if (rate == null) return context.tr('여행 준비 중');
    if (rate < .25) return context.tr('잠시 숨 고르는 중');
    if (rate < .5) return context.tr('천천히 출발하는 중');
    if (rate < .75) return context.tr('힘차게 걷는 중');
    if (rate < 1) return context.tr('목표에 가까워지는 중');
    return context.tr('최상의 컨디션');
  }

  _PeriodStat _periodStat(
    DateTime start,
    DateTime end,
    String label, {
    bool isCurrent = false,
  }) {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final eligibleEnd = end.isAfter(tomorrow) ? tomorrow : end;
    final items = eligibleEnd.isAfter(start)
        ? _itemsInRange(start, eligibleEnd)
        : <TodoItem>[];
    return _PeriodStat(
      label: label,
      scheduled: items.length,
      completed: items.where((todo) => todo.done).length,
      isCurrent: isCurrent,
    );
  }

  Map<RecordRange, List<_PeriodStat>> _recordGroups() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentWeek = _startOfWeek(today);
    final currentMonth = DateTime(today.year, today.month);

    return {
      RecordRange.day: [
        for (var offset = 6; offset >= 0; offset--)
          () {
            final start = today.subtract(Duration(days: offset));
            return _periodStat(
              start,
              start.add(const Duration(days: 1)),
              offset == 0 ? '오늘' : '${start.month}/${start.day}',
              isCurrent: offset == 0,
            );
          }(),
      ],
      RecordRange.week: [
        for (var offset = 7; offset >= 0; offset--)
          () {
            final start = currentWeek.subtract(Duration(days: offset * 7));
            final end = start.add(const Duration(days: 7));
            return _periodStat(
              start,
              end,
              offset == 0
                  ? '이번 주'
                  : '${start.month}/${start.day}–${end.subtract(const Duration(days: 1)).month}/${end.subtract(const Duration(days: 1)).day}',
              isCurrent: offset == 0,
            );
          }(),
      ],
      RecordRange.month: [
        for (var offset = 11; offset >= 0; offset--)
          () {
            final start = DateTime(
              currentMonth.year,
              currentMonth.month - offset,
            );
            final end = DateTime(start.year, start.month + 1);
            return _periodStat(
              start,
              end,
              offset == 0 ? '이번 달' : '${start.year}.${start.month}',
              isCurrent: offset == 0,
            );
          }(),
      ],
      RecordRange.year: [
        for (var offset = 4; offset >= 0; offset--)
          () {
            final year = today.year - offset;
            return _periodStat(
              DateTime(year),
              DateTime(year + 1),
              offset == 0 ? '올해' : '$year',
              isCurrent: offset == 0,
            );
          }(),
      ],
    };
  }

  void _openRecordsPage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _RecordsPage(groups: _recordGroups()),
      ),
    );
  }

  void _openGrowthPage() {
    final journeyEnd = _pageStart.add(const Duration(days: 14));
    final journeyTodos = _itemsInRange(_pageStart, journeyEnd);
    final today = DateTime.now();
    final endOfToday = DateTime(today.year, today.month, today.day, 23, 59, 59);
    final eligibleJourneyTodos = journeyTodos
        .where((todo) => !todo.date.isAfter(endOfToday))
        .toList();
    final journeyCompleted = eligibleJourneyTodos
        .where((todo) => todo.done)
        .length;
    final journeyRate = eligibleJourneyTodos.isEmpty
        ? null
        : journeyCompleted / eligibleJourneyTodos.length;
    var dailyScore = 0.0;
    for (var day = 0; day < 14; day++) {
      final date = _pageStart.add(Duration(days: day));
      if (date.isAfter(endOfToday)) continue;
      final dailyTodos = journeyTodos
          .where((todo) => _sameDay(todo.date, date))
          .toList();
      if (dailyTodos.isNotEmpty) {
        dailyScore +=
            dailyTodos.where((todo) => todo.done).length / dailyTodos.length;
      }
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => GrowthPage(
          completedCount: _completedCount,
          fortnightRate: journeyRate,
          journeyProgress: dailyScore / 14,
        ),
      ),
    );
  }

  Future<void> _changePage(int direction) async {
    if (_pageTransitioning) return;
    setState(() {
      _pageTransitioning = true;
      _pageStart = _pageStart.add(Duration(days: 7 * _viewWeeks * direction));
    });
    if (_soundEnabled) SystemSound.play(SystemSoundType.click);
    HapticFeedback.selectionClick();
    await Future<void>.delayed(const Duration(milliseconds: 380));
    if (mounted) setState(() => _pageTransitioning = false);
  }

  Future<void> _changePortraitWeek(int direction) async {
    if (_pageTransitioning) return;
    setState(() {
      _pageTransitioning = true;
      _pageStart = _pageStart.add(Duration(days: 7 * direction));
      _portraitSelectedDate = _portraitSelectedDate.add(
        Duration(days: 7 * direction),
      );
    });
    if (_soundEnabled) SystemSound.play(SystemSoundType.click);
    HapticFeedback.selectionClick();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (mounted) setState(() => _pageTransitioning = false);
  }

  void _changePortraitPeriod(int direction) {
    setState(() {
      if (_portraitView == PortraitCalendarView.day) {
        final next = _portraitSelectedDate.add(Duration(days: direction));
        _portraitSelectedDate = next;
        final visibleEnd = _pageStart.add(const Duration(days: 6));
        if (next.isBefore(_pageStart) || next.isAfter(visibleEnd)) {
          _pageStart = _startOfWeek(next);
        }
      } else if (_portraitView == PortraitCalendarView.month) {
        final next = DateTime(
          _portraitSelectedDate.year,
          _portraitSelectedDate.month + direction,
          1,
        );
        _portraitSelectedDate = next;
        _pageStart = _startOfWeek(next);
      } else {
        final days = switch (_portraitView) {
          PortraitCalendarView.day => throw StateError('Handled above'),
          PortraitCalendarView.week => 7,
          PortraitCalendarView.twoWeeks => 14,
          PortraitCalendarView.month => throw StateError('Handled above'),
        };
        _pageStart = _pageStart.add(Duration(days: days * direction));
        _portraitSelectedDate = _portraitSelectedDate.add(
          Duration(days: days * direction),
        );
      }
    });
    HapticFeedback.selectionClick();
  }

  Future<void> _setViewWeeks(int weeks) async {
    if (_viewWeeks == weeks) return;
    setState(() => _viewWeeks = weeks);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_viewWeeksKey, weeks);
  }

  Future<void> _setPortraitView(PortraitCalendarView view) async {
    if (_portraitView == view) return;
    setState(() => _portraitView = view);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_portraitViewKey, view.name);
  }

  Future<void> _openPortraitDay(DateTime date) async {
    setState(() {
      _portraitSelectedDate = date;
      _pageStart = _startOfWeek(date);
      _portraitView = PortraitCalendarView.day;
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _portraitViewKey,
      PortraitCalendarView.day.name,
    );
  }

  Future<void> _openDateNavigator() async {
    final selected = await showDialog<DateTime>(
      context: context,
      builder: (context) => _DateNavigatorDialog(
        initialDate: _pageStart,
        weekStartsMonday: _weekStartsMonday,
      ),
    );
    if (selected != null && mounted) {
      setState(() => _pageStart = _startOfWeek(selected));
    }
  }

  Future<bool> _openEditor(
    DateTime date, [
    TodoItem? existing,
    String? calendarEventId,
  ]) async {
    final result = await showDialog<_EditResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _TodoEditorDialog(date: date, existing: existing),
    );
    if (result == null || !mounted) return false;
    RepeatEditScope? scope;
    if (existing?.seriesId != null) {
      scope = await _chooseRepeatEditScope(isDelete: result.delete);
      if (scope == null || !mounted) return false;
    }
    if (result.delete) {
      final dynamicTemplate = _todoById(existing?.templateId);
      if (existing?.templateId != null && dynamicTemplate == null) {
        return false;
      }
      setState(() {
        if (existing?.templateId != null) {
          final occurrence = existing!;
          final template = dynamicTemplate!;
          if (scope == RepeatEditScope.single) {
            final key = _dateKey(occurrence.date);
            template.excludedDates.add(key);
            template.completedDates.remove(key);
          } else if (scope == RepeatEditScope.following) {
            _removeCompletedDatesFrom(template, occurrence.date);
            template.repeatEndType = RepeatEndType.date;
            template.repeatEndDate = occurrence.date.subtract(
              const Duration(days: 1),
            );
          } else {
            // Remove by identity key so stray duplicate copies go together.
            _todos.removeWhere((todo) => todo.id == template.id);
          }
        } else if (scope == null || scope == RepeatEditScope.single) {
          _todos.removeWhere((todo) => todo.id == existing?.id);
        } else {
          _todos.removeWhere(
            (todo) =>
                todo.seriesId == existing?.seriesId &&
                (scope == RepeatEditScope.all ||
                    !todo.date.isBefore(existing!.date)),
          );
        }
      });
      await _persist();
      return true;
    }
    final cleanTitle = result.title.trim();
    if (cleanTitle.isEmpty) return false;
    if (existing != null) {
      if (existing.templateId != null) {
        _editDynamicOccurrence(
          existing: existing,
          result: result,
          title: cleanTitle,
          scope: scope!,
        );
      } else if (scope == null && result.repeat != RepeatRule.none) {
        setState(() => _todos.removeWhere((todo) => todo.id == existing.id));
        _addRepeatedTodos(
          startDate: existing.date,
          title: cleanTitle,
          priority: result.priority,
          repeat: result.repeat,
          interval: result.interval,
          weekdays: result.weekdays,
          endType: result.endType,
          repeatCount: result.repeatCount,
          endDate: result.endDate,
        );
      } else if (scope == null || scope == RepeatEditScope.single) {
        setState(() {
          existing.title = cleanTitle;
          existing.priority = result.priority;
          // A single edited occurrence becomes independent from its old series.
          existing.repeatRule = RepeatRule.none;
          existing.seriesId = null;
        });
      } else {
        _updateRepeatedTodos(
          existing: existing,
          result: result,
          title: cleanTitle,
          scope: scope,
        );
      }
    } else {
      final seriesId = DateTime.now().microsecondsSinceEpoch.toString();
      _addRepeatedTodos(
        startDate: date,
        title: cleanTitle,
        priority: result.priority,
        repeat: result.repeat,
        interval: result.interval,
        weekdays: result.weekdays,
        endType: result.endType,
        repeatCount: result.repeatCount,
        endDate: result.endDate,
        seriesId: seriesId,
        calendarEventId: calendarEventId,
      );
    }
    await _persist();
    return false;
  }

  void _addRepeatedTodos({
    required DateTime startDate,
    required String title,
    required Priority priority,
    required RepeatRule repeat,
    int interval = 1,
    Set<int> weekdays = const {},
    RepeatEndType endType = RepeatEndType.never,
    int? repeatCount,
    DateTime? endDate,
    String? seriesId,
    String? calendarEventId,
  }) {
    final id = seriesId ?? DateTime.now().microsecondsSinceEpoch.toString();
    setState(() {
      _todos.add(
        TodoItem(
          id: id,
          title: title,
          date: startDate,
          priority: priority,
          repeatRule: repeat,
          seriesId: repeat == RepeatRule.none ? null : id,
          repeatInterval: interval,
          repeatWeekdays: weekdays,
          repeatEndType: endType,
          repeatCount: repeatCount,
          repeatEndDate: endDate,
          dynamicRecurrence: repeat != RepeatRule.none,
          calendarEventId: calendarEventId,
        ),
      );
    });
  }

  Future<RepeatEditScope?> _chooseRepeatEditScope({required bool isDelete}) {
    return showDialog<RepeatEditScope>(
      context: context,
      builder: (context) => _RepeatScopeDialog(isDelete: isDelete),
    );
  }

  void _removeCompletedDatesFrom(TodoItem template, DateTime from) {
    template.completedDates.removeWhere((key) {
      final date = DateTime.tryParse(key);
      return date != null && !date.isBefore(from);
    });
  }

  Set<String> _takeCompletedDatesFrom(TodoItem template, DateTime from) {
    final moved = template.completedDates.where((key) {
      final date = DateTime.tryParse(key);
      return date != null && !date.isBefore(from);
    }).toSet();
    template.completedDates.removeAll(moved);
    return moved;
  }

  void _copyMatchingCompletions(TodoItem target, Set<String> candidates) {
    for (final key in candidates) {
      final date = DateTime.tryParse(key);
      if (date != null && _occursOn(target, date)) {
        target.completedDates.add(key);
      }
    }
  }

  void _excludeDynamicOccurrence(TodoItem template, TodoItem occurrence) {
    final key = _dateKey(occurrence.date);
    template.excludedDates.add(key);
    template.completedDates.remove(key);
  }

  TodoItem _independentOccurrence(
    TodoItem existing,
    String title,
    Priority priority,
  ) {
    return TodoItem(
      id: '${DateTime.now().microsecondsSinceEpoch}_exception',
      title: title,
      date: existing.date,
      done: existing.done,
      priority: priority,
    );
  }

  void _replaceFollowingDynamicOccurrences({
    required TodoItem template,
    required TodoItem existing,
    required _EditResult result,
    required String title,
  }) {
    final movedCompletions = _takeCompletedDatesFrom(template, existing.date);
    template.repeatEndType = RepeatEndType.date;
    template.repeatEndDate = existing.date.subtract(const Duration(days: 1));

    if (result.repeat == RepeatRule.none) {
      _todos.add(_independentOccurrence(existing, title, result.priority));
      return;
    }

    final replacement = _templateFromResult(existing.date, title, result);
    _copyMatchingCompletions(replacement, movedCompletions);
    _todos.add(replacement);
  }

  void _updateWholeDynamicSeries(
    TodoItem template,
    String title,
    _EditResult result,
  ) {
    template
      ..title = title
      ..priority = result.priority
      ..repeatRule = result.repeat
      ..repeatInterval = result.interval
      ..repeatWeekdays = {...result.weekdays}
      ..repeatEndType = result.endType
      ..repeatCount = result.repeatCount
      ..repeatEndDate = result.endDate
      ..dynamicRecurrence = result.repeat != RepeatRule.none;

    if (result.repeat != RepeatRule.none) {
      template.completedDates.removeWhere((key) {
        final date = DateTime.tryParse(key);
        return date == null || !_occursOn(template, date);
      });
    }
  }

  void _editSingleDynamicOccurrence({
    required TodoItem template,
    required TodoItem existing,
    required String title,
    required Priority priority,
  }) {
    _excludeDynamicOccurrence(template, existing);
    _todos.add(_independentOccurrence(existing, title, priority));
  }

  void _applyDynamicEdit({
    required TodoItem template,
    required TodoItem existing,
    required _EditResult result,
    required String title,
    required RepeatEditScope scope,
  }) {
    switch (scope) {
      case RepeatEditScope.single:
        _editSingleDynamicOccurrence(
          template: template,
          existing: existing,
          title: title,
          priority: result.priority,
        );
        return;
      case RepeatEditScope.following:
        _replaceFollowingDynamicOccurrences(
          template: template,
          existing: existing,
          result: result,
          title: title,
        );
        return;
      case RepeatEditScope.all:
        _updateWholeDynamicSeries(template, title, result);
        return;
    }
  }

  void _editDynamicOccurrence({
    required TodoItem existing,
    required _EditResult result,
    required String title,
    required RepeatEditScope scope,
  }) {
    final template = _todoById(existing.templateId);
    if (template == null) return;
    setState(() {
      _applyDynamicEdit(
        template: template,
        existing: existing,
        result: result,
        title: title,
        scope: scope,
      );
    });
  }

  TodoItem _templateFromResult(
    DateTime startDate,
    String title,
    _EditResult result,
  ) {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    return TodoItem(
      id: id,
      title: title,
      date: startDate,
      priority: result.priority,
      repeatRule: result.repeat,
      seriesId: id,
      repeatInterval: result.interval,
      repeatWeekdays: result.weekdays,
      repeatEndType: result.endType,
      repeatCount: result.repeatCount,
      repeatEndDate: result.endDate,
      dynamicRecurrence: true,
    );
  }

  void _updateRepeatedTodos({
    required TodoItem existing,
    required _EditResult result,
    required String title,
    required RepeatEditScope scope,
  }) {
    final originalSeriesId = existing.seriesId!;
    final series =
        _todos.where((todo) => todo.seriesId == originalSeriesId).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    final startDate = scope == RepeatEditScope.all
        ? series.first.date
        : existing.date;
    final replacedItems = series
        .where(
          (todo) =>
              scope == RepeatEditScope.all || !todo.date.isBefore(startDate),
        )
        .toList();

    setState(() {
      _todos.removeWhere(
        (todo) =>
            todo.seriesId == originalSeriesId &&
            (scope == RepeatEditScope.all || !todo.date.isBefore(startDate)),
      );

      if (result.repeat == RepeatRule.none) {
        _todos.add(
          TodoItem(
            id: '${DateTime.now().microsecondsSinceEpoch}_0',
            title: title,
            date: startDate,
            done: existing.done,
            priority: result.priority,
          ),
        );
        return;
      }

      // Legacy series used a fixed number of materialized items and silently
      // ignored repeat end settings. Convert edits to the same dynamic template
      // used by newly-created recurrences so date/count endings remain exact.
      final replacement = _templateFromResult(startDate, title, result);
      for (final todo in replacedItems.where((todo) => todo.done)) {
        if (_occursOn(replacement, todo.date)) {
          replacement.completedDates.add(_dateKey(todo.date));
        }
      }
      _todos.add(replacement);
    });
  }

  Future<void> _toggle(TodoItem todo) async {
    final wasDone = todo.done;
    final dynamicTemplate = _todoById(todo.templateId);
    if (todo.templateId != null && dynamicTemplate == null) return;
    setState(() {
      if (todo.templateId != null) {
        final template = dynamicTemplate!;
        final key = _dateKey(todo.date);
        if (template.completedDates.contains(key)) {
          template.completedDates.remove(key);
          todo.done = false;
        } else {
          template.completedDates.add(key);
          todo.done = true;
        }
      } else {
        todo.done = !todo.done;
      }
    });
    final earned = !wasDone && todo.done;
    if (earned) HapticFeedback.lightImpact();
    if (wasDone != todo.done) {
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            key: const Key('footprint-reward-message'),
            content: Row(
              children: [
                const Icon(Icons.directions_walk, color: Color(0xFFF5ECD7)),
                const SizedBox(width: 10),
                Expanded(child: Text(context.footprintChange(earned: earned))),
                Text(
                  context.footprintPoints(_footprintPoints),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            duration: const Duration(milliseconds: 1400),
          ),
        );
    }
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) {
        final portrait = viewport.maxHeight > viewport.maxWidth;
        final compact = viewport.maxHeight < 600 || viewport.maxWidth < 1000;
        final outerPadding = compact ? 6.0 : 10.0;
        final cornerRadius = compact ? 8.0 : 10.0;

        return Scaffold(
          body: SafeArea(
            minimum: EdgeInsets.all(outerPadding),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: paper,
                borderRadius: BorderRadius.circular(cornerRadius),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 14,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(cornerRadius),
                child: CustomPaint(
                  painter: const _PaperTexturePainter(),
                  child: Column(
                    children: [
                      portrait
                          ? _buildPortraitHeader()
                          : _buildHeader(compact: compact),
                      const Divider(height: 1, color: line),
                      Expanded(
                        child: _loading
                            ? const Center(child: CircularProgressIndicator())
                            : portrait
                            ? _buildRefreshablePortraitCalendar()
                            : Padding(
                                // Keep the second week clear of rounded screen
                                // corners and gesture-navigation insets on short
                                // landscape devices.
                                padding: EdgeInsets.only(
                                  bottom: compact ? 4 : 0,
                                ),
                                child: GestureDetector(
                                  key: const Key('calendar-content'),
                                  behavior: HitTestBehavior.translucent,
                                  onVerticalDragUpdate: (details) {
                                    if (_pageTransitioning) return;
                                    _dragDistance += details.delta.dy;
                                  },
                                  onVerticalDragEnd: (_) {
                                    if (!_pageTransitioning &&
                                        _dragDistance.abs() > 70) {
                                      _changePage(_dragDistance < 0 ? 1 : -1);
                                    }
                                    _dragDistance = 0;
                                  },
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 360),
                                    layoutBuilder:
                                        (currentChild, previousChildren) =>
                                            currentChild ??
                                            const SizedBox.shrink(),
                                    transitionBuilder: (child, animation) =>
                                        FadeTransition(
                                          opacity: animation,
                                          child: SlideTransition(
                                            position: Tween<Offset>(
                                              begin: const Offset(0, .06),
                                              end: Offset.zero,
                                            ).animate(animation),
                                            child: child,
                                          ),
                                        ),
                                    child: Column(
                                      key: ValueKey(_pageStart),
                                      children: [
                                        for (
                                          var week = 0;
                                          week < _viewWeeks;
                                          week++
                                        ) ...[
                                          Expanded(
                                            child: _buildWeek(
                                              _pageStart.add(
                                                Duration(days: week * 7),
                                              ),
                                            ),
                                          ),
                                          if (week < _viewWeeks - 1)
                                            Container(
                                              height: compact ? 3 : 5,
                                              decoration: const BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Colors.transparent,
                                                    Color(0x33766752),
                                                    Colors.transparent,
                                                  ],
                                                ),
                                              ),
                                            ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPortraitHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
      child: Row(
        children: [
          const Icon(Icons.auto_stories_outlined, size: 22, color: ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr('작은 발자국'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
          TextButton(
            key: const Key('portrait-today-button'),
            onPressed: _goToToday,
            style: TextButton.styleFrom(
              minimumSize: const Size(42, 40),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              visualDensity: VisualDensity.compact,
            ),
            child: Text(
              context.tr('오늘'),
              maxLines: 1,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            key: const Key('open-records-page'),
            tooltip: context.tr('나의 기록'),
            onPressed: _openRecordsPage,
            icon: const Icon(Icons.insights, color: Color(0xFF788B57)),
          ),
          IconButton(
            key: const Key('open-growth-page'),
            tooltip:
                '${context.tr('성장과 여행 보기')} · ${context.footprintPoints(_footprintPoints)}',
            onPressed: _openGrowthPage,
            icon: Badge(
              key: const Key('portrait-footprint-badge'),
              isLabelVisible: _footprintPoints > 0,
              label: Text(
                _footprintPoints > 999 ? '999+' : '$_footprintPoints',
              ),
              child: const Icon(Icons.hiking, color: Color(0xFF6E7B4E)),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: context.tr('더보기'),
            onSelected: (value) {
              if (value == 'today') {
                _goToToday();
              } else if (value == 'date') {
                _openPortraitDateNavigator();
              } else if (value == 'weekStart') {
                _setWeekStart(!_weekStartsMonday);
              } else if (value == 'sound') {
                setState(() => _soundEnabled = !_soundEnabled);
              } else if (value == 'privacy') {
                _showPrivacyPolicy();
              } else if (value == 'account') {
                _showAccountDialog();
              } else if (value.startsWith('locale:')) {
                final code = value.substring(7);
                SmallStepsApp.changeLocale(
                  context,
                  code == 'system' ? null : Locale(code),
                );
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'today', child: Text(context.tr('오늘'))),
              PopupMenuItem(value: 'date', child: Text(context.tr('날짜 선택'))),
              PopupMenuItem(
                value: 'weekStart',
                child: Text(
                  context.tr(_weekStartsMonday ? '일요일 시작' : '월요일 시작'),
                ),
              ),
              PopupMenuItem(
                value: 'sound',
                child: Text(context.tr(_soundEnabled ? '소리 끄기' : '소리 켜기')),
              ),
              const PopupMenuDivider(),
              for (final entry in const {
                'ko': '한국어',
                'en': '영어',
                'ja': '일본어',
                'es': '스페인어',
              }.entries)
                PopupMenuItem(
                  value: 'locale:${entry.key}',
                  child: Text(context.tr(entry.value)),
                ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'account',
                child: Row(
                  children: [
                    Icon(
                      _cloudUser == null
                          ? Icons.account_circle_outlined
                          : Icons.account_circle,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Flexible(child: Text(_accountMenuLabel(context))),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'privacy',
                child: Text(context.tr('개인정보처리방침')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _goToToday() {
    final now = DateTime.now();
    setState(() {
      _portraitSelectedDate = now;
      _pageStart = _startOfWeek(now);
    });
    HapticFeedback.selectionClick();
  }

  Future<void> _openPortraitDateNavigator() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _portraitSelectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: context.tr('날짜 선택'),
    );
    if (selected != null && mounted) {
      setState(() {
        _portraitSelectedDate = selected;
        _pageStart = _startOfWeek(selected);
      });
    }
  }

  Widget _buildRefreshablePortraitCalendar() {
    return RefreshIndicator(
      key: const Key('calendar-pull-to-sync'),
      onRefresh: _pullToSync,
      notificationPredicate: (notification) =>
          notification.metrics.axis == Axis.vertical && notification.depth <= 1,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: (details) {
                if (_pageTransitioning) return;
                _horizontalDragDistance += details.delta.dx;
              },
              onHorizontalDragEnd: (_) {
                if (!_pageTransitioning && _horizontalDragDistance.abs() > 55) {
                  _changePortraitPeriod(_horizontalDragDistance < 0 ? 1 : -1);
                }
                _horizontalDragDistance = 0;
              },
              onHorizontalDragCancel: () => _horizontalDragDistance = 0,
              child: SizedBox(
                height: constraints.maxHeight,
                child: _buildPortraitCalendar(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pullToSync() async {
    final operations = <Future<void>>[];
    if (_cloudSyncEnabled && _cloudUser != null) {
      operations.add(_refreshFromCloud());
    }

    final service = widget.accountService;
    final calendarAuthorization = service is GoogleCalendarAuthorizationService
        ? service as GoogleCalendarAuthorizationService
        : null;
    final calendarNeedsConnection =
        _cloudUser != null &&
        calendarAuthorization != null &&
        !calendarAuthorization.isGoogleCalendarConnected;
    if (_cloudUser != null &&
        calendarAuthorization?.isGoogleCalendarConnected == true &&
        service is CalendarEventService) {
      operations.add(_syncCalendar());
    }

    if (operations.isNotEmpty) {
      await Future.wait(operations);
    } else {
      final items = await _todoStore.load();
      if (!mounted) return;
      setState(() {
        _todos
          ..clear()
          ..addAll(normalizeTodoIdentities(items));
      });
    }

    if (calendarNeedsConnection && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Google Calendar 연결이 필요합니다.'))),
      );
    }
  }

  Widget _buildPortraitCalendar() {
    if (_portraitView == PortraitCalendarView.week) {
      return _buildPortraitWeekView();
    }
    if (_portraitView == PortraitCalendarView.twoWeeks) {
      return _buildPortraitTwoWeekView();
    }
    if (_portraitView == PortraitCalendarView.month) {
      return _buildPortraitMonthView();
    }
    final selectedItems = _itemsFor(_portraitSelectedDate);
    final selectedEvents = _visibleCalendarEventsFor(_portraitSelectedDate);
    final orderedItems = [
      ...selectedItems.where((todo) => !todo.done),
      ...selectedItems.where((todo) => todo.done),
    ];
    final completed = selectedItems.where((todo) => todo.done).length;
    final rate = selectedItems.isEmpty
        ? null
        : completed / selectedItems.length;
    return Column(
      key: const Key('portrait-calendar'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
          child: Row(
            children: [
              IconButton(
                tooltip: context.tr('이전 주'),
                onPressed: _pageTransitioning
                    ? null
                    : () => _changePortraitWeek(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: InkWell(
                  onTap: _openPortraitDateNavigator,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${_pageStart.year}.${_pageStart.month}.${_pageStart.day} — '
                      '${_pageStart.add(const Duration(days: 6)).month}.${_pageStart.add(const Duration(days: 6)).day}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: context.tr('다음 주'),
                onPressed: _pageTransitioning
                    ? null
                    : () => _changePortraitWeek(1),
                icon: const Icon(Icons.chevron_right),
              ),
              _buildPortraitViewMenu(),
            ],
          ),
        ),
        SizedBox(
          height: 72,
          child: Row(
            children: List.generate(7, (index) {
              final date = _pageStart.add(Duration(days: index));
              final selected = _sameDay(date, _portraitSelectedDate);
              final today = _sameDay(date, DateTime.now());
              final count =
                  _itemsFor(date).length +
                  _visibleCalendarEventsFor(date).length;
              final dayIndex = date.weekday % 7;
              final color = dayIndex == 0
                  ? const Color(0xFFA85D53)
                  : dayIndex == 6
                  ? const Color(0xFF526E8E)
                  : ink;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    key: ValueKey('portrait-day-${_dateKey(date)}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _portraitSelectedDate = date),
                    child: AnimatedContainer(
                      key: selected
                          ? ValueKey('portrait-selected-date-${_dateKey(date)}')
                          : null,
                      duration: const Duration(milliseconds: 180),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFFFFDDAF)
                            : today
                            ? const Color(0x22B7833E)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: selected
                            ? Border.all(color: const Color(0xFFB7833E))
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            MaterialLocalizations.of(
                              context,
                            ).narrowWeekdays[dayIndex],
                            style: TextStyle(fontSize: 11, color: color),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${date.day}',
                            style: TextStyle(
                              color: color,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (count > 0)
                            Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                color: Color(0xFF788B57),
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const Divider(height: 1, color: line),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatFullDate(_portraitSelectedDate),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      rate == null
                          ? context.tr('기록 없음')
                          : context.recordSummary(
                              completed,
                              selectedItems.length,
                            ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF756955),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filled(
                key: ValueKey('add-${_dateKey(_portraitSelectedDate)}'),
                tooltip: context.tr('할 일 추가'),
                onPressed: () => _openEditor(_portraitSelectedDate),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        if (rate != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LinearProgressIndicator(
              value: rate,
              minHeight: 5,
              borderRadius: BorderRadius.circular(4),
              color: const Color(0xFF788B57),
              backgroundColor: const Color(0xFFD8CEB7),
            ),
          ),
        Expanded(
          child: selectedItems.isEmpty && selectedEvents.isEmpty
              ? InkWell(
                  onTap: () => _openEditor(_portraitSelectedDate),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.edit_note,
                          size: 42,
                          color: Color(0xFF9E927D),
                        ),
                        const SizedBox(height: 8),
                        Text(context.tr('할 일을 추가해 보세요.')),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                  itemCount:
                      orderedItems.length +
                      selectedEvents.length +
                      (orderedItems.isEmpty ? 0 : 1) +
                      (selectedEvents.isEmpty ? 0 : 1),
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    var itemIndex = index;
                    if (orderedItems.isNotEmpty) {
                      if (itemIndex == 0) {
                        return _buildDaySectionHeader(
                          icon: Icons.check_circle_outline,
                          title: context.tr('오늘의 미션'),
                        );
                      }
                      itemIndex -= 1;
                      if (itemIndex < orderedItems.length) {
                        return _buildPortraitTodoCard(orderedItems[itemIndex]);
                      }
                      itemIndex -= orderedItems.length;
                    }
                    if (selectedEvents.isNotEmpty && itemIndex == 0) {
                      return _buildDaySectionHeader(
                        icon: Icons.calendar_today_outlined,
                        title: context.tr('오늘의 일정'),
                      );
                    }
                    if (selectedEvents.isNotEmpty) itemIndex -= 1;
                    final event = selectedEvents[itemIndex];
                    return _CalendarEventCard(
                      event: event,
                      missionCount: _todos
                          .where(
                            (todo) =>
                                todo.calendarEventId == event.id ||
                                todo.calendarEventId == event.googleEventId,
                          )
                          .length,
                      onAddMission: () {
                        _addMissionFromCalendarEvent(event);
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDaySectionHeader({
    required IconData icon,
    required String title,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF756955)),
          const SizedBox(width: 6),
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Color(0xFF554A38),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortraitTodoCard(TodoItem todo) {
    final linkedEvent = _calendarEventForTodo(todo);
    return Card(
      color: const Color(0x99FFF9EA),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TodoRow(
              todo: todo,
              onToggle: () => _toggle(todo),
              onEdit: () => _openEditor(_portraitSelectedDate, todo),
            ),
            if (linkedEvent != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(34, 0, 4, 3),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _calendarMissionSourceLabel(linkedEvent),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF56717C),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPortraitViewMenu({String menuKey = 'portrait-view-menu'}) {
    final label = switch (_portraitView) {
      PortraitCalendarView.day => context.tr('하루'),
      PortraitCalendarView.week => context.tr('1주'),
      PortraitCalendarView.twoWeeks => context.tr('2주'),
      PortraitCalendarView.month => context.tr('한 달'),
    };
    return PopupMenuButton<PortraitCalendarView>(
      key: ValueKey(menuKey),
      tooltip: context.tr('달력 보기 기간'),
      initialValue: _portraitView,
      onSelected: _setPortraitView,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: PortraitCalendarView.day,
          child: Text(context.tr('하루 보기')),
        ),
        PopupMenuItem(
          value: PortraitCalendarView.week,
          child: Text(context.tr('1주 보기')),
        ),
        PopupMenuItem(
          value: PortraitCalendarView.twoWeeks,
          child: Text(context.tr('2주 보기')),
        ),
        PopupMenuItem(
          value: PortraitCalendarView.month,
          child: Text(context.tr('한 달 보기')),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildPortraitPeriodHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: context.tr('이전'),
            onPressed: () => _changePortraitPeriod(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: context.tr('다음'),
            onPressed: () => _changePortraitPeriod(1),
            icon: const Icon(Icons.chevron_right),
          ),
          _buildPortraitViewMenu(),
        ],
      ),
    );
  }

  Widget _buildPortraitWeekView() {
    return Column(
      key: const Key('portrait-week-view'),
      children: [
        Expanded(
          child: _buildPortraitWeekPanel(
            _pageStart,
            menuKey: 'portrait-view-menu',
          ),
        ),
      ],
    );
  }

  Widget _buildPortraitTwoWeekView() {
    final secondWeek = _pageStart.add(const Duration(days: 7));
    return Column(
      key: const Key('portrait-two-week-view'),
      children: [
        Expanded(
          child: _buildPortraitWeekPanel(
            _pageStart,
            menuKey: 'portrait-view-menu',
          ),
        ),
        Container(
          height: 5,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                Color(0x44766752),
                Colors.transparent,
              ],
            ),
          ),
        ),
        Expanded(
          child: _buildPortraitWeekPanel(
            secondWeek,
            menuKey: 'portrait-view-menu-secondary',
          ),
        ),
      ],
    );
  }

  Widget _buildPortraitWeekPanel(DateTime start, {required String menuKey}) {
    final end = start.add(const Duration(days: 6));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 5, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: context.tr('이전'),
                onPressed: () => _changePortraitPeriod(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${start.year}.${start.month}.${start.day} — ${end.month}.${end.day}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: context.tr('다음'),
                onPressed: () => _changePortraitPeriod(1),
                icon: const Icon(Icons.chevron_right),
              ),
              _buildPortraitViewMenu(menuKey: menuKey),
            ],
          ),
        ),
        const Divider(height: 1, color: line),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: List.generate(7, (index) {
              final date = start.add(Duration(days: index));
              return Expanded(
                child: _PortraitGridDayColumn(
                  date: date,
                  items: _itemsFor(date),
                  calendarEvents: _visibleCalendarEventsFor(date),
                  isToday: _sameDay(date, DateTime.now()),
                  onOpenDay: () => _openPortraitDay(date),
                  onAdd: () => _openEditor(date),
                  onToggle: _toggle,
                  onEdit: (todo) => _openEditor(date, todo),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildPortraitMonthView() {
    final month = DateTime(
      _portraitSelectedDate.year,
      _portraitSelectedDate.month,
    );
    final firstGridDate = _startOfWeek(month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingDays = month.difference(firstGridDate).inDays;
    final cellCount = ((leadingDays + daysInMonth + 6) ~/ 7) * 7;
    return Column(
      key: const Key('portrait-month-view'),
      children: [
        _buildPortraitPeriodHeader('${month.year}.${month.month}'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: List.generate(7, (index) {
              final date = firstGridDate.add(Duration(days: index));
              return Expanded(
                child: Text(
                  MaterialLocalizations.of(
                    context,
                  ).narrowWeekdays[date.weekday % 7],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF756955),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: .78,
              mainAxisSpacing: 3,
              crossAxisSpacing: 3,
            ),
            itemCount: cellCount,
            itemBuilder: (context, index) {
              final date = firstGridDate.add(Duration(days: index));
              final inMonth = date.month == month.month;
              final today = _sameDay(date, DateTime.now());
              final items = _itemsFor(date);
              final calendarEvents = _visibleCalendarEventsFor(date);
              return InkWell(
                key: ValueKey('month-day-${_dateKey(date)}'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => _openPortraitDay(date),
                child: Container(
                  decoration: BoxDecoration(
                    color: today ? const Color(0xFFFFDDAF) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: today
                          ? const Color(0xFFB7833E)
                          : const Color(0x44B8A98C),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${date.day}',
                        style: TextStyle(
                          color: inMonth ? ink : const Color(0x779E927D),
                          fontWeight: today ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (items.isNotEmpty)
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFF788B57),
                                shape: BoxShape.circle,
                              ),
                            ),
                          if (items.isNotEmpty && calendarEvents.isNotEmpty)
                            const SizedBox(width: 4),
                          if (calendarEvents.isNotEmpty)
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFF6F9CB2),
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeader({required bool compact}) {
    final end = _pageStart.add(Duration(days: 7 * _viewWeeks - 1));
    return SizedBox(
      height: compact ? 42 : 48,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Row(
          children: [
            const SizedBox(width: 14),
            PopupMenuButton<bool>(
              tooltip: context.tr('주 시작 요일'),
              icon: const Icon(Icons.calendar_view_week_outlined),
              onSelected: _setWeekStart,
              itemBuilder: (context) => [
                CheckedPopupMenuItem<bool>(
                  value: false,
                  checked: !_weekStartsMonday,
                  child: Text(context.tr('일요일 시작')),
                ),
                CheckedPopupMenuItem<bool>(
                  value: true,
                  checked: _weekStartsMonday,
                  child: Text(context.tr('월요일 시작')),
                ),
              ],
            ),
            const Icon(Icons.auto_stories_outlined, size: 20, color: ink),
            const SizedBox(width: 8),
            Text(
              context.tr('작은 발자국'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            PopupMenuButton<String>(
              tooltip: context.tr('언어'),
              icon: const Icon(Icons.language, size: 20),
              onSelected: (code) {
                if (code == 'privacy') {
                  _showPrivacyPolicy();
                  return;
                }
                SmallStepsApp.changeLocale(
                  context,
                  code == 'system' ? null : Locale(code),
                );
              },
              itemBuilder: (context) {
                final selected = SmallStepsApp.selectedLocaleOf(
                  context,
                )?.languageCode;
                return [
                  CheckedPopupMenuItem<String>(
                    value: 'system',
                    checked: selected == null,
                    child: Text(context.tr('기기 설정')),
                  ),
                  for (final entry in const {
                    'ko': '한국어',
                    'en': '영어',
                    'ja': '일본어',
                    'es': '스페인어',
                  }.entries)
                    CheckedPopupMenuItem<String>(
                      value: entry.key,
                      checked: selected == entry.key,
                      child: Text(context.tr(entry.value)),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'privacy',
                    child: Text(context.tr('개인정보처리방침')),
                  ),
                ];
              },
            ),
            const SizedBox(width: 24),
            PopupMenuButton<int>(
              tooltip: context.tr('달력 보기 기간'),
              onSelected: _setViewWeeks,
              itemBuilder: (context) => [
                for (final weeks in const [1, 2, 4])
                  CheckedPopupMenuItem<int>(
                    value: weeks,
                    checked: _viewWeeks == weeks,
                    child: Text(context.weeksView(weeks)),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Text(context.weeks(_viewWeeks)),
                    const Icon(Icons.arrow_drop_down, size: 18),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: '${context.tr('이전')} ${context.weeks(_viewWeeks)}',
              onPressed: _pageTransitioning ? null : () => _changePage(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _openDateNavigator,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  children: [
                    Text(
                      '${_pageStart.year}.${_pageStart.month}.${_pageStart.day} — '
                      '${end.year}.${end.month}.${end.day}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 3),
                    const Icon(Icons.expand_more, size: 18),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: '${context.tr('다음')} ${context.weeks(_viewWeeks)}',
              onPressed: _pageTransitioning ? null : () => _changePage(1),
              icon: const Icon(Icons.chevron_right),
            ),
            TextButton(
              onPressed: () =>
                  setState(() => _pageStart = _startOfWeek(DateTime.now())),
              child: Text(context.tr('오늘')),
            ),
            Tooltip(
              message: '${context.weeks(_viewWeeks)} · $_conditionLabel',
              child: InkWell(
                key: const Key('open-records-page'),
                onTap: _openRecordsPage,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: SizedBox(
                    width: 96,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _pageSuccessRate == null
                              ? '${context.weeks(_viewWeeks)} ${context.tr('기록 없음')}'
                              : '${context.weeks(_viewWeeks)} ${(_pageSuccessRate! * 100).round()}%',
                          style: const TextStyle(fontSize: 11),
                        ),
                        const SizedBox(height: 3),
                        LinearProgressIndicator(
                          value: _pageSuccessRate ?? 0,
                          minHeight: 4,
                          color: const Color(0xFFB7833E),
                          backgroundColor: const Color(0xFFD8CEB7),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: context.tr('성장과 여행 보기'),
              child: InkWell(
                key: const Key('open-growth-page'),
                onTap: _openGrowthPage,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 5,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.hiking,
                        size: 20,
                        color: Color(0xFF6E7B4E),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        context.footprintPoints(_footprintPoints),
                        key: const Key('landscape-footprint-points'),
                        style: const TextStyle(fontSize: 11),
                      ),
                      const SizedBox(width: 7),
                      Text('Lv.$_level'),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 55,
                        child: LinearProgressIndicator(
                          value: _levelProgress / 100,
                          color: const Color(0xFF788B57),
                          backgroundColor: const Color(0xFFD8CEB7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: context.tr(_soundEnabled ? '소리 끄기' : '소리 켜기'),
              onPressed: () => setState(() => _soundEnabled = !_soundEnabled),
              icon: Icon(
                _soundEnabled
                    ? Icons.volume_up_outlined
                    : Icons.volume_off_outlined,
              ),
            ),
            IconButton(
              key: const Key('open-account-dialog'),
              tooltip: context.tr('계정 및 클라우드 기능'),
              onPressed: _showAccountDialog,
              icon: Icon(
                _cloudUser == null
                    ? Icons.account_circle_outlined
                    : Icons.account_circle,
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }

  Future<void> _showAccountDialog() async {
    final service = widget.accountService;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StreamBuilder<CloudUser?>(
        initialData: service?.currentUser,
        stream: service?.userChanges,
        builder: (context, snapshot) {
          final user = snapshot.data;
          return AlertDialog(
            title: Text(context.tr('계정 및 클라우드 기능')),
            scrollable: true,
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (user == null) ...[
                    Text(
                      context.tr(
                        '로그인하지 않아도 지금처럼 모든 기본 기능을 사용할 수 있으며, 할 일은 기기에 저장됩니다.',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.tr(
                        '로그인하면 앞으로 Google 캘린더 연동, 외부 AI 일정 등록, 공동 챌린지와 클라우드 동기화를 사용할 수 있습니다.',
                      ),
                    ),
                  ] else ...[
                    Text(
                      user.displayName?.trim().isNotEmpty == true
                          ? user.displayName!
                          : context.tr('로그인됨'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (user.email != null) Text(user.email!),
                    const SizedBox(height: 14),
                    if (_cloudSyncEnabled) ...[
                      Row(
                        children: [
                          Icon(
                            _cloudSyncPending
                                ? Icons.cloud_upload_outlined
                                : Icons.cloud_done_outlined,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.tr(
                                _cloudSyncPending
                                    ? '기기에 저장됨 · 동기화 대기'
                                    : '클라우드 동기화 사용 중',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _cloudSyncPending
                            ? context.tr('인터넷 연결 시 다시 동기화합니다.')
                            : _lastCloudSyncAt == null
                            ? context.tr('동기화 준비 중')
                            : context.lastCloudCheckLabel(_lastCloudSyncAt!),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.tr(
                          '할 일 동기화는 이 앱의 할 일과 완료 상태를 클라우드에 저장하고 다른 기기와 맞춥니다. Google Calendar 일정은 가져오지 않습니다.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ] else
                      Text(
                        context.tr(
                          '현재 일정은 기기에 저장됩니다. 원할 때 클라우드 동기화를 시작할 수 있습니다.',
                        ),
                      ),
                    if (_googleCalendarBetaEnabled &&
                        service is GoogleCalendarAuthorizationService) ...[
                      const SizedBox(height: 18),
                      const Divider(),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.calendar_month_outlined, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.tr('Google Calendar'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                context.tr(
                                  (service as GoogleCalendarAuthorizationService)
                                          .isGoogleCalendarConnected
                                      ? 'Calendar 연결됨'
                                      : 'Calendar 연결 필요',
                                ),
                                style: TextStyle(
                                  color:
                                      (service
                                              as GoogleCalendarAuthorizationService)
                                          .isGoogleCalendarConnected
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.tr(
                          'Google 일정은 앱을 열 때 자동으로 다시 표시됩니다. 미션으로 추가한 항목만 성장 기록과 완료 체크에 반영됩니다.',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.info_outline, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    context.tr(
                                      '휴대폰 캘린더 앱이 위에 표시된 Google 계정의 일정을 보여주는지 먼저 확인해 주세요.',
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              context.tr(
                                '연동된 일정은 Google Calendar에서 삭제한 뒤 ‘캘린더 일정 불러오기’를 다시 누르면 앱에서도 사라집니다.',
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              context.tr(
                                '일정을 미션으로 추가하면 독립된 할 일이 됩니다. 이후 Google 일정을 삭제해도 미션은 유지되며 앱에서 수정하거나 삭제할 수 있습니다.',
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              context.tr(
                                '다른 캘린더 앱에서 만든 일정은 Google Calendar에 반영되기까지 시간이 걸릴 수 있습니다. 일정이 보이지 않으면 Google Calendar 앱에서 먼저 확인한 뒤 잠시 후 다시 동기화해 주세요.',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            actions: [
              if (service != null && user == null)
                FilledButton.icon(
                  key: const Key('google-sign-in'),
                  onPressed: () async {
                    try {
                      await service.signInWithGoogle();
                    } catch (error) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(
                          content: Text(
                            this.context.tr('Google 로그인을 시작하지 못했습니다.'),
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.login),
                  label: Text(context.tr('Google로 로그인')),
                ),
              if (service != null && user != null)
                if (!_cloudSyncEnabled)
                  FilledButton.icon(
                    key: const Key('enable-cloud-sync'),
                    onPressed: _cloudSyncing
                        ? null
                        : () => _enableCloudSync(context),
                    icon: _cloudSyncing
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_upload_outlined),
                    label: Text(context.tr('클라우드 동기화 시작')),
                  ),
              if (service != null && user != null && _cloudSyncEnabled)
                OutlinedButton.icon(
                  key: const Key('sync-cloud-now'),
                  onPressed: _cloudSyncing ? null : () => _syncNow(context),
                  icon: const Icon(Icons.sync),
                  label: Text(context.tr('할 일 클라우드 동기화')),
                ),
              if (_googleCalendarBetaEnabled &&
                  user != null &&
                  service is GoogleCalendarAuthorizationService)
                OutlinedButton.icon(
                  key: const Key('connect-google-calendar'),
                  onPressed: () async {
                    try {
                      await (service as GoogleCalendarAuthorizationService)
                          .authorizeGoogleCalendar();
                      if (!mounted) return;
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(
                          content: Text(
                            this.context.tr('Google Calendar 권한 화면을 열었습니다.'),
                          ),
                        ),
                      );
                    } catch (error) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(
                          content: Text(
                            this.context.tr('Google Calendar 연결을 시작하지 못했습니다.'),
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(
                    context.tr(
                      (service as GoogleCalendarAuthorizationService)
                              .isGoogleCalendarConnected
                          ? 'Google Calendar 다시 연결'
                          : 'Google Calendar 연결',
                    ),
                  ),
                ),
              if (_googleCalendarBetaEnabled &&
                  user != null &&
                  service is CalendarEventService)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ValueListenableBuilder<bool>(
                      valueListenable: _calendarSyncing,
                      builder: (context, syncing, _) => OutlinedButton.icon(
                        key: const Key('sync-google-calendar'),
                        onPressed: syncing
                            ? null
                            : () async {
                                Navigator.pop(dialogContext);
                                await _syncCalendar();
                              },
                        icon: syncing
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.event_repeat_outlined),
                        label: Text(context.tr('Google Calendar 동기화')),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _lastCalendarSyncAt == null
                          ? context.tr('아직 동기화하지 않음')
                          : context.lastSyncLabel(_lastCalendarSyncAt!),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              // Diagnostics are a debugging aid; keep them out of releases.
              if (kDebugMode)
                TextButton(
                  key: const Key('todo-sync-diagnostics'),
                  onPressed: () => _showTodoDiagnostics(),
                  child: Text(_todoDiagnosticsLabel),
                ),
              if (service != null && user != null)
                TextButton(
                  key: const Key('delete-cloud-account'),
                  onPressed: () =>
                      _confirmAndDeleteAccount(dialogContext, service, user),
                  child: Text(
                    context.tr('계정 삭제'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (service != null && user != null)
                TextButton(
                  key: const Key('cloud-sign-out'),
                  onPressed: () async {
                    await service.signOut();
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(context.tr('로그아웃')),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.tr('닫기')),
              ),
            ],
          );
        },
      ),
    );
    if (mounted) setState(() {});
  }

  String get _todoDiagnosticsLabel =>
      switch (Localizations.localeOf(context).languageCode) {
        'ko' => '할 일 동기화 진단',
        'ja' => 'タスク同期の診断',
        'es' => 'Diagnóstico de sincronización',
        _ => 'Task sync diagnostics',
      };

  Future<void> _showTodoDiagnostics() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = await _todoStore.load();
    if (!mounted) return;
    Map<String, Object> counts(List<TodoItem> items) => {
      'records': items.length,
      'uniqueIds': items.map((item) => item.id).toSet().length,
      'templates': items.where((item) => item.isRecurringTemplate).length,
    };
    final report = const JsonEncoder.withIndent('  ').convert({
      'diagnosticVersion': 1,
      'selectedDate': _dateKey(_portraitSelectedDate),
      'cloudEnabled': _cloudSyncEnabled,
      'pending': _cloudSyncPending,
      'memory': counts(_todos),
      'device': counts(stored),
      'visibleDay': counts(_itemsFor(_portraitSelectedDate)),
      'duplicateBackup': preferences.containsKey(
        LocalTodoStore.duplicateBackupKey,
      ),
    });
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_todoDiagnosticsLabel),
        content: SingleChildScrollView(child: SelectableText(report)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('닫기')),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAndDeleteAccount(
    BuildContext accountDialogContext,
    CloudAccountService service,
    CloudUser user,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (confirmContext) => AlertDialog(
        title: Text(confirmContext.tr('계정을 삭제할까요?')),
        content: Text(
          confirmContext.tr('클라우드 계정과 클라우드 일정이 영구 삭제됩니다. 이 기기에 저장된 일정은 유지됩니다.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(confirmContext, false),
            child: Text(confirmContext.tr('취소')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(confirmContext, true),
            child: Text(confirmContext.tr('삭제')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await service.deleteAccount();
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_cloudSyncPreferenceKey(user.id));
      await preferences.remove(_cloudPendingPreferenceKey(user.id));
      if (accountDialogContext.mounted) {
        Navigator.pop(accountDialogContext);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('계정 삭제를 완료하지 못했습니다.'))));
    }
  }

  Future<void> _showPrivacyPolicy() => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr('개인정보처리방침')),
      content: Text(
        dialogContext.tr(
          '로그인하지 않으면 할 일과 설정은 기기 내부에만 저장됩니다. Google 로그인을 선택하면 인증에 필요한 계정 정보가 Supabase와 Google에 전송되며, 클라우드 동기화를 시작하면 일정이 Supabase에 저장됩니다.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => launchUrl(
            Uri.parse('https://ken-do-it.github.io/small-steps-app/'),
            mode: LaunchMode.externalApplication,
          ),
          child: Text(dialogContext.tr('원문 보기')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(dialogContext.tr('확인')),
        ),
      ],
    ),
  );

  Widget _buildWeek(DateTime start) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(
          left: BorderSide(color: line, width: 1),
          right: BorderSide(color: line, width: 1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: List.generate(7, (index) {
          final date = start.add(Duration(days: index));
          return Expanded(
            child: _DayColumn(
              date: date,
              items: _itemsFor(date),
              calendarEvents: _visibleCalendarEventsFor(date),
              viewWeeks: _viewWeeks,
              isToday: _sameDay(date, DateTime.now()),
              onAdd: () => _openEditor(date),
              onToggle: _toggle,
              onEdit: (todo) => _openEditor(date, todo),
            ),
          );
        }),
      ),
    );
  }
}

class _EditResult {
  const _EditResult(
    this.title,
    this.priority,
    this.repeat, {
    this.interval = 1,
    this.weekdays = const {},
    this.endType = RepeatEndType.never,
    this.repeatCount,
    this.endDate,
  }) : delete = false;
  const _EditResult.delete()
    : title = '',
      priority = Priority.normal,
      repeat = RepeatRule.none,
      interval = 1,
      weekdays = const {},
      endType = RepeatEndType.never,
      repeatCount = null,
      endDate = null,
      delete = true;

  final String title;
  final Priority priority;
  final RepeatRule repeat;
  final int interval;
  final Set<int> weekdays;
  final RepeatEndType endType;
  final int? repeatCount;
  final DateTime? endDate;
  final bool delete;
}

class _DateNavigatorDialog extends StatefulWidget {
  const _DateNavigatorDialog({
    required this.initialDate,
    required this.weekStartsMonday,
  });

  final DateTime initialDate;
  final bool weekStartsMonday;

  @override
  State<_DateNavigatorDialog> createState() => _DateNavigatorDialogState();
}

class _DateNavigatorDialogState extends State<_DateNavigatorDialog> {
  late DateTime _focus;
  DateNavigationLevel _level = DateNavigationLevel.fortnight;

  @override
  void initState() {
    super.initState();
    _focus = widget.initialDate;
  }

  DateTime _startOfWeek(DateTime date) {
    final clean = DateTime(date.year, date.month, date.day);
    final offset = widget.weekStartsMonday
        ? clean.weekday - DateTime.monday
        : clean.weekday % 7;
    return clean.subtract(Duration(days: offset));
  }

  void _choose(DateTime date) => Navigator.pop(context, date);

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: _DiaryPageState.paper,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SizedBox(
        width: math.min(650, screen.width - 72),
        height: math.min(430, screen.height - 32),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    context.tr('날짜 찾아가기'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: context.tr('이전'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _focus = switch (_level) {
                        DateNavigationLevel.fortnight => _focus.subtract(
                          const Duration(days: 14),
                        ),
                        DateNavigationLevel.month ||
                        DateNavigationLevel.months => DateTime(
                          _focus.year - 1,
                          _focus.month,
                        ),
                        DateNavigationLevel.year => DateTime(_focus.year - 12),
                      };
                    }),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(switch (_level) {
                    DateNavigationLevel.fortnight => '${_focus.year}',
                    DateNavigationLevel.month => MaterialLocalizations.of(
                      context,
                    ).formatMonthYear(_focus),
                    DateNavigationLevel.months => '${_focus.year}',
                    DateNavigationLevel.year =>
                      '${_focus.year - 5}–${_focus.year + 6}',
                  }, style: const TextStyle(fontSize: 20)),
                  IconButton(
                    tooltip: context.tr('다음'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _focus = switch (_level) {
                        DateNavigationLevel.fortnight => _focus.add(
                          const Duration(days: 14),
                        ),
                        DateNavigationLevel.month ||
                        DateNavigationLevel.months => DateTime(
                          _focus.year + 1,
                          _focus.month,
                        ),
                        DateNavigationLevel.year => DateTime(_focus.year + 12),
                      };
                    }),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SegmentedButton<DateNavigationLevel>(
                segments: [
                  ButtonSegment(
                    value: DateNavigationLevel.fortnight,
                    label: Text(context.tr('2주')),
                  ),
                  ButtonSegment(
                    value: DateNavigationLevel.month,
                    label: Text(context.tr('월')),
                  ),
                  ButtonSegment(
                    value: DateNavigationLevel.months,
                    label: Text(context.tr('12개월')),
                  ),
                  ButtonSegment(
                    value: DateNavigationLevel.year,
                    label: Text(context.tr('연도')),
                  ),
                ],
                selected: {_level},
                onSelectionChanged: (value) =>
                    setState(() => _level = value.first),
              ),
              const SizedBox(height: 8),
              Expanded(child: _buildLevel()),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => _choose(DateTime.now()),
                    child: Text(context.tr('오늘')),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.tr('취소')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLevel() {
    return switch (_level) {
      DateNavigationLevel.fortnight => _buildFortnights(),
      DateNavigationLevel.month => _buildMonthDays(),
      DateNavigationLevel.months => _buildMonths(),
      DateNavigationLevel.year => _buildYears(),
    };
  }

  Widget _buildMonthDays() {
    final first = DateTime(_focus.year, _focus.month, 1);
    final daysInMonth = DateTime(_focus.year, _focus.month + 1, 0).day;
    final leading = widget.weekStartsMonday
        ? first.weekday - DateTime.monday
        : first.weekday % 7;
    final sundayFirst = MaterialLocalizations.of(context).narrowWeekdays;
    final labels = widget.weekStartsMonday
        ? [...sundayFirst.skip(1), sundayFirst.first]
        : sundayFirst;
    final cells = ((leading + daysInMonth + 6) ~/ 7) * 7;
    return Column(
      children: [
        Row(
          children: [
            for (final label in labels)
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final rows = cells ~/ 7;
              final rowHeight =
                  (constraints.maxHeight - ((rows - 1) * 2)) / rows;
              return GridView.builder(
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisExtent: rowHeight,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                ),
                itemCount: cells,
                itemBuilder: (context, index) {
                  final day = index - leading + 1;
                  if (day < 1 || day > daysInMonth) {
                    return const SizedBox.shrink();
                  }
                  final date = DateTime(_focus.year, _focus.month, day);
                  final selected = day == _focus.day;
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _choose(date),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: selected ? const Color(0x33B7833E) : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '$day',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFortnights() {
    final center = _startOfWeek(_focus);
    final starts = [
      for (var offset = -42; offset <= 42; offset += 14)
        center.add(Duration(days: offset)),
    ];
    return ListView.separated(
      itemCount: starts.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final start = starts[index];
        final end = start.add(const Duration(days: 13));
        return ListTile(
          dense: true,
          leading: const Icon(Icons.calendar_view_week_outlined),
          title: Text(
            '${start.year}.${start.month}.${start.day} — '
            '${end.year}.${end.month}.${end.day}',
          ),
          onTap: () => _choose(start),
        );
      },
    );
  }

  Widget _buildMonths() => Column(
    children: [
      for (var row = 0; row < 3; row++)
        Expanded(
          child: Row(
            children: [
              for (var column = 0; column < 4; column++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() {
                      _focus = DateTime(_focus.year, row * 4 + column + 1, 1);
                      _level = DateNavigationLevel.month;
                    }),
                    child: Center(
                      child: Text(
                        MaterialLocalizations.of(context).formatMonthYear(
                          DateTime(_focus.year, row * 4 + column + 1),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
    ],
  );

  Widget _buildYears() {
    final years = [
      for (var year = _focus.year - 5; year <= _focus.year + 6; year++) year,
    ];
    return Column(
      children: [
        for (var row = 0; row < 3; row++)
          Expanded(
            child: Row(
              children: [
                for (var column = 0; column < 4; column++)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() {
                        _focus = DateTime(
                          years[row * 4 + column],
                          _focus.month,
                          1,
                        );
                        _level = DateNavigationLevel.months;
                      }),
                      child: Center(child: Text('${years[row * 4 + column]}')),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RepeatScopeDialog extends StatelessWidget {
  const _RepeatScopeDialog({required this.isDelete});

  final bool isDelete;

  @override
  Widget build(BuildContext context) {
    final accent = isDelete ? const Color(0xFFB45149) : const Color(0xFF8B5700);
    return Dialog(
      backgroundColor: _DiaryPageState.paper,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.repeatScopeTitle(isDelete),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.repeatScopePrompt(isDelete),
                style: const TextStyle(color: Color(0xFF756955)),
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _RepeatScopeOption(
                      icon: Icons.event,
                      title: context.tr('이번 일정만'),
                      description: context.tr('선택한 날짜 한 번에만 적용'),
                      accent: accent,
                      onTap: () =>
                          Navigator.pop(context, RepeatEditScope.single),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _RepeatScopeOption(
                      icon: Icons.arrow_forward,
                      title: context.tr('이번 및 이후'),
                      description: context.tr('선택한 날짜부터 앞으로 적용'),
                      accent: accent,
                      onTap: () =>
                          Navigator.pop(context, RepeatEditScope.following),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _RepeatScopeOption(
                      icon: Icons.repeat,
                      title: context.tr('모든 반복 일정'),
                      description: context.tr('과거와 미래 전체에 적용'),
                      accent: accent,
                      onTap: () => Navigator.pop(context, RepeatEditScope.all),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.tr('취소')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RepeatScopeOption extends StatelessWidget {
  const _RepeatScopeOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0x66FFF9EA),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Color(0xFFC9B99A)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: accent, size: 22),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                maxLines: 2,
                style: const TextStyle(fontSize: 11, color: Color(0xFF756955)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodoEditorDialog extends StatefulWidget {
  const _TodoEditorDialog({required this.date, this.existing});

  final DateTime date;
  final TodoItem? existing;

  @override
  State<_TodoEditorDialog> createState() => _TodoEditorDialogState();
}

class _TodoEditorDialogState extends State<_TodoEditorDialog> {
  late final TextEditingController _titleController;
  late final FocusNode _titleFocusNode;
  final ScrollController _settingsScrollController = ScrollController();
  late Priority _priority;
  late RepeatRule _repeat;
  late int _interval;
  late Set<int> _weekdays;
  late RepeatEndType _endType;
  late int _repeatCount;
  DateTime? _endDate;
  bool _closing = false;
  bool _refinementDismissed = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.existing?.title ?? '',
    );
    _titleFocusNode = FocusNode();
    _priority = widget.existing?.priority ?? Priority.normal;
    _repeat = widget.existing?.repeatRule ?? RepeatRule.none;
    _interval = widget.existing?.repeatInterval ?? 1;
    _weekdays = {
      ...(widget.existing?.repeatWeekdays ?? <int>{widget.date.weekday}),
    };
    _endType = widget.existing?.repeatEndType ?? RepeatEndType.never;
    _repeatCount = widget.existing?.repeatCount ?? 10;
    _endDate = widget.existing?.repeatEndDate;
  }

  @override
  void dispose() {
    _settingsScrollController.dispose();
    _titleFocusNode.dispose();
    _titleController.dispose();
    super.dispose();
  }

  void _close([_EditResult? result]) {
    if (_closing) return;
    _closing = true;
    _titleFocusNode.unfocus();
    Navigator.of(context).pop(result);
  }

  _EditResult _result() => _EditResult(
    _titleController.text,
    _priority,
    _repeat,
    interval: _interval,
    weekdays: _weekdays,
    endType: _endType,
    repeatCount: _endType == RepeatEndType.count ? _repeatCount : null,
    endDate: _endType == RepeatEndType.date ? _endDate : null,
  );

  String get _repeatSummary {
    if (_repeat == RepeatRule.none) return context.tr('반복 없음');
    final cadence = switch (_repeat) {
      RepeatRule.daily => context.repeatEvery(_interval, _repeat),
      RepeatRule.weekdays => context.weekdayCadence(_interval),
      RepeatRule.weekly => context.repeatEvery(_interval, _repeat),
      RepeatRule.monthly => context.repeatEvery(_interval, _repeat),
      RepeatRule.none => '',
    };
    final ending = switch (_endType) {
      RepeatEndType.never => context.tr('종료 없음'),
      RepeatEndType.count => context.repeatCount(_repeatCount),
      RepeatEndType.date =>
        _endDate == null
            ? context.tr('종료 날짜 미선택')
            : MaterialLocalizations.of(context).formatCompactDate(_endDate!),
    };
    return '$cadence · $ending';
  }

  Future<void> _openRepeatSettings() async {
    var interval = _interval;
    var weekdays = {..._weekdays};
    var endType = _endType;
    var repeatCount = _repeatCount;
    var endDate = _endDate;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          backgroundColor: _DiaryPageState.paper,
          alignment: Alignment.center,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          constraints: BoxConstraints(
            maxWidth: 720,
            maxHeight: MediaQuery.sizeOf(context).height - 24,
          ),
          titlePadding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
          contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
          title: Text(context.tr('반복 상세 설정')),
          content: SizedBox(
            width: math.min(640, MediaQuery.sizeOf(context).width - 110),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(context.tr('반복 간격')),
                      const SizedBox(width: 16),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 38,
                          height: 38,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: interval > 1
                            ? () => update(() => interval--)
                            : null,
                        icon: const Icon(Icons.remove),
                      ),
                      Text('$interval', style: const TextStyle(fontSize: 18)),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 38,
                          height: 38,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: interval < 12
                            ? () => update(() => interval++)
                            : null,
                        icon: const Icon(Icons.add),
                      ),
                      Text(switch (_repeat) {
                        RepeatRule.daily => context.tr('일마다'),
                        RepeatRule.weekdays => context.tr('주마다'),
                        RepeatRule.weekly => context.tr('주마다'),
                        RepeatRule.monthly => context.tr('개월마다'),
                        RepeatRule.none => '',
                      }),
                    ],
                  ),
                  if (_repeat == RepeatRule.weekly) ...[
                    const SizedBox(height: 2),
                    Text(context.tr('반복할 요일')),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (var day = 1; day <= 7; day++)
                          FilterChip(
                            label: Text(
                              MaterialLocalizations.of(
                                context,
                              ).narrowWeekdays[day % 7],
                            ),
                            selected: weekdays.contains(day),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onSelected: (selected) => update(() {
                              if (selected) {
                                weekdays.add(day);
                              } else if (weekdays.length > 1) {
                                weekdays.remove(day);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(context.tr('반복 종료')),
                  const SizedBox(height: 4),
                  SegmentedButton<RepeatEndType>(
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      minimumSize: WidgetStatePropertyAll(Size(80, 42)),
                    ),
                    segments: [
                      ButtonSegment(
                        value: RepeatEndType.never,
                        label: Text(context.tr('계속')),
                      ),
                      ButtonSegment(
                        value: RepeatEndType.count,
                        label: Text(context.tr('횟수')),
                      ),
                      ButtonSegment(
                        value: RepeatEndType.date,
                        label: Text(context.tr('날짜')),
                      ),
                    ],
                    selected: {endType},
                    onSelectionChanged: (value) =>
                        update(() => endType = value.first),
                  ),
                  if (endType == RepeatEndType.never)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(context.tr('종료 날짜 없이 계속 반복됩니다.')),
                    ),
                  if (endType == RepeatEndType.count)
                    SizedBox(
                      height: 42,
                      child: Row(
                        children: [
                          Text(context.tr('총 반복 횟수')),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 36,
                              height: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: repeatCount > 1
                                ? () => update(() => repeatCount--)
                                : null,
                            icon: const Icon(Icons.remove),
                          ),
                          SizedBox(
                            width: 52,
                            child: Text(
                              context.repeatCount(repeatCount),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 36,
                              height: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: repeatCount < 999
                                ? () => update(() => repeatCount++)
                                : null,
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                    ),
                  if (endType == RepeatEndType.date)
                    SizedBox(
                      height: 42,
                      child: Row(
                        children: [
                          Text(context.tr('종료 날짜')),
                          const Spacer(),
                          TextButton(
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate:
                                    endDate ??
                                    widget.date.add(const Duration(days: 30)),
                                firstDate: widget.date,
                                lastDate: DateTime(widget.date.year + 10),
                              );
                              if (picked != null) {
                                update(() => endDate = picked);
                              }
                            },
                            child: Text(
                              endDate == null
                                  ? context.tr('선택')
                                  : MaterialLocalizations.of(
                                      context,
                                    ).formatCompactDate(endDate!),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.tr('취소')),
            ),
            FilledButton(
              onPressed: endType == RepeatEndType.date && endDate == null
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: Text(context.tr('적용')),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _interval = interval;
        _weekdays = weekdays;
        _endType = endType;
        _repeatCount = repeatCount;
        _endDate = endDate;
      });
    }
  }

  Widget _buildTitleField({required bool compact}) => TextField(
    key: const Key('todo-title-field'),
    controller: _titleController,
    focusNode: _titleFocusNode,
    autofocus: true,
    maxLength: 40,
    textInputAction: TextInputAction.done,
    decoration: InputDecoration(
      labelText: context.tr('무엇을 시도해 볼까요?'),
      isDense: true,
      counterText: compact ? '' : null,
      contentPadding: EdgeInsets.fromLTRB(
        14,
        compact ? 11 : 16,
        14,
        compact ? 10 : 14,
      ),
    ),
    onTapOutside: (_) => _titleFocusNode.unfocus(),
    onSubmitted: (_) => _titleFocusNode.unfocus(),
    onChanged: (_) => setState(() => _refinementDismissed = false),
  );

  List<String> get _refinementSuggestions {
    if (_refinementDismissed) return const [];
    final title = _titleController.text.trim().toLowerCase();
    if (title.isEmpty) return const [];
    final language = Localizations.localeOf(context).languageCode;
    final exerciseKeywords = switch (language) {
      'en' => const {'exercise', 'work out', 'workout'},
      'ja' => const {'運動', '運動する'},
      'es' => const {'ejercicio', 'hacer ejercicio'},
      _ => const {'운동', '운동하기', '헬스', '헬스하기'},
    };
    final studyKeywords = switch (language) {
      'en' => const {'study', 'studying'},
      'ja' => const {'勉強', '勉強する'},
      'es' => const {'estudiar', 'estudio'},
      _ => const {'공부', '공부하기', '학습', '학습하기'},
    };
    final readingKeywords = switch (language) {
      'en' => const {'read', 'reading'},
      'ja' => const {'読書', '本を読む'},
      'es' => const {'leer', 'lectura'},
      _ => const {'독서', '독서하기', '책 읽기', '책읽기'},
    };
    final codingKeywords = switch (language) {
      'en' => const {'code', 'coding', 'programming'},
      'ja' => const {'コーディング', 'プログラミング'},
      'es' => const {'programar', 'programación', 'código'},
      _ => const {'코딩', '코딩하기', '프로그래밍', '프로그래밍하기'},
    };
    final jobKeywords = switch (language) {
      'en' => const {'job search', 'prepare for a job', 'job preparation'},
      'ja' => const {'就職活動', '就活', '就職準備'},
      'es' => const {'buscar trabajo', 'búsqueda de empleo', 'preparar empleo'},
      _ => const {'취업 준비', '취업준비', '취업 준비하기', '취업하기'},
    };
    final cleaningKeywords = switch (language) {
      'en' => const {'clean', 'cleaning'},
      'ja' => const {'掃除', '掃除する'},
      'es' => const {'limpiar', 'limpieza'},
      _ => const {'청소', '청소하기', '집 청소', '집청소'},
    };
    if (exerciseKeywords.contains(title)) {
      return switch (language) {
        'en' => const [
          'Stretch for 10 minutes',
          'Walk for 20 minutes',
          'Put on workout clothes',
        ],
        'ja' => const ['10分ストレッチする', '20分歩く', '運動着に着替えて5分始める'],
        'es' => const [
          'Estirar durante 10 minutos',
          'Caminar durante 20 minutos',
          'Ponerme ropa deportiva',
        ],
        _ => const ['10분 스트레칭하기', '20분 걷기', '운동복 입고 5분 시작하기'],
      };
    }
    if (studyKeywords.contains(title)) {
      return switch (language) {
        'en' => const [
          'Study for 25 minutes',
          'Read 5 pages',
          'Solve 3 practice problems',
        ],
        'ja' => const ['25分勉強する', '教材を5ページ読む', '練習問題を3問解く'],
        'es' => const [
          'Estudiar durante 25 minutos',
          'Leer 5 páginas',
          'Resolver 3 ejercicios',
        ],
        _ => const ['25분 공부하기', '교재 5쪽 읽기', '문제 3개 풀기'],
      };
    }
    if (readingKeywords.contains(title)) {
      return switch (language) {
        'en' => const [
          'Read for 10 minutes',
          'Read 5 pages',
          'Open the book and read 1 page',
        ],
        'ja' => const ['10分読書する', '本を5ページ読む', '本を開いて1ページ読む'],
        'es' => const [
          'Leer durante 10 minutos',
          'Leer 5 páginas',
          'Abrir el libro y leer 1 página',
        ],
        _ => const ['10분 독서하기', '책 5쪽 읽기', '책을 펼쳐 1쪽 읽기'],
      };
    }
    if (codingKeywords.contains(title)) {
      return switch (language) {
        'en' => const [
          'Code for 20 minutes',
          'Fix one small bug',
          'Open the project and write one line',
        ],
        'ja' => const ['20分コーディングする', '小さなバグを1つ直す', 'プロジェクトを開いて1行書く'],
        'es' => const [
          'Programar durante 20 minutos',
          'Corregir un error pequeño',
          'Abrir el proyecto y escribir una línea',
        ],
        _ => const ['20분 코딩하기', '작은 오류 1개 수정하기', '프로젝트를 열고 코드 한 줄 작성하기'],
      };
    }
    if (jobKeywords.contains(title)) {
      return switch (language) {
        'en' => const [
          'Review one job posting',
          'Improve one résumé sentence',
          'Submit one application',
        ],
        'ja' => const ['求人を1件確認する', '履歴書の文章を1つ直す', '1社に応募する'],
        'es' => const [
          'Revisar una oferta de empleo',
          'Mejorar una frase del currículum',
          'Enviar una solicitud',
        ],
        _ => const ['채용 공고 1개 확인하기', '이력서 문장 1개 수정하기', '지원서 1개 제출하기'],
      };
    }
    if (cleaningKeywords.contains(title)) {
      return switch (language) {
        'en' => const [
          'Clean for 10 minutes',
          'Clear the top of the desk',
          'Put away 5 items',
        ],
        'ja' => const ['10分掃除する', '机の上を片づける', '物を5つ片づける'],
        'es' => const [
          'Limpiar durante 10 minutos',
          'Ordenar la superficie del escritorio',
          'Guardar 5 objetos',
        ],
        _ => const ['10분 청소하기', '책상 위 정리하기', '물건 5개 제자리에 두기'],
      };
    }
    return const [];
  }

  void _applyRefinement(String suggestion) {
    _titleController.value = TextEditingValue(
      text: suggestion,
      selection: TextSelection.collapsed(offset: suggestion.length),
    );
    setState(() => _refinementDismissed = true);
    _titleFocusNode.requestFocus();
  }

  Widget _buildRefinementHelper(List<String> suggestions) => Container(
    key: const Key('todo-refinement-helper'),
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(12, 8, 6, 10),
    decoration: BoxDecoration(
      color: const Color(0x66FFF9EA),
      border: Border.all(color: const Color(0xFFC9B99A)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_fix_high, size: 18, color: Color(0xFF788B57)),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                context.tr('조금 더 구체적으로 만들어 볼까요?'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              key: const Key('dismiss-refinement-helper'),
              tooltip: context.tr('닫기'),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              padding: EdgeInsets.zero,
              onPressed: () => setState(() => _refinementDismissed = true),
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
        Text(
          context.tr('작은 행동으로 바꾸면 시작하기 쉬워요. 제안을 선택하거나 그대로 저장할 수 있어요.'),
          style: const TextStyle(fontSize: 11, color: Color(0xFF756955)),
        ),
        const SizedBox(height: 7),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final suggestion in suggestions)
              ActionChip(
                key: ValueKey('refinement-$suggestion'),
                label: Text(suggestion),
                visualDensity: VisualDensity.compact,
                onPressed: () => _applyRefinement(suggestion),
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final mediaQuery = MediaQuery.of(context);
    final keyboardVisible = mediaQuery.viewInsets.bottom > 0;
    // DialogRoute already removes viewInsets from its layout constraints.
    // Subtracting the keyboard here again would collapse the scrollable body.
    final availableHeight = math.max(180.0, mediaQuery.size.height - 16);
    final refinementSuggestions = _refinementSuggestions;
    return Dialog(
      backgroundColor: _DiaryPageState.paper,
      clipBehavior: Clip.antiAlias,
      alignment: keyboardVisible ? const Alignment(0, -0.45) : Alignment.center,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: SizedBox(
        key: const Key('todo-editor-dialog'),
        width: 680,
        // A concrete height makes the middle flex area participate in layout.
        // DialogRoute clamps this to the space remaining above the keyboard.
        height: availableHeight,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            keyboardVisible ? 16 : 24,
            keyboardVisible ? 10 : 16,
            keyboardVisible ? 16 : 24,
            keyboardVisible ? 8 : 12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      existing == null
                          ? '${MaterialLocalizations.of(context).formatMediumDate(widget.date)} · ${context.tr('할 일 추가')}'
                          : context.tr('할 일 수정'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(onPressed: _close, child: Text(context.tr('취소'))),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _close(_result()),
                    child: Text(context.tr(existing == null ? '추가' : '저장')),
                  ),
                ],
              ),
              SizedBox(height: keyboardVisible ? 6 : 12),
              // This field must remain under the same parent while the IME
              // opens. Moving it between layout branches drops Android focus.
              _buildTitleField(compact: keyboardVisible),
              // Keep the outlined labels below from visually colliding with
              // the title field, including while the keyboard is visible.
              SizedBox(height: keyboardVisible ? 12 : 16),
              Expanded(
                key: const Key('todo-editor-content-area'),
                child: Scrollbar(
                  controller: _settingsScrollController,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    key: const Key('todo-editor-scroll-area'),
                    controller: _settingsScrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.only(
                      top: 2,
                      right: 10,
                      bottom: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (refinementSuggestions.isNotEmpty) ...[
                          _buildRefinementHelper(refinementSuggestions),
                          const SizedBox(height: 12),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<Priority>(
                                initialValue: _priority,
                                isDense: true,
                                decoration: InputDecoration(
                                  labelText: context.tr('중요도'),
                                  isDense: true,
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    12,
                                    10,
                                    12,
                                    8,
                                  ),
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: Priority.normal,
                                    child: Text(context.tr('일반')),
                                  ),
                                  DropdownMenuItem(
                                    value: Priority.important,
                                    child: Text(context.tr('중요')),
                                  ),
                                  DropdownMenuItem(
                                    value: Priority.urgent,
                                    child: Text(context.tr('긴급')),
                                  ),
                                ],
                                onChanged: (value) => setState(
                                  () => _priority = value ?? Priority.normal,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<RepeatRule>(
                                initialValue: _repeat,
                                isDense: true,
                                decoration: InputDecoration(
                                  labelText: context.tr('반복'),
                                  isDense: true,
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    12,
                                    10,
                                    12,
                                    8,
                                  ),
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: RepeatRule.none,
                                    child: Text(context.tr('반복 없음')),
                                  ),
                                  DropdownMenuItem(
                                    value: RepeatRule.daily,
                                    child: Text(context.tr('매일')),
                                  ),
                                  DropdownMenuItem(
                                    value: RepeatRule.weekdays,
                                    child: Text(context.tr('평일')),
                                  ),
                                  DropdownMenuItem(
                                    value: RepeatRule.weekly,
                                    child: Text(context.tr('매주')),
                                  ),
                                  DropdownMenuItem(
                                    value: RepeatRule.monthly,
                                    child: Text(context.tr('매월')),
                                  ),
                                ],
                                onChanged: (value) => setState(
                                  () => _repeat = value ?? RepeatRule.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_repeat != RepeatRule.none) ...[
                          const SizedBox(height: 10),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: _openRepeatSettings,
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 64),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: const Color(0xFFB8A98C),
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.repeat),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          context.tr('반복 상세 설정'),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _repeatSummary,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF756955),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (existing != null)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () =>
                                  _close(const _EditResult.delete()),
                              child: Text(
                                context.tr('삭제'),
                                style: const TextStyle(color: Colors.red),
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PortraitGridDayColumn extends StatelessWidget {
  const _PortraitGridDayColumn({
    required this.date,
    required this.items,
    required this.calendarEvents,
    required this.isToday,
    required this.onOpenDay,
    required this.onAdd,
    required this.onToggle,
    required this.onEdit,
  });

  final DateTime date;
  final List<TodoItem> items;
  final List<CalendarEvent> calendarEvents;
  final bool isToday;
  final VoidCallback onOpenDay;
  final VoidCallback onAdd;
  final ValueChanged<TodoItem> onToggle;
  final Future<bool> Function(TodoItem) onEdit;

  @override
  Widget build(BuildContext context) {
    final dayIndex = date.weekday % 7;
    final color = dayIndex == 0
        ? const Color(0xFFA85D53)
        : dayIndex == 6
        ? const Color(0xFF526E8E)
        : _DiaryPageState.ink;
    return Container(
      decoration: BoxDecoration(
        color: isToday ? const Color(0x1FD7B85C) : Colors.transparent,
        border: const Border(right: BorderSide(color: Color(0x55B8A98C))),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableCount = math.max(
            1,
            ((constraints.maxHeight - 52) / 35).floor(),
          );
          final eventSlotCount = calendarEvents.isEmpty ? 0 : 1;
          final visibleCount = math.max(0, availableCount - eventSlotCount);
          final visible = items.take(visibleCount).toList();
          return InkWell(
            onTap: onOpenDay,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 48,
                  child: Stack(
                    children: [
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              MaterialLocalizations.of(
                                context,
                              ).narrowWeekdays[dayIndex],
                              style: TextStyle(fontSize: 9, color: color),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${date.day}',
                              style: TextStyle(
                                color: color,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: InkWell(
                          key: ValueKey(
                            'grid-add-${date.year}-${date.month}-${date.day}',
                          ),
                          onTap: onAdd,
                          child: const Padding(
                            padding: EdgeInsets.all(3),
                            child: Icon(
                              Icons.add,
                              size: 12,
                              color: Color(0x99857867),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0x889E8E72)),
                Expanded(
                  child: Column(
                    children: [
                      for (final todo in visible)
                        InkWell(
                          onTap: () => onEdit(todo),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Column(
                              children: [
                                GestureDetector(
                                  onTap: () => onToggle(todo),
                                  child: Icon(
                                    todo.done
                                        ? Icons.check_box
                                        : Icons.check_box_outline_blank,
                                    size: 18,
                                    color: todo.done
                                        ? const Color(0xFF788B57)
                                        : const Color(0xFF8A8172),
                                  ),
                                ),
                                Text(
                                  todo.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    decoration: todo.done
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (items.length > visible.length)
                        Text(
                          '+${items.length - visible.length}',
                          style: const TextStyle(
                            fontSize: 9,
                            color: Color(0xFF8B5700),
                          ),
                        ),
                      if (calendarEvents.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(2, 3, 2, 0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 10,
                                color: Color(0xFF52798A),
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  calendarEvents.length == 1
                                      ? calendarEvents.first.title
                                      : context.calendarEventCount(
                                          calendarEvents.length,
                                        ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 8,
                                    color: Color(0xFF52798A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CompactCalendarEventRow extends StatelessWidget {
  const _CompactCalendarEventRow({required this.event, required this.showTime});

  final CalendarEvent event;
  final bool showTime;

  @override
  Widget build(BuildContext context) {
    final localStart = event.startsAt.toLocal();
    final time = event.allDay
        ? ''
        : MaterialLocalizations.of(
            context,
          ).formatTimeOfDay(TimeOfDay.fromDateTime(localStart));
    final label = showTime && time.isNotEmpty
        ? '$time ${event.title}'
        : event.title;
    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 2, 3, 1),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_today_outlined,
            size: 10,
            color: Color(0xFF52798A),
          ),
          const SizedBox(width: 3),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9, color: Color(0xFF52798A)),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.date,
    required this.items,
    required this.calendarEvents,
    required this.viewWeeks,
    required this.isToday,
    required this.onAdd,
    required this.onToggle,
    required this.onEdit,
  });

  final DateTime date;
  final List<TodoItem> items;
  final List<CalendarEvent> calendarEvents;
  final int viewWeeks;
  final bool isToday;
  final VoidCallback onAdd;
  final ValueChanged<TodoItem> onToggle;
  final Future<bool> Function(TodoItem) onEdit;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isFourWeekView = viewWeeks == 4;
    final baseVisibleCount = viewWeeks == 4
        ? 1
        : screenHeight < 520
        ? 2
        : 5;
    final calendarRows = calendarEvents.isEmpty || isFourWeekView
        ? 0
        : viewWeeks == 1
        ? math.min(2, calendarEvents.length)
        : 1;
    final visibleCount = math.max(0, baseVisibleCount - calendarRows);
    final displayItems = items.length > visibleCount
        ? _incompleteFirst(items)
        : items;
    final visible = displayItems.take(visibleCount).toList();
    final completedCount = items.where((todo) => todo.done).length;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final dailyRate = items.isEmpty || day.isAfter(today)
        ? null
        : completedCount / items.length;
    final dayIndex = date.weekday % 7;
    final weekendColor = switch (dayIndex) {
      0 => const Color(0xFFA85D53),
      6 => const Color(0xFF526E8E),
      _ => const Color(0xFF40382E),
    };

    return InkWell(
      onTap: onAdd,
      child: Container(
        decoration: BoxDecoration(
          color: isToday ? const Color(0x1FD7B85C) : Colors.transparent,
          border: const Border(
            right: BorderSide(color: Color(0xFFB8A98C), width: .7),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: isFourWeekView
                  ? const EdgeInsets.fromLTRB(6, 2, 4, 2)
                  : const EdgeInsets.fromLTRB(8, 5, 6, 4),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${date.month}/${date.day}',
                            style: TextStyle(
                              color: weekendColor,
                              fontWeight: FontWeight.w700,
                              fontSize: isFourWeekView ? 10.5 : 13,
                            ),
                          ),
                          SizedBox(width: isFourWeekView ? 2 : 4),
                          Text(
                            MaterialLocalizations.of(
                              context,
                            ).narrowWeekdays[dayIndex],
                            style: TextStyle(
                              color: weekendColor,
                              fontSize: isFourWeekView ? 9 : 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isToday)
                    Text(
                      context.tr('오늘'),
                      style: const TextStyle(
                        fontSize: 8,
                        color: Color(0xFF8B6D28),
                      ),
                    ),
                  if (isFourWeekView && calendarEvents.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: Icon(
                        Icons.calendar_today_outlined,
                        size: 9,
                        color: const Color(0xFF52798A),
                      ),
                    ),
                  GestureDetector(
                    key: ValueKey<String>(
                      'add-${date.year}-${date.month}-${date.day}',
                    ),
                    onTap: onAdd,
                    behavior: HitTestBehavior.opaque,
                    child: const Padding(
                      padding: EdgeInsets.only(left: 2),
                      child: Icon(
                        Icons.add,
                        size: 14,
                        color: Color(0x99857867),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1, color: Color(0xFF9E8E72)),
            if (dailyRate != null)
              Padding(
                padding: isFourWeekView
                    ? const EdgeInsets.fromLTRB(5, 1, 5, 0)
                    : const EdgeInsets.fromLTRB(6, 3, 6, 1),
                child: Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: dailyRate,
                          minHeight: isFourWeekView ? 2 : 3,
                          color: const Color(0xFF7B8A5B),
                          backgroundColor: const Color(0xFFD8CEB7),
                        ),
                      ),
                    ),
                    SizedBox(width: isFourWeekView ? 2 : 4),
                    Text(
                      '${(dailyRate * 100).round()}%',
                      style: TextStyle(
                        fontSize: isFourWeekView ? 7 : 8,
                        color: Color(0xFF756955),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 3,
                  vertical: isFourWeekView ? 0 : 3,
                ),
                child: Column(
                  children: [
                    for (final todo in visible)
                      _TodoRow(
                        todo: todo,
                        compact: isFourWeekView,
                        onToggle: () => onToggle(todo),
                        onEdit: () => onEdit(todo),
                      ),
                    if (items.length > visibleCount)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          onTap: () => _showAll(context),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              isFourWeekView ? 3 : 6,
                              isFourWeekView ? 0 : 2,
                              4,
                              isFourWeekView ? 1 : 2,
                            ),
                            child: Text(
                              context.moreTasks(items.length - visibleCount),
                              style: TextStyle(
                                fontSize: isFourWeekView ? 9 : 11,
                                color: const Color(0xFF8B5700),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (!isFourWeekView)
                      for (final event in calendarEvents.take(calendarRows))
                        _CompactCalendarEventRow(
                          event: event,
                          showTime: viewWeeks == 1,
                        ),
                    if (!isFourWeekView && calendarEvents.length > calendarRows)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            context.moreCalendarEvents(
                              calendarEvents.length - calendarRows,
                            ),
                            style: const TextStyle(
                              fontSize: 9,
                              color: Color(0xFF52798A),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<TodoItem> _incompleteFirst(List<TodoItem> source) => [
    ...source.where((todo) => !todo.done),
    ...source.where((todo) => todo.done),
  ];

  Future<void> _showAll(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: const Color(0xFFF5ECD7),
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * .72,
      maxHeight: MediaQuery.sizeOf(context).height * .72,
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, updateSheet) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              MaterialLocalizations.of(context).formatFullDate(date),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Divider(),
            Expanded(
              child: ListView(
                children: [
                  for (final todo in _incompleteFirst(items))
                    _TodoRow(
                      todo: todo,
                      onToggle: () async {
                        onToggle(todo);
                        updateSheet(() {});
                      },
                      onEdit: () async {
                        final deleted = await onEdit(todo);
                        if (deleted) items.remove(todo);
                        updateSheet(() {});
                      },
                    ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                onAdd();
              },
              icon: const Icon(Icons.add),
              label: Text(context.tr('할 일 추가')),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TodoRow extends StatelessWidget {
  const _TodoRow({
    required this.todo,
    required this.onToggle,
    required this.onEdit,
    this.compact = false,
  });

  final TodoItem todo;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final priorityColor = switch (todo.priority) {
      Priority.normal => const Color(0xFF8A8172),
      Priority.important => const Color(0xFFCF8A32),
      Priority.urgent => const Color(0xFFB45149),
    };
    return SizedBox(
      height: compact ? 18 : 26,
      child: Row(
        children: [
          SizedBox(
            width: compact ? 20 : 25,
            child: Transform.scale(
              scale: compact ? .78 : 1,
              child: Checkbox(
                key: ValueKey('todo-toggle-${todo.id}'),
                value: todo.done,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(color: priorityColor, width: 1.4),
                activeColor: const Color(0xFF77835B),
                onChanged: (_) => onToggle(),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onEdit,
              child: Text(
                todo.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 9.5 : 11,
                  color: todo.done
                      ? const Color(0x8840382E)
                      : const Color(0xFF40382E),
                  decoration: todo.done ? TextDecoration.lineThrough : null,
                  decorationThickness: 1.4,
                ),
              ),
            ),
          ),
          if (todo.repeatRule != RepeatRule.none)
            const Padding(
              padding: EdgeInsets.only(right: 2),
              child: Icon(Icons.repeat, size: 9, color: Color(0xFF8A8172)),
            ),
          if (todo.calendarEventId != null)
            const Padding(
              padding: EdgeInsets.only(right: 2),
              child: Icon(
                Icons.calendar_today_outlined,
                size: 10,
                color: Color(0xFF56717C),
              ),
            ),
        ],
      ),
    );
  }
}

class _CalendarEventCard extends StatelessWidget {
  const _CalendarEventCard({
    required this.event,
    required this.missionCount,
    required this.onAddMission,
  });

  final CalendarEvent event;
  final int missionCount;
  final VoidCallback onAddMission;

  @override
  Widget build(BuildContext context) {
    final accent = _calendarAccent(event.calendarColor);
    final localStart = event.startsAt.toLocal();
    final time = event.allDay
        ? context.tr('종일')
        : MaterialLocalizations.of(
            context,
          ).formatTimeOfDay(TimeOfDay.fromDateTime(localStart));
    return Card(
      key: ValueKey('calendar-event-${event.id}'),
      color: Color.alphaBlend(accent.withAlpha(24), const Color(0xFFF4F5F2)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.calendar_today_outlined, size: 18, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    [
                      event.calendarName,
                      time,
                      if (event.location?.trim().isNotEmpty == true)
                        event.location!.trim(),
                      if (missionCount > 0)
                        '${context.tr('연결된 미션')} $missionCount',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF56717C),
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              key: ValueKey('add-mission-${event.id}'),
              onPressed: missionCount > 0 ? null : onAddMission,
              icon: Icon(
                missionCount > 0 ? Icons.task_alt : Icons.add_task,
                size: 17,
              ),
              label: Text(context.tr(missionCount > 0 ? '미션 추가됨' : '미션 추가')),
            ),
          ],
        ),
      ),
    );
  }

  Color _calendarAccent(String? value) {
    final normalized = value?.replaceFirst('#', '');
    if (normalized == null || normalized.length != 6) {
      return const Color(0xFF56717C);
    }
    final parsed = int.tryParse(normalized, radix: 16);
    return parsed == null
        ? const Color(0xFF56717C)
        : Color(0xFF000000 | parsed);
  }
}

class _PaperTexturePainter extends CustomPainter {
  const _PaperTexturePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(42);
    final paint = Paint()..color = const Color(0x0D6B5A42);
    for (var i = 0; i < 700; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        random.nextDouble() * .65,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RecordsPage extends StatefulWidget {
  const _RecordsPage({required this.groups});

  final Map<RecordRange, List<_PeriodStat>> groups;

  @override
  State<_RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<_RecordsPage> {
  RecordRange _range = RecordRange.week;
  final ScrollController _periodScrollController = ScrollController();

  @override
  void dispose() {
    _periodScrollController.dispose();
    super.dispose();
  }

  List<_PeriodStat> get _stats => widget.groups[_range] ?? const [];

  int get _scheduled => _stats.fold(0, (sum, stat) => sum + stat.scheduled);

  int get _completed => _stats.fold(0, (sum, stat) => sum + stat.completed);

  double? get _rate => _scheduled == 0 ? null : _completed / _scheduled;

  String get _rangeTitle => context.tr(switch (_range) {
    RecordRange.day => '최근 7일',
    RecordRange.week => '최근 8주',
    RecordRange.month => '최근 12개월',
    RecordRange.year => '최근 5년',
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) {
        final portrait = viewport.maxHeight > viewport.maxWidth;
        final compact = viewport.maxHeight < 620;
        final outerInset = compact ? 8.0 : 12.0;
        final contentPadding = compact
            ? const EdgeInsets.fromLTRB(14, 8, 14, 10)
            : const EdgeInsets.fromLTRB(20, 12, 20, 16);
        return Scaffold(
          body: SafeArea(
            minimum: EdgeInsets.all(outerInset),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _DiaryPageState.paper,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 14,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: CustomPaint(
                  painter: const _PaperTexturePainter(),
                  child: Padding(
                    padding: contentPadding,
                    child: Column(
                      children: [
                        if (portrait) ...[
                          Row(
                            children: [
                              IconButton.filledTonal(
                                tooltip: context.tr('달력으로 돌아가기'),
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.arrow_back),
                              ),
                              const SizedBox(width: 10),
                              const Icon(
                                Icons.insights,
                                color: Color(0xFF788B57),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  context.tr('나의 기록'),
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<RecordRange>(
                              showSelectedIcon: false,
                              segments: [
                                ButtonSegment(
                                  value: RecordRange.day,
                                  label: Text(context.tr('일')),
                                ),
                                ButtonSegment(
                                  value: RecordRange.week,
                                  label: Text(context.tr('주')),
                                ),
                                ButtonSegment(
                                  value: RecordRange.month,
                                  label: Text(context.tr('월')),
                                ),
                                ButtonSegment(
                                  value: RecordRange.year,
                                  label: Text(context.tr('년')),
                                ),
                              ],
                              selected: {_range},
                              onSelectionChanged: _changeRecordRange,
                            ),
                          ),
                        ] else
                          Row(
                            children: [
                              IconButton.filledTonal(
                                tooltip: context.tr('달력으로 돌아가기'),
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.arrow_back),
                              ),
                              const SizedBox(width: 10),
                              const Icon(
                                Icons.insights,
                                color: Color(0xFF788B57),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                context.tr('나의 기록'),
                                style: const TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              SegmentedButton<RecordRange>(
                                showSelectedIcon: false,
                                segments: [
                                  ButtonSegment(
                                    value: RecordRange.day,
                                    label: Text(context.tr('일')),
                                  ),
                                  ButtonSegment(
                                    value: RecordRange.week,
                                    label: Text(context.tr('주')),
                                  ),
                                  ButtonSegment(
                                    value: RecordRange.month,
                                    label: Text(context.tr('월')),
                                  ),
                                  ButtonSegment(
                                    value: RecordRange.year,
                                    label: Text(context.tr('년')),
                                  ),
                                ],
                                selected: {_range},
                                onSelectionChanged: _changeRecordRange,
                              ),
                            ],
                          ),
                        Divider(
                          height: compact ? 12 : 18,
                          color: _DiaryPageState.line,
                        ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, body) {
                              final cardHeight = math.min(
                                body.maxHeight,
                                compact ? 250.0 : 320.0,
                              );
                              if (portrait) {
                                return Column(
                                  children: [
                                    SizedBox(
                                      height: math.min(
                                        190,
                                        body.maxHeight * .42,
                                      ),
                                      width: double.infinity,
                                      child: _RecordSummaryCard(
                                        title: _rangeTitle,
                                        scheduled: _scheduled,
                                        completed: _completed,
                                        rate: _rate,
                                        compact: true,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Expanded(
                                      child: _stats.isEmpty
                                          ? Center(
                                              child: Text(
                                                context.tr('아직 기록이 없습니다.'),
                                              ),
                                            )
                                          : ListView.separated(
                                              scrollDirection: Axis.horizontal,
                                              itemCount: _stats.length,
                                              separatorBuilder: (_, _) =>
                                                  const SizedBox(width: 8),
                                              itemBuilder: (context, index) =>
                                                  _RecordPeriodCard(
                                                    stat: _stats[index],
                                                    compact: true,
                                                  ),
                                            ),
                                    ),
                                  ],
                                );
                              }
                              return Center(
                                child: SizedBox(
                                  height: cardHeight,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SizedBox(
                                        width: compact ? 184 : 220,
                                        child: _RecordSummaryCard(
                                          title: _rangeTitle,
                                          scheduled: _scheduled,
                                          completed: _completed,
                                          rate: _rate,
                                          compact: compact,
                                        ),
                                      ),
                                      SizedBox(width: compact ? 10 : 14),
                                      Expanded(
                                        child: _stats.isEmpty
                                            ? Center(
                                                child: Text(
                                                  context.tr('아직 기록이 없습니다.'),
                                                ),
                                              )
                                            : Scrollbar(
                                                controller:
                                                    _periodScrollController,
                                                thumbVisibility: true,
                                                trackVisibility: true,
                                                thickness: 4,
                                                radius: const Radius.circular(
                                                  4,
                                                ),
                                                scrollbarOrientation:
                                                    ScrollbarOrientation.bottom,
                                                child: ListView.separated(
                                                  controller:
                                                      _periodScrollController,
                                                  scrollDirection:
                                                      Axis.horizontal,
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                        0,
                                                        4,
                                                        24,
                                                        12,
                                                      ),
                                                  itemCount: _stats.length,
                                                  separatorBuilder: (_, _) =>
                                                      SizedBox(
                                                        width: compact ? 7 : 9,
                                                      ),
                                                  itemBuilder:
                                                      (context, index) =>
                                                          _RecordPeriodCard(
                                                            stat: _stats[index],
                                                            compact: compact,
                                                          ),
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        SizedBox(height: compact ? 5 : 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            context.tr(
                              '달성률은 해당 기간에 예정된 할 일 중 완료한 비율입니다. 할 일이 없는 기간은 기록 없음으로 표시됩니다.',
                            ),
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFF756955),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _changeRecordRange(Set<RecordRange> value) {
    setState(() => _range = value.first);
    if (_periodScrollController.hasClients) {
      _periodScrollController.jumpTo(0);
    }
  }
}

class _RecordSummaryCard extends StatelessWidget {
  const _RecordSummaryCard({
    required this.title,
    required this.scheduled,
    required this.completed,
    required this.rate,
    required this.compact,
  });

  final String title;
  final int scheduled;
  final int completed;
  final double? rate;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x99FFF9EA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFC9B99A)),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: compact ? 15 : 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              rate == null ? '—' : '${(rate! * 100).round()}%',
              style: TextStyle(
                fontSize: compact ? 34 : 42,
                fontWeight: FontWeight.w700,
                color: Color(0xFF788B57),
              ),
            ),
            Text(
              rate == null
                  ? context.tr('기록 없음')
                  : context.recordSummary(completed, scheduled),
              style: const TextStyle(fontSize: 12),
            ),
            SizedBox(height: compact ? 8 : 12),
            LinearProgressIndicator(
              value: rate ?? 0,
              minHeight: 7,
              borderRadius: BorderRadius.circular(5),
              color: const Color(0xFF788B57),
              backgroundColor: const Color(0xFFD8CEB7),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordPeriodCard extends StatelessWidget {
  const _RecordPeriodCard({required this.stat, required this.compact});

  final _PeriodStat stat;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final rate = stat.rate;
    return Container(
      width: compact ? 102 : 112,
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: stat.isCurrent
            ? const Color(0xFFFFE9C9)
            : const Color(0x77FFF9EA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: stat.isCurrent
              ? const Color(0xFFB7833E)
              : const Color(0xFFC9B99A),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr(stat.label),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          Align(
            alignment: Alignment.center,
            child: Text(
              rate == null ? '—' : '${(rate * 100).round()}%',
              style: TextStyle(
                fontSize: compact ? 21 : 25,
                fontWeight: FontWeight.w700,
                color: rate == null
                    ? const Color(0xFF9E927D)
                    : const Color(0xFF788B57),
              ),
            ),
          ),
          const Spacer(),
          Text(
            rate == null
                ? context.tr('기록 없음')
                : context.completedOf(stat.completed, stat.scheduled),
            style: const TextStyle(fontSize: 10, color: Color(0xFF756955)),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: rate ?? 0,
            minHeight: 5,
            borderRadius: BorderRadius.circular(4),
            color: const Color(0xFF788B57),
            backgroundColor: const Color(0xFFD8CEB7),
          ),
        ],
      ),
    );
  }
}

class GrowthPage extends StatefulWidget {
  const GrowthPage({
    super.key,
    required this.completedCount,
    required this.fortnightRate,
    this.journeyProgress = 0,
  });

  final int completedCount;
  final double? fortnightRate;
  final double journeyProgress;

  @override
  State<GrowthPage> createState() => _GrowthPageState();
}

class _GrowthPageState extends State<GrowthPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _walkController;

  static const _backgrounds = [
    'backgrounds/jungle-entrance.webp',
    'backgrounds/deep-jungle.webp',
    'backgrounds/forgotten-ruins.webp',
    'backgrounds/light-temple.webp',
  ];
  static const _regionNames = ['정글 입구', '깊은 정글', '잊힌 유적', '빛의 신전'];
  static const _footprintThresholds = [0, 100, 300, 600];

  int get _footprintPoints => widget.completedCount * 10;

  int get _stage {
    if (_footprintPoints >= 600) return 3;
    if (_footprintPoints >= 300) return 2;
    if (_footprintPoints >= 100) return 1;
    return 0;
  }

  int get _nextFootprintThreshold =>
      _stage == 3 ? 1000 : _footprintThresholds[_stage + 1];

  @override
  void initState() {
    super.initState();
    _walkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    )..repeat();
  }

  @override
  void dispose() {
    _walkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remainingFootprints = math.max(
      0,
      _nextFootprintThreshold - _footprintPoints,
    );
    final condition = _conditionFor(widget.fortnightRate);
    // Each day contributes at most one point; 14 daily points complete a trip.
    final journeyProgress = widget.journeyProgress.clamp(0.0, 1.0);
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(_backgrounds[_stage], fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x33000000), Color(0x99000000)],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final portrait = constraints.maxHeight > constraints.maxWidth;
                final compact = constraints.maxHeight < 600;
                final veryCompact = constraints.maxHeight < 420;
                final spriteSize = portrait
                    ? math.min(150.0, constraints.maxWidth * .36)
                    : veryCompact
                    ? 112.0
                    : 180.0;
                return Padding(
                  padding: EdgeInsets.all(compact ? 10 : 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconButton.filledTonal(
                            tooltip: context.tr('달력으로 돌아가기'),
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.arrow_back),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            context.tr('나의 성장 여행'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              shadows: [
                                Shadow(color: Colors.black87, blurRadius: 8),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned(
                              left: 24,
                              right: 24,
                              bottom: 13,
                              child: Container(
                                height: 7,
                                decoration: BoxDecoration(
                                  color: const Color(0xAAE7D7A8),
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black54,
                                      blurRadius: 5,
                                    ),
                                  ],
                                ),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: journeyProgress,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF9EC85C),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 18,
                              bottom: 25,
                              child: _JourneyMarker(
                                icon: Icons.flag_outlined,
                                label: context.tr('출발'),
                              ),
                            ),
                            Positioned(
                              right: 18,
                              bottom: 25,
                              child: _JourneyMarker(
                                icon: Icons.location_on_outlined,
                                label: context.tr('목적지'),
                              ),
                            ),
                            AnimatedAlign(
                              key: const Key('journey-character-position'),
                              duration: const Duration(milliseconds: 650),
                              curve: Curves.easeInOutCubic,
                              alignment: Alignment(
                                -0.82 + (1.64 * journeyProgress),
                                veryCompact ? 0.42 : 0.72,
                              ),
                              child: AnimatedBuilder(
                                animation: _walkController,
                                builder: (context, _) {
                                  final frame = _walkController.value < .5
                                      ? 2
                                      : 3;
                                  return _SpriteFrame(
                                    key: const Key('journey-character-sprite'),
                                    stage: _stage,
                                    frame: frame,
                                    displaySize: spriteSize,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.all(compact ? 10 : 16),
                        decoration: BoxDecoration(
                          color: const Color(0xDDF5ECD7),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFB8A98C)),
                        ),
                        child: portrait
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    context.tr(_regionNames[_stage]),
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(context.journeyCondition(condition)),
                                  Text(
                                    context.journeyDistance(
                                      (journeyProgress * 100).round(),
                                    ),
                                  ),
                                  Text(
                                    context.totalCompleted(
                                      widget.completedCount,
                                    ),
                                  ),
                                  Text(
                                    context.footprintPoints(
                                      widget.completedCount * 10,
                                    ),
                                    key: const Key('growth-footprint-points'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF71864B),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    context.untilNextFootprints(
                                      remainingFootprints,
                                      season: _stage == 3,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  LinearProgressIndicator(
                                    value: math.min(
                                      1,
                                      _footprintPoints /
                                          _nextFootprintThreshold,
                                    ),
                                    minHeight: 9,
                                    color: const Color(0xFF71864B),
                                    backgroundColor: const Color(0xFFCEC3AA),
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          context.tr(_regionNames[_stage]),
                                          style: TextStyle(
                                            fontSize: compact ? 16 : 20,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          context.journeyCondition(condition),
                                        ),
                                        Text(
                                          context.journeyDistance(
                                            (journeyProgress * 100).round(),
                                          ),
                                        ),
                                        Text(
                                          context.totalCompleted(
                                            widget.completedCount,
                                          ),
                                        ),
                                        Text(
                                          context.footprintPoints(
                                            widget.completedCount * 10,
                                          ),
                                          key: const Key(
                                            'growth-footprint-points',
                                          ),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF71864B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    width: compact ? 210 : 260,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          context.untilNextFootprints(
                                            remainingFootprints,
                                            season: _stage == 3,
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        LinearProgressIndicator(
                                          value: math.min(
                                            1,
                                            _footprintPoints /
                                                _nextFootprintThreshold,
                                          ),
                                          minHeight: 9,
                                          color: const Color(0xFF71864B),
                                          backgroundColor: const Color(
                                            0xFFCEC3AA,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _conditionFor(double? rate) {
    if (rate == null) return context.tr('여행 준비 중');
    if (rate < .25) return context.tr('잠시 숨 고르는 중');
    if (rate < .5) return context.tr('천천히 출발하는 중');
    if (rate < .75) return context.tr('힘차게 걷는 중');
    if (rate < 1) return context.tr('목표에 가까워지는 중');
    return context.tr('최상의 컨디션');
  }
}

class _SpriteFrame extends StatelessWidget {
  const _SpriteFrame({
    super.key,
    required this.stage,
    required this.frame,
    this.displaySize = 180,
  });

  final int stage;
  final int frame;
  final double displaySize;

  @override
  Widget build(BuildContext context) {
    const sheetWidth = 1536.0;
    const sheetHeight = 1024.0;
    const columns = 6;
    const rows = 4;
    const cellWidth = sheetWidth / columns;
    const cellHeight = sheetHeight / rows;
    final displayWidth = displaySize;
    final displayHeight = displaySize;
    final scale = displayWidth / cellWidth;

    return SizedBox(
      width: displayWidth,
      height: displayHeight,
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: -frame * cellWidth * scale,
              top: -stage * cellHeight * scale,
              child: Image.asset(
                'sprites/diceword-traveler-transparent.png',
                width: sheetWidth * scale,
                height: sheetHeight * scale,
                filterQuality: FilterQuality.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JourneyMarker extends StatelessWidget {
  const _JourneyMarker({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 25),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            shadows: [Shadow(color: Colors.black, blurRadius: 5)],
          ),
        ),
      ],
    );
  }
}
