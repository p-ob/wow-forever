# Changelog

All notable changes to **Yapper** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this addon adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **`Friends` tab (`Chat | Friends | Analytics`, `/yap friends`)**:
  - Unified Character (`C_FriendList`) and Battle.net (`C_BattleNet`) friends roster grouped into **Online** and **Offline** sections with live online/pending-invite counts on the tab, search, `Hide Offline` toggle, **Pin to Top / Unpin** favorites (with gold pushpin icons, saved account-wide), one-click **DM** (opens straight in Yapper Chat) and **Inv** buttons, and right-click context menus (**Direct Message**, **Invite to Party**, **View Profile**, **Pin to Top/Unpin**, **Edit Friend Note**, and confirmed **Remove Friend**).
  - **`+ Add` Friend** dialog supporting both Character names and `BattleTag#1234` invites, **Presence Status** switcher (**Online / AFK / DND / Appear Offline**), and **Battle.net Broadcast** message bar.
  - **`Requests`** sub-tab for accepting/declining incoming Battle.net friend invites, and **`Ignore`** sub-tab for adding/removing ignored players.
  - **Friend actions everywhere**: added `+Friend` / `Unfriend` button to the **Player Profile** action bar and `Add Friend` / `Remove Friend` / `Edit Friend Note` / `Invite to Party` / `Ignore Player` entries to Chat message, DM sidebar, and Party Roster right-click menus (and fixed right-clicking a player name in chat to open the context menu instead of jumping straight to DM), plus Battle.net friend online/offline notices in `#System`.
- **Compose `/1`–`/9` and `/r` shorthands**: Yapper's compose box now executes numbered channel commands (`/1`–`/20`) and `/r` / `/reply` (replying to the last tell target or most recent DM) natively.

### Fixed
- **Stale/fallback `#Channel` sidebar entry**: tracked active non-empty channel IDs in `Core/Store.lua` so `GetKnownChannelNames()` omits stale 0-message channels, ignored blank `CHAT_MSG_CHANNEL` names in `Core/Events.lua`, and excluded fallback `Channel`/`RaidWarning` keys from `Chat/Sidebar.lua`.
- **12.0 secret-value & escape-sequence hardening**: added shared `Util.HasSecret(...)` helper and guarded remaining unit, loot-roll, Battle.net game-account, `/who`, and `GetPlayerInfoByGUID` reads; updated `Util.HighlightText` and `Util.LinkifyURLs` to skip `|cn...:` named color escapes, `|A...|a` atlas escapes, and full `|H...|h...|h` hyperlinks cleanly; wrapped `C_ChatInfo.SendChatMessage` in `pcall`.
- **Popup & dropdown dismissal**: pressing `Esc` with a context menu or the Analytics channel dropdown open now closes that menu instead of collapsing Yapper, and the Analytics channel dropdown now closes when clicking outside it.
- **Stale `All Chat` send target**: validated `allChatTarget` against currently available channels/groups on refresh and send so leaving a group or capital city automatically falls back to `Say`.
- **Party re-invite & role actions**: localized `Store` in `Chat/Party/Actions.lua` so re-invite candidate filtering properly excludes current group members and role/re-invite player lookups resolve.
- **Party message recording & archived stats runs**: preserved member `subgroup`, `role`, `isDead`, `isGhost`, `zone`, and `left` fields when recording party chat, guarded against nil dereferences after member deduplication, and surfaced stats-only archived runs in Past Parties.
- **Minimap unread dot**: fixed `MainWindow.Refresh()` calling `UpdateUnreadBadge()` instead of the nonexistent `UpdateUnreadDot()`.
- **Chat UI & popups**: preserved DM/Party thread header right anchors so titles don't overlap voice/action buttons, fixed context menu width measurement with `GetUnboundedStringWidth()`, added multi-line support to `CopyDialog` (for Party Stats copies), exposed all 8 raid markers in Roster context menus, aligned compact raid row status badges, and fixed mojibake in Analytics hints/tooltips.
- **State cleanup & edge cases**: routed sidebar close/hide/delete fallbacks through `SelectThread("all")`, reset `ChatWindow` state on Reset All Data, scoped outgoing whispers in Player Profile to the current character, prevented empty realm caching in `getOwnRealmCompact()`, deferred `FriendsFrame` `/who` event restoration out of combat, guarded `READY_CHECK_FINISHED` timers with a generation counter, wrapped re-entrancy guards in `pcall`, and skipped disabled channels in `findJoinedChannelIndex()`.

