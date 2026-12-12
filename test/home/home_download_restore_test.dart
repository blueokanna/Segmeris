import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segmeris/src/app/api_download_engine.dart';
import 'package:segmeris/src/app/app_localizations.dart';
import 'package:segmeris/src/app/app_settings.dart';
import 'package:segmeris/src/app/app_theme.dart';
import 'package:segmeris/src/app/download_engine.dart';
import 'package:segmeris/src/app/download_state_store.dart';
import 'package:segmeris/src/home/download_session.dart';
import 'package:segmeris/src/home/download_task_request.dart';
import 'package:segmeris/src/home/home_download_tasks_card.dart';
import 'package:segmeris/src/home/home_history_card.dart';
import 'package:segmeris/src/home/home_page.dart';
import 'package:segmeris/src/home/home_page_controller.dart';
import 'package:segmeris/src/home/home_widgets.dart';
import 'package:segmeris/src/rust/api/downloader.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/capability_fixture.dart';

const _settings = AppSettings(
  themeProfileId: 'monet_flow',
  themeMode: ThemeMode.light,
  localeTag: 'en',
  autoOpenAuthBrowser: false,
  apiBaseUrl: defaultApiBaseUrl,
  apiToken: '',
);
const _context = RequestContext(
  userAgent: '',
  referer: '',
  origin: '',
  cookie: '',
  headers: [],
);
const _request = DownloadTaskRequest(
  pageUrl: 'https://example.com/video.mp4',
  mediaUrl: 'https://example.com/video.mp4',
  audioUrl: null,
  output: '/durable/video.mp4',
  chosenDir: '/durable',
  options: DownloadOptions(
    concurrency: 6,
    retries: 5,
    videoBitrate: 0,
    audioBitrate: 0,
    keepTemp: false,
    subtitleMode: SubtitleMode.off,
    subtitleValue: '',
  ),
  requestContext: _context,
  fileName: 'video.mp4',
  sourcePage: 'https://example.com/video.mp4',
);

class _Engine extends DownloadEngine {
  final progress = StreamController<ProgressUpdate>();
  final started = <String>[];
  final optionsSeen = <DownloadOptions>[];
  @override
  Future<void> init() async {}
  @override
  bool get writesLocalFiles => false;
  @override
  String? get lastResultPath => '/durable/video.mp4';
  @override
  Future<MediaInspectionResult> inspect({
    required String url,
    required RequestContext requestContext,
  }) async => throw StateError('Direct file must not be reinterpreted');
  @override
  Stream<ProgressUpdate> download({
    required String pageUrl,
    required String mediaUrl,
    List<String> mediaFallbackUrls = const [],
    String? audioUrl,
    List<String> audioFallbackUrls = const [],
    required String output,
    required DownloadOptions options,
    required RequestContext requestContext,
  }) {
    started.add(output);
    optionsSeen.add(options);
    return progress.stream;
  }
}

Widget _app(
  DownloadStateStore store,
  DownloadEngine engine, {
  HistoryRetention retention = HistoryRetention.forever,
}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  theme: buildAppTheme(_settings.themeProfile, Brightness.light),
  home: HomePage(
    settings: _settings.copyWith(historyRetention: retention),
    onSettingsChanged: (_) {},
    capabilityProbe: unknownCapabilities,
    downloadEngine: engine,
    stateStore: store,
  ),
);

