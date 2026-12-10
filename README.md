# QuestSentinel

Angry Goose Inc. (AGI) - 0.8.0-dev

QuestSentinel enhances Blizzard's UI. The quest log and its matching options are the only custom windows. Other features use Blizzard's existing tracker, NPC dialogue, quest-item controls, timers, map, tooltips and confirmation dialogs.

## Install

Extract the archive and copy its QuestSentinel folder into Interface/AddOns for the chosen client, then restart WoW or reload the UI. Disable older QuestAgent installations. The folder must contain QuestSentinel.toc directly.

One shared manifest declares Retail 120105, Forever 16001, Mists Classic 50504, Anniversary/TBC 20506 and Era 11509. Interface declarations are not proof that every API works on every client; /qs status prints the installed version and captured warnings.

## What changed in 0.8.0

- Automatic addon map overlays exclude dungeon/raid tags and finished objectives. Explicit navigation remains a player action, including navigation to a group quest when deliberately selected.
- Completion/failure/removal cancels the selected objective target. A new turn-in destination requires another explicit selection. Data refreshes, settings changes and login no longer recreate saved targets.
- Clearing or replacing the native waypoint cancels the addon's target. `/qs clear` releases only owned waypoints. The minimap visual updater runs at most twice per second while moving and sleeps while stationary; quest data comes from events.
- Blizzard's quest dialogue receives a difficulty-colored level prefix, existing player/current-NPC/current-area highlighting and an observed NPC interaction coordinate line. Native controls and scripts stay in place. The existing `dialogue` setting controls text changes; font/scale adjustments remain separately opt-in.
- Yellow bag highlights recognize exact active objective/observed item relationships and a small verified legacy requirement table. Dry Times explicitly covers Keg of Thunderbrew Lager and its Hops prerequisite, as well as the three purchased drinks. Hops stops being indirectly required once the keg is carried. Thunderbrew itself also identifies Hops while active.
- Vendor prompts include these verified requirements and still require a confirmation click. The known legacy table is **not a complete prerequisite database**; unidentified legacy chains still need explicit data or reliable API relationships.
- History has not been redesigned or removed. Existing records and recording behavior are preserved pending the Blizzard API investigation in [HISTORY_RESEARCH.md](Docs/HISTORY_RESEARCH.md). No bulk completion import or new history database was added.
- Existing tracker ownership, sound defaults, announcement spacing, settings visibility, status icons and timers are retained.

## What changed in 0.7.0

- Retained the two-pane quest log, history, abandonment records, reward cards, search and matching options window.
- Removed the custom tracker, NPC reader, item dock, navigation window and vendor window. Native tracker headers, timers, item buttons, menus, reward choices and confirmation scripts remain owned by Blizzard.
- The log reads and changes Blizzard's actual watch list. Checkboxes, Shift-click and external watch changes stay in sync. When chat accepts a quest link, Shift-click inserts that link rather than changing tracking.
- Native tracker scale, opacity and font adjustments are opt-in. Native NPC scale and quest-text size are also opt-in. Disabling an enhancement restores its captured appearance; the addon never moves these native frames.
- Automatic removal of ready quests is optional and off by default. Ready quests can be manually watched. Upgrade disables the previously forced removal once; later choices persist.
- Ready/failed icons are shown in the log. Group controls remain available; native client watch limits apply.
- Navigation uses Blizzard's waypoint/super-tracking display or optional TomTom. There is no separate QuestSentinel arrow window.
- Vendor matches use Blizzard's standard purchase confirmation popup. Each purchase still requires a click and offer/quantity/price checks. Currency/item costs stay in the native vendor interface.

## Defaults and saved preferences

The supplied original sound defaults are restored: progress 558118 (PeasantReady1), objective complete 558137 (PeonReady1), and all objectives complete 558132 (PeonBuildingComplete1). The Peasant / Peon preset selects these exact IDs. Numeric file IDs use PlaySoundFile; only 888 and 618 use PlaySound, matching the supplied source mapping.

Sound and announcements are off for new profiles. Existing enabled/disabled preferences are preserved. Existing custom sound IDs are preserved, including numeric saved values. Upgrade replaces only the known old factory triple 888/618/888 with the supplied original defaults. Other presets remain choices, not routing overrides.

QuestSentinel's announcement templates are retained with spaced counts: $done / $needed. Only the exact older factory templates are updated; custom templates remain unchanged. Source switches retain sound slots enabled, party enabled, echo disabled, and completion/acceptance announcements disabled by default. Party messages require announcements enabled and the party checkbox enabled.

Old replacement flags and window positions are no longer used to suppress or move native frames. Existing history and abandoned records remain intact. Previously imported server-only completions without observed turn-ins are cleaned up; no server-history import runs.

## Controls

| Control | Action |
| --- | --- |
| /qs | Toggle the custom quest log |
| /qs settings | Open options; quest content hides until options closes |
| /qs tracker | Explicitly toggle Blizzard's tracker visibility |
| /qs native | Open Blizzard's original quest log |
| /qs status | Print client information and captured warnings |
| /qs clear | Clear the addon's owned navigation target |
| /qs quest ID | Look up quest completion |
| /qs lock | Lock the custom log/options geometry |
| /qs help | List commands |

The log, options and native-tracker toggle have assignable key bindings. Ordinary tracker movement/folding, NPC actions, quest-item activation and rewards use Blizzard's familiar controls.

Modules contains opt-in native appearance options and optional completed-quest removal. The auto-watch checkbox reads Blizzard's autoQuestWatch CVar and writes it only when clicked. Display adjusts sizes and opacity using sliders/numeric fields. Alerts provides sound preset selection, custom IDs, message help and preview. Blank sound IDs mean silence; unmatched IDs select Custom without being overwritten.

## Retained enhancements

Quest-item inventory highlights preserve original item icons and interaction. Map/minimap pins are optional additions to the existing map surfaces. Tooltips can show observed quest relationships. Quest history records hand-ins observed while the addon runs, with metadata and snapshots where available. Social sharing stays opt-in; TomTom and LibDataBroker are optional integrations.

Quest timers on the native tracker remain native. The custom log also shows client-supplied remaining time. It never invents durations, marks a quest failed merely because a local countdown reached zero, or saves a stale deadline across logins.

Vendor prompts require exact item IDs from progression data; names alone are not used to guess relationships. Shared item requirements use the largest deficit rather than their sum. Purchases are never automatic.

## Validation

95 offline checks pass for fresh settings, old factory settings and custom numeric-ID profiles. Tests cover native ownership, tracking synchronization, appearance restoration, sound dispatch, options, history, timers, navigation, inventory and purchase validation. Previous replacement-frame tests were rewritten to assert that native frames remain in control.

These checks do not establish real rendering, sound playback, secure-frame safety or compatibility on every client. See Docs/TESTING_LIST.md for the in-game pass. License and Docs/MASTER_RULES.md are unchanged.
