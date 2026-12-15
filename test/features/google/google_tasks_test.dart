import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/google/google_sign_in.dart';
import 'package:todo_app/features/google/google_tasks.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

/// A Takeout export as Google writes it, trimmed to what matters.
final _takeout = jsonEncode({
  'kind': 'tasks#taskLists',
  'items': [
    {
      'kind': 'tasks#taskList',
      'id': 'L1',
      'title': 'meine aufgaben',
      'items': [
        {
          'kind': 'tasks#task',
          'id': 'b/2+',
          'title': 'Second',
          'status': 'needsAction',
          'position': '00000000000000000001',
          'due': '2026-12-15T00:00:00.000Z',
        },
        {
          'kind': 'tasks#task',
          'id': 'a1',
          'title': ' First ',
          'notes': 'Line one',
          'status': 'needsAction',
          'position': '00000000000000000000',
          'links': [
            {
              'type': 'email',
              'description': 'Mail from Anna',
              'link': 'https://mail.google.com/mail/#all/123',
            },
          ],
        },
        {
          'kind': 'tasks#task',
          'id': 'c3',
          'title': 'Sub',
          'parent': 'a1',
          'status': 'completed',
          'completed': '2026-12-01T10:00:00.000Z',
          'position': '00000000000000000000',
        },
        {
          'kind': 'tasks#task',
          'id': 'd4',
          'title': '',
          'notes': 'Call the plumber\nabout the boiler',
          'status': 'needsAction',
          'position': '00000000000000000002',
          'scheduled_time': [
            {
              'current': true,
              'start': '2026-12-20T13:30:00Z',
              'end': '2026-12-20T14:00:00Z',
            },
          ],
        },
        {'kind': 'tasks#task', 'id': 'gone', 'title': 'Old', 'deleted': true},
        {'kind': 'tasks#task', 'id': 'blank', 'title': '  '},
      ],
    },
    {
      'kind': 'tasks#taskList',
      'id': 'L2',
      'title': 'Reise',
      'items': [
        {
          'kind': 'tasks#task',
          'id': 'e5',
          'title': 'Packen',
          'status': 'completed',
          'completed': '2026-11-30T08:00:00.000Z',
        },
      ],
    },
  ],
});

