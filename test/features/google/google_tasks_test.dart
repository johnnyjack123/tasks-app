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
      }) => {
        'kind': 'tasks#task',
        'id': id,
        'title': 'Water the plants',
        'status': done ? 'completed' : 'needsAction',
        if (done) 'completed': '2026-12-01T18:00:00.000Z',
        'task_recurrence_id': 'R1',
        if (hidden) 'visibility': 'PAST_HIDDEN',
        'scheduled_time': [
          {'current': true, 'start': '2026-12-01T17:00:00Z'},
        ],
      };

      List<GoogleTaskList> export(List<Map<String, Object?>> tasks) =>
          parseTakeout(
            jsonEncode({
              'kind': 'tasks#taskLists',
              'items': [
                {
                  'kind': 'tasks#taskList',
                  'id': 'L1',
                  'title': 'Meine Aufgaben',
                  'items': tasks,
                },
              ],
            }),
          );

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
