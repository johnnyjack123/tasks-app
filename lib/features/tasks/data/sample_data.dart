import '../domain/models.dart';
import 'task_store.dart';

/// Demo content for the prototype, relative to [now] so "today" views are
/// always populated.
TaskStore createSampleStore({DateTime Function()? clock}) {
  final now = (clock ?? DateTime.now)();
  final today = dateOnly(now);
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days);

  const privat = 'list-privat';
  const arbeit = 'list-arbeit';
  const einkauf = 'list-einkauf';
  const urlaub = 'list-urlaub';
  const projekte = 'list-projekte';

  final lists = [
    const TaskList(
      id: privat,
      name: 'Privat',
      color: ListColor.blue,
      icon: ListIcon.house,
      sortOrder: 0 * sortOrderStep,
    ),
    const TaskList(
      id: arbeit,
      name: 'Arbeit',
      color: ListColor.orange,
      icon: ListIcon.briefcase,
      sortOrder: 1 * sortOrderStep,
    ),
    const TaskList(
      id: einkauf,
      name: 'Einkaufen',
      color: ListColor.green,
      icon: ListIcon.cart,
      sortOrder: 2 * sortOrderStep,
    ),
    const TaskList(
      id: urlaub,
      name: 'Urlaub Portugal',
      color: ListColor.teal,
      icon: ListIcon.airplane,
      sortOrder: 3 * sortOrderStep,
    ),
    const TaskList(
      id: projekte,
      name: 'Projekte',
      color: ListColor.indigo,
      icon: ListIcon.lightbulb,
      sortOrder: 4 * sortOrderStep,
    ),
  ];

  var order = 0;
  Task task(
    String id,
    String listId,
    String title, {
    String? parent,
    String notes = '',
    DateTime? due,
    bool flagged = false,
    bool done = false,
  }) {
    return Task(
      id: id,
      listId: listId,
      parentId: parent,
      title: title,
      notes: notes,
      dueDate: due,
      priority: flagged ? 1 : 0,
      completedAt: done ? now : null,
      sortOrder: (order++) * sortOrderStep,
    );
  }

  final tasks = [
    task('t1', privat, 'Zahnarzttermin vereinbaren', due: today, flagged: true),
    task(
      't2',
      privat,
      'Steuererklärung 2025 abschließen',
      due: inDays(-1),
      notes: 'Belege aus dem Ordner „Finanzen“ scannen',
    ),
    task(
      't2a',
      privat,
      'Nebenkostenabrechnung heraussuchen',
      parent: 't2',
      done: true,
    ),
    task('t2b', privat, 'Spendenquittungen sammeln', parent: 't2'),
    task('t2c', privat, 'Elster-Formular prüfen', parent: 't2'),
    task(
      't3',
      privat,
      'Geburtstagsgeschenk für Anna',
      due: inDays(3),
      notes: 'Buch oder Konzertkarten?',
    ),
    task('t4', privat, 'Fahrrad zur Inspektion bringen'),
    task('t5', privat, 'Wäsche waschen', done: true),
    task(
      't6',
      arbeit,
      'Quartalsbericht vorbereiten',
      due: inDays(1),
      flagged: true,
      notes: 'Zahlen aus dem Controlling bis Mittwoch',
    ),
    task('t6a', arbeit, 'Folienvorlage aktualisieren', parent: 't6'),
    task('t6b', arbeit, 'Kennzahlen prüfen', parent: 't6'),
    task('t7', arbeit, 'Feedback zum Konzept geben', due: today),
    task('t8', arbeit, 'Einzelgespräche mit dem Team planen', due: inDays(5)),
    task('t9', arbeit, 'Reisekosten einreichen'),
    task('t10', einkauf, 'Hafermilch'),
    task('t11', einkauf, 'Kaffeebohnen'),
    task('t12', einkauf, 'Tomaten'),
    task('t13', einkauf, 'Basilikum'),
    task('t14', einkauf, 'Olivenöl', done: true),
    task(
      't15',
      urlaub,
      'Unterkunft in Porto buchen',
      due: inDays(10),
      flagged: true,
    ),
    task('t16', urlaub, 'Reisepass prüfen'),
    task('t17', urlaub, 'Mietwagen vergleichen'),
    task(
      't18',
      projekte,
      'TODO-App: CalDAV-Sync bauen',
      flagged: true,
      notes: 'ETag + sync-token, Zusammenführen pro Feld',
    ),
    task(
      't18a',
      projekte,
      'Nextcloud im Docker-Container aufsetzen',
      parent: 't18',
    ),
    task('t18b', projekte, 'VTODO-Parser schreiben', parent: 't18'),
  ];

  return TaskStore(lists: lists, tasks: tasks, clock: clock);
}