void main() {
  final now = DateTime(2026, 12, 10, 9);

  TaskStore storeWith(List<TaskList> lists) =>
      TaskStore(lists: lists, tasks: const [], clock: () => now);

  final mine = const TaskList(
    id: 'mine',
    name: 'Meine Aufgaben',
    color: ListColor.blue,
    icon: ListIcon.house,
    sortOrder: 0,
  );

  group('Takeout', () {
    test('reads lists and tasks, skipping deleted ones', () {
      final lists = parseTakeout(_takeout);
      expect(lists.map((l) => l.title), ['meine aufgaben', 'Reise']);
      expect(lists.first.tasks.map((t) => t.id), [
        'b/2+',
        'a1',
        'c3',
        'd4',
        'blank',
      ]);
    });

    test('refuses other files', () {
      expect(
        () => parseTakeout('{"format": "tasks-backup"}'),
        throwsFormatException,
      );
      expect(() => parseTakeout('nope'), throwsFormatException);
    });
  });

  group('import plan', () {
    test('maps titles, notes, dates, order and subtasks', () {
      final store = storeWith([mine]);
      final plan = planGoogleImport(store, parseTakeout(_takeout), now: now);
      final byTitle = {for (final task in plan.tasks) task.title: task};

      // "meine aufgaben" matches "Meine Aufgaben"; only "Reise" is new.
      expect(plan.newLists.map((l) => l.name), ['Reise']);
      expect(byTitle['First']!.listId, 'mine');

      expect(byTitle.keys, containsAll(['First', 'Second', 'Sub', 'Packen']));
      expect(
        byTitle['First']!.notes,
        'Line one\n\nMail from Anna: https://mail.google.com/mail/#all/123',
      );
      expect(
        byTitle['First']!.sortOrder,
        lessThan(byTitle['Second']!.sortOrder),
      );

      // The day as Google shows it, whatever the time zone.
      expect(byTitle['Second']!.dueDate, DateTime(2026, 12, 15));
      expect(byTitle['Second']!.dueTime, isNull);

      expect(byTitle['Sub']!.parentId, byTitle['First']!.id);
      expect(
        byTitle['Sub']!.completedAt,
        DateTime.utc(2026, 12, 1, 10).toLocal(),
      );

      // A task with only notes takes their first line as title; Takeout's
      // time of day comes along.
      final plumber = byTitle['Call the plumber']!;
      expect(plumber.notes, 'about the boiler');
      final start = DateTime.utc(2026, 12, 20, 13, 30).toLocal();
      expect(plumber.dueDate, DateTime(start.year, start.month, start.day));
      expect(plumber.dueTime, DayTime(start.hour, start.minute));

      expect(plan.tasks.where((t) => t.title.isEmpty), isEmpty);
      expect(plan.completedCount, 2);
    });

    test('ids are safe on the server and stable, so a second import '
        'adds nothing', () {
      final store = storeWith([mine]);
      final first = planGoogleImport(
        store,
        parseTakeout(_takeout),
        now: now,
      ).apply(store, includeCompleted: true);
      expect(first, (lists: 1, tasks: 5, removed: 0));
      for (final list in store.lists) {
        for (final task in store.tasksOf(list.id)) {
          expect(task.id, matches(RegExp(r'^[A-Za-z0-9._-]+$')));
        }
      }
      final second = planGoogleImport(
        store,
        parseTakeout(_takeout),
        now: now,
      ).apply(store, includeCompleted: true);
      expect(second, (lists: 0, tasks: 0, removed: 0));
    });

    test('without completed tasks, lists that would stay empty are not '
        'created', () {
      final store = storeWith([mine]);
      final added = planGoogleImport(
        store,
        parseTakeout(_takeout),
        now: now,
      ).apply(store, includeCompleted: false);
      expect(added, (lists: 0, tasks: 3, removed: 0));
      expect(store.lists.map((l) => l.name), ['Meine Aufgaben']);
    });

    group('repeating tasks', () {
      Map<String, Object?> occurrence(
        String id, {
        required bool done,
        bool hidden = true,
        String series = 'R1',
        String start = '2026-12-01T17:00:00Z',
      }) => {
        'kind': 'tasks#task',
        'id': id,
        'title': 'Water the plants',
        'status': done ? 'completed' : 'needsAction',
        if (done) 'completed': '2026-12-01T18:00:00.000Z',
        'task_recurrence_id': series,
        if (hidden) 'visibility': 'PAST_HIDDEN',
        'scheduled_time': [
          {'current': true, 'start': start},
        ],
      };

      Map<String, Object?> series(
        String id,
        Map<String, Object?> interval, {
        String first = '2026-11-04T17:00:00Z',
        String? until,
        bool stopped = false,
      }) => {
        'kind': 'tasks#recurrence',
        'id': id,
        'title': 'Water the plants',
        'schedule': {
          'first_instance_date': first,
          'interval': {'interval_multiplier': 1, ...interval},
          'time_zone': 'Europe/Berlin',
          if (until != null) 'end_condition': {'date_boundary': until},
        },
        if (stopped) 'stopped': true,
      };

      List<GoogleTaskList> export(
        List<Map<String, Object?>> tasks, {
        List<Map<String, Object?>> recurrences = const [],
      }) => parseTakeout(
        jsonEncode({
          'kind': 'tasks#taskLists',
          'items': [
            {
              'kind': 'tasks#taskList',
              'id': 'L1',
              'title': 'Meine Aufgaben',
              'items': tasks,
              'recurrences': recurrences,
            },
          ],
        }),
      );

      test('the open occurrence of a running series repeats; a stopped '
          'series stays as it was', () {
        final store = storeWith([mine]);
        planGoogleImport(
          store,
          export(
            [
              occurrence(
                'open',
                done: false,
                hidden: false,
                start: '2026-12-12T17:00:00Z',
              ),
              occurrence('old', done: false, hidden: false, series: 'R2'),
            ],
            recurrences: [
              series('R1', {
                'weekly': {
                  'day_of_week': ['WEDNESDAY', 'SATURDAY'],
                },
              }),
              series('R2', {'daily': <String, Object?>{}}, stopped: true),
            ],
          ),
          now: now,
        ).apply(store, includeCompleted: true);

        final tasks = store.tasksOf('mine');
        final open = tasks.singleWhere(
          (t) => t.dueDate == DateTime(2026, 12, 12),
        );
        expect(open.recurrence?.rule, 'FREQ=WEEKLY;BYDAY=WE,SA');
        expect(open.dueTime, isNotNull);
        expect(tasks.singleWhere((t) => t != open).recurrence, isNull);
      });

      test('a running series with only done occurrences comes in due on its '
          'next date, at the time it had', () {
        final store = storeWith([mine]);
        planGoogleImport(
          store,
          export(
            [
              occurrence(
                'done',
                done: true,
                hidden: false,
                start: '2026-11-14T09:00:00Z',
              ),
            ],
            recurrences: [
              series(
                'R1',
                {
                  'monthly': {
                    'monthly_day_of_week': {
                      'week_number': 2,
                      'day_of_week': 'SATURDAY',
                    },
                  },
                },
                first: '2026-01-10T09:00:00Z',
                until: '2027-06-30T00:00:00Z',
              ),
            ],
          ),
          now: now,
        ).apply(store, includeCompleted: true);

        final repeating = store
            .tasksOf('mine')
            .singleWhere((t) => !t.isCompleted);
        // The second Saturday of December.
        expect(repeating.dueDate, DateTime(2026, 12, 12));
        expect(
          repeating.recurrence?.rule,
          'FREQ=MONTHLY;BYDAY=2SA;UNTIL=20270630T235959Z',
        );
        expect(
          repeating.dueTime,
          DayTime(DateTime.parse('2026-11-14T09:00:00Z').toLocal().hour, 0),
        );
      });

      // Runners west of Greenwich would put midnight UTC on the day before.
      test('end dates and all-day starts are the days written, in every time '
          'zone', () {
        final allDay = GoogleSeries.fromJson(
          series(
            'R1',
            {'daily': <String, Object?>{}},
            first: '2026-11-04T00:00:00Z',
            until: '2027-06-30T00:00:00Z',
          ),
        )!;
        expect(allDay.start, DateTime(2026, 11, 4));
        expect(allDay.until, DateTime(2027, 6, 30));
        final timed = GoogleSeries.fromJson(
          series('R2', {'daily': <String, Object?>{}}),
        )!;
        final local = DateTime.parse('2026-11-04T17:00:00Z').toLocal();
        expect(timed.start, DateTime(local.year, local.month, local.day));
      });

      test('an ended series and unknown schedules bring no repeat', () {
        final lists = export(
          [occurrence('open', done: false, hidden: false)],
          recurrences: [
            series('R1', {
              'daily': <String, Object?>{},
            }, until: '2026-12-05T00:00:00Z'),
          ],
        );
        expect(
          lists.single.series.single.runsOn(DateTime(2026, 12, 10)),
          isFalse,
        );
        final yearly = GoogleSeries.fromJson(
          series('R9', {'yearly': <String, Object?>{}}),
        )!;
        expect(yearly.rule, isNull);
        final everyOther = GoogleSeries.fromJson({
          ...series('R8', {'daily': <String, Object?>{}}),
          'schedule': {
            'first_instance_date': '2026-11-04T17:00:00Z',
            'interval': {
              'interval_multiplier': 2,
              'daily': <String, Object?>{},
            },
          },
        })!;
        expect(everyOther.rule?.rule, 'FREQ=DAILY;INTERVAL=2');
      });

      test('importing again lets an occurrence an earlier import added '
          'repeat', () {
        final store = storeWith([mine]);
        final tasks = [
          occurrence(
            'open',
            done: false,
            hidden: false,
            start: '2026-12-12T17:00:00Z',
          ),
        ];
        planGoogleImport(
          store,
          export(tasks),
          now: now,
        ).apply(store, includeCompleted: true);
        expect(store.tasksOf('mine').single.recurrence, isNull);

        final plan = planGoogleImport(
          store,
          export(
            tasks,
            recurrences: [
              series('R1', {
                'weekly': {
                  'day_of_week': ['SATURDAY'],
                },
              }),
            ],
          ),
          now: now,
        );
        expect(plan.repeats, hasLength(1));
        plan.apply(store, includeCompleted: true);
        expect(
          store.tasksOf('mine').single.recurrence?.rule,
          'FREQ=WEEKLY;BYDAY=SA',
        );
      });

      for (final (name, past) in [
        ('ticked off in Google', (done: true, hidden: true)),
        ('missed in Google', (done: false, hidden: true)),
      ]) {
        test('importing again does not add a repeating task a second time '
            'once it moved on, its first date $name', () {
          final store = storeWith([mine]);
          final daily = [
            series('R1', {'daily': <String, Object?>{}}),
          ];
          planGoogleImport(
            store,
            export([
              occurrence(
                'first',
                done: false,
                hidden: false,
                start: '2026-12-10T17:00:00Z',
              ),
            ], recurrences: daily),
            now: now,
          ).apply(store, includeCompleted: true);
          final task = store.tasksOf('mine').single;
          store.updateTask(task.id, notes: 'Only a little');
          store.setCompleted(task.id, true);

          List<GoogleTaskList> later({required bool open}) => export([
            occurrence(
              'first',
              done: past.done,
              hidden: past.hidden,
              start: '2026-12-10T17:00:00Z',
            ),
            if (open)
              occurrence(
                'second',
                done: false,
                hidden: false,
                start: '2026-12-11T17:00:00Z',
              ),
          ], recurrences: daily);
          // Also while Google shows no open occurrence.
          for (final open in [true, false]) {
            final plan = planGoogleImport(
              store,
              later(open: open),
              now: now.add(const Duration(days: 1)),
            );
            expect(plan.staleIds, isEmpty);
            plan.apply(store, includeCompleted: true);
            final repeating = store
                .tasksOf('mine')
                .where((t) => !t.isCompleted)
                .single;
            expect(repeating.id, task.id);
            expect(repeating.notes, 'Only a little');
          }
        });
      }

      test('missed occurrences Google hides are left out, done ones '
          'stay as history', () {
        final store = storeWith([mine]);
        final plan = planGoogleImport(
          store,
          export([
            occurrence('missed', done: false),
            occurrence('done', done: true),
            occurrence('open', done: false, hidden: false),
          ]),
          now: now,
        );
        expect(plan.hiddenCount, 1);
        expect(plan.staleIds, isEmpty);
        expect(plan.apply(store, includeCompleted: true), (
          lists: 0,
          tasks: 2,
          removed: 0,
        ));
        final tasks = store.tasksOf('mine');
        expect(tasks.where((t) => t.isCompleted), hasLength(1));
        expect(tasks.where((t) => !t.isCompleted), hasLength(1));
      });

      test('importing again removes the missed occurrences an earlier '
          'import added, unless they were ticked off since', () {
        final store = storeWith([mine]);
        // What versions before 0.6.0 did: every occurrence came in.
        planGoogleImport(
          store,
          export([
            occurrence('missed-1', done: false, hidden: false),
            occurrence('missed-2', done: false, hidden: false),
          ]),
          now: now,
        ).apply(store, includeCompleted: true);
        final ticked = store.tasksOf('mine').last;
        store.setCompleted(ticked.id, true);

        final plan = planGoogleImport(
          store,
          export([
            occurrence('missed-1', done: false),
            occurrence('missed-2', done: false),
          ]),
          now: now,
        );
        expect(plan.hiddenCount, 2);
        expect(plan.staleIds, hasLength(1));
        expect(plan.apply(store, includeCompleted: true), (
          lists: 0,
          tasks: 0,
          removed: 1,
        ));
        expect(store.tasksOf('mine').map((t) => t.id), [ticked.id]);
      });
    });
  });

  group('Tasks API', () {
    late HttpServer server;
    final requests = <HttpRequest>[];

    setUp(() async {
      requests.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requests.add(request);
        final response = request.response
          ..headers.contentType = ContentType.json;
        final path = request.uri.path;
        final page = request.uri.queryParameters['pageToken'];
        if (request.headers.value('authorization') != 'Bearer token-1') {
          response
            ..statusCode = 401
            ..write(
              jsonEncode({
                'error': {'code': 401, 'message': 'Invalid Credentials'},
              }),
            );
        } else if (path.endsWith('/users/@me/lists')) {
          response.write(
            jsonEncode({
              'items': [
                {'id': 'L/1', 'title': 'Inbox'},
              ],
            }),
          );
        } else if (path.endsWith('/lists/L%2F1/tasks') ||
            path.endsWith('/lists/L/1/tasks')) {
          expect(request.uri.queryParameters['showHidden'], 'true');
          response.write(
            jsonEncode(
              page == null
                  ? {
                      'items': [
                        {'id': 't1', 'title': 'One'},
                      ],
                      'nextPageToken': 'p2',
                    }
                  : {
                      'items': [
                        {'id': 't2', 'title': 'Two'},
                      ],
                    },
            ),
          );
        } else {
          response.statusCode = 404;
        }
        await response.close();
      });
    });

    tearDown(() => server.close(force: true));

    Uri endpoint() => Uri.parse('http://127.0.0.1:${server.port}/tasks/v1/');

    test('reads every page of every list', () async {
      final client = GoogleTasksClient(
        accessToken: 'token-1',
        endpoint: endpoint(),
      );
      final lists = await client.fetchAll();
      client.close();
      expect(lists.single.title, 'Inbox');
      expect(lists.single.tasks.map((t) => t.title), ['One', 'Two']);
    });

    test("Google's refusal carries its message", () async {
      final client = GoogleTasksClient(
        accessToken: 'wrong',
        endpoint: endpoint(),
      );
      await expectLater(
        client.fetchAll(),
        throwsA(
          isA<GoogleApiException>()
              .having((e) => e.status, 'status', 401)
              .having((e) => e.message, 'message', 'Invalid Credentials'),
        ),
      );
      client.close();
    });
  });

  group('sign-in', () {
    late HttpServer google;
    late Map<String, String> tokenRequest;

    setUp(() async {
      google = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      google.listen((request) async {
        tokenRequest = Uri.splitQueryString(await utf8.decodeStream(request));
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'access_token': 'token-1'}));
        await request.response.close();
      });
    });

    tearDown(() => google.close(force: true));

    GoogleSignIn signIn(Future<void> Function(Uri) browser) => GoogleSignIn(
      client: const GoogleClient(id: 'id-1', secret: 'secret-1'),
      openBrowser: browser,
      donePage: '<p>done</p>',
      tokenEndpoint: Uri.parse('http://127.0.0.1:${google.port}/token'),
    );

    /// What the browser does once the user allowed access: Google sends it
    /// back to the redirect address with a code.
    Future<String> redirectBack(Uri auth, Map<String, String> answer) async {
      final redirect = Uri.parse(auth.queryParameters['redirect_uri']!);
      final http = HttpClient();
      // A stray request, as browsers make for icons, must not count.
      await (await http.getUrl(redirect.resolve('/favicon.ico'))).close();
      final response = await (await http.getUrl(
        redirect.replace(queryParameters: answer),
      )).close();
      final page = await utf8.decodeStream(response);
      http.close();
      return page;
    }

    test('exchanges the code with the PKCE verifier for a token', () async {
      late Uri auth;
      late String page;
      final token = await signIn((url) async {
        auth = url;
        page = await redirectBack(url, {
          'code': 'code-1',
          'state': url.queryParameters['state']!,
        });
      }).accessToken();

      expect(token, 'token-1');
      expect(page, '<p>done</p>');
      expect(auth.queryParameters['scope'], googleTasksScope);
      expect(auth.queryParameters['client_id'], 'id-1');
      expect(tokenRequest['code'], 'code-1');
      expect(tokenRequest['client_secret'], 'secret-1');
      final challenge = base64Url
          .encode(
            sha256.convert(ascii.encode(tokenRequest['code_verifier']!)).bytes,
          )
          .replaceAll('=', '');
      expect(auth.queryParameters['code_challenge'], challenge);
      expect(
        tokenRequest['redirect_uri'],
        auth.queryParameters['redirect_uri'],
      );
    });

    test('a declined consent ends the sign-in', () async {
      await expectLater(
        signIn((url) async {
          await redirectBack(url, {
            'error': 'access_denied',
            'state': url.queryParameters['state']!,
          });
        }).accessToken(),
        throwsA(
          isA<GoogleSignInException>().having(
            (e) => e.code,
            'code',
            'access_denied',
          ),
        ),
      );
    });

    test('cancel stops waiting for the browser', () async {
      late GoogleSignIn pending;
      pending = signIn((_) async => Future(pending.cancel));
      await expectLater(
        pending.accessToken(),
        throwsA(
          isA<GoogleSignInException>().having(
            (e) => e.code,
            'code',
            'cancelled',
          ),
        ),
      );
    });
  });
}
