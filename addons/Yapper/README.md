# Yapper

A lightweight addon for **World of Warcraft: Forever** (`Interface: 16001`) that combines two complementary tools on a single persistent chat store:

1. **Yapper - Analytics (`/yap`)** — A compact, resizable leaderboard and historical analytics window (`Players | Zones`) across global channels (`General`, `Trade`, `LookingForGroup`, `World`, etc.), local chat (`Local` — `/say` & `/yell`), group & guild chat (`Party`, `Instance`, `Raid`, `Guild`, `Officer`), and private whispers.
2. **Yapper - Chat (`/yap chat`)** — A dedicated, resizable, two-pane Classic WoW–styled chat client with persistent channel streams, two-way Direct Message threads, and automatic **Live & Archived Party** threads.
3. **Yapper - Party (`/yap party` / `/yap loot`)** — A dedicated resizable party management & loot hub with rich member profile cards, leader settings toolbar, tabbed **`Chat | Loot`** views, and expandable Need/Greed/Pass roll histories persisted onto each run.

## Features

- **Dedicated Two-Pane Yapper Chat (`/yap chat` / `Chat` button / Shift-click minimap)**:
  - **Left Sidebar**: Organizes conversations into **Live Group** (current active Party/Raid/Instance auto-titled by zone or dungeon, expandable with `v`/`>` to show current party members with class icons and friend markers — click to DM, right-click for options), **Channels** (`All Chat`, `Guild`, `Officer`, `General`, `LFG`, `Local`, `LocalDefense`, plus a dedicated `TRADE` section for `Trade`, `Trade (Local)`, and `Trade (Services)`, automatically hiding background addon sync channels, normalizing sharded global channels into a single row with shard tooltips, dimming unjoined/muted channels with a right-aligned `Zz` mute icon, and a right-click context menu for **Join**, **Mark as Read**, **Mute/Unmute in Chat**, and **Hide/Unhide** for custom channels), **Direct Messages** (persistent two-way character whispers AND account-wide **Battle.net whispers** with sky-blue `[BNet]` presence badges, live game/zone subtitles, and right-click context menus for **View Profile**, **/who Lookup**, **Invite to Party**, **Ignore/Unignore**, **Mark as Read**, **Pin to Top/Unpin** (pinned DMs stay above unpinned ones and sort among themselves by most recent message, marked with a gold pushpin icon, saved per character), and **Close DM**), and **Past Parties** (expandable read-only historical party runs frozen on `GROUP_LEFT`, retaining up to 20 past groups with a right-click context menu to expand/collapse or **Delete from History**).
  - **Right Conversation Pane**: Chronological message stream persisted across `/reload` with **horizontal session & shard dividers** marking each new login (`PLAYER_ENTERING_WORLD`) and chat-shard join/switch (e.g. `Joined Shard 52`, plus a subtle shard tag in the channel header), **native WoW chat timestamps** (automatically respects WoW's `showTimestamps` setting — None, 12-hour, 24-hour, with/without seconds, updating live via `CVAR_UPDATE`), **focus-aware unread dots & count pills** (plus badges on the Yap Meter `Chat` button and minimap icon), **auto-scroll & `v Latest` jump**, **spam folding** (`(x3)`), per-thread live search, clickable party member roster strip, **clickable URLs** (`Ctrl+C` copy dialog), **clickable sender names** (click for DM, Shift-click for full profile), hover/click item/spell/quest/enchant/achievement links (click-only for profession `trade:` links), **right-click message context menu** (**Copy Message**, **Direct Message**, **View Profile**, **`/who` Lookup**, and **Echo to Blizzard Chat** for native Report), an **inline compose bar** with **Shift-click item/spell/quest linking**, **Up/Down sent-message history**, **per-thread draft persistence**, instant `/` handoff to WoW's default chat box for slash commands, context-aware city-channel / archived-party notices, and a one-click **`Join`** button for unjoined global channels, plus **bottom-anchored minimize/collapse (`-`/`+`, double-click title bar, or `Esc`)** that collapses the title bar downward to the bottom edge of the chat area (pressing `Esc` again when already minimized passes straight through to WoW's Game Menu, while `Esc` closes the Yap Meter, Detail Drawer, Copy Dialog, and Settings window).
- **Yapper Settings (`/yap settings` or gear icon in title bar)**: Dedicated Classic WoW–styled configuration window keeping the title bars uncluttered — includes **Chat Font Size** (`11pt`–`18pt`), **Capture Enter Key** (`/` still opens WoW's default chat), **Fold Duplicate Spam**, **DM Alert Sound** while minimized, **Chat Timestamps** dropdown (**WoW Default** or explicit `None` / 12h / 24h / seconds overrides), **Minimap Button** toggle, **Hide Blizzard Default Chat Frame** toggle (taint-free invisible/click-through mode while keeping `/` slash input and all channel subscriptions active), live **Blizzard General Chat** config health check with one-click **Fix** (also surfaced as a dismissible warning banner in **Yapper - Chat** when channels/message types are unchecked), **Window Opacity** (`70%`–`100%`), live **Storage & Data** readout with adjustable retention caps, and one-click **Reset Session** / two-click **Reset All Data**.
- **Compact Yap Meter (`/yap`)**: Draggable & **resizable** Classic WoW–styled interface with a **minimize/collapse (`-`/`+`)** title bar toggle (also double-click title bar), a draggable **minimap button**, class icons, textured status bars, clickable/draggable scrollbars, a **Players | Zones** view switcher, and hover tooltips. Automatically excludes your own character from the leaderboard and history totals (while keeping your own sent messages visible inside Yapper Chat conversations and two-way DMs).
- **Standalone Player Profile Window**: Clicking a player row or choosing **View Profile** opens a standalone, draggable dossier (independent of **Yapper - Analytics**) featuring **race/gender portrait**, **faction icon**, race/class/level/guild subtitle, channel & zone breakdowns, chronological message history interleaving both incoming whispers and your outgoing replies (`[You ->]`), clickable links, and a one-click action bar (**`/who`**, **Whisper** jumping straight to their DM thread in **Yapper - Chat**, **Inspect**, **Ignore/Unignore**).
- **Friend Flagging Across All UIs**: Automatically recognizes both in-game character friends (`C_FriendList`) and Battle.net friends (`C_BattleNet`), showing color-coded friend icons in the **Yap Meter** (emerald for character friends, sky-blue for Battle.net), `[Friend]` / `[BNet]` tags & friend notes in the **Detail Drawer** and tooltips, and friend markers in **Yapper Chat** (DM sidebar, DM headers, party rosters, and message streams). Type `friend` or `bnet` in the Yap Meter search box to filter straight to your friends.
- **Sort Modes (`Msgs` / `Words` / `Recent`)**: Cycle sorting between total messages, total words, or most recent activity.
- **Live Search & Highlighting**: Filter players in real time by name, class, race, faction, guild, `/who` zone, or recent saved message text (and filter zones by name in **Zones** view) while preserving true ranks and **highlighting matching quotes** directly inside the Detail Drawer.
- **Alliance vs. Horde Split Bar (Clickable Filter)**: Live faction split bar across the active timeframe and channel filter, derived from each chatter's race via `GetPlayerInfoByGUID`—click the left side to filter to **Alliance**, the right side for **Horde**, or click again to show both.
- **Timeframe, Channel, Mute & Zone Filters**: Switch between **Session**, **Today**, **7d**, and **All**, filter by **All Channels** or any channel, **mute noisy channels** (e.g. `Trade` / `Services`) out of `All Channels` right from the dropdown, or click any row in **Zones** view to drill down into that zone's players and messages (with a one-click `x` button to clear the filter).
- **Clickable Player Detail Drawer**: Features **race/gender portrait**, **faction icon**, race/class/level/guild subtitle, channel & zone breakdowns, interactive recent saved messages, and a one-click action bar (**`/who`**, **Whisper**, **Inspect**, **Ignore/Unignore**).
- **Bounded Hybrid Storage (`YapperDB`)**: Shares server-wide public channel history and analytics across alts while scoping private conversations (**Direct Messages** and **Live/Past Parties**) per character (`ownerGuid`). Keeps lightweight aggregate stats indefinitely while capping stored message text by default at **200 messages per player** (configurable up to `2,000`), **25,000 messages total** (configurable up to `100,000`), and **20 archived parties per character (60 msgs each)**, automatically protecting private whispers ahead of public channel chatter during pruning.
- **12.0 / Midnight Safe**: Guards incoming chat, unit, and zone fields with `hasanysecretvalues` and uses `C_ChatInfo.SendChatMessage`, `C_ClassColor.GetClassColor`, `C_Texture.GetAtlasExists`, and `GetPlayerInfoByGUID`.

## Slash Commands

| Command | Behavior |
| --- | --- |
| `/yap` or `/yapper` | Toggle the **Yapper - Analytics** window |
| `/yap chat` | Toggle the **Yapper - Chat** window |
| `/yap party` | Toggle the **Yapper - Party** hub (members, leader settings, chat & loot) |
| `/yap loot` | Open **Yapper - Party** directly to the **Loot & Rolls** tab |
| `/yap settings` / `/yap options` | Toggle the **Yapper Settings** panel |
| `/yap show` / `/yap hide` | Show or hide **Yapper - Analytics** |
| `/yap minimap` | Show or hide the minimap launcher button |
| `/yap top [session\|today\|7d\|all] [n]` | Print top `n` yappers (default `10`, max `25`) to chat |
| `/yap who <name>` | Print stats, faction/race/class, zones, and recent messages for a matching player |
| `/yap factions [session\|today\|7d\|all]` | Print the Alliance vs. Horde message split |
| `/yap zones [session\|today\|7d\|all] [n]` | Print top active zones from zone-scoped channels (`General`, `LocalDefense`, etc.) |
| `/yap reset session` | Clear current session counters |
| `/yap reset all confirm` | Wipe all saved `YapperDB` history |
| `/yap help` | Print command help |

## Installation

From the repository root:

```powershell
.\scripts\install.ps1 Yapper
```

To uninstall:

```powershell
.\scripts\uninstall.ps1 Yapper
```

Or copy `addons/Yapper/src` into `World of Warcraft\_forever_\Interface\AddOns\Yapper`.

## Files

Runtime files live in `src/` (installed into `_forever_\Interface\AddOns\Yapper`) and unit tests live in `tests/`:

- `src/Yapper.toc` — Addon metadata (`Interface: 16001`, `Category: P-OB`, `IconTexture`, `SavedVariables: YapperDB`) and module load order.
- `src/Constants.lua` — Shared configuration defaults, theme palette, layout dimensions, and timeframe definitions.
- `src/Util.lua` — Pure utility functions (formatting, native/override chat timestamps, class colors, URL linkification, channel/player normalization, word counting).
- `src/Store/Core.lua` — `YapperDB` and session state initialization, channel/zone interning, player identity lookup, message recording, Whisper-protected pruning, and reset handlers.
- `src/Store/Settings.lua` — Persistent config getters/setters for window geometry, minimap, muted/hidden channels, dismissed DMs, chat typography, Enter capture, timestamps, spam folding, whisper sound, opacity, and retention caps.
- `src/Store/Analytics.lua` — Read-only analytics queries (leaderboards, sorted channels, player/zone breakdowns, faction splits, and player search).
- `src/Store/Chat.lua` — Chronological chat feed with spam folding, player conversation history, two-way DM threads, and unread counters.
- `src/Store/Party.lua` — Live and archived party/raid thread lifecycle, member roster snapshots/deduplication/departure/offline tracking, and dungeon title upgrades.
- `src/Actions.lua` — Player interaction and chat-send helpers (`C_ChatInfo.SendChatMessage`, `C_PartyInfo.InviteUnit`, `/who` lookup via `C_FriendList.SendWho`, friend/BNet online status cache, whisper, in-range inspect, echo-to-chat, ignore toggle).
- `src/Events.lua` — WoW event bridge (`ADDON_LOADED`, `PLAYER_ENTERING_WORLD`, `GROUP_*`, `UNIT_CONNECTION`, `ZONE_CHANGED_NEW_AREA`, `CHANNEL_UI_UPDATE`, `CVAR_UPDATE`, `UPDATE_BINDINGS`, `CHAT_MSG_*`, `WHO_LIST_UPDATE`, `FRIENDLIST_UPDATE`, `BN_FRIEND_*`) with secret-value guards and throttled UI refreshes.
- `src/UI/Widgets.lua` — Reusable Classic WoW frames, buttons, context menus, search box, resize handle, tooltips, icons, hyperlinks, and interactive scrollbar primitives.
- `src/UI/CopyDialog.lua` — Pre-selected `Ctrl+C` modal popup for copying URLs clicked in chat.
- `src/UI/DetailDrawer.lua` — Standalone draggable player profile and chronological message history inspector with clickable links and quick-action bar.
- `src/UI/MainWindow.lua` — **Yapper - Analytics** window with timeframe tabs, channel dropdown with mute toggles, sort cycling, search box, Players/Zones toggle, clickable faction filter, Chat/Settings launchers, resizable virtualized rows, and tooltips.
- `src/UI/ChatWindow.lua` — **Yapper - Chat** resizable two-pane chat client with sidebar (Live Group, Channels, Direct Messages, Past Parties), right-click context menus, offline indicators, thread search, interactive hyperlinks, spam folding, unread counts, `/` slash handoff, and context-aware compose bar.
- `src/UI/MinimapButton.lua` — Draggable circular minimap button (Left-click: Yapper - Analytics, Shift-click: Yapper - Chat, Right-click: Minimize/Expand Analytics).
- `src/UI/SettingsWindow.lua` — Classic WoW–styled settings panel for chat typography, Enter capture, spam folding, DM alerts, chat timestamp overrides, minimap & opacity, and storage limits/resets.
- `src/UI/PartyWindow.lua` — Dedicated **Yapper - Party** dialog with member profile cards (portraits, level, leader/ready badges, target markers, promote controls), leader settings bar (Loot Method, Loot Threshold, Ready Check, Pull Timer, Convert to Raid/Party, Reset Instances, Invite), and tabbed **`Chat | Loot`** views with expandable Need/Greed/Pass roll breakdowns.
- `src/Slash.lua` — `/yap` and `/yapper` slash command router.
- `src/Types.lua` — LuaLS `---@meta` type definitions (IDE-only; not loaded by WoW).
- `src/icon.tga` — 64×64 addon icon displayed in the in-game AddOns list and window title bars.
- `tests/test_util.lua`, `tests/test_store.lua` — Lua 5.1 unit test suites executed via `.\scripts\test.ps1`.
