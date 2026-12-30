// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get smartToday => 'Heute';

  @override
  String get smartScheduled => 'Geplant';

  @override
  String get smartAll => 'Alle';

  @override
  String get smartFlagged => 'Markiert';

  @override
  String get myLists => 'Meine Listen';

  @override
  String get addList => 'Liste hinzufügen';

  @override
  String get newListName => 'Neue Liste';

  @override
  String get searchPlaceholder => 'Suchen';

  @override
  String get searchResults => 'Ergebnisse';

  @override
  String noSearchResults(String query) {
    return 'Keine Treffer für „$query“';
  }

  @override
  String get newTaskPlaceholder => 'Neue Aufgabe';

  @override
  String get completedSection => 'Erledigt';

  @override
  String completedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count erledigte Aufgaben',
      one: '1 erledigte Aufgabe',
    );
    return '$_temp0';
  }

  @override
  String get emptyTitle => 'Keine Aufgaben';

  @override
  String get emptyMessage => 'Alles erledigt. Genieß die freie Zeit.';

  @override
  String get overdue => 'Überfällig';

  @override
  String get today => 'Heute';

  @override
  String get tomorrow => 'Morgen';

  @override
  String get yesterday => 'Gestern';

  @override
  String subtaskCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Unteraufgaben',
      one: '1 Unteraufgabe',
    );
    return '$_temp0';
  }

  @override
  String attachmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Anhänge',
      one: '1 Anhang',
    );
    return '$_temp0';
  }

  @override
  String markCompleted(String title) {
    return '„$title“ als erledigt markieren';
  }

  @override
  String markOpen(String title) {
    return '„$title“ als offen markieren';
  }

  @override
  String get flagTask => 'Markieren';

  @override
  String get unflagTask => 'Markierung entfernen';

  @override
  String get back => 'Zurück';

  @override
  String get designGallery => 'Design-Galerie';

  @override
  String get taskDetails => 'Details';

  @override
  String get openDetails => 'Details anzeigen';

  @override
  String get closeDetails => 'Details schließen';

  @override
  String get titlePlaceholder => 'Titel';

  @override
  String get notesPlaceholder => 'Notizen';

  @override
  String get dueDate => 'Datum';

  @override
  String get noDate => 'Kein Datum';

  @override
  String get nextWeek => 'Nächste Woche';

  @override
  String get list => 'Liste';

  @override
  String get subtasks => 'Unteraufgaben';

  @override
  String get newSubtaskPlaceholder => 'Neue Unteraufgabe';

  @override
  String get deleteTask => 'Aufgabe löschen';

  @override
  String taskDeleted(String title) {
    return '„$title“ gelöscht';
  }

  @override
  String taskCompleted(String title) {
    return '„$title“ erledigt';
  }

  @override
  String get undo => 'Rückgängig';

  @override
  String get moveTo => 'Verschieben nach';

  @override
  String get indent => 'Zur Unteraufgabe machen';

  @override
  String get outdent => 'Aus Unteraufgabe lösen';

  @override
  String expandSubtasks(String title) {
    return 'Unteraufgaben von „$title“ einblenden';
  }

  @override
  String collapseSubtasks(String title) {
    return 'Unteraufgaben von „$title“ ausblenden';
  }

  @override
  String get previousMonth => 'Vorheriger Monat';

  @override
  String get nextMonth => 'Nächster Monat';

  @override
  String get listInfo => 'Listeninfo …';

  @override
  String get listName => 'Name';

  @override
  String get listColor => 'Farbe';

  @override
  String get listIcon => 'Symbol';

  @override
  String get deleteList => 'Liste löschen';

  @override
  String listDeleted(String name) {
    return 'Liste „$name“ gelöscht';
  }

  @override
  String get done => 'Fertig';

  @override
  String get markCompletedShort => 'Als erledigt markieren';

  @override
  String get markOpenShort => 'Als offen markieren';

  @override
  String get swipeDetails => 'Details';

  @override
  String get swipeUnflag => 'Entmarkieren';

  @override
  String get swipeDelete => 'Löschen';

  @override
  String get dueToday => 'Heute fällig';

  @override
  String get removeDate => 'Datum entfernen';

  @override
  String get editTitle => 'Titel bearbeiten';

  @override
  String get newTask => 'Neue Aufgabe';

  @override
  String get quickAddSave => 'Speichern';

  @override
  String get quickAddNotes => 'Notizen hinzufügen';

  @override
  String get quickAddDate => 'Datum festlegen';

  @override
  String get quickAddTime => 'Uhrzeit';

  @override
  String get removeTime => 'Uhrzeit entfernen';

  @override
  String colorName(String color) {
    String _temp0 = intl.Intl.selectLogic(color, {
      'red': 'Rot',
      'orange': 'Orange',
      'yellow': 'Gelb',
      'green': 'Grün',
      'mint': 'Mint',
      'teal': 'Petrol',
      'cyan': 'Cyan',
      'blue': 'Blau',
      'indigo': 'Indigo',
      'purple': 'Lila',
      'pink': 'Pink',
      'brown': 'Braun',
      'other': 'Graphit',
    });
    return '$_temp0';
  }

  @override
  String iconName(String icon) {
    String _temp0 = intl.Intl.selectLogic(icon, {
      'house': 'Zuhause',
      'briefcase': 'Arbeit',
      'cart': 'Einkauf',
      'airplane': 'Reise',
      'lightbulb': 'Idee',
      'book': 'Buch',
      'gift': 'Geschenk',
      'heart': 'Herz',
      'star': 'Stern',
      'other': 'Liste',
    });
    return '$_temp0';
  }

  @override
  String movedToList(String name) {
    return 'Nach „$name“ verschoben';
  }

  @override
  String get keyCtrl => 'Strg';

  @override
  String get keyShift => 'Umschalt';

  @override
  String get keyDelete => 'Entf';

  @override
  String get moveUp => 'Nach oben';

  @override
  String get moveDown => 'Nach unten';

  @override
  String get listInfoTitle => 'Listeninfo';

  @override
  String get defaultListName => 'Persönlich';

  @override
  String get settings => 'Einstellungen';

  @override
  String get settingsGeneral => 'Allgemein';

  @override
  String get settingsDisplay => 'Darstellung';

  @override
  String get settingsAbout => 'Info';

  @override
  String get settingsVersion => 'Version';

  @override
  String get accountSignInSection => 'Anmeldung';

  @override
  String get appearance => 'Erscheinungsbild';

  @override
  String get appearanceSystem => 'System';

  @override
  String get appearanceLight => 'Hell';

  @override
  String get appearanceDark => 'Dunkel';

  @override
  String get density => 'Dichte';

  @override
  String get densityComfortable => 'Komfortabel';

  @override
  String get densityCompact => 'Kompakt';

  @override
  String get separation => 'Abgrenzung';

  @override
  String get separationShadow => 'Schatten';

  @override
  String get separationHairline => 'Linien';

  @override
  String get corners => 'Ecken';

  @override
  String get cornersRounded => 'Rund';

  @override
  String get cornersSubtle => 'Dezent';

  @override
  String get liquidGlass => 'Liquid Glass';

  @override
  String get liquidGlassHint => 'Menüs, Panels und Leisten aus Glas';

  @override
  String get mica => 'Mica';

  @override
  String get micaHint => 'Windows-Hintergrund hinter der Seitenleiste';

  @override
  String get minimizeWindow => 'Minimieren';

  @override
  String get maximizeWindow => 'Maximieren';

  @override
  String get restoreWindow => 'Verkleinern';

  @override
  String get closeWindow => 'Schließen';

  @override
  String get language => 'Sprache';

  @override
  String get languageName => 'Deutsch';

  @override
  String get languageSystem => 'System';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get syncSection => 'Nextcloud';

  @override
  String get accountNotConnected => 'Nicht verbunden';

  @override
  String accountSummary(String user, String host) {
    return '$user auf $host';
  }

  @override
  String get accountConnect => 'Verbinden …';

  @override
  String get accountEdit => 'Ändern …';

  @override
  String get accountSignOut => 'Abmelden';

  @override
  String get accountTitle => 'Mit Nextcloud verbinden';

  @override
  String get accountSignInBrowser => 'Im Browser anmelden';

  @override
  String get accountBrowserHint =>
      'Deine Nextcloud öffnet sich im Browser. Dort erlaubst du den Zugriff, und die App bekommt ein eigenes Passwort, das du jederzeit widerrufen kannst.';

  @override
  String get accountWaiting => 'Im Browser anmelden und Zugriff erlauben …';

  @override
  String get accountPasswordSection => 'Oder mit App-Passwort';

  @override
  String get accountErrorTimeout =>
      'Die Anmeldung im Browser wurde nicht abgeschlossen.';

  @override
  String get accountErrorNoConnection =>
      'Der Server ist gerade nicht erreichbar.';

  @override
  String get accountErrorBrowser => 'Der Browser ließ sich nicht öffnen.';

  @override
  String get accountPrivacy =>
      'Die Anmeldedaten bleiben auf diesem Gerät, das Passwort wird verschlüsselt gespeichert.';

  @override
  String get accountServer => 'Server-Adresse';

  @override
  String get accountServerPlaceholder => 'cloud.example.com';

  @override
  String get accountUser => 'Benutzername';

  @override
  String get accountPassword => 'App-Passwort';

  @override
  String get accountPasswordKept => 'Gespeichert';

  @override
  String get accountPasswordHint =>
      'Erstellen kannst du es in Nextcloud unter Persönliche Einstellungen → Sicherheit → Geräte & Sitzungen.';

  @override
  String get accountChecking => 'Verbindung wird geprüft …';

  @override
  String get accountSave => 'Verbinden';

  @override
  String get accountSaveAnyway => 'Trotzdem speichern';

  @override
  String get accountErrorAddress => 'Gib die Adresse deiner Nextcloud ein.';

  @override
  String get accountErrorFields =>
      'Gib deinen Benutzernamen und ein App-Passwort ein.';

  @override
  String get accountErrorUnauthorized =>
      'Benutzername oder App-Passwort stimmt nicht.';

  @override
  String get accountErrorNotNextcloud =>
      'Unter dieser Adresse antwortet keine Nextcloud.';

  @override
  String get accountErrorCertificate =>
      'Das Zertifikat des Servers ist nicht vertrauenswürdig.';

  @override
  String get accountErrorUnreachable =>
      'Der Server ist gerade nicht erreichbar. Du kannst trotzdem speichern.';

  @override
  String get accountInsecure =>
      'Diese Adresse ist unverschlüsselt (http), das Passwort ginge im Klartext übers Netz.';

  @override
  String get accountConnected => 'Mit Nextcloud verbunden';

  @override
  String get syncFooter =>
      'Neben Listen und Aufgaben wandern gespeicherte Orte, Darstellung, Sprache, eingeklappte Unteraufgaben sowie die Einstellungen für Erinnerungen und Fristen auf deine anderen Geräte mit, über einen eigenen Ordner der App in deinen Dateien.';

  @override
  String syncFooterFolder(String folder) {
    return 'Neben Listen und Aufgaben wandern gespeicherte Orte, Darstellung, Sprache, eingeklappte Unteraufgaben sowie die Einstellungen für Erinnerungen und Fristen auf deine anderen Geräte mit. Sie liegen mit den Anhängen im Ordner „$folder“ ganz oben in deinen Dateien.';
  }

  @override
  String get appFolderTitle => 'Ordner der App in Nextcloud';

  @override
  String appFolderNotice(String folder) {
    return 'Anhänge, gespeicherte Orte und Einstellungen liegen im Ordner „$folder“ ganz oben in deinen Nextcloud-Dateien. Die App schreibt dort laufend hinein, lass ihn also bitte, wie er ist: nichts umbenennen, verschieben oder darin ändern. Und teile ihn besser nicht, denn alle Anhänge liegen darin.';
  }

  @override
  String get appFolderNumbered =>
      'Einen Ordner „Tasks“ gab es schon; den lässt die App in Ruhe.';

  @override
  String get appFolderPending => 'Noch nicht eingerichtet';

  @override
  String get appFolderPendingFooter =>
      'Der nächste Sync richtet ihn ein. Bis dahin warten Anhänge, gespeicherte Orte und Einstellungen; Listen und Aufgaben synchronisieren schon.';

  @override
  String get appFolderFailed => 'Konnte nicht eingerichtet werden';

  @override
  String get appFolderFailedFooter =>
      'Bis er eingerichtet ist, warten Anhänge, gespeicherte Orte und Einstellungen; Listen und Aufgaben synchronisieren trotzdem. Die App versucht es bei jedem Sync erneut.';

  @override
  String get appFolderNoFiles => 'Keine Dateien in diesem Konto';

  @override
  String get appFolderNoFilesFooter =>
      'Nextcloud hält für dieses Konto keine Dateien bereit, etwa weil die App „Dateien“ aus ist. Anhänge, gespeicherte Orte und Einstellungen bleiben deshalb auf jedem Gerät für sich.';

  @override
  String get appFolderOk => 'Verstanden';

  @override
  String get appFolderReadme =>
      'Dieser Ordner gehört zur App „Tasks“.\n\nDie App legt hier die Anhänge deiner Aufgaben ab (ein Ordner je Aufgabe) und in „data“ deine gespeicherten Orte und Einstellungen, damit sie auf all deinen Geräten gleich sind. Sie schreibt laufend hinein.\n\nBitte nichts darin umbenennen, verschieben, löschen oder ändern, und den Ordner besser nicht teilen: Alle Anhänge liegen darin. Die versteckte Datei „.tasks-app“ zeigt jedem Gerät, dass der Ordner der App gehört.\n\nDateien, auf die keine Aufgabe mehr verweist, löscht die App 14 Tage später selbst.';

  @override
  String get syncNow => 'Jetzt synchronisieren';

  @override
  String get syncStatusSyncing => 'Wird synchronisiert …';

  @override
  String syncStatusSynced(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Synchronisiert um $timeString';
  }

  @override
  String syncStatusSyncedNoFolder(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Synchronisiert um $timeString, ohne den Ordner der App';
  }

  @override
  String get syncStatusNever => 'Noch nicht synchronisiert';

  @override
  String get syncStatusOffline => 'Offline – Änderungen gehen später raus';

  @override
  String get syncErrorUnauthorized =>
      'Nextcloud hat die Anmeldung abgelehnt. Prüfe das App-Passwort.';

  @override
  String get syncErrorCertificate =>
      'Dem Zertifikat des Servers wird nicht vertraut.';

  @override
  String get syncErrorServer =>
      'Synchronisierung fehlgeschlagen, wird erneut versucht.';

  @override
  String get dueTime => 'Uhrzeit';

  @override
  String dueWithTime(String day, String time) {
    return '$day, $time';
  }

  @override
  String get dataSection => 'Daten';

  @override
  String get backupExport => 'Backup exportieren …';

  @override
  String get backupImport => 'Backup importieren …';

  @override
  String get backupHint =>
      'Eine Datei mit allen Listen, Aufgaben und Orten. Beim Import kommt nur hinzu, was fehlt; nichts wird geändert oder gelöscht.';

  @override
  String get backupSaved => 'Backup gespeichert';

  @override
  String importAdded(int lists, int tasks) {
    String _temp0 = intl.Intl.pluralLogic(
      lists,
      locale: localeName,
      other: '$lists Listen und ',
      one: '1 Liste und ',
      zero: '',
    );
    String _temp1 = intl.Intl.pluralLogic(
      tasks,
      locale: localeName,
      other: '$tasks Aufgaben',
      one: '1 Aufgabe',
      zero: 'keine Aufgaben',
    );
    return '$_temp0$_temp1 hinzugefügt';
  }

  @override
  String get importNothingNew => 'Nichts Neues: alles ist schon da';

  @override
  String get backupNotReadable => 'Diese Datei ist kein Backup von Tasks.';

  @override
  String get backupTooNew =>
      'Dieses Backup stammt aus einer neueren Version von Tasks. Aktualisiere zuerst die App.';

  @override
  String get autoBackupTitle => 'Automatische Backups';

  @override
  String get autoBackupOff => 'Aus';

  @override
  String get autoBackupIntro =>
      'Sichert alle Listen, Aufgaben und Orte regelmäßig in einen Ordner auf diesem Gerät, damit du zu einem früheren Stand zurückkehren kannst. Das stellst du auf jedem Gerät selbst ein.';

  @override
  String get autoBackupSwitch => 'Automatisch sichern';

  @override
  String get autoBackupEvery => 'Häufigkeit';

  @override
  String get autoBackupHourly => 'Stündlich';

  @override
  String get autoBackupDaily => 'Täglich';

  @override
  String get autoBackupWeekly => 'Wöchentlich';

  @override
  String get autoBackupKeep => 'Aufbewahren';

  @override
  String get autoBackupKeepWeek => '1 Woche';

  @override
  String get autoBackupKeepMonth => '1 Monat';

  @override
  String get autoBackupKeepQuarter => '3 Monate';

  @override
  String get autoBackupKeepYear => '1 Jahr';

  @override
  String get autoBackupFolder => 'Ordner';

  @override
  String get autoBackupFolderPick => 'Anderen Ordner wählen …';

  @override
  String get autoBackupFooter =>
      'Ein neues Backup entsteht nur, wenn sich seit dem letzten etwas geändert hat. Ältere werden gelöscht, das neueste bleibt immer.';

  @override
  String get autoBackupNow => 'Jetzt sichern';

  @override
  String get autoBackupUnreachable => 'Der Backup-Ordner ist nicht erreichbar.';

  @override
  String autoBackupLast(String time) {
    return 'Letztes Backup: $time';
  }

  @override
  String get autoBackupNone => 'Noch keine Backups in diesem Ordner.';

  @override
  String get autoBackupAndroidFooter =>
      'Die Backups liegen im Ordner „Download“. Apps mit Zugriff auf alle Dateien und ein per USB verbundener Computer können sie lesen. Nach einer Neuinstallation öffnest du ältere mit „Aus Datei wiederherstellen …“.';

  @override
  String get startFailedTitle => 'Tasks konnte nicht starten';

  @override
  String get startFailedMessage =>
      'Beende die App und starte sie neu. Hilft das nicht, gib diese Meldung weiter:';

  @override
  String get startFailedQuit => 'Beenden';

  @override
  String get restore => 'Wiederherstellen';

  @override
  String get restoreFooter =>
      'Vor dem Wiederherstellen siehst du, was sich ändert. Der aktuelle Stand wird vorher gesichert, so lässt sich auch das rückgängig machen.';

  @override
  String get restoreFromFile => 'Aus Datei wiederherstellen …';

  @override
  String get backupBeforeRestore => 'Vor einer Wiederherstellung gesichert';

  @override
  String restoreIntro(String time) {
    return 'Stand: $time. So ändern sich deine Listen und Aufgaben, mit Nextcloud auch auf deinen anderen Geräten:';
  }

  @override
  String get restoreNoChange =>
      'Dieses Backup entspricht dem aktuellen Stand. Es gibt nichts wiederherzustellen.';

  @override
  String get restoreListsBack => 'Listen, die wiederkommen';

  @override
  String get restoreListsGone => 'Listen, die gelöscht werden';

  @override
  String get restoreListsChanged => 'Listen, die sich ändern';

  @override
  String get restoreTasksBack => 'Aufgaben, die wiederkommen';

  @override
  String get restoreTasksGone => 'Aufgaben, die gelöscht werden';

  @override
  String get restoreTasksChanged => 'Aufgaben, die sich ändern';

  @override
  String get restorePlacesBack => 'Orte, die wiederkommen';

  @override
  String get restorePlacesGone => 'Orte, die gelöscht werden';

  @override
  String get restorePlacesChanged => 'Orte, die sich ändern';

  @override
  String restoreListTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mit $count Aufgaben',
      one: 'Mit 1 Aufgabe',
      zero: 'Ohne Aufgaben',
    );
    return '$_temp0';
  }

  @override
  String restoreReordered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben stehen wieder an ihrer früheren Stelle.',
      one: '1 Aufgabe steht wieder an ihrer früheren Stelle.',
    );
    return '$_temp0';
  }

  @override
  String restoreMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'und $count weitere',
      one: 'und 1 weitere',
    );
    return '$_temp0';
  }

  @override
  String restoreRenamed(String name) {
    return 'Heißt jetzt „$name“';
  }

  @override
  String get restoreLooks => 'Farbe oder Symbol';

  @override
  String get restoreAspectTitle => 'Titel';

  @override
  String get restoreAspectNotes => 'Notizen';

  @override
  String get restoreAspectDate => 'Datum';

  @override
  String get restoreAspectPriority => 'Priorität';

  @override
  String get restoreAspectReopened => 'wieder offen';

  @override
  String get restoreAspectCompleted => 'erledigt';

  @override
  String get restoreAspectList => 'Liste';

  @override
  String get restoreAspectParent => 'Einordnung';

  @override
  String get restoreAspectAttachments => 'Anhänge';

  @override
  String get restoreAspectLocation => 'Ort';

  @override
  String get restoreAspectRepeat => 'Wiederholung';

  @override
  String get restoreAspectHidden => 'Ausblenden';

  @override
  String get restoreConfirm => 'Diesen Stand wiederherstellen';

  @override
  String restoreDone(String time) {
    return 'Stand wiederhergestellt: $time';
  }

  @override
  String get restoreBackupFailed =>
      'Der aktuelle Stand ließ sich nicht sichern, darum wurde nichts geändert.';

  @override
  String get importSection => 'Importieren';

  @override
  String get importSectionFooter =>
      'Google Tasks: einmalig über deine Anmeldung bei Google. Microsoft To Do: eine Textdatei mit einer oder mehreren Listen, je oben der Name, darunter eine Zeile pro Aufgabe. Es kommt nur hinzu, was fehlt.';

  @override
  String get microsoftImportTitle => 'Aus Microsoft To Do importieren …';

  @override
  String get microsoftNothingFound =>
      'In dieser Datei stehen keine Aufgaben aus Microsoft To Do.';

  @override
  String get googleImport => 'Aus Google Tasks importieren …';

  @override
  String get googleImportTitle => 'Aus Google Tasks importieren';

  @override
  String get googleImportIntro =>
      'Liest deine Listen und Aufgaben einmalig aus Google. Hier wird nur hinzugefügt; Google bleibt, wie es ist.';

  @override
  String get googleSignInSection => 'Mit deinem Google-Konto';

  @override
  String get googleClientId => 'Client-ID';

  @override
  String get googleClientSecret => 'Client-Schlüssel';

  @override
  String get googleClientHint =>
      'Einmalig nötig: ein OAuth-Client vom Typ „Desktop-App“ aus der Google Cloud Console, mit aktivierter Tasks API. Die README erklärt, wie.';

  @override
  String get googleSignIn => 'Mit Google anmelden …';

  @override
  String get googleTakeoutSection => 'Oder aus Google Takeout';

  @override
  String get googleTakeoutPick => 'Tasks.json wählen …';

  @override
  String get googleTakeoutHint =>
      'Auf takeout.google.com nur „Tasks“ auswählen, den Download entpacken und Takeout/Tasks/Tasks.json wählen. Takeout enthält auch Uhrzeiten, die die API weglässt.';

  @override
  String get googleWaiting => 'Im Browser anmelden und Zugriff erlauben …';

  @override
  String get googleLoading => 'Listen und Aufgaben werden geladen …';

  @override
  String googleFound(int lists, int tasks, int completed) {
    String _temp0 = intl.Intl.pluralLogic(
      lists,
      locale: localeName,
      other: '$lists Listen',
      one: '1 Liste',
    );
    String _temp1 = intl.Intl.pluralLogic(
      tasks,
      locale: localeName,
      other: '$tasks Aufgaben',
      one: '1 Aufgabe',
    );
    return '$_temp0 mit $_temp1 gefunden, davon $completed erledigt.';
  }

  @override
  String googleNewLists(String names) {
    return 'Neue Listen: $names';
  }

  @override
  String get googleExistingLists =>
      'Aufgaben aus gleichnamigen Listen kommen in die vorhandene Liste.';

  @override
  String googleHiddenSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count verpasste Wiederholungen, die Google ausblendet, bleiben weg.',
      one: '1 verpasste Wiederholung, die Google ausblendet, bleibt weg.',
    );
    return '$_temp0';
  }

  @override
  String googleStaleRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count davon kamen mit einem früheren Import herein und werden entfernt.',
      one: '1 davon kam mit einem früheren Import herein und wird entfernt.',
    );
    return '$_temp0';
  }

  @override
  String googleRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verpasste Wiederholungen entfernt',
      one: '1 verpasste Wiederholung entfernt',
    );
    return '$_temp0';
  }

  @override
  String get googleIncludeCompleted => 'Erledigte Aufgaben übernehmen';

  @override
  String get googleImportNow => 'Importieren';

  @override
  String get googleDenied => 'Der Zugriff wurde in Google abgelehnt.';

  @override
  String get googleTimeout =>
      'Die Anmeldung hat zu lange gedauert. Versuch es noch einmal.';

  @override
  String googleRefused(String detail) {
    return 'Google hat abgelehnt: $detail';
  }

  @override
  String get googleOffline => 'Google ist nicht erreichbar. Bist du online?';

  @override
  String get googleNotTakeout =>
      'Diese Datei ist kein Google-Tasks-Export (Tasks.json).';

  @override
  String get googleDoneTitle => 'Fertig';

  @override
  String get googleDoneText =>
      'Du kannst dieses Fenster schließen und zu Tasks zurückkehren.';

  @override
  String get remindersSection => 'Erinnerungen';

  @override
  String get remindersNotify => 'Bei Fälligkeit benachrichtigen';

  @override
  String get remindersNotifyHint => 'Auch wenn Tasks geschlossen ist';

  @override
  String get remindersAllDay => 'Aufgaben ohne Uhrzeit um';

  @override
  String get remindersBlocked =>
      'Benachrichtigungen für Tasks sind in den Systemeinstellungen aus.';

  @override
  String get remindersAllow => 'Erlauben …';

  @override
  String get reminderComplete => 'Abhaken';

  @override
  String get deadlineToday => 'Frist heute';

  @override
  String deadlineTodayAt(String time) {
    return 'Frist heute um $time';
  }

  @override
  String get deadlineTomorrow => 'Frist morgen';

  @override
  String deadlineTomorrowAt(String time) {
    return 'Frist morgen um $time';
  }

  @override
  String deadlineInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Frist in $count Tagen',
      one: 'Frist in 1 Tag',
    );
    return '$_temp0';
  }

  @override
  String get deadlinesSection => 'Fristen';

  @override
  String get deadlinesDetect => 'Vor Fristen erinnern';

  @override
  String get deadlinesDetectHint =>
      'Wie „bis 24. Dezember“ oder „Abgabe 15.01.“ in einer Aufgabe';

  @override
  String get deadlinesLead => 'Erste Erinnerung';

  @override
  String get deadlinesEvery => 'Danach';

  @override
  String get deadlinesFooter =>
      'Fristen werden nach Wörtern wie „bis“, „spätestens“, „Frist“ oder „Abgabe“ erkannt. Die Erinnerungen kommen zur Uhrzeit für Aufgaben ohne Uhrzeit, bis zum Tag der Frist.';

  @override
  String get deadlineLeadSameDay => 'Am Tag selbst';

  @override
  String deadlineLeadDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage vorher',
      one: '1 Tag vorher',
    );
    return '$_temp0';
  }

  @override
  String deadlineLeadWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Wochen vorher',
      one: '1 Woche vorher',
    );
    return '$_temp0';
  }

  @override
  String get deadlineEveryOnce => 'Nicht mehr';

  @override
  String deadlineEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Tage',
      one: 'Täglich',
    );
    return '$_temp0';
  }

  @override
  String get deadlineEveryWeek => 'Wöchentlich';

  @override
  String get deadlineFound => 'Frist';

  @override
  String deadlineRemindsFrom(String date, String often) {
    return 'Erinnerungen ab $date, $often';
  }

  @override
  String deadlineOftenDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'alle $count Tage',
      one: 'täglich',
    );
    return '$_temp0';
  }

  @override
  String get deadlineOftenWeek => 'wöchentlich';

  @override
  String deadlineRemindsOn(String date) {
    return 'Erinnerung am $date';
  }

  @override
  String get deadlineRemindersOff => 'Erinnerungen an Fristen sind aus';

  @override
  String get attachments => 'Anhänge';

  @override
  String get attachmentsDropHint =>
      'Zieh Dateien auf eine Aufgabe, um sie anzuhängen. Sie werden in deine Nextcloud hochgeladen.';

  @override
  String get attachmentAdd => 'Datei hinzufügen';

  @override
  String get attachmentPending => 'Noch nicht hochgeladen';

  @override
  String get attachmentLoading => 'Wird geladen …';

  @override
  String get attachmentUnavailable => 'Nicht verfügbar';

  @override
  String attachmentOpen(String name) {
    return '$name öffnen';
  }

  @override
  String attachmentSave(String name) {
    return '$name speichern';
  }

  @override
  String attachmentRemove(String name) {
    return '$name entfernen';
  }

  @override
  String get location => 'Ort';

  @override
  String get locationAdd => 'Ort hinzufügen';

  @override
  String get locationNone => 'Keiner';

  @override
  String get locationRemove => 'Ort entfernen';

  @override
  String locationArrivingAt(String title) {
    return 'Bei Ankunft: $title';
  }

  @override
  String locationLeavingFrom(String title) {
    return 'Beim Verlassen: $title';
  }

  @override
  String get locationAndroidOnly => 'Erinnert auf deinem Android-Handy';

  @override
  String get locationFromDue => 'Ab dem Datum oben';

  @override
  String get locationTitle => 'An einem Ort erinnern';

  @override
  String get locationIntro =>
      'Dein Handy erinnert dich, wenn du ankommst oder gehst, auch wenn Tasks geschlossen ist. Ist es gesperrt, wartet die Erinnerung, bis du es entsperrst.';

  @override
  String get locationIntroPc =>
      'Dieser PC schaut alle paar Minuten, wo er ist, und erinnert dich beim Ankommen oder Gehen, dein Handy ebenso. Hat dich eins erinnert, bleiben die anderen still.';

  @override
  String get locationIntroPcOff =>
      'Dein Handy erinnert dich beim Ankommen oder Gehen. Damit auch dieser PC erinnert, schalte in den Einstellungen „Orte auf diesem PC prüfen“ ein.';

  @override
  String get locationPermissionPc =>
      'Windows lässt Tasks den Standort nicht lesen. Schalte in den Einstellungen die Ortungsdienste und „Desktop-Apps Zugriff auf deinen Standort erlauben“ ein.';

  @override
  String get locationOpenSettings => 'Einstellungen öffnen';

  @override
  String get placesWatchSection => 'Orts-Erinnerungen auf diesem PC';

  @override
  String get placesWatch => 'Orte auf diesem PC prüfen';

  @override
  String get placesWatchHint => 'Anhand der WLANs in der Nähe';

  @override
  String get placesWatchFooter =>
      'Tasks schaut alle 5 Minuten, wo dieser PC ist, bei geschlossener App alle 15, und erinnert dich, wenn du am Ort einer Aufgabe ankommst oder ihn verlässt. Was auf einem Gerät erinnert hat, bleibt auf den anderen still, sobald sie abgeglichen haben.';

  @override
  String get placesWatchDenied =>
      'Windows lässt Tasks den Standort nicht lesen.';

  @override
  String get locationPermissionNeeded =>
      'Tasks braucht deinen Standort „immer“, um Ankünfte zu bemerken, während es geschlossen ist.';

  @override
  String get locationAllow => 'Standort erlauben';

  @override
  String get locationArriving => 'Ankommen';

  @override
  String get locationLeaving => 'Verlassen';

  @override
  String get locationSearch => 'Ort';

  @override
  String get locationSearchHint => 'Adresse oder Ort';

  @override
  String get locationCurrent => 'Aktueller Standort';

  @override
  String get locationNothingFound => 'Nichts gefunden.';

  @override
  String locationChosen(String title) {
    return 'Gewählt: $title';
  }

  @override
  String get locationSave => 'Diesen Ort verwenden';

  @override
  String get placesSaved => 'Gespeicherte Orte';

  @override
  String get placesEmpty =>
      'Noch keine. Speichere Orte wie „Zuhause“ hier oder beim Wählen eines Orts für eine Erinnerung.';

  @override
  String get placeAdd => 'Ort hinzufügen';

  @override
  String get placeNew => 'Neuer Ort';

  @override
  String get placesFooter =>
      'Tippe auf einen Ort, um ihn umzubenennen. Mit Nextcloud werden gespeicherte Orte über den Ordner der App in deinen Dateien abgeglichen.';

  @override
  String get placeLogSave => 'Standort-Protokoll sichern';

  @override
  String get placeLogFooter =>
      'Hält fest, wann Android einen Ort meldet und was die App daraus macht, nur mit Abständen, ohne Koordinaten. Es bleibt auf diesem Handy, bis du es sicherst.';

  @override
  String get placeLogSaved => 'Standort-Protokoll gesichert';

  @override
  String get placeLogFailed => 'Das Protokoll ließ sich nicht lesen.';

  @override
  String get saveFailed => 'Die Datei ließ sich dort nicht speichern.';

  @override
  String attachmentAddFailed(String names) {
    return 'Nicht angehängt: $names';
  }

  @override
  String placeRename(String name) {
    return '$name umbenennen';
  }

  @override
  String placeRemove(String name) {
    return '$name entfernen';
  }

  @override
  String get placeName => 'Name';

  @override
  String get placeNameHint => 'z. B. Zuhause';

  @override
  String get placeSave => 'Speichern';

  @override
  String get placeSaveAs => 'Ort speichern';

  @override
  String get repeat => 'Wiederholen';

  @override
  String get repeatNever => 'Nie';

  @override
  String get repeatDaily => 'Täglich';

  @override
  String get repeatWeekdays => 'Wochentags';

  @override
  String get repeatWeekly => 'Wöchentlich';

  @override
  String get repeatBiweekly => 'Alle 2 Wochen';

  @override
  String get repeatMonthly => 'Monatlich';

  @override
  String get repeatYearly => 'Jährlich';

  @override
  String get repeatCustom => 'Benutzerdefiniert';

  @override
  String repeatEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Tage',
      one: 'Täglich',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Wochen',
      one: 'Wöchentlich',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Monate',
      one: 'Monatlich',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Jahre',
      one: 'Jährlich',
    );
    return '$_temp0';
  }

  @override
  String repeatedTask(String date) {
    return 'Wieder fällig: $date';
  }
}
