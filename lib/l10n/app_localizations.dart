import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @smartToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get smartToday;

  /// No description provided for @smartScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get smartScheduled;

  /// No description provided for @smartAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get smartAll;

  /// No description provided for @smartFlagged.
  ///
  /// In en, this message translates to:
  /// **'Flagged'**
  String get smartFlagged;

  /// No description provided for @myLists.
  ///
  /// In en, this message translates to:
  /// **'My Lists'**
  String get myLists;

  /// No description provided for @addList.
  ///
  /// In en, this message translates to:
  /// **'Add List'**
  String get addList;

  /// No description provided for @newListName.
  ///
  /// In en, this message translates to:
  /// **'New List'**
  String get newListName;

  /// No description provided for @searchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchPlaceholder;

  /// No description provided for @searchResults.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get searchResults;

  /// No description provided for @noSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No results for “{query}”'**
  String noSearchResults(String query);

  /// No description provided for @newTaskPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'New Task'**
  String get newTaskPlaceholder;

  /// Header of the foldable section with completed tasks at the end of a list.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completedSection;

  /// Spoken label of the completed section header.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 completed task} other{{count} completed tasks}}'**
  String completedCount(int count);

  /// No description provided for @emptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Tasks'**
  String get emptyTitle;

  /// No description provided for @emptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Everything is done. Enjoy the free time.'**
  String get emptyMessage;

  /// No description provided for @overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get overdue;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get tomorrow;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @subtaskCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 subtask} other{{count} subtasks}}'**
  String subtaskCount(int count);

  /// No description provided for @attachmentCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 attachment} other{{count} attachments}}'**
  String attachmentCount(int count);

  /// No description provided for @markCompleted.
  ///
  /// In en, this message translates to:
  /// **'Mark “{title}” as completed'**
  String markCompleted(String title);

  /// No description provided for @markOpen.
  ///
  /// In en, this message translates to:
  /// **'Mark “{title}” as open'**
  String markOpen(String title);

  /// No description provided for @flagTask.
  ///
  /// In en, this message translates to:
  /// **'Flag'**
  String get flagTask;

  /// No description provided for @unflagTask.
  ///
  /// In en, this message translates to:
  /// **'Remove Flag'**
  String get unflagTask;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @designGallery.
  ///
  /// In en, this message translates to:
  /// **'Design Gallery'**
  String get designGallery;

  /// No description provided for @taskDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get taskDetails;

  /// No description provided for @openDetails.
  ///
  /// In en, this message translates to:
  /// **'Show Details'**
  String get openDetails;

  /// No description provided for @closeDetails.
  ///
  /// In en, this message translates to:
  /// **'Close Details'**
  String get closeDetails;

  /// No description provided for @titlePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get titlePlaceholder;

  /// No description provided for @notesPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notesPlaceholder;

  /// No description provided for @dueDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get dueDate;

  /// No description provided for @noDate.
  ///
  /// In en, this message translates to:
  /// **'No Date'**
  String get noDate;

  /// No description provided for @nextWeek.
  ///
  /// In en, this message translates to:
  /// **'Next Week'**
  String get nextWeek;

  /// No description provided for @list.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get list;

  /// No description provided for @subtasks.
  ///
  /// In en, this message translates to:
  /// **'Subtasks'**
  String get subtasks;

  /// No description provided for @newSubtaskPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'New Subtask'**
  String get newSubtaskPlaceholder;

  /// No description provided for @deleteTask.
  ///
  /// In en, this message translates to:
  /// **'Delete Task'**
  String get deleteTask;

  /// No description provided for @taskDeleted.
  ///
  /// In en, this message translates to:
  /// **'“{title}” deleted'**
  String taskDeleted(String title);

  /// Toast after ticking a task off, with an undo button.
  ///
  /// In en, this message translates to:
  /// **'“{title}” completed'**
  String taskCompleted(String title);

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @moveTo.
  ///
  /// In en, this message translates to:
  /// **'Move to'**
  String get moveTo;

  /// No description provided for @indent.
  ///
  /// In en, this message translates to:
  /// **'Make Subtask'**
  String get indent;

  /// No description provided for @outdent.
  ///
  /// In en, this message translates to:
  /// **'Move Out of Parent'**
  String get outdent;

  /// No description provided for @expandSubtasks.
  ///
  /// In en, this message translates to:
  /// **'Show Subtasks of “{title}”'**
  String expandSubtasks(String title);

  /// No description provided for @collapseSubtasks.
  ///
  /// In en, this message translates to:
  /// **'Hide Subtasks of “{title}”'**
  String collapseSubtasks(String title);

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous Month'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next Month'**
  String get nextMonth;

  /// No description provided for @listInfo.
  ///
  /// In en, this message translates to:
  /// **'List Info…'**
  String get listInfo;

  /// No description provided for @listName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get listName;

  /// No description provided for @listColor.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get listColor;

  /// No description provided for @listIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get listIcon;

  /// No description provided for @deleteList.
  ///
  /// In en, this message translates to:
  /// **'Delete List'**
  String get deleteList;

  /// No description provided for @listDeleted.
  ///
  /// In en, this message translates to:
  /// **'List “{name}” deleted'**
  String listDeleted(String name);

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @markCompletedShort.
  ///
  /// In en, this message translates to:
  /// **'Mark as Completed'**
  String get markCompletedShort;

  /// No description provided for @markOpenShort.
  ///
  /// In en, this message translates to:
  /// **'Mark as Open'**
  String get markOpenShort;

  /// No description provided for @swipeDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get swipeDetails;

  /// No description provided for @swipeUnflag.
  ///
  /// In en, this message translates to:
  /// **'Unflag'**
  String get swipeUnflag;

  /// No description provided for @swipeDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get swipeDelete;

  /// No description provided for @dueToday.
  ///
  /// In en, this message translates to:
  /// **'Due Today'**
  String get dueToday;

  /// No description provided for @removeDate.
  ///
  /// In en, this message translates to:
  /// **'Remove Date'**
  String get removeDate;

  /// No description provided for @editTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Title'**
  String get editTitle;

  /// No description provided for @newTask.
  ///
  /// In en, this message translates to:
  /// **'New Task'**
  String get newTask;

  /// No description provided for @quickAddSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get quickAddSave;

  /// No description provided for @quickAddNotes.
  ///
  /// In en, this message translates to:
  /// **'Add notes'**
  String get quickAddNotes;

  /// No description provided for @quickAddDate.
  ///
  /// In en, this message translates to:
  /// **'Set date'**
  String get quickAddDate;

  /// No description provided for @quickAddTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get quickAddTime;

  /// No description provided for @removeTime.
  ///
  /// In en, this message translates to:
  /// **'Remove time'**
  String get removeTime;

  /// No description provided for @colorName.
  ///
  /// In en, this message translates to:
  /// **'{color, select, red{Red} orange{Orange} yellow{Yellow} green{Green} mint{Mint} teal{Teal} cyan{Cyan} blue{Blue} indigo{Indigo} purple{Purple} pink{Pink} brown{Brown} other{Graphite}}'**
  String colorName(String color);

  /// No description provided for @iconName.
  ///
  /// In en, this message translates to:
  /// **'{icon, select, house{Home} briefcase{Work} cart{Shopping} airplane{Travel} lightbulb{Idea} book{Book} gift{Gift} heart{Heart} star{Star} other{List}}'**
  String iconName(String icon);

  /// No description provided for @movedToList.
  ///
  /// In en, this message translates to:
  /// **'Moved to “{name}”'**
  String movedToList(String name);

  /// No description provided for @keyCtrl.
  ///
  /// In en, this message translates to:
  /// **'Ctrl'**
  String get keyCtrl;

  /// No description provided for @keyShift.
  ///
  /// In en, this message translates to:
  /// **'Shift'**
  String get keyShift;

  /// No description provided for @keyDelete.
  ///
  /// In en, this message translates to:
  /// **'Del'**
  String get keyDelete;

  /// No description provided for @moveUp.
  ///
  /// In en, this message translates to:
  /// **'Move Up'**
  String get moveUp;

  /// No description provided for @moveDown.
  ///
  /// In en, this message translates to:
  /// **'Move Down'**
  String get moveDown;

  /// No description provided for @listInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'List Info'**
  String get listInfoTitle;

  /// No description provided for @defaultListName.
  ///
  /// In en, this message translates to:
  /// **'Personal'**
  String get defaultListName;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @settingsGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneral;

  /// No description provided for @settingsDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get settingsDisplay;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsVersion;

  /// No description provided for @accountSignInSection.
  ///
  /// In en, this message translates to:
  /// **'Sign-in'**
  String get accountSignInSection;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @appearanceSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get appearanceSystem;

  /// No description provided for @appearanceLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get appearanceLight;

  /// No description provided for @appearanceDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get appearanceDark;

  /// No description provided for @density.
  ///
  /// In en, this message translates to:
  /// **'Density'**
  String get density;

  /// No description provided for @densityComfortable.
  ///
  /// In en, this message translates to:
  /// **'Comfortable'**
  String get densityComfortable;

  /// No description provided for @densityCompact.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get densityCompact;

  /// No description provided for @separation.
  ///
  /// In en, this message translates to:
  /// **'Separation'**
  String get separation;

  /// No description provided for @separationShadow.
  ///
  /// In en, this message translates to:
  /// **'Shadows'**
  String get separationShadow;

  /// No description provided for @separationHairline.
  ///
  /// In en, this message translates to:
  /// **'Lines'**
  String get separationHairline;

  /// No description provided for @corners.
  ///
  /// In en, this message translates to:
  /// **'Corners'**
  String get corners;

  /// No description provided for @cornersRounded.
  ///
  /// In en, this message translates to:
  /// **'Rounded'**
  String get cornersRounded;

  /// No description provided for @cornersSubtle.
  ///
  /// In en, this message translates to:
  /// **'Subtle'**
  String get cornersSubtle;

  /// No description provided for @liquidGlass.
  ///
  /// In en, this message translates to:
  /// **'Liquid Glass'**
  String get liquidGlass;

  /// No description provided for @liquidGlassHint.
  ///
  /// In en, this message translates to:
  /// **'Menus, panels and bars made of glass'**
  String get liquidGlassHint;

  /// No description provided for @mica.
  ///
  /// In en, this message translates to:
  /// **'Mica'**
  String get mica;

  /// No description provided for @micaHint.
  ///
  /// In en, this message translates to:
  /// **'Windows backdrop behind the sidebar'**
  String get micaHint;

  /// No description provided for @minimizeWindow.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get minimizeWindow;

  /// No description provided for @maximizeWindow.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get maximizeWindow;

  /// No description provided for @restoreWindow.
  ///
  /// In en, this message translates to:
  /// **'Restore Down'**
  String get restoreWindow;

  /// No description provided for @closeWindow.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeWindow;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// The name of this language, written in it. The language setting lists every translation by this name.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageName;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @syncSection.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud'**
  String get syncSection;

  /// No description provided for @accountNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get accountNotConnected;

  /// No description provided for @accountSummary.
  ///
  /// In en, this message translates to:
  /// **'{user} on {host}'**
  String accountSummary(String user, String host);

  /// No description provided for @accountConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect…'**
  String get accountConnect;

  /// No description provided for @accountEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit…'**
  String get accountEdit;

  /// No description provided for @accountSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get accountSignOut;

  /// No description provided for @accountTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to Nextcloud'**
  String get accountTitle;

  /// No description provided for @accountSignInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Sign In with Browser'**
  String get accountSignInBrowser;

  /// No description provided for @accountBrowserHint.
  ///
  /// In en, this message translates to:
  /// **'Your Nextcloud opens in the browser. Allow access there, and the app gets a password of its own, which you can revoke at any time.'**
  String get accountBrowserHint;

  /// No description provided for @accountWaiting.
  ///
  /// In en, this message translates to:
  /// **'Sign in in the browser and allow access …'**
  String get accountWaiting;

  /// No description provided for @accountPasswordSection.
  ///
  /// In en, this message translates to:
  /// **'Or with an App Password'**
  String get accountPasswordSection;

  /// No description provided for @accountErrorTimeout.
  ///
  /// In en, this message translates to:
  /// **'Signing in in the browser was not finished.'**
  String get accountErrorTimeout;

  /// No description provided for @accountErrorNoConnection.
  ///
  /// In en, this message translates to:
  /// **'The server can\'t be reached right now.'**
  String get accountErrorNoConnection;

  /// No description provided for @accountErrorBrowser.
  ///
  /// In en, this message translates to:
  /// **'The browser could not be opened.'**
  String get accountErrorBrowser;

  /// No description provided for @accountPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Your sign-in stays on this device; the password is stored encrypted.'**
  String get accountPrivacy;

  /// No description provided for @accountServer.
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get accountServer;

  /// No description provided for @accountServerPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'cloud.example.com'**
  String get accountServerPlaceholder;

  /// No description provided for @accountUser.
  ///
  /// In en, this message translates to:
  /// **'User name'**
  String get accountUser;

  /// No description provided for @accountPassword.
  ///
  /// In en, this message translates to:
  /// **'App password'**
  String get accountPassword;

  /// Placeholder of the empty password field when a password is already stored; leaving it empty keeps that one.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get accountPasswordKept;

  /// No description provided for @accountPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Create one in Nextcloud under Personal settings → Security → Devices & sessions.'**
  String get accountPasswordHint;

  /// No description provided for @accountChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the connection…'**
  String get accountChecking;

  /// No description provided for @accountSave.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get accountSave;

  /// No description provided for @accountSaveAnyway.
  ///
  /// In en, this message translates to:
  /// **'Save Anyway'**
  String get accountSaveAnyway;

  /// No description provided for @accountErrorAddress.
  ///
  /// In en, this message translates to:
  /// **'Enter the address of your Nextcloud.'**
  String get accountErrorAddress;

  /// No description provided for @accountErrorFields.
  ///
  /// In en, this message translates to:
  /// **'Enter your user name and an app password.'**
  String get accountErrorFields;

  /// No description provided for @accountErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'The user name or app password is wrong.'**
  String get accountErrorUnauthorized;

  /// No description provided for @accountErrorNotNextcloud.
  ///
  /// In en, this message translates to:
  /// **'No Nextcloud answers at this address.'**
  String get accountErrorNotNextcloud;

  /// No description provided for @accountErrorCertificate.
  ///
  /// In en, this message translates to:
  /// **'The server\'s certificate is not trusted.'**
  String get accountErrorCertificate;

  /// No description provided for @accountErrorUnreachable.
  ///
  /// In en, this message translates to:
  /// **'The server can\'t be reached right now. You can save anyway.'**
  String get accountErrorUnreachable;

  /// No description provided for @accountInsecure.
  ///
  /// In en, this message translates to:
  /// **'This address is not encrypted (http); the password would be sent in plain text.'**
  String get accountInsecure;

  /// No description provided for @accountConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected to Nextcloud'**
  String get accountConnected;

  /// No description provided for @syncFooter.
  ///
  /// In en, this message translates to:
  /// **'Besides lists and tasks, saved places, the appearance, the language, folded subtasks and the reminder and deadline settings follow you to your other devices, through a folder of the app’s own in your files.'**
  String get syncFooter;

  /// No description provided for @syncFooterFolder.
  ///
  /// In en, this message translates to:
  /// **'Besides lists and tasks, saved places, the appearance, the language, folded subtasks and the reminder and deadline settings follow you to your other devices. They are kept with the attachments in “{folder}” at the top of your files.'**
  String syncFooterFolder(String folder);

  /// No description provided for @appFolderTitle.
  ///
  /// In en, this message translates to:
  /// **'The app’s folder in Nextcloud'**
  String get appFolderTitle;

  /// No description provided for @appFolderNotice.
  ///
  /// In en, this message translates to:
  /// **'Attachments, saved places and settings are kept in the folder “{folder}” at the top of your Nextcloud files. The app writes there all the time, so please leave it as it is: don’t rename, move or change anything in it. And better not share it, since every attachment is in it.'**
  String appFolderNotice(String folder);

  /// No description provided for @appFolderNumbered.
  ///
  /// In en, this message translates to:
  /// **'There was a folder “Tasks” already; the app leaves it alone.'**
  String get appFolderNumbered;

  /// No description provided for @appFolderPending.
  ///
  /// In en, this message translates to:
  /// **'Not set up yet'**
  String get appFolderPending;

  /// No description provided for @appFolderPendingFooter.
  ///
  /// In en, this message translates to:
  /// **'The next sync sets it up. Until then attachments, saved places and settings wait; lists and tasks sync already.'**
  String get appFolderPendingFooter;

  /// No description provided for @appFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not be set up'**
  String get appFolderFailed;

  /// No description provided for @appFolderFailedFooter.
  ///
  /// In en, this message translates to:
  /// **'Until it is, attachments, saved places and settings wait; lists and tasks sync all the same. The app tries again with every sync.'**
  String get appFolderFailedFooter;

  /// No description provided for @appFolderNoFiles.
  ///
  /// In en, this message translates to:
  /// **'No files in this account'**
  String get appFolderNoFiles;

  /// No description provided for @appFolderNoFilesFooter.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud keeps no files for this account, for example because its Files app is off. So attachments, saved places and settings stay on each device.'**
  String get appFolderNoFilesFooter;

  /// No description provided for @appFolderOk.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get appFolderOk;

  /// Text of README.txt in the app's Nextcloud folder; every language's text goes into the file.
  ///
  /// In en, this message translates to:
  /// **'This folder belongs to the app “Tasks”.\n\nThe app keeps the attachments of your tasks here (one folder per task), and in “data” your saved places and settings, so that they are the same on all your devices. It writes here all the time.\n\nPlease don’t rename, move, delete or change anything in it, and better not share the folder: every attachment is in it. The hidden file “.tasks-app” tells each device that the folder is the app’s.\n\nFiles no task links to any more are deleted by the app 14 days later.'**
  String get appFolderReadme;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @syncStatusSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncStatusSyncing;

  /// No description provided for @syncStatusSynced.
  ///
  /// In en, this message translates to:
  /// **'Synced at {time}'**
  String syncStatusSynced(DateTime time);

  /// No description provided for @syncStatusSyncedNoFolder.
  ///
  /// In en, this message translates to:
  /// **'Synced at {time}, without the app’s folder'**
  String syncStatusSyncedNoFolder(DateTime time);

  /// No description provided for @syncStatusNever.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get syncStatusNever;

  /// No description provided for @syncStatusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline – changes go out later'**
  String get syncStatusOffline;

  /// No description provided for @syncErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud refused the sign-in. Check the app password.'**
  String get syncErrorUnauthorized;

  /// No description provided for @syncErrorCertificate.
  ///
  /// In en, this message translates to:
  /// **'The server\'s certificate is not trusted.'**
  String get syncErrorCertificate;

  /// No description provided for @syncErrorServer.
  ///
  /// In en, this message translates to:
  /// **'Sync failed; it will be tried again.'**
  String get syncErrorServer;

  /// Label of the switch and field that give a due date a time of day; the app reminds at that time.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get dueTime;

  /// Due label with a time, e.g. 'Today, 09:00'.
  ///
  /// In en, this message translates to:
  /// **'{day}, {time}'**
  String dueWithTime(String day, String time);

  /// Settings section for backups and imports.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get dataSection;

  /// No description provided for @backupExport.
  ///
  /// In en, this message translates to:
  /// **'Export backup …'**
  String get backupExport;

  /// No description provided for @backupImport.
  ///
  /// In en, this message translates to:
  /// **'Import backup …'**
  String get backupImport;

  /// No description provided for @backupHint.
  ///
  /// In en, this message translates to:
  /// **'A file with all lists, tasks and places. Importing only adds what is missing; nothing is changed or deleted.'**
  String get backupHint;

  /// No description provided for @backupSaved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved'**
  String get backupSaved;

  /// Toast after an import. The list part is empty when no list was added.
  ///
  /// In en, this message translates to:
  /// **'{lists, plural, =0{} =1{1 list and } other{{lists} lists and }}{tasks, plural, =0{no tasks} =1{1 task} other{{tasks} tasks}} added'**
  String importAdded(int lists, int tasks);

  /// No description provided for @importNothingNew.
  ///
  /// In en, this message translates to:
  /// **'Nothing new: everything is here already'**
  String get importNothingNew;

  /// No description provided for @backupNotReadable.
  ///
  /// In en, this message translates to:
  /// **'This file is not a backup of Tasks.'**
  String get backupNotReadable;

  /// No description provided for @backupTooNew.
  ///
  /// In en, this message translates to:
  /// **'This backup is from a newer version of Tasks. Update the app first.'**
  String get backupTooNew;

  /// No description provided for @autoBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Automatic backups'**
  String get autoBackupTitle;

  /// Value of the automatic backups row while they are off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get autoBackupOff;

  /// No description provided for @autoBackupIntro.
  ///
  /// In en, this message translates to:
  /// **'Saves all lists, tasks and places regularly to a folder on this device, so you can go back to an earlier state. Each device is set up on its own.'**
  String get autoBackupIntro;

  /// No description provided for @autoBackupSwitch.
  ///
  /// In en, this message translates to:
  /// **'Back up automatically'**
  String get autoBackupSwitch;

  /// No description provided for @autoBackupEvery.
  ///
  /// In en, this message translates to:
  /// **'Frequency'**
  String get autoBackupEvery;

  /// No description provided for @autoBackupHourly.
  ///
  /// In en, this message translates to:
  /// **'Hourly'**
  String get autoBackupHourly;

  /// No description provided for @autoBackupDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get autoBackupDaily;

  /// No description provided for @autoBackupWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get autoBackupWeekly;

  /// No description provided for @autoBackupKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep for'**
  String get autoBackupKeep;

  /// No description provided for @autoBackupKeepWeek.
  ///
  /// In en, this message translates to:
  /// **'1 week'**
  String get autoBackupKeepWeek;

  /// No description provided for @autoBackupKeepMonth.
  ///
  /// In en, this message translates to:
  /// **'1 month'**
  String get autoBackupKeepMonth;

  /// No description provided for @autoBackupKeepQuarter.
  ///
  /// In en, this message translates to:
  /// **'3 months'**
  String get autoBackupKeepQuarter;

  /// No description provided for @autoBackupKeepYear.
  ///
  /// In en, this message translates to:
  /// **'1 year'**
  String get autoBackupKeepYear;

  /// No description provided for @autoBackupFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get autoBackupFolder;

  /// No description provided for @autoBackupFolderPick.
  ///
  /// In en, this message translates to:
  /// **'Choose another folder …'**
  String get autoBackupFolderPick;

  /// No description provided for @autoBackupFooter.
  ///
  /// In en, this message translates to:
  /// **'A new backup is only made when something changed since the last one. Older ones are deleted; the newest always stays.'**
  String get autoBackupFooter;

  /// No description provided for @autoBackupNow.
  ///
  /// In en, this message translates to:
  /// **'Back up now'**
  String get autoBackupNow;

  /// No description provided for @autoBackupUnreachable.
  ///
  /// In en, this message translates to:
  /// **'The backup folder cannot be reached.'**
  String get autoBackupUnreachable;

  /// E.g. "Last backup: Today, 14:30".
  ///
  /// In en, this message translates to:
  /// **'Last backup: {time}'**
  String autoBackupLast(String time);

  /// No description provided for @autoBackupNone.
  ///
  /// In en, this message translates to:
  /// **'No backups in this folder yet.'**
  String get autoBackupNone;

  /// No description provided for @autoBackupAndroidFooter.
  ///
  /// In en, this message translates to:
  /// **'Backups are kept in the “Download” folder. Apps with access to all files and a computer connected by USB can read them. After a reinstall, open older ones with “Restore from file …”.'**
  String get autoBackupAndroidFooter;

  /// No description provided for @startFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Tasks could not start'**
  String get startFailedTitle;

  /// No description provided for @startFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Quit the app and start it again. If that does not help, pass on this message:'**
  String get startFailedMessage;

  /// No description provided for @startFailedQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get startFailedQuit;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @restoreFooter.
  ///
  /// In en, this message translates to:
  /// **'Before restoring, you see what changes. The current state is saved first, so that can be undone too.'**
  String get restoreFooter;

  /// No description provided for @restoreFromFile.
  ///
  /// In en, this message translates to:
  /// **'Restore from file …'**
  String get restoreFromFile;

  /// No description provided for @backupBeforeRestore.
  ///
  /// In en, this message translates to:
  /// **'Saved before a restore'**
  String get backupBeforeRestore;

  /// No description provided for @restoreIntro.
  ///
  /// In en, this message translates to:
  /// **'State: {time}. This is how your lists and tasks change, with Nextcloud also on your other devices:'**
  String restoreIntro(String time);

  /// No description provided for @restoreNoChange.
  ///
  /// In en, this message translates to:
  /// **'This backup matches the current state. There is nothing to restore.'**
  String get restoreNoChange;

  /// No description provided for @restoreListsBack.
  ///
  /// In en, this message translates to:
  /// **'Lists that come back'**
  String get restoreListsBack;

  /// No description provided for @restoreListsGone.
  ///
  /// In en, this message translates to:
  /// **'Lists that are deleted'**
  String get restoreListsGone;

  /// No description provided for @restoreListsChanged.
  ///
  /// In en, this message translates to:
  /// **'Lists that change'**
  String get restoreListsChanged;

  /// No description provided for @restoreTasksBack.
  ///
  /// In en, this message translates to:
  /// **'Tasks that come back'**
  String get restoreTasksBack;

  /// No description provided for @restoreTasksGone.
  ///
  /// In en, this message translates to:
  /// **'Tasks that are deleted'**
  String get restoreTasksGone;

  /// No description provided for @restoreTasksChanged.
  ///
  /// In en, this message translates to:
  /// **'Tasks that change'**
  String get restoreTasksChanged;

  /// No description provided for @restorePlacesBack.
  ///
  /// In en, this message translates to:
  /// **'Places that come back'**
  String get restorePlacesBack;

  /// No description provided for @restorePlacesGone.
  ///
  /// In en, this message translates to:
  /// **'Places that are deleted'**
  String get restorePlacesGone;

  /// No description provided for @restorePlacesChanged.
  ///
  /// In en, this message translates to:
  /// **'Places that change'**
  String get restorePlacesChanged;

  /// No description provided for @restoreListTasks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No tasks} =1{With 1 task} other{With {count} tasks}}'**
  String restoreListTasks(int count);

  /// No description provided for @restoreReordered.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 task moves back to its earlier position.} other{{count} tasks move back to their earlier positions.}}'**
  String restoreReordered(int count);

  /// No description provided for @restoreMore.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{and 1 more} other{and {count} more}}'**
  String restoreMore(int count);

  /// No description provided for @restoreRenamed.
  ///
  /// In en, this message translates to:
  /// **'Now called “{name}”'**
  String restoreRenamed(String name);

  /// No description provided for @restoreLooks.
  ///
  /// In en, this message translates to:
  /// **'Colour or symbol'**
  String get restoreLooks;

  /// No description provided for @restoreAspectTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get restoreAspectTitle;

  /// No description provided for @restoreAspectNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get restoreAspectNotes;

  /// No description provided for @restoreAspectDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get restoreAspectDate;

  /// No description provided for @restoreAspectPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get restoreAspectPriority;

  /// No description provided for @restoreAspectReopened.
  ///
  /// In en, this message translates to:
  /// **'open again'**
  String get restoreAspectReopened;

  /// No description provided for @restoreAspectCompleted.
  ///
  /// In en, this message translates to:
  /// **'done'**
  String get restoreAspectCompleted;

  /// No description provided for @restoreAspectList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get restoreAspectList;

  /// No description provided for @restoreAspectParent.
  ///
  /// In en, this message translates to:
  /// **'Nesting'**
  String get restoreAspectParent;

  /// No description provided for @restoreAspectAttachments.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get restoreAspectAttachments;

  /// No description provided for @restoreAspectLocation.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get restoreAspectLocation;

  /// No description provided for @restoreAspectRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get restoreAspectRepeat;

  /// No description provided for @restoreAspectHidden.
  ///
  /// In en, this message translates to:
  /// **'Hiding'**
  String get restoreAspectHidden;

  /// No description provided for @restoreConfirm.
  ///
  /// In en, this message translates to:
  /// **'Restore this state'**
  String get restoreConfirm;

  /// No description provided for @restoreDone.
  ///
  /// In en, this message translates to:
  /// **'State restored: {time}'**
  String restoreDone(String time);

  /// No description provided for @restoreBackupFailed.
  ///
  /// In en, this message translates to:
  /// **'The current state could not be saved, so nothing was changed.'**
  String get restoreBackupFailed;

  /// No description provided for @importSection.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get importSection;

  /// No description provided for @importSectionFooter.
  ///
  /// In en, this message translates to:
  /// **'Google Tasks: once, by signing in to Google. Microsoft To Do: a text file with one or more lists, each with its name at the top and one line per task below. Only what is missing is added.'**
  String get importSectionFooter;

  /// No description provided for @microsoftImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import from Microsoft To Do …'**
  String get microsoftImportTitle;

  /// No description provided for @microsoftNothingFound.
  ///
  /// In en, this message translates to:
  /// **'This file holds no tasks from Microsoft To Do.'**
  String get microsoftNothingFound;

  /// No description provided for @googleImport.
  ///
  /// In en, this message translates to:
  /// **'Import from Google Tasks …'**
  String get googleImport;

  /// No description provided for @googleImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import from Google Tasks'**
  String get googleImportTitle;

  /// No description provided for @googleImportIntro.
  ///
  /// In en, this message translates to:
  /// **'Reads your lists and tasks from Google once. Here it only adds; Google stays as it is.'**
  String get googleImportIntro;

  /// No description provided for @googleSignInSection.
  ///
  /// In en, this message translates to:
  /// **'With your Google account'**
  String get googleSignInSection;

  /// No description provided for @googleClientId.
  ///
  /// In en, this message translates to:
  /// **'Client ID'**
  String get googleClientId;

  /// No description provided for @googleClientSecret.
  ///
  /// In en, this message translates to:
  /// **'Client secret'**
  String get googleClientSecret;

  /// No description provided for @googleClientHint.
  ///
  /// In en, this message translates to:
  /// **'Needed once: an OAuth client of type “Desktop app” from the Google Cloud Console, with the Tasks API enabled. The README explains how.'**
  String get googleClientHint;

  /// No description provided for @googleSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Google …'**
  String get googleSignIn;

  /// No description provided for @googleTakeoutSection.
  ///
  /// In en, this message translates to:
  /// **'Or from Google Takeout'**
  String get googleTakeoutSection;

  /// No description provided for @googleTakeoutPick.
  ///
  /// In en, this message translates to:
  /// **'Choose Tasks.json …'**
  String get googleTakeoutPick;

  /// No description provided for @googleTakeoutHint.
  ///
  /// In en, this message translates to:
  /// **'At takeout.google.com select only “Tasks”, unzip the download and choose Takeout/Tasks/Tasks.json. Takeout also keeps times of day, which the API leaves out.'**
  String get googleTakeoutHint;

  /// No description provided for @googleWaiting.
  ///
  /// In en, this message translates to:
  /// **'Sign in in the browser and allow access …'**
  String get googleWaiting;

  /// No description provided for @googleLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading lists and tasks …'**
  String get googleLoading;

  /// No description provided for @googleFound.
  ///
  /// In en, this message translates to:
  /// **'Found {lists, plural, =1{1 list} other{{lists} lists}} with {tasks, plural, =1{1 task} other{{tasks} tasks}}, {completed} of them completed.'**
  String googleFound(int lists, int tasks, int completed);

  /// No description provided for @googleNewLists.
  ///
  /// In en, this message translates to:
  /// **'New lists: {names}'**
  String googleNewLists(String names);

  /// No description provided for @googleExistingLists.
  ///
  /// In en, this message translates to:
  /// **'Tasks of lists with the same name go into the existing list.'**
  String get googleExistingLists;

  /// Past occurrences of repeating Google tasks that were never done; Google no longer shows them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 missed repeat, which Google hides, is left out.} other{{count} missed repeats, which Google hides, are left out.}}'**
  String googleHiddenSkipped(int count);

  /// No description provided for @googleStaleRemoved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 of them came in with an earlier import and is removed.} other{{count} of them came in with an earlier import and are removed.}}'**
  String googleStaleRemoved(int count);

  /// No description provided for @googleRemoved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 missed repeat removed} other{{count} missed repeats removed}}'**
  String googleRemoved(int count);

  /// No description provided for @googleIncludeCompleted.
  ///
  /// In en, this message translates to:
  /// **'Import completed tasks'**
  String get googleIncludeCompleted;

  /// No description provided for @googleImportNow.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get googleImportNow;

  /// No description provided for @googleDenied.
  ///
  /// In en, this message translates to:
  /// **'Access was declined in Google.'**
  String get googleDenied;

  /// No description provided for @googleTimeout.
  ///
  /// In en, this message translates to:
  /// **'Signing in took too long. Try again.'**
  String get googleTimeout;

  /// No description provided for @googleRefused.
  ///
  /// In en, this message translates to:
  /// **'Google refused: {detail}'**
  String googleRefused(String detail);

  /// No description provided for @googleOffline.
  ///
  /// In en, this message translates to:
  /// **'Google cannot be reached. Are you online?'**
  String get googleOffline;

  /// No description provided for @googleNotTakeout.
  ///
  /// In en, this message translates to:
  /// **'This file is not a Google Tasks export (Tasks.json).'**
  String get googleNotTakeout;

  /// No description provided for @googleDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get googleDoneTitle;

  /// No description provided for @googleDoneText.
  ///
  /// In en, this message translates to:
  /// **'You can close this window and return to Tasks.'**
  String get googleDoneText;

  /// No description provided for @remindersSection.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get remindersSection;

  /// No description provided for @remindersNotify.
  ///
  /// In en, this message translates to:
  /// **'Notify when tasks are due'**
  String get remindersNotify;

  /// No description provided for @remindersNotifyHint.
  ///
  /// In en, this message translates to:
  /// **'Also while Tasks is closed'**
  String get remindersNotifyHint;

  /// No description provided for @remindersAllDay.
  ///
  /// In en, this message translates to:
  /// **'Tasks without a time at'**
  String get remindersAllDay;

  /// No description provided for @remindersBlocked.
  ///
  /// In en, this message translates to:
  /// **'Notifications for Tasks are turned off in the system settings.'**
  String get remindersBlocked;

  /// No description provided for @remindersAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow …'**
  String get remindersAllow;

  /// The button on a reminder notification that ticks its task off.
  ///
  /// In en, this message translates to:
  /// **'Mark as done'**
  String get reminderComplete;

  /// No description provided for @deadlineToday.
  ///
  /// In en, this message translates to:
  /// **'Due today'**
  String get deadlineToday;

  /// No description provided for @deadlineTodayAt.
  ///
  /// In en, this message translates to:
  /// **'Due today at {time}'**
  String deadlineTodayAt(String time);

  /// No description provided for @deadlineTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Due tomorrow'**
  String get deadlineTomorrow;

  /// No description provided for @deadlineTomorrowAt.
  ///
  /// In en, this message translates to:
  /// **'Due tomorrow at {time}'**
  String deadlineTomorrowAt(String time);

  /// Starts a reminder ahead of a deadline found in a task's text.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Due in 1 day} other{Due in {count} days}}'**
  String deadlineInDays(int count);

  /// No description provided for @deadlinesSection.
  ///
  /// In en, this message translates to:
  /// **'Deadlines'**
  String get deadlinesSection;

  /// No description provided for @deadlinesDetect.
  ///
  /// In en, this message translates to:
  /// **'Remind Before Deadlines'**
  String get deadlinesDetect;

  /// No description provided for @deadlinesDetectHint.
  ///
  /// In en, this message translates to:
  /// **'Such as “by 24 December” or “due 15.01.” in a task'**
  String get deadlinesDetectHint;

  /// No description provided for @deadlinesLead.
  ///
  /// In en, this message translates to:
  /// **'First Reminder'**
  String get deadlinesLead;

  /// No description provided for @deadlinesEvery.
  ///
  /// In en, this message translates to:
  /// **'Then'**
  String get deadlinesEvery;

  /// No description provided for @deadlinesFooter.
  ///
  /// In en, this message translates to:
  /// **'Deadlines are found after words such as “by”, “until”, “due” or “deadline”. Reminders come at the time for tasks without a time, up to the deadline’s day.'**
  String get deadlinesFooter;

  /// No description provided for @deadlineLeadSameDay.
  ///
  /// In en, this message translates to:
  /// **'On the day'**
  String get deadlineLeadSameDay;

  /// No description provided for @deadlineLeadDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day before} other{{count} days before}}'**
  String deadlineLeadDays(int count);

  /// No description provided for @deadlineLeadWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 week before} other{{count} weeks before}}'**
  String deadlineLeadWeeks(int count);

  /// No description provided for @deadlineEveryOnce.
  ///
  /// In en, this message translates to:
  /// **'No more'**
  String get deadlineEveryOnce;

  /// No description provided for @deadlineEveryDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every day} other{Every {count} days}}'**
  String deadlineEveryDays(int count);

  /// No description provided for @deadlineEveryWeek.
  ///
  /// In en, this message translates to:
  /// **'Every week'**
  String get deadlineEveryWeek;

  /// No description provided for @deadlineFound.
  ///
  /// In en, this message translates to:
  /// **'Deadline'**
  String get deadlineFound;

  /// No description provided for @deadlineRemindsFrom.
  ///
  /// In en, this message translates to:
  /// **'Reminders from {date}, {often}'**
  String deadlineRemindsFrom(String date, String often);

  /// Ends “Reminders from {date}, …” in a task's details.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{every day} other{every {count} days}}'**
  String deadlineOftenDays(int count);

  /// No description provided for @deadlineOftenWeek.
  ///
  /// In en, this message translates to:
  /// **'every week'**
  String get deadlineOftenWeek;

  /// No description provided for @deadlineRemindsOn.
  ///
  /// In en, this message translates to:
  /// **'Reminder on {date}'**
  String deadlineRemindsOn(String date);

  /// No description provided for @deadlineRemindersOff.
  ///
  /// In en, this message translates to:
  /// **'Reminders for deadlines are off'**
  String get deadlineRemindersOff;

  /// No description provided for @attachments.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get attachments;

  /// No description provided for @attachmentsDropHint.
  ///
  /// In en, this message translates to:
  /// **'Drop files on a task to attach them. They are uploaded to your Nextcloud.'**
  String get attachmentsDropHint;

  /// No description provided for @attachmentAdd.
  ///
  /// In en, this message translates to:
  /// **'Add File'**
  String get attachmentAdd;

  /// No description provided for @attachmentPending.
  ///
  /// In en, this message translates to:
  /// **'Not uploaded yet'**
  String get attachmentPending;

  /// No description provided for @attachmentLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get attachmentLoading;

  /// A file that could not be downloaded.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get attachmentUnavailable;

  /// Accessibility label of an attachment.
  ///
  /// In en, this message translates to:
  /// **'Open {name}'**
  String attachmentOpen(String name);

  /// No description provided for @attachmentSave.
  ///
  /// In en, this message translates to:
  /// **'Save {name}'**
  String attachmentSave(String name);

  /// The file stays in Nextcloud.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String attachmentRemove(String name);

  /// No description provided for @location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get location;

  /// No description provided for @locationAdd.
  ///
  /// In en, this message translates to:
  /// **'Add Location'**
  String get locationAdd;

  /// No description provided for @locationNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get locationNone;

  /// No description provided for @locationRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove location'**
  String get locationRemove;

  /// Location reminder that goes off on arrival.
  ///
  /// In en, this message translates to:
  /// **'Arriving: {title}'**
  String locationArrivingAt(String title);

  /// No description provided for @locationLeavingFrom.
  ///
  /// In en, this message translates to:
  /// **'Leaving: {title}'**
  String locationLeavingFrom(String title);

  /// Shown on desktop, which cannot watch places.
  ///
  /// In en, this message translates to:
  /// **'Reminds on your Android phone'**
  String get locationAndroidOnly;

  /// Under a task's place when it has a date: the place only reminds from then on.
  ///
  /// In en, this message translates to:
  /// **'From the date above on'**
  String get locationFromDue;

  /// No description provided for @locationTitle.
  ///
  /// In en, this message translates to:
  /// **'Remind at a Place'**
  String get locationTitle;

  /// No description provided for @locationIntro.
  ///
  /// In en, this message translates to:
  /// **'Your phone reminds you when you arrive or leave, also while Tasks is closed. If it is locked, the reminder waits until you unlock it.'**
  String get locationIntro;

  /// No description provided for @locationIntroPc.
  ///
  /// In en, this message translates to:
  /// **'This PC checks every few minutes where it is and reminds you when you arrive or leave; so does your phone. Once one has reminded you, the others stay quiet.'**
  String get locationIntroPc;

  /// No description provided for @locationIntroPcOff.
  ///
  /// In en, this message translates to:
  /// **'Your phone reminds you when you arrive or leave. To have this PC remind you too, turn on “Check places on this PC” in the settings.'**
  String get locationIntroPcOff;

  /// No description provided for @locationPermissionPc.
  ///
  /// In en, this message translates to:
  /// **'Windows doesn’t let Tasks read the location. Turn on location services and “Let desktop apps access your location” in the settings.'**
  String get locationPermissionPc;

  /// No description provided for @locationOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get locationOpenSettings;

  /// No description provided for @placesWatchSection.
  ///
  /// In en, this message translates to:
  /// **'Location reminders on this PC'**
  String get placesWatchSection;

  /// No description provided for @placesWatch.
  ///
  /// In en, this message translates to:
  /// **'Check places on this PC'**
  String get placesWatch;

  /// No description provided for @placesWatchHint.
  ///
  /// In en, this message translates to:
  /// **'By the Wi-Fi networks around it'**
  String get placesWatchHint;

  /// No description provided for @placesWatchFooter.
  ///
  /// In en, this message translates to:
  /// **'Tasks looks where this PC is every 5 minutes, and every 15 while it is closed, and reminds you when you arrive at or leave a task’s place. A reminder that went off on one device stays quiet on the others once they sync.'**
  String get placesWatchFooter;

  /// No description provided for @placesWatchDenied.
  ///
  /// In en, this message translates to:
  /// **'Windows doesn’t let Tasks read the location.'**
  String get placesWatchDenied;

  /// No description provided for @locationPermissionNeeded.
  ///
  /// In en, this message translates to:
  /// **'Tasks needs your location “all the time” to notice arrivals while it is closed.'**
  String get locationPermissionNeeded;

  /// No description provided for @locationAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow Location'**
  String get locationAllow;

  /// No description provided for @locationArriving.
  ///
  /// In en, this message translates to:
  /// **'Arriving'**
  String get locationArriving;

  /// No description provided for @locationLeaving.
  ///
  /// In en, this message translates to:
  /// **'Leaving'**
  String get locationLeaving;

  /// No description provided for @locationSearch.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get locationSearch;

  /// No description provided for @locationSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Address or place'**
  String get locationSearchHint;

  /// No description provided for @locationCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current Location'**
  String get locationCurrent;

  /// No description provided for @locationNothingFound.
  ///
  /// In en, this message translates to:
  /// **'Nothing found.'**
  String get locationNothingFound;

  /// No description provided for @locationChosen.
  ///
  /// In en, this message translates to:
  /// **'Chosen: {title}'**
  String locationChosen(String title);

  /// No description provided for @locationSave.
  ///
  /// In en, this message translates to:
  /// **'Use This Place'**
  String get locationSave;

  /// No description provided for @placesSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved Places'**
  String get placesSaved;

  /// No description provided for @placesEmpty.
  ///
  /// In en, this message translates to:
  /// **'None yet. Save places such as “Home” here, or when you pick a place for a reminder.'**
  String get placesEmpty;

  /// No description provided for @placeAdd.
  ///
  /// In en, this message translates to:
  /// **'Add Place'**
  String get placeAdd;

  /// No description provided for @placeNew.
  ///
  /// In en, this message translates to:
  /// **'New Place'**
  String get placeNew;

  /// No description provided for @placesFooter.
  ///
  /// In en, this message translates to:
  /// **'Tap a place to rename it. With Nextcloud, saved places sync through the app’s folder in your files.'**
  String get placesFooter;

  /// No description provided for @placeLogSave.
  ///
  /// In en, this message translates to:
  /// **'Save location log'**
  String get placeLogSave;

  /// Footer of the Android settings section with the button that saves the diagnostic log of location reminders.
  ///
  /// In en, this message translates to:
  /// **'Records when Android reports a place and what the app makes of it, with distances only, no coordinates. It stays on this phone until you save it.'**
  String get placeLogFooter;

  /// No description provided for @placeLogSaved.
  ///
  /// In en, this message translates to:
  /// **'Location log saved'**
  String get placeLogSaved;

  /// No description provided for @placeLogFailed.
  ///
  /// In en, this message translates to:
  /// **'The log could not be read.'**
  String get placeLogFailed;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'The file could not be saved there.'**
  String get saveFailed;

  /// Toast when files picked or dropped on a task could not be read or copied; the others were attached.
  ///
  /// In en, this message translates to:
  /// **'Could not attach: {names}'**
  String attachmentAddFailed(String names);

  /// No description provided for @placeRename.
  ///
  /// In en, this message translates to:
  /// **'Rename {name}'**
  String placeRename(String name);

  /// No description provided for @placeRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String placeRemove(String name);

  /// No description provided for @placeName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get placeName;

  /// No description provided for @placeNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Home'**
  String get placeNameHint;

  /// No description provided for @placeSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get placeSave;

  /// No description provided for @placeSaveAs.
  ///
  /// In en, this message translates to:
  /// **'Save Place'**
  String get placeSaveAs;

  /// Label of the inspector row that picks how a task repeats.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get repeat;

  /// No description provided for @repeatNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get repeatNever;

  /// No description provided for @repeatDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get repeatDaily;

  /// No description provided for @repeatWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Weekdays'**
  String get repeatWeekdays;

  /// No description provided for @repeatWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get repeatWeekly;

  /// No description provided for @repeatBiweekly.
  ///
  /// In en, this message translates to:
  /// **'Every 2 Weeks'**
  String get repeatBiweekly;

  /// No description provided for @repeatMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get repeatMonthly;

  /// No description provided for @repeatYearly.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get repeatYearly;

  /// A repeat rule from another app that the picker cannot show; it is kept as it is.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get repeatCustom;

  /// No description provided for @repeatEveryDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Daily} other{Every {count} days}}'**
  String repeatEveryDays(int count);

  /// No description provided for @repeatEveryWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Weekly} other{Every {count} weeks}}'**
  String repeatEveryWeeks(int count);

  /// No description provided for @repeatEveryMonths.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Monthly} other{Every {count} months}}'**
  String repeatEveryMonths(int count);

  /// No description provided for @repeatEveryYears.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Yearly} other{Every {count} years}}'**
  String repeatEveryYears(int count);

  /// Toast after ticking off a repeating task, which moved on to its next date.
  ///
  /// In en, this message translates to:
  /// **'Next on {date}'**
  String repeatedTask(String date);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
