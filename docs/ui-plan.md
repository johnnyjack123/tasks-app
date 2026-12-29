# UI plan: settings

Where each setting and action of the settings lives, and why. Every later change to the settings
starts with a placement check against this page. Started 2026-12-28 with the automatic backups; the
task screens are not planned here yet.

## Goals

People open the settings to: connect Nextcloud; make the app look and speak as they like; decide what
reminds them and when; keep their data safe (backups, restore, imports); see the version.

## Inventory and homes

| Section (header) | Rows | Code | Shown when |
|---|---|---|---|
| Nextcloud | account → page *Nextcloud* | `settings_page.dart` `_AccountSection`, `account_page.dart` | passwords can be kept |
| Allgemein | Sprache | `settings_page.dart` | always |
| Darstellung | Erscheinungsbild, Dichte, Abgrenzung, Ecken, Liquid Glass, Mica | `settings_page.dart` | Mica: Windows 11 |
| Erinnerungen, Fristen | reminders on, all-day time; deadlines | `reminder_settings_section.dart` | the platform notifies |
| Orte | saved places; this PC checks places; location log | `saved_places_section.dart`, `place_watch_section.dart`, `place_log_section.dart` | places can be picked or exist; Windows; Android |
| Daten | Automatische Backups → page; Backup exportieren …; Backup importieren … | `settings_page.dart` `_DataSection` | backups row: Windows, Linux, Android 10+ |
| Importieren | Aus Google Tasks importieren → page; Aus Microsoft To Do importieren … | `settings_page.dart` | always |
| Info | Version | `_VersionRow` | always |

Page *Automatische Backups* (`backups_page.dart`): Automatisch sichern, Häufigkeit, Aufbewahren (the
last two only while on) · Ordner, Anderen Ordner wählen … (PC only), Jetzt sichern, footer: last
backup · Wiederherstellen: one row per backup (newest first, at most 100), Aus Datei wiederherstellen ….

Page *Wiederherstellen*: what goes, comes back and changes (lists, tasks, places), then the button.

Page *Nextcloud* (`account_page.dart`): Anmeldung (address, Im Browser anmelden) · Oder mit
App-Passwort · with an account: Ordner der App in Nextcloud (its state), Abmelden.

One home per thing: the backup settings exist only on their page; the settings row shows their state
(off or the interval) and leads there. Restoring exists only on that page, also for a file. The app
folder's state lives on the page *Nextcloud*; a folder that could not be set up also shows in the
account row's sync state and on the sync button, which lead there or retry.

## Vocabulary

- **Backup** (de "Backup"): a file with lists, tasks and places. **sichern**: write one.
- **Importieren**: add what is missing, change nothing. **Wiederherstellen**: make everything as in a
  backup, deletions included. The two are never mixed in one place or one word.
- **Stand**: the data at one time ("Stand: Gestern, 07:00").

## States

| Item | States and what the user sees |
|---|---|
| Automatic backups | off (row value "Aus"; page shows the switch, folder, back up now, restore) · on (interval as value) |
| Folder | reachable (path) · unreachable (path in the danger colour, "nicht erreichbar"; back up now fails with a toast; choose another folder on a PC) |
| Backup list | not read yet (only "Aus Datei wiederherstellen …") · empty ("Noch keine Backups …") · entries |
| Preview | changes (sections, button) · none (intro says so, button disabled) · restoring (button disabled) · saving the state before failed (toast, nothing changed) |
| App folder | set up (name as value, footer: leave it be) · not yet ("Noch nicht eingerichtet", the next sync sets it up) · failed (danger subtitle; settings row "Synchronisiert um …, ohne den Ordner der App" in the danger colour; warning icon on the sync button; every sync retries) · no files on the server (subtitle and footer on the page only: it stays so) |

## Foresight

- Backups to the Nextcloud app folder as well: a row in the folder section of the backup page.
- More importers (Todoist, Apple Reminders): rows in *Importieren*; a page if one needs a sign-in.
- Export to other formats (ICS, CSV): rows in *Daten*.
- A choice of folder on Android (document tree) if Downloads proves too limiting: the folder row
  becomes tappable there too.

## Migration map (2026-12-28)

| Item | Before | After | Why |
|---|---|---|---|
| Aus Google Tasks importieren | section without header, footer about Google | *Importieren*, shared footer | room for the Microsoft import |
| Aus Microsoft To Do importieren … | – | *Importieren* | new |
| Automatische Backups | – | *Daten*, first row | with the other backup actions |
| Everything else | unchanged | unchanged | – |