### Changed
- **Unified UI components (`UI/Widgets.lua`)**: added reusable `Widgets.CreateTabButton` / `Widgets.SetTabActive` and `Widgets.CreateTextInput` primitives and migrated all tab strips (`MainWindow` nav, `Friends` sub-tabs, `Analytics` timeframe & `Players | Zones` tabs, and `Party` sub-tabs) and Friends text inputs to share one consistent bordered, hover-highlighted Classic WoW style; replaced the missing status dot glyph (`●`) on the Friends status button with a colored texture dot and mapped raw Battle.net client codes (e.g. `BSAp`) to readable app/game names.
- **Performance optimizations**: replaced `O(N^2)` `chronologicalFeed` trimming with `O(N)` tail slicing and batch trimming, added an `O(1)` `playersByGuid` index and deduplicated GUID backfill timers, switched Sidebar channel discovery to `GetKnownChannelNames()`, added `GetMessageTotals()` for minimap hover tooltips, capped `DetailDrawer` message rendering to 200 rows, restricted `AnalyticsView` refresh/search to the active view mode, pre-sliced Party/BNet message rendering, avoided full roster snapshots on every party message, and debounced post-combat `SnapshotActivePartyStats()`.

## [0.5.0] - 2026-12-01

### Added
- **Party `Stats` sub-tab (`Chat | Roster | Loot | Stats`)**:
  - Live `C_DamageMeter`-backed combat stats supporting **Damage**, **Healing**, **Absorbs**, **Damage Taken**, **Avoidable**, **Interrupts**, **Dispels**, and **Deaths** (left-click metric button to cycle, right-click to pick directly).
  - Session selector for **Overall**, **Current**, and individual recorded pulls/boss fights.
  - Class-colored `StatusBar` rows with rank, spec/class icon, total + rate + share %, hover tooltips, click-to-expand spell breakdowns, **Share** (top 5 to party/raid chat or right-click to copy), and two-click **Reset** (right-click to toggle WoW's `damageMeterResetOnNewInstance` CVar).
  - 12.0 secret-value safe rendering in combat via native `StatusBar` and `FontString` widgets.
  - **Party-scoped resets & archived run snapshots**: automatically resets `C_DamageMeter` when joining a new party (preserved across `/reload`), snapshots non-secret `Overall` stats and top spells after combat and on archive, and displays saved scoreboards on archived party threads.
- **Live member status on `Roster` cards**: Tank/Healer/DPS role badges (`[T]`/`[H]`/`[D]`), `DEAD`/`GHOST` indicators, member zone (highlighted in amber when in a different zone), and right-click role assignment (`UnitSetRole`) for yourself (or any group member if leader/assistant).
- **Confirmed `Re-invite Party` on archived runs**: two-click confirmed button on archived `Roster` tabs excluding self and current group members, with staggered invites and a cooldown.
- **Quick `Quests` share button**: live party toolbar menu to share all shareable quests, current-zone quests, or an individual quest via `C_QuestLog` + `QuestLogPushQuest` (staggered with a cooldown).
- **`Loot` winner tally strip**: compact `Won:` summary bar at the top of the `Loot` tab with a Need/Greed/Other hover tooltip.

### Changed
- **Minimized `Enter` key behavior**: pressing `Enter` while Yapper is minimized now expands the window to the `Chat` tab without auto-focusing the compose input; a second `Enter` (or `Enter` while already expanded) focuses the compose box.
- **`/` key capture**: when Enter capture is enabled, pressing `/` now opens and focuses Yapper's compose input pre-filled with `/` instead of opening Blizzard's default chat box (protected Blizzard commands still hand off cleanly on submit).
- **Party header `Members:` strip**: displays first names only so full 5-player groups fit cleanly on one line.

### Fixed
- **Duplicate `Rolling...` loot rows**: matched `START_LOOT_ROLL` and `CHAT_MSG_LOOT` entries by item ID + name (not just exact hyperlink string, which differs between `|cnIQ*:` and `|cff*` / colon fields) and pruned orphaned pending rows so each drop renders as a single row.
- **Shift-click quest linking**: post-hooked `QuestMapLogTitleButton_OnClick` so Shift-clicking a quest in the Quest Log (`L`) inserts its quest hyperlink into Yapper's focused compose box.

## [0.4.0] - 2026-11-30

### Added
- Two-pane **Chat** client (`All Chat`, channels, two-way character & Battle.net DMs, live/archived party & raid threads with `Chat | Roster | Loot` sub-tabs, Blizzard Party Voice controls, leader tools, ready checks, pull timers, and Need/Greed/Pass loot history).
- **Analytics (Yap Meter)** leaderboards, zone breakdowns, faction split bar, and standalone **Player Profiles**.
- **Settings** panel, minimap launcher button, and 12.0 / Midnight secret-value safety guards.
