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
  String get dueToday => 'Due Today';

  @override
  String get removeDate => 'Remove Date';

  @override
  String get editTitle => 'Edit Title';

  @override
  String get newTask => 'New Task';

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
}