Map<String, dynamic> _snapshot({bool paused = false}) => DownloadSession(
  tasks: [
    HomeDownloadTask(
      id: 'durable',
      fileName: 'video.mp4',
      sourcePage: _request.pageUrl,
      status: 'Downloading media',
      progress: .45,
      stage: HomeWorkflowStage.transfer,
      startedAt: DateTime(2026),
      running: true,
      paused: paused,
    ),
  ],
  history: [
    DownloadRecord(
      taskId: 'old',
      name: 'old.mp4',
      source: _request.pageUrl,
      path: '/durable/old.mp4',
      time: DateTime(2026),
    ),
  ],
  requests: const {'durable': _request},
).toJson();

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('inspection and paging preserve a typed output filename', (
    tester,
  ) async {
    _showTaskPane(tester);
    final api = ApiDownloadEngine(
      apiBaseUrl: defaultApiBaseUrl,
      client: MockClient((request) async {
        expect(request.url.path, '/inspect');
        return http.Response(
          jsonEncode({
            'page_url': _request.pageUrl,
            'candidates': [
              for (var i = 0; i < 121; i++)
                {
                  'id': 'track-$i',
                  'title': 'Stream $i',
                  'media_url': 'https://example.com/$i.mp4',
                },
            ],
          }),
          200,
        );
      }),
    );
    await _appPump(tester, _app(MemoryDownloadStateStore(), api));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, _request.pageUrl);
    await tester.enterText(fields.at(1), 'custom.mp4');
    await tester.tap(find.text('Analyze source'));
    await tester.pumpAndSettle();
    expect(find.text('custom.mp4'), findsOneWidget);
    expect(find.byType(CandidateTile), findsNWidgets(6));
    final next = find.byTooltip('Next page');
    await tester.ensureVisible(next);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();
    final last = find.text('Stream 11');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(find.text('2 / 21'), findsOneWidget);
    expect(
      tester.widget<CandidateTile>(find.byType(CandidateTile).last).selected,
      isTrue,
    );
    await tester.drag(find.byType(ListView).first, const Offset(0, 2400));
    await tester.pumpAndSettle();
    expect(find.text('custom.mp4'), findsOneWidget);
  });

  testWidgets(
    'exit retention survives process loss, keeps background history and preserves paused work',
    (tester) async {
      _showTaskPane(tester);
      final store = MemoryDownloadStateStore(
        initialData: _snapshot(paused: true),
      );
      final engine = _Engine();
      await _appPump(tester, _app(store, engine));
      List<String> visibleNames() => tester
          .widget<HomeHistoryCard>(find.byType(HomeHistoryCard))
          .history
          .map((r) => r.name)
          .toList();
      expect(visibleNames(), ['old.mp4']);
      await _appPump(
        tester,
        _app(store, engine, retention: HistoryRetention.untilExit),
      );
      expect(visibleNames(), ['old.mp4']);
      await _lifecycle(tester, AppLifecycleState.paused);
      await _lifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(visibleNames(), ['old.mp4']);
      // Simulate abrupt termination by copying the durable state before dispose.
      final atKill = (await store.load())!;
      final durable = await DownloadSession.fromJson(atKill);
      expect(durable.history, isEmpty);
      expect(durable.tasks.single.paused, isTrue);
      expect(durable.requests.keys, ['durable']);
      await _appPump(tester, const SizedBox.shrink());
      final reopened = MemoryDownloadStateStore(initialData: atKill);
      await _appPump(
        tester,
        _app(reopened, engine, retention: HistoryRetention.untilExit),
      );
      expect(visibleNames(), isEmpty);
      final card = tester.widget<HomeDownloadTasksCard>(
        find.byType(HomeDownloadTasksCard),
      );
      card.onRetry('durable');
      await tester.pumpAndSettle();
      engine.progress.add(
        const ProgressUpdate(message: 'Completed', progress: 1),
      );
      // The stream can reach 100% while the output is still being finalized.
      await tester.pump();
      await _lifecycle(tester, AppLifecycleState.paused);
      await _lifecycle(tester, AppLifecycleState.resumed);
      final beforeExport = await DownloadSession.fromJson(
        (await reopened.load())!,
      );
      expect(beforeExport.tasks.single.stage, HomeWorkflowStage.completed);
      expect(beforeExport.unfinishedOnly().tasks.single.interrupted, isTrue);
      expect(beforeExport.unfinishedOnly().requests.keys, ['durable']);
      expect(beforeExport.history, isEmpty);
      await engine.progress.close();
      await _expectCompletedTask(tester);
      expect(visibleNames(), ['video.mp4']);
      final afterCompletion = await DownloadSession.fromJson(
        (await reopened.load())!,
      );
      expect(afterCompletion.tasks, isEmpty);
      expect(afterCompletion.history, isEmpty);
      expect(afterCompletion.requests, isEmpty);
      await _appPump(tester, _app(reopened, engine));
      final retained = await DownloadSession.fromJson((await reopened.load())!);
      expect(retained.history.single.name, 'video.mp4');
      expect(retained.tasks.single.isCompleted, isTrue);
      await _appPump(
        tester,
        _app(reopened, engine, retention: HistoryRetention.untilExit),
      );
      await _lifecycle(tester, AppLifecycleState.detached);
      await _lifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(visibleNames(), isEmpty);
      await _appPump(tester, const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cold restore drops legacy completed history under the exit policy',
    (tester) async {
      final store = MemoryDownloadStateStore(
        initialData: _snapshot(paused: true),
      );
      await _appPump(
        tester,
        _app(store, _Engine(), retention: HistoryRetention.untilExit),
      );
      final durable = await DownloadSession.fromJson((await store.load())!);
      expect(durable.history, isEmpty);
      expect(durable.tasks.single.id, 'durable');
      await _appPump(tester, const SizedBox.shrink());
    },
  );

  testWidgets(
    'restart resumes original output and parameters, then persists completion',
    (tester) async {
      _showTaskPane(tester);
      final store = MemoryDownloadStateStore(initialData: _snapshot());
      final engine = _Engine();
      await _request.saveCredentials('durable');
      await tester.pumpWidget(_app(store, engine));
      await tester.pumpAndSettle();
      expect(engine.started, ['/durable/video.mp4']);
      expect(engine.optionsSeen.single.concurrency, 6);
      engine.progress.add(
        const ProgressUpdate(message: 'Completed', progress: 1),
      );
      await engine.progress.close();
      await _expectCompletedTask(tester);
      final restored = await DownloadSession.fromJson((await store.load())!);
      expect(restored.history.map((item) => item.name), [
        'video.mp4',
        'old.mp4',
      ]);
      expect(restored.tasks.single.stage, HomeWorkflowStage.completed);
      expect(restored.requests, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('completed web filenames stop reattaching after journal commit', (
    tester,
  ) async {
    _showTaskPane(tester);
    final store = MemoryDownloadStateStore(initialData: _snapshot());
    final calls = <String>[];
    final api = ApiDownloadEngine(
      apiBaseUrl: defaultApiBaseUrl,
      client: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        return http.Response(
          jsonEncode({
            'status': 'completed',
            'output_path': '/server/video.mp4',
          }),
          200,
        );
      }),
    );
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      api.taskMappingKey,
      jsonEncode({_request.output: 'current', '/durable/old.mp4': 'obsolete'}),
    );
    await _appPump(tester, _app(store, api));
    await _expectCompletedTask(tester);
    expect(calls, ['GET /status/current']);
    final saved = await DownloadSession.fromJson((await store.load())!);
    expect(saved.history.first.path, '/server/video.mp4');
    expect(saved.history.last.path, '/durable/old.mp4');
    expect(preferences.containsKey(api.taskMappingKey), isFalse);
    expect(await api.canReattach(output: _request.output), isFalse);
    await _appPump(tester, const SizedBox.shrink());
  });

  testWidgets('explicit pause and failed work survive the exit policy', (
    tester,
  ) async {
    _showTaskPane(tester);
    final store = MemoryDownloadStateStore(
      initialData: _snapshot(paused: true),
    );
    final engine = _Engine();
    await _appPump(
      tester,
      _app(store, engine, retention: HistoryRetention.untilExit),
    );
    expect(engine.started, isEmpty);
    final card = tester.widget<HomeDownloadTasksCard>(
      find.byType(HomeDownloadTasksCard),
    );
    expect(card.tasks.single.interrupted, isTrue);
    card.onRetry('durable');
    await tester.pumpAndSettle();
    expect(engine.started, ['/durable/video.mp4']);
    engine.progress.add(
      const ProgressUpdate(
        message: 'Failed',
        progress: .45,
        error: 'Network unavailable',
      ),
    );
    unawaited(engine.progress.close());
    await tester.pumpAndSettle();
    final restored = await DownloadSession.fromJson((await store.load())!);
    expect(restored.tasks.single.error, 'Network unavailable');
    expect(restored.history, isEmpty);
    expect(restored.requests.keys, ['durable']);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

Future<void> _appPump(WidgetTester tester, Widget widget) async {
  await tester.pumpWidget(widget);
  await tester.pumpAndSettle();
}

void _showTaskPane(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1440, 900);
  addTearDown(tester.view.reset);
}

Future<void> _expectCompletedTask(WidgetTester tester) async {
  // The stream's done event can precede the await-for cleanup in the browser.
  // Let that continuation run outside the fake frame clock before asserting.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
  final card = tester.widget<HomeDownloadTasksCard>(
    find.byType(HomeDownloadTasksCard),
  );
  final task = card.tasks.single;
  expect(
    task.isCompleted,
    isTrue,
    reason:
        '${task.status}, ${task.stage}, running=${task.running}, error=${task.error}',
  );
}

Future<void> _lifecycle(WidgetTester tester, AppLifecycleState state) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.lifecycle.name,
    SystemChannels.lifecycle.codec.encodeMessage(state.toString()),
    null,
  );
}
