// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get smartToday => 'Today';

  @override
  String get smartScheduled => 'Scheduled';

  @override
  String get smartAll => 'All';

  @override
  String get smartFlagged => 'Flagged';

  @override
  String get myLists => 'My Lists';

  @override
  String get addList => 'Add List';

  @override
  String get newListName => 'New List';

  @override
  String get searchPlaceholder => 'Search';

  @override
  String get searchResults => 'Results';

  @override
  String noSearchResults(String query) {
    return 'No results for “$query”';
  }

  @override
  String get newTaskPlaceholder => 'New Task';

  @override
  String get completedSection => 'Completed';

  @override
  String completedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count completed tasks',
      one: '1 completed task',
    );
    return '$_temp0';
  }

  @override
  String get emptyTitle => 'No Tasks';

  @override
  String get emptyMessage => 'Everything is done. Enjoy the free time.';

  @override
  String get overdue => 'Overdue';

  @override
  String get today => 'Today';

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String get yesterday => 'Yesterday';

  @override
  String subtaskCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subtasks',
      one: '1 subtask',
    );
    return '$_temp0';
  }

  @override
  String attachmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attachments',
      one: '1 attachment',
    );
    return '$_temp0';
  }

  @override
  String markCompleted(String title) {
    return 'Mark “$title” as completed';
  }

  @override
  String markOpen(String title) {
    return 'Mark “$title” as open';
  }

  @override
  String get flagTask => 'Flag';

  @override
  String get unflagTask => 'Remove Flag';

  @override
  String get back => 'Back';

  @override
  String get designGallery => 'Design Gallery';

  @override
  String get taskDetails => 'Details';

  @override
  String get openDetails => 'Show Details';

  @override
  String get closeDetails => 'Close Details';

  @override
  String get titlePlaceholder => 'Title';

  @override
  String get notesPlaceholder => 'Notes';

  @override
  String get dueDate => 'Date';

  @override
  String get noDate => 'No Date';

  @override
  String get nextWeek => 'Next Week';

  @override
  String get list => 'List';

  @override
  String get subtasks => 'Subtasks';

  @override
  String get newSubtaskPlaceholder => 'New Subtask';

  @override
  String get deleteTask => 'Delete Task';

  @override
  String taskDeleted(String title) {
    return '“$title” deleted';
  }

  @override
  String taskCompleted(String title) {
    return '“$title” completed';
  }

  @override
  String get undo => 'Undo';

  @override
  String get moveTo => 'Move to';

  @override
  String get indent => 'Make Subtask';

  @override
  String get outdent => 'Move Out of Parent';

  @override
  String expandSubtasks(String title) {
    return 'Show Subtasks of “$title”';
  }

  @override
  String collapseSubtasks(String title) {
    return 'Hide Subtasks of “$title”';
  }

  @override
  String get previousMonth => 'Previous Month';

  @override
  String get nextMonth => 'Next Month';

  @override
  String get listInfo => 'List Info…';

  @override
  String get listName => 'Name';

  @override
  String get listColor => 'Color';

  @override
  String get listIcon => 'Icon';

  @override
  String get deleteList => 'Delete List';

  @override
  String listDeleted(String name) {
    return 'List “$name” deleted';
  }

  @override
  String get done => 'Done';

  @override
  String get markCompletedShort => 'Mark as Completed';

  @override
  String get markOpenShort => 'Mark as Open';

  @override
  String get swipeDetails => 'Details';

  @override
  String get swipeUnflag => 'Unflag';

  @override
  String get swipeDelete => 'Delete';

  @override
  String get dueToday => 'Due Today';

  @override
  String get removeDate => 'Remove Date';

  @override
  String get editTitle => 'Edit Title';

  @override
  String get newTask => 'New Task';

  @override
  String get quickAddSave => 'Save';

  @override
  String get quickAddNotes => 'Add notes';

  @override
  String get quickAddDate => 'Set date';

  @override
  String get quickAddTime => 'Time';

  @override
  String get removeTime => 'Remove time';

  @override
  String colorName(String color) {
    String _temp0 = intl.Intl.selectLogic(color, {
      'red': 'Red',
      'orange': 'Orange',
      'yellow': 'Yellow',
      'green': 'Green',
      'mint': 'Mint',
      'teal': 'Teal',
      'cyan': 'Cyan',
      'blue': 'Blue',
      'indigo': 'Indigo',
      'purple': 'Purple',
      'pink': 'Pink',
      'brown': 'Brown',
      'other': 'Graphite',
    });
    return '$_temp0';
  }

  @override
  String iconName(String icon) {
    String _temp0 = intl.Intl.selectLogic(icon, {
      'house': 'Home',
      'briefcase': 'Work',
      'cart': 'Shopping',
      'airplane': 'Travel',
      'lightbulb': 'Idea',
      'book': 'Book',
      'gift': 'Gift',
      'heart': 'Heart',
      'star': 'Star',
      'other': 'List',
    });
    return '$_temp0';
  }

  @override
  String movedToList(String name) {
    return 'Moved to “$name”';
  }

  @override
  String get keyCtrl => 'Ctrl';

  @override
  String get keyShift => 'Shift';

  @override
  String get keyDelete => 'Del';

  @override
  String get moveUp => 'Move Up';

  @override
  String get moveDown => 'Move Down';

  @override
  String get listInfoTitle => 'List Info';

  @override
  String get defaultListName => 'Personal';

  @override
  String get settings => 'Settings';

  @override
  String get settingsGeneral => 'General';

  @override
  String get settingsDisplay => 'Display';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsVersion => 'Version';

  @override
  String get accountSignInSection => 'Sign-in';

  @override
  String get appearance => 'Appearance';

  @override
  String get appearanceSystem => 'System';

  @override
  String get appearanceLight => 'Light';

  @override
  String get appearanceDark => 'Dark';

  @override
  String get density => 'Density';

  @override
  String get densityComfortable => 'Comfortable';

  @override
  String get densityCompact => 'Compact';

  @override
  String get separation => 'Separation';

  @override
  String get separationShadow => 'Shadows';

  @override
  String get separationHairline => 'Lines';

  @override
  String get corners => 'Corners';

  @override
  String get cornersRounded => 'Rounded';

  @override
  String get cornersSubtle => 'Subtle';

  @override
  String get liquidGlass => 'Liquid Glass';

  @override
  String get liquidGlassHint => 'Menus, panels and bars made of glass';

  @override
  String get mica => 'Mica';

  @override
  String get micaHint => 'Windows backdrop behind the sidebar';

  @override
  String get minimizeWindow => 'Minimize';

  @override
  String get maximizeWindow => 'Maximize';

  @override
  String get restoreWindow => 'Restore Down';

  @override
  String get closeWindow => 'Close';

  @override
  String get language => 'Language';

  @override
  String get languageName => 'English';

  @override
  String get languageSystem => 'System';

  @override
  String get cancel => 'Cancel';

  @override
  String get syncSection => 'Nextcloud';

  @override
  String get accountNotConnected => 'Not connected';

  @override
  String accountSummary(String user, String host) {
    return '$user on $host';
  }

  @override
  String get accountConnect => 'Connect…';

  @override
  String get accountEdit => 'Edit…';

  @override
  String get accountSignOut => 'Sign Out';

  @override
  String get accountTitle => 'Connect to Nextcloud';

  @override
  String get accountSignInBrowser => 'Sign In with Browser';

  @override
  String get accountBrowserHint =>
      'Your Nextcloud opens in the browser. Allow access there, and the app gets a password of its own, which you can revoke at any time.';

  @override
  String get accountWaiting => 'Sign in in the browser and allow access …';

  @override
  String get accountPasswordSection => 'Or with an App Password';

  @override
  String get accountErrorTimeout =>
      'Signing in in the browser was not finished.';

  @override
  String get accountErrorNoConnection =>
      'The server can\'t be reached right now.';

  @override
  String get accountErrorBrowser => 'The browser could not be opened.';

  @override
  String get accountPrivacy =>
      'Your sign-in stays on this device; the password is stored encrypted.';

  @override
  String get accountServer => 'Server address';

  @override
  String get accountServerPlaceholder => 'cloud.example.com';

  @override
  String get accountUser => 'User name';

  @override
  String get accountPassword => 'App password';

  @override
  String get accountPasswordKept => 'Saved';

  @override
  String get accountPasswordHint =>
      'Create one in Nextcloud under Personal settings → Security → Devices & sessions.';

  @override
  String get accountChecking => 'Checking the connection…';

  @override
  String get accountSave => 'Connect';

  @override
  String get accountSaveAnyway => 'Save Anyway';

  @override
  String get accountErrorAddress => 'Enter the address of your Nextcloud.';

  @override
  String get accountErrorFields => 'Enter your user name and an app password.';

  @override
  String get accountErrorUnauthorized =>
      'The user name or app password is wrong.';

  @override
  String get accountErrorNotNextcloud =>
      'No Nextcloud answers at this address.';

  @override
  String get accountErrorCertificate =>
      'The server\'s certificate is not trusted.';

  @override
  String get accountErrorUnreachable =>
      'The server can\'t be reached right now. You can save anyway.';

  @override
  String get accountInsecure =>
      'This address is not encrypted (http); the password would be sent in plain text.';

  @override
  String get accountConnected => 'Connected to Nextcloud';

  @override
  String get syncFooter =>
      'Besides lists and tasks, saved places, the appearance, the language, folded subtasks and the reminder and deadline settings follow you to your other devices, through a folder of the app’s own in your files.';

  @override
  String syncFooterFolder(String folder) {
    return 'Besides lists and tasks, saved places, the appearance, the language, folded subtasks and the reminder and deadline settings follow you to your other devices. They are kept with the attachments in “$folder” at the top of your files.';
  }

  @override
  String get appFolderTitle => 'The app’s folder in Nextcloud';

  @override
  String appFolderNotice(String folder) {
    return 'Attachments, saved places and settings are kept in the folder “$folder” at the top of your Nextcloud files. The app writes there all the time, so please leave it as it is: don’t rename, move or change anything in it. And better not share it, since every attachment is in it.';
  }

  @override
  String get appFolderNumbered =>
      'There was a folder “Tasks” already; the app leaves it alone.';

  @override
  String get appFolderPending => 'Not set up yet';

  @override
  String get appFolderPendingFooter =>
      'The next sync sets it up. Until then attachments, saved places and settings wait; lists and tasks sync already.';

  @override
  String get appFolderFailed => 'Could not be set up';

  @override
  String get appFolderFailedFooter =>
      'Until it is, attachments, saved places and settings wait; lists and tasks sync all the same. The app tries again with every sync.';

  @override
  String get appFolderNoFiles => 'No files in this account';

  @override
  String get appFolderNoFilesFooter =>
      'Nextcloud keeps no files for this account, for example because its Files app is off. So attachments, saved places and settings stay on each device.';

  @override
  String get appFolderOk => 'Got it';

  @override
  String get appFolderReadme =>
      'This folder belongs to the app “Tasks”.\n\nThe app keeps the attachments of your tasks here (one folder per task), and in “data” your saved places and settings, so that they are the same on all your devices. It writes here all the time.\n\nPlease don’t rename, move, delete or change anything in it, and better not share the folder: every attachment is in it. The hidden file “.tasks-app” tells each device that the folder is the app’s.\n\nFiles no task links to any more are deleted by the app 14 days later.';

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncStatusSyncing => 'Syncing…';

  @override
  String syncStatusSynced(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Synced at $timeString';
  }

  @override
  String syncStatusSyncedNoFolder(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Synced at $timeString, without the app’s folder';
  }

  @override
  String get syncStatusNever => 'Not synced yet';

  @override
  String get syncStatusOffline => 'Offline – changes go out later';

  @override
  String get syncErrorUnauthorized =>
      'Nextcloud refused the sign-in. Check the app password.';

  @override
  String get syncErrorCertificate =>
      'The server\'s certificate is not trusted.';

  @override
  String get syncErrorServer => 'Sync failed; it will be tried again.';

  @override
  String get dueTime => 'Time';

  @override
  String dueWithTime(String day, String time) {
    return '$day, $time';
  }

  @override
  String get dataSection => 'Data';

  @override
  String get backupExport => 'Export backup …';

  @override
  String get backupImport => 'Import backup …';

  @override
  String get backupHint =>
      'A file with all lists, tasks and places. Importing only adds what is missing; nothing is changed or deleted.';

  @override
  String get backupSaved => 'Backup saved';

  @override
  String importAdded(int lists, int tasks) {
    String _temp0 = intl.Intl.pluralLogic(
      lists,
      locale: localeName,
      other: '$lists lists and ',
      one: '1 list and ',
      zero: '',
    );
    String _temp1 = intl.Intl.pluralLogic(
      tasks,
      locale: localeName,
      other: '$tasks tasks',
      one: '1 task',
      zero: 'no tasks',
    );
    return '$_temp0$_temp1 added';
  }

  @override
  String get importNothingNew => 'Nothing new: everything is here already';

  @override
  String get backupNotReadable => 'This file is not a backup of Tasks.';

  @override
  String get backupTooNew =>
      'This backup is from a newer version of Tasks. Update the app first.';

  @override
  String get autoBackupTitle => 'Automatic backups';

  @override
  String get autoBackupOff => 'Off';

  @override
  String get autoBackupIntro =>
      'Saves all lists, tasks and places regularly to a folder on this device, so you can go back to an earlier state. Each device is set up on its own.';

  @override
  String get autoBackupSwitch => 'Back up automatically';

  @override
  String get autoBackupEvery => 'Frequency';

  @override
  String get autoBackupHourly => 'Hourly';

  @override
  String get autoBackupDaily => 'Daily';

  @override
  String get autoBackupWeekly => 'Weekly';

  @override
  String get autoBackupKeep => 'Keep for';

  @override
  String get autoBackupKeepWeek => '1 week';

  @override
  String get autoBackupKeepMonth => '1 month';

  @override
  String get autoBackupKeepQuarter => '3 months';

  @override
  String get autoBackupKeepYear => '1 year';

  @override
  String get autoBackupFolder => 'Folder';

  @override
  String get autoBackupFolderPick => 'Choose another folder …';

  @override
  String get autoBackupFooter =>
      'A new backup is only made when something changed since the last one. Older ones are deleted; the newest always stays.';

  @override
  String get autoBackupNow => 'Back up now';

  @override
  String get autoBackupUnreachable => 'The backup folder cannot be reached.';

  @override
  String autoBackupLast(String time) {
    return 'Last backup: $time';
  }

  @override
  String get autoBackupNone => 'No backups in this folder yet.';

  @override
  String get autoBackupAndroidFooter =>
      'Backups are kept in the “Download” folder. Apps with access to all files and a computer connected by USB can read them. After a reinstall, open older ones with “Restore from file …”.';

  @override
  String get startFailedTitle => 'Tasks could not start';

  @override
  String get startFailedMessage =>
      'Quit the app and start it again. If that does not help, pass on this message:';

  @override
  String get startFailedQuit => 'Quit';

  @override
  String get restore => 'Restore';

  @override
  String get restoreFooter =>
      'Before restoring, you see what changes. The current state is saved first, so that can be undone too.';

  @override
  String get restoreFromFile => 'Restore from file …';

  @override
  String get backupBeforeRestore => 'Saved before a restore';

  @override
  String restoreIntro(String time) {
    return 'State: $time. This is how your lists and tasks change, with Nextcloud also on your other devices:';
  }

  @override
  String get restoreNoChange =>
      'This backup matches the current state. There is nothing to restore.';

  @override
  String get restoreListsBack => 'Lists that come back';

  @override
  String get restoreListsGone => 'Lists that are deleted';

  @override
  String get restoreListsChanged => 'Lists that change';

  @override
  String get restoreTasksBack => 'Tasks that come back';

  @override
  String get restoreTasksGone => 'Tasks that are deleted';

  @override
  String get restoreTasksChanged => 'Tasks that change';

  @override
  String get restorePlacesBack => 'Places that come back';

  @override
  String get restorePlacesGone => 'Places that are deleted';

  @override
  String get restorePlacesChanged => 'Places that change';

  @override
  String restoreListTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'With $count tasks',
      one: 'With 1 task',
      zero: 'No tasks',
    );
    return '$_temp0';
  }

  @override
  String restoreReordered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks move back to their earlier positions.',
      one: '1 task moves back to its earlier position.',
    );
    return '$_temp0';
  }

  @override
  String restoreMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'and $count more',
      one: 'and 1 more',
    );
    return '$_temp0';
  }

  @override
  String restoreRenamed(String name) {
    return 'Now called “$name”';
  }

  @override
  String get restoreLooks => 'Colour or symbol';

  @override
  String get restoreAspectTitle => 'Title';

  @override
  String get restoreAspectNotes => 'Notes';

  @override
  String get restoreAspectDate => 'Date';

  @override
  String get restoreAspectPriority => 'Priority';

  @override
  String get restoreAspectReopened => 'open again';

  @override
  String get restoreAspectCompleted => 'done';

  @override
  String get restoreAspectList => 'List';

  @override
  String get restoreAspectParent => 'Nesting';

  @override
  String get restoreAspectAttachments => 'Attachments';

  @override
  String get restoreAspectLocation => 'Place';

  @override
  String get restoreAspectRepeat => 'Repeat';

  @override
  String get restoreAspectHidden => 'Hiding';

  @override
  String get restoreConfirm => 'Restore this state';

  @override
  String restoreDone(String time) {
    return 'State restored: $time';
  }

  @override
  String get restoreBackupFailed =>
      'The current state could not be saved, so nothing was changed.';

  @override
  String get importSection => 'Import';

  @override
  String get importSectionFooter =>
      'Google Tasks: once, by signing in to Google. Microsoft To Do: a text file with one or more lists, each with its name at the top and one line per task below. Only what is missing is added.';

  @override
  String get microsoftImportTitle => 'Import from Microsoft To Do …';

  @override
  String get microsoftNothingFound =>
      'This file holds no tasks from Microsoft To Do.';

  @override
  String get googleImport => 'Import from Google Tasks …';

  @override
  String get googleImportTitle => 'Import from Google Tasks';

  @override
  String get googleImportIntro =>
      'Reads your lists and tasks from Google once. Here it only adds; Google stays as it is.';

  @override
  String get googleSignInSection => 'With your Google account';

  @override
  String get googleClientId => 'Client ID';

  @override
  String get googleClientSecret => 'Client secret';

  @override
  String get googleClientHint =>
      'Needed once: an OAuth client of type “Desktop app” from the Google Cloud Console, with the Tasks API enabled. The README explains how.';

  @override
  String get googleSignIn => 'Sign in with Google …';

  @override
  String get googleTakeoutSection => 'Or from Google Takeout';

  @override
  String get googleTakeoutPick => 'Choose Tasks.json …';

  @override
  String get googleTakeoutHint =>
      'At takeout.google.com select only “Tasks”, unzip the download and choose Takeout/Tasks/Tasks.json. Takeout also keeps times of day, which the API leaves out.';

  @override
  String get googleWaiting => 'Sign in in the browser and allow access …';

  @override
  String get googleLoading => 'Loading lists and tasks …';

  @override
  String googleFound(int lists, int tasks, int completed) {
    String _temp0 = intl.Intl.pluralLogic(
      lists,
      locale: localeName,
      other: '$lists lists',
      one: '1 list',
    );
    String _temp1 = intl.Intl.pluralLogic(
      tasks,
      locale: localeName,
      other: '$tasks tasks',
      one: '1 task',
    );
    return 'Found $_temp0 with $_temp1, $completed of them completed.';
  }

  @override
  String googleNewLists(String names) {
    return 'New lists: $names';
  }

  @override
  String get googleExistingLists =>
      'Tasks of lists with the same name go into the existing list.';

  @override
  String googleHiddenSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missed repeats, which Google hides, are left out.',
      one: '1 missed repeat, which Google hides, is left out.',
    );
    return '$_temp0';
  }

  @override
  String googleStaleRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count of them came in with an earlier import and are removed.',
      one: '1 of them came in with an earlier import and is removed.',
    );
    return '$_temp0';
  }

  @override
  String googleRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missed repeats removed',
      one: '1 missed repeat removed',
    );
    return '$_temp0';
  }

  @override
  String get googleIncludeCompleted => 'Import completed tasks';

  @override
  String get googleImportNow => 'Import';

  @override
  String get googleDenied => 'Access was declined in Google.';

  @override
  String get googleTimeout => 'Signing in took too long. Try again.';

  @override
  String googleRefused(String detail) {
    return 'Google refused: $detail';
  }

  @override
  String get googleOffline => 'Google cannot be reached. Are you online?';

  @override
  String get googleNotTakeout =>
      'This file is not a Google Tasks export (Tasks.json).';

  @override
  String get googleDoneTitle => 'Done';

  @override
  String get googleDoneText => 'You can close this window and return to Tasks.';

  @override
  String get remindersSection => 'Reminders';

  @override
  String get remindersNotify => 'Notify when tasks are due';

  @override
  String get remindersNotifyHint => 'Also while Tasks is closed';

  @override
  String get remindersAllDay => 'Tasks without a time at';

  @override
  String get remindersBlocked =>
      'Notifications for Tasks are turned off in the system settings.';

  @override
  String get remindersAllow => 'Allow …';

  @override
  String get reminderComplete => 'Mark as done';

  @override
  String get deadlineToday => 'Due today';

  @override
  String deadlineTodayAt(String time) {
    return 'Due today at $time';
  }

  @override
  String get deadlineTomorrow => 'Due tomorrow';

  @override
  String deadlineTomorrowAt(String time) {
    return 'Due tomorrow at $time';
  }

  @override
  String deadlineInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Due in $count days',
      one: 'Due in 1 day',
    );
    return '$_temp0';
  }

  @override
  String get deadlinesSection => 'Deadlines';

  @override
  String get deadlinesDetect => 'Remind Before Deadlines';

  @override
  String get deadlinesDetectHint =>
      'Such as “by 24 December” or “due 15.01.” in a task';

  @override
  String get deadlinesLead => 'First Reminder';

  @override
  String get deadlinesEvery => 'Then';

  @override
  String get deadlinesFooter =>
      'Deadlines are found after words such as “by”, “until”, “due” or “deadline”. Reminders come at the time for tasks without a time, up to the deadline’s day.';

  @override
  String get deadlineLeadSameDay => 'On the day';

  @override
  String deadlineLeadDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days before',
      one: '1 day before',
    );
    return '$_temp0';
  }

  @override
  String deadlineLeadWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks before',
      one: '1 week before',
    );
    return '$_temp0';
  }

  @override
  String get deadlineEveryOnce => 'No more';

  @override
  String deadlineEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count days',
      one: 'Every day',
    );
    return '$_temp0';
  }

  @override
  String get deadlineEveryWeek => 'Every week';

  @override
  String get deadlineFound => 'Deadline';

  @override
  String deadlineRemindsFrom(String date, String often) {
    return 'Reminders from $date, $often';
  }

  @override
  String deadlineOftenDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'every $count days',
      one: 'every day',
    );
    return '$_temp0';
  }

  @override
  String get deadlineOftenWeek => 'every week';

  @override
  String deadlineRemindsOn(String date) {
    return 'Reminder on $date';
  }

  @override
  String get deadlineRemindersOff => 'Reminders for deadlines are off';

  @override
  String get attachments => 'Attachments';

  @override
  String get attachmentsDropHint =>
      'Drop files on a task to attach them. They are uploaded to your Nextcloud.';

  @override
  String get attachmentAdd => 'Add File';

  @override
  String get attachmentPending => 'Not uploaded yet';

  @override
  String get attachmentLoading => 'Loading…';

  @override
  String get attachmentUnavailable => 'Not available';

  @override
  String attachmentOpen(String name) {
    return 'Open $name';
  }

  @override
  String attachmentSave(String name) {
    return 'Save $name';
  }

  @override
  String attachmentRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get location => 'Location';

  @override
  String get locationAdd => 'Add Location';

  @override
  String get locationNone => 'None';

  @override
  String get locationRemove => 'Remove location';

  @override
  String locationArrivingAt(String title) {
    return 'Arriving: $title';
  }

  @override
  String locationLeavingFrom(String title) {
    return 'Leaving: $title';
  }

  @override
  String get locationAndroidOnly => 'Reminds on your Android phone';

  @override
  String get locationFromDue => 'From the date above on';

  @override
  String get locationTitle => 'Remind at a Place';

  @override
  String get locationIntro =>
      'Your phone reminds you when you arrive or leave, also while Tasks is closed. If it is locked, the reminder waits until you unlock it.';

  @override
  String get locationIntroPc =>
      'This PC checks every few minutes where it is and reminds you when you arrive or leave; so does your phone. Once one has reminded you, the others stay quiet.';

  @override
  String get locationIntroPcOff =>
      'Your phone reminds you when you arrive or leave. To have this PC remind you too, turn on “Check places on this PC” in the settings.';

  @override
  String get locationPermissionPc =>
      'Windows doesn’t let Tasks read the location. Turn on location services and “Let desktop apps access your location” in the settings.';

  @override
  String get locationOpenSettings => 'Open settings';

  @override
  String get placesWatchSection => 'Location reminders on this PC';

  @override
  String get placesWatch => 'Check places on this PC';

  @override
  String get placesWatchHint => 'By the Wi-Fi networks around it';

  @override
  String get placesWatchFooter =>
      'Tasks looks where this PC is every 5 minutes, and every 15 while it is closed, and reminds you when you arrive at or leave a task’s place. A reminder that went off on one device stays quiet on the others once they sync.';

  @override
  String get placesWatchDenied =>
      'Windows doesn’t let Tasks read the location.';

  @override
  String get locationPermissionNeeded =>
      'Tasks needs your location “all the time” to notice arrivals while it is closed.';

  @override
  String get locationAllow => 'Allow Location';

  @override
  String get locationArriving => 'Arriving';

  @override
  String get locationLeaving => 'Leaving';

  @override
  String get locationSearch => 'Place';

  @override
  String get locationSearchHint => 'Address or place';

  @override
  String get locationCurrent => 'Current Location';

  @override
  String get locationNothingFound => 'Nothing found.';

  @override
  String locationChosen(String title) {
    return 'Chosen: $title';
  }

  @override
  String get locationSave => 'Use This Place';

  @override
  String get placesSaved => 'Saved Places';

  @override
  String get placesEmpty =>
      'None yet. Save places such as “Home” here, or when you pick a place for a reminder.';

  @override
  String get placeAdd => 'Add Place';

  @override
  String get placeNew => 'New Place';

  @override
  String get placesFooter =>
      'Tap a place to rename it. With Nextcloud, saved places sync through the app’s folder in your files.';

  @override
  String get placeLogSave => 'Save location log';

  @override
  String get placeLogFooter =>
      'Records when Android reports a place and what the app makes of it, with distances only, no coordinates. It stays on this phone until you save it.';

  @override
  String get placeLogSaved => 'Location log saved';

  @override
  String get placeLogFailed => 'The log could not be read.';

  @override
  String get saveFailed => 'The file could not be saved there.';

  @override
  String attachmentAddFailed(String names) {
    return 'Could not attach: $names';
  }

  @override
  String placeRename(String name) {
    return 'Rename $name';
  }

  @override
  String placeRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get placeName => 'Name';

  @override
  String get placeNameHint => 'e.g. Home';

  @override
  String get placeSave => 'Save';

  @override
  String get placeSaveAs => 'Save Place';

  @override
  String get repeat => 'Repeat';

  @override
  String get repeatNever => 'Never';

  @override
  String get repeatDaily => 'Daily';

  @override
  String get repeatWeekdays => 'Weekdays';

  @override
  String get repeatWeekly => 'Weekly';

  @override
  String get repeatBiweekly => 'Every 2 Weeks';

  @override
  String get repeatMonthly => 'Monthly';

  @override
  String get repeatYearly => 'Yearly';

  @override
  String get repeatCustom => 'Custom';

  @override
  String repeatEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count days',
      one: 'Daily',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count weeks',
      one: 'Weekly',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count months',
      one: 'Monthly',
    );
    return '$_temp0';
  }

  @override
  String repeatEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count years',
      one: 'Yearly',
    );
    return '$_temp0';
  }

  @override
  String repeatedTask(String date) {
    return 'Next on $date';
  }
}
