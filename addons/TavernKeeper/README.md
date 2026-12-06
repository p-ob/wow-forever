# TavernKeeper

A modern chat replacement for **World of Warcraft: Forever** (`Interface: 16001`) that organizes your channels, whispers, and groups into a persistent two-pane messenger—with built-in party/raid tools and server chat analytics.

- **Chat** — Persistent channel streams, two-way character & Battle.net DMs, and live/archived party & raid threads with **`Chat | Roster | Loot | Stats | Awards`** sub-tabs, live `C_DamageMeter` combat stats (Damage, Healing, Absorbs, Damage Taken, Avoidable, Interrupts, Dispels, Deaths with expandable spell breakdowns, session switcher & out-of-zone hints), role-normalized **Run MVP** & combat/cheeky **Awards** (fair across Tanks, Healers & DPS with one-click party announcement), Blizzard **Party Voice** controls (`Voice`, `Mute`, `Deaf`, speaking/muted indicators, per-member mute), whole-party header **`Reset`** (clears stats, loot & awards while keeping chat history), leader controls, invite bar, ready checks, pull timers, and Need/Greed/Pass roll histories.
- **Social** — Dedicated **`Social`** tab between `Chat` and `Analytics` with **`Friends | Guild | Requests | Ignore`** sub-tabs: Character and Battle.net friends with online/offline grouping, pinned/favorite friends (gold pushpin icons sorted to the top), search, one-click DM & party invite, `+ Add` (Character name or `BattleTag#1234`), **Presence Status** (`Online`/`AFK`/`DND`/`Appear Offline`), Battle.net broadcast bar, a searchable **Guild** roster with live MOTD banner, online/offline toggle, ranks, levels, zones, public/officer notes, one-click DM/Invite, and permission-gated `+ Invite` & note editing, incoming **Requests** (Accept/Decline), **Ignore** list management, and Add/Remove Friend & Edit Note actions across Chat, DMs, Party Roster, and Player Profiles.
- **Analytics** — Server chat leaderboards, zone activity breakdowns (`Players | Zones`), faction splits, and searchable player message history across global channels, local chat (`/say` & `/yell`), guild/group chat, and whispers.
- **Settings (`/tk settings` or gear icon)** — Typography, Enter capture, spam folding, alert sounds, timestamps, Blizzard chat hiding, window opacity, and history retention controls.

## Features

