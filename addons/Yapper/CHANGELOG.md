# Changelog

All notable changes to **Yapper** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this addon adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **UI interaction sound effects** (#42): added native WoW `SFX` interaction sounds across Yapper (opening/closing/collapsing the main window, Player Profile drawer, and dialogs; switching tabs; clicking buttons, checkboxes, menus, and sidebar threads/sections) via `ns.UISounds` and `Util.PlayUISound`, with a **Play UI interaction sounds** toggle in Settings (enabled by default).
- **Lock Window toggle** (#34): added a **Lock window position & size** option under **Settings → Interface** that disables title-bar dragging and hides the resize grip (persisted in `YapperDB` across `/reload`).
- **Sidebar & menu quick actions** (#37): added right-click **Mark All as Read** on **All Chat**, **New Direct Message…** on the **Direct Messages** section header, and **View Combat Stats** on Party/Raid thread context menus.

### Fixed
- **Friends presence status reading & switching**: fixed `Actions.GetSelfPresenceStatus()` to unpack the real 8-value `BNGetInfo()` tuple (`isAFK` at slot 5, `isDND` at slot 6, `appearOffline` at slot 8 instead of slots 10–12), updated `Actions.SetSelfPresenceStatus()` to only invoke the `C_BattleNet.Set*` transitions that actually need to change (preventing same-frame Battle.net RPC races), and listened for `PLAYER_FLAGS_CHANGED` on `"player"` to keep the status button synced.
- **Live `#System` updates for `/dump` & `print()`**: `Actions.HandleDefaultChatAddMessage()` now calls `ChatWindow.OnNewMessage("channel:System", true)` so `/dump` and addon `print()` output renders immediately while viewing `#System` without needing to switch threads.

### Changed
- **Wider Chat filter input & cleaner search boxes**: scaled the per-thread Chat filter box dynamically with the conversation header width (140–280 px, 22 px tall, instead of a fixed 124×20 px) so the `"Filter (-exclude)..."` placeholder and longer queries no longer truncate; updated `Widgets.CreateSearchBox` to span the full right edge for placeholder text while the clear button is hidden and raised the query limit to 128 characters.
- **Aligned Friends header controls**: standardized the right-column action buttons (`Online` status, `+ Add`, `Hide/Show Offline`, and `Ignore`) in the Friends tab to a uniform `92` px width so all right-side buttons and adjacent input fields align cleanly.

## [0.6.0] - 2026-12-03

### Added
- **`Friends` tab (`Chat | Friends | Analytics`, `/yap friends`)**:
  - Unified Character (`C_FriendList`) and Battle.net (`C_BattleNet`) friends roster grouped into **Online** and **Offline** sections with live online/pending-invite counts on the tab, search, `Hide Offline` toggle, **Pin to Top / Unpin** favorites (with gold pushpin icons, saved account-wide), one-click **DM** (opens straight in Yapper Chat) and **Inv** buttons, and right-click context menus (**Direct Message**, **Invite to Party**, **View Profile**, **Pin to Top/Unpin**, **Edit Friend Note**, and confirmed **Remove Friend**).
  - **`+ Add` Friend** dialog supporting both Character names and `BattleTag#1234` invites, **Presence Status** switcher (**Online / AFK / DND / Appear Offline**), and **Battle.net Broadcast** message bar.
  - **`Requests`** sub-tab for accepting/declining incoming Battle.net friend invites, and **`Ignore`** sub-tab for adding/removing ignored players.
  - **Friend actions everywhere**: added `+Friend` / `Unfriend` button to the **Player Profile** action bar and `Add Friend` / `Remove Friend` / `Edit Friend Note` / `Invite to Party` / `Ignore Player` entries to Chat message, DM sidebar, and Party Roster right-click menus (and fixed right-clicking a player name in chat to open the context menu instead of jumping straight to DM), plus Battle.net friend online/offline notices in `#System`.
- **Compose `/1`–`/9` and `/r` shorthands**: Yapper's compose box now executes numbered channel commands (`/1`–`/20`) and `/r` / `/reply` (replying to the last tell target or most recent DM) natively.
- **Inline raid target icons** (#11): chat streams and Player Profiles now render `{rt1}`–`{rt8}`, `{star}`, `{circle}`, `{diamond}`, `{triangle}`, `{moon}`, `{square}`, `{cross}`/`{x}`, `{skull}`, and localized `ICON_TAG_LIST` tags as inline WoW raid target textures while preserving clean copy text and hyperlinks.
- **AFK / DND auto-replies & `/afk`/`/dnd`** (#12): captures `CHAT_MSG_AFK` and `CHAT_MSG_DND` auto-replies inline in the matching player's DM thread (session-only, without polluting Analytics), and executes `/afk`/`/away` and `/dnd`/`/busy` natively from the compose box.
- **`Tab` target cycling & Reply quick-jump** (#13): pressing `Tab` (or `Shift+Tab`) in the compose bar cycles send targets in `All Chat`, toggles `Say`/`Yell` in `#Local`, toggles `Raid`/`Raid Warning` for raid leaders/assistants, and cycles recent DM threads; when key capture is enabled, pressing WoW's configured Reply keybind (`REPLYMESSAGE`, default `R`) jumps straight into the most recent incoming whisper thread.
- **Addon `print()` / `DEFAULT_CHAT_FRAME` capture** (#14): when **Hide Blizzard Default Chat Frame** is enabled, non-chat messages written to `DEFAULT_CHAT_FRAME:AddMessage` (such as `/dump`, third-party addon output, and Yapper's own `Util.Print` feedback) are captured into `#System` without duplicating native chat events.
- **Raid boss emotes, battleground alerts, & NPC dialogue** (#16): captures `CHAT_MSG_RAID_BOSS_EMOTE` / `_WHISPER` (with `%s` boss-name substitution and 12.0 secret guards) and `CHAT_MSG_BG_SYSTEM_ALLIANCE` / `_HORDE` / `_NEUTRAL` into the active group thread (or `#System` when solo), plus an opt-in **Capture NPC dialogue in `#System`** setting for `CHAT_MSG_MONSTER_*`.
- **Mention highlighting & keyword watchlist alerts** (#18): highlights incoming messages mentioning your character's name or custom comma-separated watchlist keywords (word-boundary aware to prevent false positives) in `All Chat`, channels, and group threads, with optional throttled alert sound and Settings controls.
- **Spoken language selection & incoming language tagging** (#21, #24): characters who know multiple racial/faction languages can switch spoken languages for `Say`/`Yell` from the `#Local` or `All Chat` send menu (passing `languageID` to `C_ChatInfo.SendChatMessage`), and incoming `CHAT_MSG_SAY`/`CHAT_MSG_YELL` messages in non-default languages display an inline `[Language]` tag (teal when understood, muted gray with dimmed text when unknown/scrambled).
- **Public chat spam / topic filter & `-word` search exclusions** (#19): display-only keyword/phrase filtering for public channels (`General`, `Trade`, `Trade (Services)`, `LFG`, `Local`, custom channels — never affecting DMs, Guild, Party/Raid, or Analytics) with configurable **`Collapse` / `Dim` / `Hide`** modes, a thread-header **`N filtered`** peek toggle, right-click **`Filter Phrase...`** in chat, and ad-hoc `-word` exclusions in the per-thread search bar.
- **Compose character counter & long-message auto-splitting** (#20): raised the compose box limit from 255 to 1,000 bytes with a subtle character/chunk counter appearing at ≥200 bytes (`215/255` or `310 (2 msgs)`), and automatically splits >255-byte outgoing messages (standard chat & Battle.net whispers) cleanly on word boundaries without breaking WoW hyperlinks or UTF-8 characters (leaving slash commands untouched).
- **Custom channel management** (#15): added native `/join <channel> [password]` and `/leave <channel|number>` support in the compose box, a **Join / Create Channel...** action on the `World` sidebar section right-click menu, and a **Leave Channel** action on joined channels in the sidebar.
- **Guild channel enhancements** (#17): captures live `GUILD_MOTD` updates and `CHAT_MSG_GUILD_ACHIEVEMENT` announcements inline in `#Guild` (without polluting Analytics), and adds an **`Online (N)`** guild roster button in the `#Guild` header showing online guildmates (class-colored name, level, zone) with one-click DM.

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
- **Friends, Settings, Analytics, & DM rename fixes**: fixed `FriendsView` Battle.net party invites to pass `(bnetKey, bnetAccountID)` (and accepted `WoWC` in `InviteBNetFriend`), fixed `FriendsView.OnSizeChanged()` pool table references (`ui.*Pool` instead of `state.*Pool`), fixed Settings keyword inputs calling `Widgets.CreateTextInput` with the wrong argument order and `openFilterModeMenu` referencing `Theme.GOLD` instead of `Theme.TEXT_GOLD`, implemented `Store.GetMutedChannelIds()` so `Analytics` message totals exclude muted channels, and fixed `RenamePlayerKey` to migrate `ownerGuid|partnerkey` entries in `dismissedDMs`.

### Changed
- **Unified UI components (`UI/Widgets.lua`)**: added reusable `Widgets.CreateTabButton` / `Widgets.SetTabActive` and `Widgets.CreateTextInput` primitives and migrated all tab strips (`MainWindow` nav, `Friends` sub-tabs, `Analytics` timeframe & `Players | Zones` tabs, and `Party` sub-tabs) and Friends text inputs to share one consistent bordered, hover-highlighted Classic WoW style; replaced the missing status dot glyph (`●`) on the Friends status button with a colored texture dot and mapped raw Battle.net client codes (e.g. `BSAp`) to readable app/game names.
- **Performance optimizations**:
  - **Refresh scoping & hot-path guards**: scoped `MainWindow.Refresh()` so chat-only ticks skip `FriendsView`, `SettingsWindow`, and unchanged `DetailDrawer` profiles (and skip hidden `UpdateUnreadBadge()` work); throttled Analytics chat ticks to `0.5s` and debounced Analytics & thread search boxes (`150ms`); guarded `Widgets.SetFontSize()` against no-op `SetFont` calls, memoized atlas existence & class hex colors, added a fast early-exit path to `Util.LinkifyURLs()`, short-circuited `Util.IsSelfPlayer()` on GUID mismatch, and removed redundant `RefreshGuildCache()` from `RefreshFriendsCache()`.
  - **Core Store & Chat**: added hysteresis to `PruneGlobalMessageCap()`, made `playersByGuid` authoritative (removing `O(P)` fallback scans), indexed whisper partners for `GetDMThreads()`, added backwards-scanning `limit` support to `Store.GetFeed()`, merged `All Chat` feed + system entries before formatting, fixed `db.channelMap` → `db.channelToId` in `GetPlayerConversation()`, cached Blizzard chat config audits (15s TTL), guarded pane re-anchoring, and targeted Blizzard fade/tab-alpha hooks to the individual frame.
  - **Party & Raid**: added a 30s cooldown on post-combat `SnapshotActivePartyStats()`, limited & cached `C_Spell` lookups in `GetDamageMeterSourceSpells()`, resolved combat meter `playerKey` lazily on right-click, mutated party members in place with `O(M)` surname deduplication, deferred loot roll sorting to read time, eliminated duplicate `GetPartyLoot()` calls in `LootTab`, skipped hidden subtitle work in compact raid `RosterTab`, and removed duplicate voice channel queries.
  - **Friends & Settings**: hoisted Friends/Ignore sort comparators with precomputed lowercase sort keys, switched inactive Friends sub-tab badges to `O(1)` count APIs, made `FriendsView.OnSizeChanged()` update widths/scrollbar without re-polling, skipped per-player pruning when `maxMessagesPerPlayer` is not lowered, and guarded `SettingsWindow` layout re-anchoring.
- **Modularization & shared factories**: extracted shared `Util` helpers (`SafeString`, `SafeBool`, `SafeNumber`, `NormalizeClassToken`, `PushBounded`, `CreateDebouncer`), `Widgets.ShowSelectMenu` / `Widgets.ApplyScrollHeight`, and `Settings/Store.lua` config factories; split retention/pruning (`Core/Retention.lua`), channel migrations (`Core/Migrations.lua`), Party sub-tab bar (`Chat/Party/PartyBar.lua`), and Sidebar context menus (`Chat/SidebarMenus.lua`) into dedicated modules; converted `Core/Events.lua` to an `O(1)` `HANDLERS[event]` dispatch table; unified player context menus via `ChatUI.AppendPlayerMenuItems`; and cleaned up stale LuaCATS annotations and dead references.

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