- **Window & Minimap Button (`/tk`)**: Draggable, resizable Classic WoW–styled window with **`Chat`**, **`Social`**, **`Analytics`**, and **`Settings`** (gear icon) tabs, a persistent unread count badge on `Chat` (with a pulsing gold highlight while collapsed whenever unread priority messages—DMs, Party/Raid, or Guild/Officer—are waiting), **bottom-anchored minimize/collapse (`-`/`+`, double-click title bar, or `Esc`)** that collapses the title bar downward to the bottom edge (pressing `Esc` again when already minimized passes straight through to WoW's Game Menu, while `Esc` closes the **Player Profile** and **Copy** popups), a draggable **minimap button** with an unread indicator dot (Left-click to toggle TavernKeeper, Shift-click for Analytics, Right-click to minimize/expand), and native **WoW Keybindings UI (`Bindings.xml`)** actions under the **TavernKeeper** category (**Toggle TavernKeeper Window**, **Minimize / Expand TavernKeeper**, **Open Chat / Social / Analytics**, and **Jump to Next Unread Thread** — all combat-safe).
- **Two-Pane Chat (`Chat` tab)**:
  - **Left Sidebar**: Pins **All Chat** (and active **Live Group**) at the top (right-click to **Mark All as Read** or **Reset Sidebar Order**) and organizes conversations into collapsible, **drag-and-drop reorderable** sections (**Live Group**, **World**, **Trade**, **Direct Messages** with right-click **New Direct Message…**, and **Past Parties** — drag section headers to reorder sections, drag channels within or across **World** / **Trade** to customize channel order, click any section header to collapse/expand with a right-aligned `-`/`+` indicator, right-click to expand/collapse or **Mark Section as Read**, with persisted collapse/order state and aggregated unread badges shown on collapsed headers):
    - **Live Group**: Current active Party/Raid/Instance auto-titled by zone or dungeon, expandable with `v`/`>` to show current members with class icons and friend markers (default-collapsed for raids, with raid subgroups and compact raid roster rows in the `Roster` tab; click a member to DM, right-click for options). Includes **Raid Warning** sending for raid leaders/assistants, `/roll` results captured in active Party/Raid threads, **Master Looter / Free for All** loot mode alerts and header badges, and Blizzard **Party Voice** controls.
    - **World & Trade**: `Guild` (with online count, clickable **`Online (N)`** roster menu for one-click DMs, live MOTD updates, and guild achievements, scoped per character), `Officer` (permission-gated & scoped per character), `General`, `LFG`, `Local`, `LocalDefense`, read-only `System` (skill/character level ups, emotes, `/roll` results, system notices, addon `print()` output when Blizzard chat is hidden, and optional NPC dialogue), and read-only `Rewards` (XP, loot, money, reputation, and honor rewards), plus a dedicated **Trade** section for `Trade`, `Trade (Local)`, and `Trade (Services)`. Automatically hides background addon sync channels, normalizes sharded global channels into a single row with shard tooltips, dims unjoined/muted channels with a right-aligned `Zz` mute icon, and offers a right-click context menu for **Join / Create Channel...** (on the `World` header), **Join** / **Leave Channel**, **Mark as Read**, **Mute/Unmute in Chat**, and **Hide/Unhide** for custom channels.
    - **Direct Messages**: Persistent two-way character whispers AND account-wide **Battle.net whispers** with inline Battle.net icons & `[BNet]` presence badges, live game/zone subtitles, and right-click context menus for **View Profile**, **/who Lookup**, **Invite to Party**, **Ignore/Unignore**, **Mark as Read**, **Pin to Top/Unpin** (pinned DMs stay above unpinned ones and sort by most recent message, marked with a gold pushpin icon, saved per character), and **Close DM**.
    - **Past Parties**: Expandable read-only historical party/raid runs frozen on `GROUP_LEFT`, retaining up to 20 past groups with a right-click context menu to expand/collapse or **Delete from History**.
  - **Right Conversation Pane**: Chronological message stream persisted across `/reload` with **optimistic local echo** (sent messages appear immediately and reconcile seamlessly on server echo), a **collapsible left sidebar** for compact mode, **horizontal session, zone-change & shard dividers** marking each new login (`PLAYER_ENTERING_WORLD`), zone/instance travel (`Entered Westfall` plus live zone tags in the header and compose box for `General`, `LocalDefense`, and `Local`), and chat-shard join/switch (e.g. `Joined Shard 52`, plus a subtle shard tag in the channel header), **native WoW chat timestamps** (respects WoW's `showTimestamps` setting live via `CVAR_UPDATE`, with optional explicit overrides), **focus-aware unread dots & count pills**, **auto-scroll & `v Latest` jump**, **spam folding** (`(x3)`), per-thread live search (including `-word` exclusions), **display-only public-channel topic filtering** (`Collapse` / `Dim` / `Hide` with a header `N filtered` peek toggle and right-click `Filter Phrase...`, leaving Analytics untouched), clickable party member roster strip, **clickable URLs** (`Ctrl+C` copy dialog), **inline raid target icons** (`{rt1}`–`{rt8}`, `{star}`, `{skull}`, etc.), **spoken language selection & incoming non-default `[Language]` tags** for `/say` & `/yell`, **AFK/DND auto-replies** in DM threads, **clickable sender names** (click for DM, Shift-click for full profile), hover/click item/spell/quest/enchant/achievement links (click-only for profession `trade:` links), **right-click message context menu** (**Copy Message**, **Direct Message**, **View Profile**, **`/who` Lookup**, and **Echo to Blizzard Chat** for native Report), and an **inline compose bar** with **Shift-click item/spell/quest linking**, **Up/Down sent-message history**, **`Tab` / `Shift+Tab` whisper-target autocomplete & send-target/DM cycling**, **character counter & hyperlink-safe auto-splitting for long messages** (>255 bytes), **per-thread draft persistence**, **native execution of safe slash commands & bare channel-switch shorthands** (`/roll`, `/me`/`/emote`, `/afk`/`/dnd`, `/join`/`/leave`, channel shorthands `/s`/`/y`/`/p`/`/ra`/`/rw`/`/i`/`/g`/`/o`/`/w`/`/r`/`/1`–`/20` with or without a message, `/reload`/`/rl`, `/played`, built-in emotes, and addon `SlashCmdList` commands — while handing off protected Blizzard `SecureCmdList` commands to WoW's default chat box), context-aware city-channel / archived-party notices, and a one-click **`Join`** button for unjoined global channels.
- **Settings (`/tk settings` or gear icon in title bar)**: Scrollable configuration panel — includes **Chat Font Size** (`11pt`–`18pt`), **Font Family** (built-in WoW fonts + `LibSharedMedia-3.0`), **Text Outline / Shadow**, **Sync Blizzard Channel Colors**, **Capture Enter, `/` & Reply Keys** (`Enter` expands when minimized and focuses input when expanded; `/` focuses input pre-filled with `/`; WoW's configured Reply keybind jumps straight to your last incoming DM), **Fold Duplicate Spam**, **Capture NPC Dialogue**, **Mention Highlighting & Keyword Watchlist** (auto-saved on blur, with optional throttled alert sound), **Public Chat Filter Mode (`Collapse`/`Dim`/`Hide`) & Filter Keywords**, **DM & Party Sound** dropdown (`Off` or selectable built-in alert ping with live preview whenever an incoming DM or Party message arrives while not actively reading that thread), **Chat Timestamps** dropdown (**WoW Default** or explicit `None` / 12h / 24h / seconds overrides), **Minimap Button**, **UI Interaction Sounds**, **Battle.net Friend Online/Offline Alerts**, **Lock Window Position & Size**, **Auto-Collapse in Combat**, **Hide Blizzard Default Chat Frame** (taint-free invisible/click-through mode while keeping all channel subscriptions active), **Hide Blizzard Damage Meter (keep recording)**, live **Blizzard General Chat** config health check (covering General, Raid, Raid Warning, Instance, and more) with one-click **Fix** (also surfaced as a dismissible warning banner in **Chat** when channels/message types are unchecked), **Window Opacity** (`70%`–`100%`), **Idle / Unfocused Opacity** (`Off` or `20%`–`90%`), **Reset Window Layout**, **Show Welcome** (re-opens the first-time install Quick Setup screen), live **Storage & Data** readout with adjustable retention caps, and one-click **Reset Session** / two-click **Reset All Data**.
- **Analytics (`Analytics` tab / Shift-click minimap)**: Leaderboards and zone breakdowns with class icons, textured status bars, clickable/draggable scrollbars, a **Players | Zones** view switcher, and hover tooltips. Automatically excludes your own character from the leaderboard and history totals (while keeping your own sent messages visible inside Chat conversations and two-way DMs).
  - **Sort Modes (`Msgs` / `Words` / `Recent`)**: Cycle sorting between total messages, total words, or most recent activity.
  - **Live Search & Highlighting**: Filter players in real time by name, class, race, faction, guild, `/who` zone, or recent saved message text (and filter zones by name in **Zones** view) while preserving true ranks and **highlighting matching quotes** directly inside the **Player Profile**.
  - **Alliance vs. Horde Split Bar (Clickable Filter)**: Live faction split bar across the active timeframe and channel filter, derived from each chatter's race via `GetPlayerInfoByGUID`—click the left side to filter to **Alliance**, the right side for **Horde**, or click again to show both.
  - **Timeframe, Channel, Mute & Zone Filters**: Switch between **Session**, **Today**, **7d**, and **All**, filter by **All Channels** or any channel, **mute noisy channels** (e.g. `Trade` / `Services`) out of `All Channels` right from the dropdown, or click any row in **Zones** view to drill down into that zone's players and messages (with a one-click `x` button to clear the filter).
- **Player Profiles**: Clicking a player row in **Analytics** or choosing **View Profile** from **Chat** opens a draggable player dossier featuring **race/gender portrait**, **faction icon**, race/class/level/guild subtitle, channel & zone breakdowns, chronological message history interleaving both incoming whispers and your outgoing replies (`[You ->]`), clickable links, and a one-click action bar (**`/who`**, **Whisper** jumping straight to their DM thread in **Chat**, **Inspect**, **Ignore/Unignore**).
- **Friend Flagging Across All UIs**: Automatically recognizes both in-game character friends (`C_FriendList`) and Battle.net friends (`C_BattleNet`), showing color-coded friend icons in **Analytics** (emerald for character friends, inline Battle.net icon / sky-blue for Battle.net), `[Friend]` / `[BNet]` tags & friend notes in the **Player Profile** and tooltips, and friend markers in **Chat** (DM sidebar, DM headers, party rosters, and message streams). Type `friend` or `bnet` in the Analytics search box to filter straight to your friends.
- **Bounded Hybrid Storage (`TavernKeeperDB`)**: Shares server-wide public channel history and analytics across alts while scoping private/character-specific conversations (**Direct Messages**, **Live/Past Parties**, **Guild/Officer**, **System**, and **Combat**) per character (`ownerGuid`). Keeps lightweight aggregate stats indefinitely while capping stored message text by default at **200 messages per player** (configurable up to `2,000`), **25,000 messages total** (configurable up to `100,000`), **20 archived groups per character (`100` msgs for parties / `300` msgs for raids)**, **200 system messages per character**, and **300 combat messages per character**, automatically protecting private whispers ahead of public channel chatter during pruning.
- **12.0 / Midnight Safe**: Guards incoming chat, unit, and zone fields with `hasanysecretvalues` and uses `C_ChatInfo.SendChatMessage`, `C_ClassColor.GetClassColor`, `C_Texture.GetAtlasExists`, and `GetPlayerInfoByGUID`.

## Slash Commands

| Command | Behavior |
| --- | --- |
| `/tk` | Toggle the main **TavernKeeper** window |
| `/tk settings` | Open the **Settings** view inside **TavernKeeper** *(aliases: `options`, `config`)* |
| `/tk help` | Print command help *(alias: `?`)* |

## Installation

From the repository root:

```powershell
.\scripts\install.ps1 TavernKeeper
```

To uninstall:

```powershell
.\scripts\uninstall.ps1 TavernKeeper
```

Or copy `addons/TavernKeeper/src` into `World of Warcraft\_forever_\Interface\AddOns\TavernKeeper`.

## Files

Runtime files live in `src/` (organized by functional area and installed into `_forever_\Interface\AddOns\TavernKeeper`) and unit tests live in `tests/`:

- `src/TavernKeeper.toc` — Addon metadata (`Interface: 16001`, `Category: P-OB`, `IconTexture`, `SavedVariables: TavernKeeperDB`) and module load order.
- `src/Bindings.xml` — Native WoW Keybindings UI definitions under the **TavernKeeper** category (auto-loaded by WoW).
- `src/Core/` — Foundation modules:
  - `Constants.lua` — Shared configuration defaults, theme palette, layout dimensions, and timeframe definitions.
  - `Util.lua` — Pure utility functions (formatting, native/override chat timestamps, class colors, URL linkification, channel/player normalization, word counting).
  - `Store.lua`, `Retention.lua`, `Migrations.lua` — `TavernKeeperDB` and session state initialization, channel/zone interning, player identity lookup/rename migration, message recording, Whisper-protected pruning, schema migrations, and reset handlers.
  - `Events.lua` — WoW event bridge with secret-value guards and throttled UI refreshes.
  - `Slash.lua` — `/tk` slash command router.
  - `Bindings.lua` — `BINDING_HEADER_TAVERNKEEPER` / `BINDING_NAME_*` globals and combat-safe keybinding handlers.
- `src/Social/` — Social hub (`Friends | Guild | Requests | Ignore`) & player interaction:
  - `PlayerActions.lua` — Unit token lookup, inspect, whisper, invite, ignore toggle, and `/who` queue.
  - `Presence.lua` — Friends, Battle.net, and guild presence caches, offline tracking, and Battle.net whisper/invite helpers.
  - `FriendsActions.lua` — Unified Character & Battle.net friend roster queries, presence status, broadcast, invites, requests, and ignore list helpers.
  - `GuildActions.lua` — Secret-safe guild roster snapshot, MOTD, guild invite, and public/officer note editing helpers.
  - `SocialView.lua` — Social tab view (`Friends | Guild | Requests | Ignore`) mounted inside the Main window.
- `src/Chat/` — **Chat** tab client:
  - `Store.lua` — Chronological chat feed with spam folding, player conversation history, two-way DM & Battle.net threads, and unread counters.
  - `Actions.lua` — Joined channel lookup, send targets, `SendChat`/`SendWhisper`/`SendRaidWarning`, native safe slash command execution, `JoinChannel`, and `EchoChatLink`.
  - `BlizzardChat.lua` — Blizzard General chat config audit, one-click fix, and taint-free hide/show.
  - `Window.lua`, `Sidebar.lua`, `SidebarMenus.lua`, `Messages.lua`, `Compose.lua` — Two-pane Chat tab view mounted inside the Main window, sidebar & context menus, message stream, and compose bar/drafts/history.
  - `Party/` — Party & raid management, voice & loot modules (rendered inside **Chat** group threads):
    - `Store.lua` — Live and archived party/raid thread lifecycle, member roster snapshots/deduplication/sorting, and live ready-check state.
    - `LootStore.lua` — Party loot roll, chat parsing, and encounter loot history tracking.
    - `Actions.lua` — Group leader/assistant actions (loot method/threshold, promote, raid markers, ready check, pull timer, raid conversion, reset/leave).
    - `Voice.lua` — Lightweight Blizzard Voice Chat bridge (`C_VoiceChat`) for party/raid join/leave, self mute/deafen, live speaking/muted member states, and per-member mute toggles.
    - `Stats.lua` — Secret-safe `C_DamageMeter` bridge for party combat metrics, session selection, spell breakdowns, formatting, and party chat reporting.
    - `Awards.lua` — Role-normalized MVP scoring (with automatic role inference), combat & cheeky fun awards, and party chat announcement formatting for live and archived groups.
    - `PartyBar.lua`, `RosterTab.lua`, `LootTab.lua`, `StatsTab.lua`, `AwardsTab.lua` — Integrated party sub-tab bar and `Roster` (member profile cards, raid subgroups, leader settings, invite bar), `Loot` (expandable Need/Greed/Pass roll breakdown), `Stats` (live `C_DamageMeter` bars, session picker, expandable spell breakdown, out-of-zone hint, share controls), and `Awards` (hero MVP card, combat & cheeky awards, role-normalized standings, announce/copy) sub-tabs.
- `src/Analytics/` — **TavernKeeper Analytics** view:
  - `Store.lua` — Read-only analytics queries (leaderboards, sorted channels, player/zone breakdowns, faction splits, and player search).
  - `AnalyticsView.lua` — Leaderboard & Zones view mounted inside the Main window.
- `src/Profile/` — Standalone player profile:
  - `DetailDrawer.lua` — Draggable player profile and chronological message history inspector.
- `src/Settings/` — **TavernKeeper Settings**:
  - `Store.lua` — Persistent config getters/setters for window geometry, active tab, minimap, muted/hidden channels, dismissed/pinned DMs, typography, opacity, and retention caps.
  - `SettingsView.lua` — Scrollable settings panel mounted inside the Main window.
- `src/UI/` — Shared UI chrome & primitives:
  - `MainWindow.lua` — Unified draggable, resizable Main window shell (`Chat` | `Social` | `Analytics` | `Settings` | `Welcome`) with bottom-anchored collapse and `Esc` minimize behavior.
  - `WelcomeView.lua` — First-time install Welcome & Quick Setup screen (also re-accessible from Settings).
  - `Widgets.lua` — Reusable Classic WoW frames, buttons, context menus, search box, compose history, resize handle, tooltips, icons, hyperlinks, and scrollbar primitives.
  - `CopyDialog.lua` — Pre-selected `Ctrl+C` modal popup for copying URLs and messages.
  - `MinimapButton.lua` — Draggable circular minimap button.
- `src/Types.lua` — LuaLS `---@meta` type definitions (IDE-only; not loaded by WoW).
- `src/icon.tga`, `src/pin.tga` — Addon and pinned-DM icons.
- `assets/logo.png` — 512×512 CurseForge/branding logo.
- `backlog/` — Tracked gap analyses and planned work (e.g. `chat-coverage-gaps.md` for Raid/Guild/other chat coverage).
- `tests/**/*.tests.lua` — Mirrored Lua 5.1 unit test suites (`Core/`, `Analytics/`, `Settings/`, `Chat/`, `Chat/Party/`, `Social/`, `UI/`) executed via `.\scripts\test.ps1`.
