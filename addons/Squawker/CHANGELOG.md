# Changelog

All notable changes to **Squawker** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this addon adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **In-Game Character Whispers for Battle.net Friends:** When a Battle.net friend is online in World of Warcraft, you can now open an in-game character whisper DM directly from their Battle.net DM header (**Whisper** button), right-click menu in the Chat sidebar or **Social → Friends** (**Whisper `<Character>`**, or Shift-click the friend row/DM button), or via `/w` compose autocomplete (which now offers both the in-game WoW character and the Battle.net account).
- **Native Custom Addon Hyperlink Tooltips:** `Widgets.AttachChatHyperlinks` now delegates hover (`OnHyperlinkEnter` / `OnHyperlinkLeave`) for custom/addon chat hyperlinks (such as `|Haddon:...|h`) directly to `DEFAULT_CHAT_FRAME`'s hooked handlers and routes clicks straight to `SetItemRef`, so any addon's interactive chat tooltips work natively in Squawker without addon-specific glue.

### Fixed
- **Opposite-Faction Battle.net Friend Guards:** Disabled **Invite to Party** (when `C_PartyInfo.CanFormCrossFactionParties()` is false) and in-game character **Whisper** actions across **Social → Friends**, Battle.net DM headers/menus, `/w` autocomplete, and whisper auto-invite when a Battle.net friend is playing on the opposite faction.
- **Ding Card Echo Deduplication:** Suppressed duplicate plain-chat `"Ding! Level N..."` lines in Squawker's Guild, Guild Chat tab, and Party/Raid views whenever a matching `[Ding!]` milestone card is already present for the same player and level within 15 seconds (regardless of arrival order), while still sending normal Guild/Party chat announcements for non-Squawker players when enabled.

## [1.7.0] - 2026-12-20

### Changed
- Organized Squawker's native **Esc → Options → AddOns → Squawker** settings into expandable Blizzard subcategories (**Squawker** root for Appearance & Window, plus **Chat & Filters**, **Alerts & Sounds**, **Social & Party**, **Blizzard UI**, and **Data & Updates**).
- Mounted Squawker's Settings directly into WoW's native **Esc → Options → AddOns → Squawker** panel instead of a custom in-window Settings tab; clicking the title-bar gear icon or running `/squawk settings` now jumps straight to the native Blizzard Options panel (#232).

### Added
- Expanded chat compose autocomplete with a compact suggestion popover supporting `@mentions`, online/recent Battle.net friends in `/w` (selecting opens their Battle.net DM), `/squawk` subcommands, built-in slash commands & common emotes, and dynamically registered addon slash commands, with `Up`/`Down`, `Tab`, `Enter`, `Escape`, and mouse selection (#211).
- Brought **Social → Guild → Chat** to parity with the main Chat window: added the **Insert Link** (`+`) picker button, in-thread search filter, compose byte/chunk counter (`N/255` and multi-message chunk count up to 1,000 bytes), **Copy Message** and **Echo to Blizzard Chat (Report)** context actions, and self-mention/watchlist keyword highlighting (#208).
- Included **Battle.net DMs in `All Chat`** (with chronological merging and unread clearing), added **Invite to Party**, **Edit Note**, and **View Profile** / `/who` actions for online Battle.net friends in DM menus and headers, and allowed starting Battle.net DMs from **New Direct Message...** (#206).
- Enabled **message reactions, inline replies, and multi-thread typing indicators in `All Chat`** for Guild, Officer, Party/Raid, Character DM, and Battle.net DM messages (#207).
- Added **Death Recap drill-down** to **Party → Stats → Deaths** using `C_DeathRecap`, showing the killing blow, attacker, damage, overkill, remaining HP, and relative timing both in expanded sub-rows and row hover tooltips (and preserving recaps in archived party runs) (#205).
- Expanded standard WoW target/focus chat tokens (`%t`, `%T`, `%n`, `%N`, `%f`, `%F`) before sending messages across chat, whispers, Battle.net DMs, and `/me` emotes, while skipping WoW hyperlinks and guarding 12.0 secret unit names (#204).

### Fixed
- Passed `exactNameMatch = true` to `C_PartyInfo.UninviteUnit`, `PromoteToLeader`, `PromoteToAssistant`, and `DemoteAssistant` so kicking and promoting party/raid members with WoW: Forever surnames (names containing spaces) works reliably from Squawker's roster menu.
- Hid the unclicked **Gratz** starter button on your own `[Ding!]` milestone cards in Chat and Guild Chat (while still displaying the `Gratz N` tally once guildmates or party members react).
- Prevented opening native Blizzard **Options → AddOns → Squawker** from collapsing the main Squawker window, guarded `Settings.OpenToCategory` against combat lockdown, hid settings canvases on creation, and gated `SettingsWindow.Refresh()` on panel visibility (`IsVisible`).
- Hardened pre-release chat & party polish: bounded Battle.net `All Chat` history merging to `MAX_RENDERED_MESSAGES`, cached dynamic `/command` autocomplete lookups, honored arrow-key/hover selection on `Tab` in `/w` autocomplete, restored deferred paced-send failures into the active compose thread, restored per-character `lastThreadIds` on cold login, cleared dead `backfilledStats` when archiving runs with local stats, and fixed death-recap tooltip timing labels.
- Scoped `lastThreadId` and `whisperInviteEnabled` per character (`ownerGuid`) with one-time migration from legacy account-wide fields, so switching to an alt no longer reopens another character's DM/guild/party thread or inherits whisper auto-invite (while keeping whisper-invite keywords and scope account-wide) (#222).
- Deduplicated simultaneous `START_LOOT_ROLL` (`roll:`) and `C_LootHistory` (`enc:`) pending entries in **Party → Loot** (in either arrival order, plus legacy saved pairs) while keeping genuinely duplicate drops separate, marked stale unresolved `Rolling...` rows (after 4 minutes or when a party is archived) with an amber **`Unresolved (!)`** warning indicator and hover tooltip, and stripped modern `|HlootHistory:...|h[Loot]|h:` prefixes from `CHAT_MSG_LOOT` lines so player names resolve cleanly.
- Routed slash-sent messages (`/g`, `/o`, `/p`, `/ra`, `/rw`, `/i`, `/bg`, `/w`, `/r`, `/s`, `/y`, `/1`–`/20`) through the same pending local echo, spell-link enrichment, and inline-reply pipeline as normal sends, added `/me` multi-chunk splitting, and paced 3+ chunk sends on non-hardware-protected channels via `C_Timer.After` (#210).
- Included backfilled party stats (`party.backfilledStats`) when computing **Party Awards** and archiving finished runs, so mid-run joiners see Awards and keep shared stats after leaving the group (#209).
- Captured senderless server channel broadcasts (such as `LocalDefense` and `WorldDefense` `"<Zone> is under attack!"` alerts that arrive with an empty sender) and rendered them in their native channel, `All Chat`, and `#System` without polluting player analytics.
- Captured senderless `CHAT_MSG_RAID_WARNING` alerts and additional system/group chat events (`CHAT_MSG_COLLECTED_APPEARANCE`, `CHAT_MSG_PET_INFO`, `CHAT_MSG_TARGETICONS`, `CHAT_MSG_PING`, `CHAT_MSG_GUILD_ITEM_LOOTED`, and `CHAT_MSG_MONSTER_PARTY`).

## [1.6.0] - 2026-12-17

### Added
- **Abilities tab in Insert Link picker & Squawker spell-link enrichment**:
  - Added an **Abilities** tab to the chat compose **Insert Link** popover (`Quests | Bags | Equipped | Abilities`) listing known spellbook and pet abilities with rank/school subtext, spell hover tooltips, cross-tab search, and click/Shift-click insertion.
  - Added out-of-band spell-link enrichment (`SPL` over `Core/Comm.lua`) so Squawker users in Guild, Officer, Party/Raid, and DMs see clickable blue `[Ability]` tooltips even when WoW: Forever's chat server strips `|Hspell:` links to plain text, and reconciled stripped spell-link echoes immediately with zero duplicate lines.
- **Party Sync & live phase/shard mismatch badges**:
  - Added **Start Party Sync** / **Stop Party Sync** (`C_QuestSession`) to the Party header **Group** menu whenever Party Sync is available or active, plus live refresh on `QUEST_SESSION_*` and `UNIT_PHASE` events.
  - Added live `PHASED` / `SHARD` / `WAR MODE` / `TIMELINE` badges and reason labels (`UnitPhaseReason`) to Party Roster member cards, with contextual right-click actions to **Start Party Sync (Align Phase)** on quest-phased members or **Promote to Leader (Join Their Shard)** on sharded members.
- **Squawker-to-Squawker Ding milestone cards & richer reaction palette**:
  - Leveling up now shares a lightweight `[Ding!]` milestone card with Guild and Party members running Squawker (enabled by default; zero noise in standard chat for non-Squawker players), complete with a one-click **Gratz** reaction pill that tallies congratulations across peers.
  - Added an opt-in **Also announce level-ups in normal Guild/Party chat** setting (**Settings → Social & Party**) for players who also want a classic `"Ding! Level N!"` message in standard chat.
  - Expanded the message reaction palette from 7 to 12 icons, adding **Gratz!**, **Hype**, **Cheers**, **Loot**, and **GG** alongside the existing check and raid-marker reactions.
- **Whisper-to-Invite** (**Settings → Social & Party**): Added an opt-in auto-invite feature that invites allowed players to your party or raid when they whisper an exact configured keyword (default `inv, invite, +1`) over character or Battle.net whispers, with configurable scope (**Friends & Guild**, **Guildmates Only**, or **Friends Only**), leader/assistant & full-group checks, and a 15-second per-sender cooldown.
- **Expanded Auto-Thank for stranger resurrections & heals**: Extended **Auto-thank strangers** (**Settings → Social & Party**) beyond buffs to also send a delayed `/thank` when a stranger resurrects you (after accepting and coming back to life) or heals you, sharing the existing 60-second per-player cooldown and AFK/lockdown/12.0 secret-value guards.

### Fixed
- Fixed kicking, promoting, and changing raid assistant status for party/raid members with WoW: Forever surnames (where `UnitName` omits the surname) by resolving full character names via `GetPlayerInfoByGUID` / `UnitFullName`, and scoped leader/management checks to the viewed party category.
- Paginated the Party **Group → Share Quests** menu (15 per page with `Previous` / `Next` controls and a `(1-15 of N)` range header) and raised the batch share limit so players with more than 15 shareable quests can browse and share all of them, and added difficulty-colored native-style quest level tags (e.g. `[37+]`, `[40D]`) to each quest row.
- Fixed sending WoW item/spell hyperlinks in Battle.net whispers briefly displaying duplicate messages by matching stripped formatting when reconciling optimistic local echoes against plain-text Battle.net server echoes (#188).
- Collapsed transient All Chat `Entered <Zone>` dividers lasting under 10 seconds with no messages in between (merging border ping-pongs back into the prior zone) so flight paths hugging zone borders no longer stack duplicate dividers.

## [1.5.0] - 2026-12-14

### Added
- **Auto-thank strangers who buff you**: Added an optional setting (**Settings → Social & Party → Auto-thank strangers who buff you**) that automatically sends a `/thank` emote after a randomized 2–4.5s delay whenever a player outside your party/raid, guild, and friends list casts a helpful buff on you (with a 60-second per-player cooldown, 15-second reciprocal-buff suppression when you recently buffed them first, AFK/dead/combat-lockdown guards, and 12.0 secret-value safety).

### Changed
- **Reorganized Settings & tuned retention defaults**: Grouped Settings into 8 clearer sections (`Appearance & Window`, `Chat & Input`, `Alerts & Sounds`, `Spam & Filters`, `Social & Party`, `Blizzard UI`, `Storage & Data`, and `Setup & Updates`), moved the Blizzard General Chat warning directly beneath `Hide Blizzard default chat frame`, lowered the default global message cap from `25,000` to `10,000` (with stepper steps `2,500`–`50,000` and per-player steps `50`–`1,000`) to keep `Squawker.lua` SavedVariables lean and reloads fast.
- **Shared POBUI library** (#164): Extracted the core warm-stone/gold theme palette and generic UI widget primitives (window chrome, buttons, tabs, inputs, search boxes, scroll panes, context menus, and copy/prompt dialogs) into the embedded shared library `libs/POBUI/` and migrated Squawker's theme, widgets, and copy dialog to consume it.
- **Consistent Chat and Social side navigation** (#166):
  - Aligned the Social tab's left navigation rail with the Chat sidebar's visual language: full-height dark recessed panel (`CONTROL_BG`), matching adaptive width (`160px` base, scaling up to `240px` on wide windows so switching between Chat and Social no longer shifts the rail), subtle antique-gold uppercase section headers with matching divider spacing, contiguous `24px` nav rows with `2px` gold active accent bars and crisp white active labels, chat-font sizing, gold unread/alert pill badges with left unread pips for pending friend requests and unread guild chat, a flat dark presence status picker matching the rail, and symmetric scroll-gutter insets on both Chat and Social sidebars when not scrolling.
- **Internal codebase refactoring & deduplication**:
  - Consolidated shared addon comm helpers (wire escaping/splitting, paced retried sends, thread/sender target resolution) in `Core/Comm.lua` and shared utilities (monotonic clock, event emitter, group unit iteration, party category resolution, secret-safe item-link metadata parsing) in `Core/Util.lua`.
  - Unified duplicated owned-log record/query paths in `Chat/Store.lua`, player channel/zone breakdowns in `Analytics/Store.lua`, guild permission/text readers in `Social/GuildActions.lua`, and Battle.net friend extraction between `Social/Presence.lua` and `Social/FriendsActions.lua`.
  - Consolidated repeated UI boilerplate into `UI/Widgets.lua` (modal dialog chrome, dialog buttons, section headers, reaction pills, group headers) and migrated 7 manual scroll frames and Guild Chat hyperlinks to existing shared widget helpers.
  - Pruned dead exports, unused constants, and stale `Types.lua` fields.

### Fixed
- Fixed the live `Entered <Zone>` divider in All Chat resetting and clearing out earlier zone entries when traveling through multiple zones without zone-scoped chat messages; All Chat now preserves a chronological history of passed zones.
- Fixed the live `Entered <Zone>` divider in All Chat staying pinned at the bottom of the feed when non-zone-scoped messages (e.g., `[LFG]`, `[System]`, `[Guild]`) arrive after entering a zone; it now anchors chronologically at zone entry and scrolls up with newer messages.
- Fixed a Lua ternary bug (`ok and nil or "send_error"`) in the `BNSendGameData` fallback path in `Core/Comm.lua` that returned `"send_error"` on successful sends.
- Added missing secret-value guards on `C_Item.GetItemInfo` / `C_Item.GetItemInfoInstant` when parsing item links for party loot.
- Fixed live party/raid roster members getting stuck displayed as `Unknown` when `UnitName()` temporarily returns the `UNKNOWNOBJECT` placeholder before a unit loads: placeholder names no longer overwrite known player names (existing `Unknown` entries auto-heal from saved player data), unresolved strangers are skipped instead of creating bogus `Unknown` rows, and `UNIT_NAME_UPDATE` refreshes the group roster once WoW resolves the name.

## [1.4.2] - 2026-12-12

### Fixed
- **Prevent fast typing from triggering chat focus auto-release**:
  - Removed the two-key movement chord heuristic so rapid typing rollover never drops chat focus; keyboard auto-release now triggers only on genuinely held-down movement keys (sustained hold or `4+` identical OS auto-repeats) alongside world clicks, camera look/turn, mouselook + movement key, and idle movement.
  - Cleared tracked held movement keys whenever any non-movement or modifier key is pressed (plus stale-key pruning) and suppressed hold timers while actively typing prose (`0.85s` grace window).

## [1.4.1] - 2026-12-12

### Changed
- **Cleaner message reactions & replies**:
  - Made reactions and inline replies right-click only (plus clicking existing reaction pills to toggle), removing the floating hover toolbar that overlapped message text.
  - Excluded Guild MOTD and guild notice rows from reactions and inline replies.
  - Anchored the reply context banner flush above the compose bar (with the typing indicator strip moving above it while active) to eliminate the empty gap.

## [1.4.0] - 2026-12-12

### Added
- **Out-of-band message reactions and inline replies** (#137):
  - Added `Chat/Interactions.lua` (`ns.Interactions`) with deterministic, clock-skew-tolerant message fingerprinting (`±15s` bucket matching) and compact `RXN` / `RPL` wire frames over `Core/Comm.lua` across Guild, Officer, Party/Raid/Instance, character DMs, and Battle.net DMs.
  - Added hover quick-react buttons (`Yes`, `Star`, `Skull`, `+` picker) and right-click **React...** on supported messages, rendering clickable reaction pills with counts and tooltips listing who reacted.
  - Added hover and right-click **Reply** to attach a dismissible reply banner above the compose bar and render a quoted preview header above reply messages for Squawker users while keeping standard WoW chat completely clean for non-Squawker clients.
  - Wired reactions and inline replies into both the main Chat window and **Social → Guild → Chat**.
- **Collapsed zone-change dividers in All Chat**:
  - All Chat now renders a single green `Entered <Zone>` divider (showing `· N channels` when multiple zoned channels are involved) across location-scoped channels (`General`, `LocalDefense`, `Local`) instead of omitting zone transitions or repeating them per channel.
  - Hovering an All Chat zone divider shows a tooltip listing the affected zoned channels (including joined city channels like `Trade` / `Services` when entering a capital city), while city-only messages never trigger spurious zone changes and muting all location-scoped channels suppresses the live footer.
  - Hovering zoned channels (`General`, `LocalDefense`, `Local`) and active city channels (`Trade`, `Services`) in the chat sidebar now displays the active zone in the tooltip.

## [1.3.0] - 2026-12-12

### Added
- **Automatic chat focus release when trying to move** (#149):
  - Added `Chat/FocusGuard.lua` (`ns.FocusGuard`) to automatically exit Squawker's input boxes when you try to move your character, preventing frozen movement and `wwwwdd` chat spam (enabled by default, with a **Release chat input focus when moving** toggle in **Settings → Chat & Appearance**).
  - Immediately releases focus on Squawker's chat and search inputs when clicking in the 3D world (`WorldFrame`), starting camera look/turning (`PLAYER_STARTED_LOOKING` / `PLAYER_STARTED_TURNING`), initiating character movement while idle (`PLAYER_STARTED_MOVING`), or pressing a movement key while mouselooking—while preserving Shift-click item/quest hyperlink insertion and active typing while autorunning.
  - Detects movement key chords (such as `W+D` or `W+Space` held together) and sustained unmodified movement-key holds/repeats (`wwww`) on Chat and Guild Chat compose inputs using your live WoW movement keybinds (`WASD`, `ESDF`, `ZQSD`, etc.), rewinds only the accidental movement characters so pre-existing drafts stay intact, stops live typing indicators, and briefly flashes the compose border.
- **Party backfill on mid-run join or `/reload`** (#139):
  - Added `Chat/Party/Backfill.lua` (`ns.PartyBackfill`). After joining a group, reloading, or logging in while grouped, Squawker asks the group for recent party chat, loot rolls, and (on a mid-run join) run stats.
  - One groupmate answers each request: the group leader first, then other members in roster order. The first answer claims the request and cancels the rest, so the channel isn't flooded.
  - Only data from that claiming groupmate is accepted, and only if they are a current group member and the data matches the outstanding request. Data is whispered in small paced batches and retried if rate-limited.
  - Shared messages and loot merge without duplicates (allowing for clock differences between clients), never override locally recorded data, never trigger unread badges or alert sounds, and shared messages show a faint `~` marker.
  - Shared run stats are kept separate from your own and appear on the Stats tab (marked *"Shared by …"*) only until your own Damage Meter has data.
- **Guild Bank snapshot sync across guildmates** (#135):
  - Added `Social/GuildBankSync.lua` (`ns.GuildBankSync`) to broadcast compact Guild Bank metadata notices (guild key, timestamp, gold balance, per-tab revision hashes, and money log hash) over `GUILD` when closing a Guild Bank vault, plus a throttled catch-up probe on login and when opening the Guild Bank tab.
  - Guildmates with older local snapshots request only changed tabs and logs over `WHISPER` using randomized jitter and polite reply suppression to prevent channel stampedes, with paced chunked transfers via `Core/Comm.lua`.
  - Enforced WoW Guild Bank tab view permissions on both sender and receiver (failing closed when view permission cannot be verified) so restricted tabs are never exposed.
  - Updated the Guild Bank status bar (`Social/GuildBankTab.lua`) to display who and when the snapshot was synced (e.g., *"Synced 4m ago via Guildmate"*).
- **Peer-to-peer addon messaging layer & passive presence detection** (#134):
  - Added `Core/Comm.lua` (`ns.Comm`) with versioned framing, automatic multi-part chunking and reassembly for payloads exceeding 255 bytes, token-bucket rate limiting and per-key throttling, WoW: Forever 12.0 combat/instance messaging lockdown gating (`C_ChatInfo.InChatMessagingLockdown` / `AreOutgoingAddonChatMessagesRestricted`) with optional deferred flush, and support for both WoW addon channels (`WHISPER`, `PARTY`, `RAID`, `INSTANCE_CHAT`, `GUILD`, `OFFICER`) and Battle.net game data (`C_BattleNet.SendGameData` / `BN_CHAT_MSG_ADDON`).
  - Added passive peer presence tracking and throttled `HELLO`/`ACK` discovery across guild, group, and direct message conversations, with a subtle `Squawker` indicator in DM headers when a peer is detected.
- **Live typing indicators for DMs, Party/Raid, and Guild** (#136):
  - Added `Chat/Typing.lua` (`ns.Typing`) to emit throttled typing heartbeats and explicit stop signals over character whispers, Battle.net DMs, Party/Raid/Instance chat, and Guild/Officer chat (silently skipped during combat messaging lockdown and when entering slash commands).
  - Rendered a compact, non-jumping typing status line just above the compose bar in Chat and Guild Chat that collapses multiple typers (*"A and B are typing..."* / *"Several people are typing..."*), expires automatically after 6 seconds, and clears immediately when a message arrives from that sender.
  - Added an opt-out **Share typing indicator with Squawker users** toggle in **Settings → Chat & Appearance** (enabled by default).
- **"What's New" dialog on updates** (#130):
  - Added a standalone centered **What's New** dialog (`UI/WhatsNewView.lua`) with a version selector dropdown, backed by a semver-sorted registry (`Core/WhatsNew.lua`) and per-release highlight files (`Core/WhatsNew/v*.lua`), that automatically opens once after updating Squawker to a new release (deferred out of combat and never stacked on top of the first-time Welcome screen).
  - Added a **Don't show on future updates** checkbox in the dialog (mirrored as **Show 'What's New' dialog on updates** in **Settings → Window & Blizzard UI**), a **What's New** button in Settings, and `/squawk whatsnew` (alias `/squawk changelog`) to revisit release highlights anytime.
- **Expanded Party/Raid leader controls & per-fight archived stats** (#98):
  - Added **Remove from Party / Raid** (`C_PartyInfo.UninviteUnit`) to the Party Roster member right-click menu for group leaders (and raid assistants removing non-officers).
  - Added **Start Role Poll** (`InitiateRolePoll`) to the Party **Group** menu and the right-click menu on the Party **Ready** button.
  - Preserved up to 15 individual encounter/pull splits from `C_DamageMeter` when archiving a party run, enabling the **Combat Session** dropdown on archived Party Stats tabs to review individual boss fights and spell breakdowns after a run ends.
- **Responsive vertical/horizontal chat layout & dynamic multi-monitor window bounds** (#126):
  - Raised Squawker's resize ceiling to `4096×4096` and clamped resize bounds dynamically against the larger of `UIParent` and `GetPhysicalScreenSize() / effectiveScale` (updating live on `DISPLAY_SIZE_CHANGED` / `UI_SCALE_CHANGED`), so Offhand setups where `UIParent` is constrained to the primary landscape monitor can still stretch Squawker across the full height of a tall portrait secondary monitor.
  - Added border/corner resize handles on all edges (`TOP`, `BOTTOM`, `LEFT`, `RIGHT`, `TOPLEFT`, `TOPRIGHT`, `BOTTOMLEFT`) in addition to the bottom-right grabber, plus `/squawk reset`, so tall windows can always be resized even when the bottom corner is off-screen. Edge/corner resize handles automatically lock during combat to prevent accidental clicks, while keeping the explicit bottom-right resize icon available.
  - Added a **Chat Layout Mode** setting (**Settings → Window & Blizzard UI**) with **Auto (Responsive)**, **Horizontal (Side-by-Side)**, and **Vertical (Stacked)** options:
    - In tall portrait proportions (or Vertical mode), the channel/DM sidebar stacks cleanly above a full-width chat stream with proportional height (`120–260px`) and up/down collapse chevrons.
    - In wide landscape windows (`>= 880px`), the side-by-side sidebar scales smoothly up to `240px` wide.
  - Capped standalone Player Profile height syncing at `760px` so tall portrait Squawker windows don't over-stretch the profile card.
- **Insert Link picker & drag-and-drop linking** (#120):
  - Added a dark-themed chain-link icon button (`link.tga`) to the chat compose bar (with an active highlight while open) that opens a searchable popover with **Quests**, **Bags** (deduplicated with stack counts), and **Equipped** tabs with live item counts, plus one-click **Location** (`Zone (X, Y)`) and active **Map Pin** buttons. Supports cross-tab search auto-switching, skipping empty tabs on open, `Up`/`Down` arrow selection with row highlighting, `Enter` to insert, `Tab` to switch tabs, `Shift+Click` / `Shift+Enter` multi-insert with confirmation feedback, and item/quest tooltips on hover.
  - Added drag-and-drop linking onto the compose input so dragging items, spells, merchant items, or mounts onto the chat box highlights the border and inserts their hyperlink directly.

### Changed
- **Compact Party & Raid controls**:
  - Folded **Start Ready Check**, **Pull Countdown** (one-click 10s plus `5s` / `15s` / `Cancel` submenu), and **Share Quests** into the Party header **Group** dropdown menu so the **Chat | Roster | Loot | Stats | Awards** sub-tab bar keeps full width without extra right-side buttons on Chat and Roster.
  - Combined the Party **Roster** tab's stacked leader settings bar and invite bar into a single slim row with inline player invite and a **Rules** dropdown menu for Loot Method, Loot Threshold, Raid/Party conversion, and two-step **Reset All Instances**.
- **Hide title-bar close (`x`) button when Blizzard chat is hidden** (#145): hid the main Squawker window's top-right `x` close button (and shifted the `-` minimize and gear settings buttons flush to the right edge) whenever **Hide Blizzard default chat frame** is enabled so players don't accidentally close their only visible chat window, updating live when toggled in Settings or via **Use Recommended Settings**.
- **Wider Settings pane layout** (#119): widened Settings max content width to 560px so larger monitors are used comfortably.

### Fixed
- **Immediate final coloring on sent messages** (#146):
  - Removed the dimmed placeholder color (`#b5aea0`) and simplified prefixes on optimistic pending sends in `Chat/Messages.lua` and `Chat/Compose.lua`, matching confirmed sender names/classes (`Store.FindPlayerByGUID` / `UnitClass` fallback), DM and Battle.net `"You"` colors (including synced Blizzard `ChatTypeInfo` whisper colors), `#Local` `[Yell]` red coloring, zone prefixes, and Party/Raid/Instance tags immediately on Enter so server echo reconciliation produces zero color flash.
  - Added optimistic local echo with immediate channel coloring and server-echo reconciliation to **Social → Guild → Chat** (`Social/GuildChatTab.lua`).
- **Responsive layout across all tabs & Party sub-tabs** (#119):
  - Fixed `ChatWindow.OnSizeChanged` skipping non-Chat Party sub-tabs (**Roster**, **Loot**, **Stats**, **Awards**), which left member cards, rows, bars, and scroll areas stuck at their pre-resize width when resizing the window.
  - Tracked window resize state across tabs so inactive tabs (**Analytics**, **Social**, **Guild**, **Settings**, **Chat**) automatically relayout when activated after a resize, and clamped vertical scroll in **Social**, **Guild**, **Guild Bank**, and **Player Profile** when resizing.
  - Tiled the title bar marble background properly (`SetHorizTile`/`SetVertTile`) so it no longer stretches at wide dimensions, and capped the **Analytics** channel dropdown width so channel names stay close to their mute/hide controls.
  - Prevented narrow-width overlaps in the title bar nav tabs, Chat header search box, Party sub-tab bar, Party leader controls, Guild Bank tab strip, and Social footer/hint text; fixed compact chat header title centering and Lua `0 or fallback` width/height bugs on unmeasured panes.
- **Static analysis bug fixes** (#123):
  - Fixed default spoken-language selection in the chat compose menu and disabled context-menu row click handlers where Lua `a and nil or b` always fell through to the non-nil branch.
  - Fixed secret-value check ordering in pending message rendering and live unit GUID lookups so potentially secret values are never compared before checking `Util.HasSecret`/`hasanysecretvalues`.
  - Fixed `WhoInfo` secret checking to inspect `fullGuildName` instead of nonexistent `guild`, and inferred BattleTag friend-invite labels from `accountName` when `C_BattleNet.GetFriendInviteInfo` does not provide `isBattleTag`.

## [1.2.0] - 2026-12-09

### Added
- **Auto-accept quests shared by party**: added an optional **Auto-accept quests shared by party** toggle (in **Settings → Party & Group** and the Party **Quests** menu) that automatically accepts quests and escort confirmations shared by party or raid members (hold **Shift** to bypass).
- **Smart retry queue for Share All Quests**: when sharing multiple quests with your party, quests that bounce because a party member is busy (`"<Name> is busy"`) are automatically queued and retried shortly afterward.

### Changed
- **Reorganized Settings sections**: grouped Settings into five clearer sections (**Chat & Appearance**, **Alerts & Filters**, **Party & Group**, **Window & Blizzard UI**, and **Storage & Data**), and surfaced **Auto-reset party stats on new instance** under **Party & Group**.
- **Decluttered Party header (`Group` menu & collapsible filter)**: combined the Party header's `Voice`, `Reset`, and `Leave` buttons into a single compact **Group** dropdown menu (keeping quick `Mute`/`Deaf` controls visible only while connected to voice), and collapsed the Party Chat filter box into a magnifying-glass icon button that expands on click and collapses when cleared.

### Fixed
- **Chat header alignment & filter sizing**: sized the chat header filter box dynamically based on the active thread title and visible right-side action buttons so longer titles are no longer truncated, and aligned top-row header controls to a uniform 20px height without crowding the subtitle line.

## [1.1.0] - 2026-12-07

### Added
- **Feature-rich Guild Hub (`Roster | Chat | Bank | Info`)** (#90): upgraded the **Social → Guild** tab into a four-view guild hub:
  - **Roster:** added sort options (`Rank`, `Name`, `Level`, `Zone`, `Last Online`), offline "last online" durations, and permission-gated officer actions (`Promote`, `Demote`, and two-step confirmed `Remove from Guild`).
  - **Chat:** embedded live **Guild** and **Officer** chat with inline compose, Shift-click item linking, compose history, clickable links, and a quick **Open in Chat** button.
  - **Bank:** added a Guild Bank viewer (items across tabs with search and tooltips, guild gold balance, and Money/Item transaction logs) that updates live at a vault and automatically caches a read-only snapshot for browsing anywhere.
  - **Info:** added an **Info** view displaying the full Message of the Day and Guild Information (with officer editing) alongside the **Guild Event Log**.
- **Party Chat sub-tab unread indicator**: when a party message arrives while another party sub-tab (Roster, Loot, Stats, Awards) is open, the **Chat** sub-tab now blinks and shows an unread count (`9+` past nine, when there is room) until you switch back to it.
- **Expanded chat event capture**: added `#Rewards` capture for currency gains (`CHAT_MSG_CURRENCY`) and `#System` capture for whisper-ignore rejections (`CHAT_MSG_IGNORED`), offline Battle.net whisper notices (`CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE`), nearby achievements (`CHAT_MSG_ACHIEVEMENT`), tradeskill/opening output (`CHAT_MSG_TRADESKILLS`, `CHAT_MSG_OPENING`), chat restriction/filter warnings (`CHAT_MSG_RESTRICTED`, `CHAT_MSG_FILTERED`), and notable channel notices (`CHAT_MSG_CHANNEL_NOTICE`).
- **Search on Character DMs & Party Chat**: enabled the conversation filter box on Character DMs and the Party **Chat** sub-tab (matching Battle.net DMs and Channels).
- **Native `/bg`, `/who`, and `/inv` slash commands**: added `/bg <msg>`, `/who <query>`, and `/inv <name>` / `/invite <name>` support directly in Squawker's compose box.
- **Profile Battle.net Whisper for offline characters**: clicking **Whisper** on a Player Profile whose character is offline now opens a Battle.net DM when that friend is online on Battle.net.

### Fixed
- **Say vs. Yell distinction in `#Local` and `All Chat`**: preserved Yell metadata on recorded `CHAT_MSG_YELL` messages so yells keep their red `[Yell]` tag and coloring after echo instead of rendering like Say.
- **Cross-realm social actions & Party promotion**: preserved `-Realm` suffixes for cross-realm whispers, party invites, and ignore toggles, and normalized realm spaces consistently in Party leader/assistant promotion.
- **Compose leading `/` after shorthands & partial multi-chunk sends**: allowed message bodies beginning with `/` after explicit shorthands (e.g. `/g /r/wow`), and preserved unsent text in the compose box with a warning if a multi-part (>255 byte) send fails partway through.
- **12.0 secret-value, combat-lockdown, and link-parsing hardening**: guarded `SetIgnoreParentAlpha`, `damageMeterEnabled` CVar updates, `CVAR_UPDATE`, `Ambiguate`, and group leader/assistant/loot-method checks against combat lockdown and secret values; switched Guild/Friends cache builders to per-field secret guards so one secret optional field no longer drops an entire row; parsed modern `|cnIQ<N>:` item links in Guild Bank; and filtered system/roll/loot notices cleanly in Party Awards.
- **Battle.net multi-account, flavor, and offline-status handling**: selected the best online matching-flavor WoW game account for Battle.net friends, prevented cross-flavor party invites across different WoW versions, and added an in-game AFK/DND fallback when Battle.net is disconnected.
- **Party Awards rename leftover**: renamed the `"Chief Yapper"` award display title to `"Chief Squawker"` to match its `"chief_squawker"` ID.
- **Concurrent Home vs. Instance group separation** (#95): tracked Home (`LE_PARTY_CATEGORY_HOME`) and Instance (`LE_PARTY_CATEGORY_INSTANCE`) groups independently so queuing into a dungeon or battleground no longer clobbers an active Home party, routed `/i` vs. `/p` messages and Leave actions to the appropriate party category, and handled `LEAVE_PARTY_CONFIRMATION`.
- **Localized loot and `/roll` chat parsing** (#96): derived Lua patterns (supporting reordered `%N$s`/`%N$d` positional specifiers) from Blizzard's localized `LOOT_ROLL_*`, `LOOT_ITEM*`, and `RANDOM_ROLL_RESULT` global strings with English fallbacks so non-English clients capture loot rolls, winners, receipts, and `/roll` results.
- **Hidden addon channel notices** (#102): filtered `CHAT_MSG_CHANNEL_NOTICE` events through `Util.IsHiddenAddonChannel()` so background addon sync channels (e.g. `CKH1L...`) no longer spam `Left channel:` / `Joined channel:` entries in `#System` and `All Chat`.
- **City tradeskill/opening system spam** (#105): restricted `CHAT_MSG_TRADESKILLS` and `CHAT_MSG_OPENING` capture to the local player's own crafts and openings (using sender identity, localized Blizzard first-person globals, and English fallbacks) so nearby players crafting in cities no longer flood `#System` and `All Chat`.

### Changed
- **Social left sidebar navigation**: replaced the stacked horizontal sub-tab bars in **Social** (`Friends | Guild | Requests | Ignore`) and **Guild** (`Roster | Chat | Bank | Info`) with a single grouped left sidebar (`People` and `Guild`) matching the **Chat** tab, with the presence status selector anchored at the bottom of the rail.
- **Scalable player retention & cached Analytics totals** (#97): indexed message-bearing players so `PruneGlobalMessageCap` skips historical zero-message records, safely pruned long-inactive low-count passersby (90+ days, ≤3 messages, no stored history/whispers/Battle.net link) on startup, memoized `Store.GetMessageTotals()` with invalidation on new messages and mute toggles, and excluded muted-channel-only players from `GetZonesBreakdown()`.

## [1.0.1] - 2026-12-06

### Changed
- **Renamed addon to Squawker**: renamed from Yapper to **Squawker** (`Squawker.toc`, `SquawkerDB`, `/squawk` slash command, and `SQUAWKER_*` keybindings) to avoid naming/folder collisions on CurseForge.
- **Standalone centered Welcome dialog with "Use Recommended Settings"**: moved the first-time Welcome & Quick Setup screen into its own centered modal-style window (`SquawkerWelcomeFrame`, separate from the main window) and added a one-click **Use Recommended Settings** preset (shows the minimap button, docks the main window to the bottom-left corner, enables Enter/Slash/Reply capture, and hides Blizzard's default chat frame and Damage Meter while keeping recording active).

### Fixed
- **First-time Welcome screen dismissed during login**: deferred opening the Welcome screen until `0.5s` after `PLAYER_ENTERING_WORLD` (instead of during `ADDON_LOADED` on the loading screen) and ignored `UIParent`-hidden `OnHide` events so Blizzard's loading-screen `CloseAllWindows()` / `UIParent` transitions can no longer auto-dismiss Welcome before you enter the world.

## [1.0.0] - 2026-12-05

First stable **1.0.0** release of **Squawker** for World of Warcraft: Forever (`Interface: 16001`)!

### Highlights
- **Complete Two-Pane Chat Client**: Persistent channels (`All Chat`, `World`, `Trade`, `Guild`, `Officer`, `#Rewards`, `#System`), two-way character & Battle.net DMs, optimistic local echo, drag-and-drop sidebar reordering, collapsible compact mode, priority unread pulse, zone & shard dividers, spam folding, keyword watchlists & public topic filters, `Tab` whisper-target autocomplete, and native WoW Keybindings UI support.
- **Integrated Party & Raid Hub**: Live and archived group threads with **`Chat | Roster | Loot | Stats | Awards`** sub-tabs — featuring live `C_DamageMeter` combat stats with spell breakdowns and out-of-zone hints, role-normalized **Run MVP** & combat/cheeky **Awards**, Need/Greed/Pass roll histories, Blizzard Party Voice controls, ready checks, pull timers, quest sharing, and a whole-party header **Reset** button.
- **Social Hub (`Friends | Guild | Requests | Ignore`)**: Unified Character & Battle.net friends with pinned favorites, presence status & broadcast bar, and a full searchable Guild roster with MOTD, online/offline toggle, and permission-gated invites & note editing.
- **Analytics & Player Profiles**: Server chat leaderboards (`Msgs`, `Words`, `Recent`), zone breakdowns, clickable Alliance vs. Horde split bar, and draggable player dossiers.
- **Onboarding & Documentation**: First-time Welcome & Quick Setup screen, comprehensive Settings panel, 12.0 secret-value & combat-taint safety throughout, and updated documentation in `README.md`.

## [0.8.0] - 2026-12-05

### Added
- **Whole-party `Reset` button in Party header**: moved `Reset` from the Party **Stats** toolbar up to the Party header (next to `Leave`), allowing a quick double-click (`Sure?`) to reset the entire run's combat stats, loot, and Awards/MVP cutoff while keeping Party Chat history intact, plus a right-click menu for granular resets (*Combat Stats Only*, *Loot Only*) and the *Auto-reset on New Instance* toggle.
- **Out-of-zone party stats hint**: the Party **Stats** tab now displays a subtle hint whenever online party members are in a different zone/instance, clarifying that WoW only records combat stats when fighting together.
- **Optimistic local echo for sent messages**: pressing `Enter` to send in any channel, DM, Battle.net DM, or Party/Raid thread now displays your message immediately in the chat stream at subtle pending opacity and seamlessly reconciles it when WoW's server echo arrives (eliminating the perceived server round-trip pause, with automatic 5s expiry if the server drops a message).
- **Drag-and-drop sidebar reordering** (#75): drag section headers (`WORLD`, `TRADE`, `DIRECT MESSAGES`, `PAST PARTIES`) to reorder sidebar sections (keeping **All Chat** and active **Live Group** pinned at the top), and drag channel rows to reorder channels within or across `WORLD` and `TRADE` with a floating ghost pill, gold insertion line, edge auto-scroll, persistent ordering in `SquawkerDB`, and a right-click **Reset Sidebar Order** action.
- **Collapsed `Chat` tab priority pulse** (#73): when Squawker is collapsed/minimized to its title bar, the **`Chat`** tab now smoothly pulses gold whenever an unread priority message is waiting (Character/Battle.net DM, Party/Raid/Instance chat, or unmuted Guild/Officer chat) until all priority threads are marked as read by any means (zero `OnUpdate` overhead when idle).
- **Zone-change dividers & live location cues for zone-scoped channels** (#69): location/instance-based channels (`General`, `LocalDefense`, and `Local`) now display the active zone right in the channel header (`# General · Westfall`) and compose bar placeholder (`Message #General - Westfall (Enter to send)...` / `Say in Westfall...`), and insert green horizontal **`Entered <Zone>`** dividers in the message stream whenever messages transition across zones or immediately as a live footer when you travel into a new zone/instance.
- **Social tab with Guild roster** (#65): renamed the top-level **Friends** tab to **Social** (`Chat | Social | Analytics`), consolidated `src/Friends/` into `src/Social/` (`Social/FriendsActions.lua`, `Social/GuildActions.lua`, `Social/SocialView.lua`), renamed keybinding `SQUAWKER_OPEN_FRIENDS` → `SQUAWKER_OPEN_SOCIAL` (*"Open Social"*), and added a **Guild** sub-tab (`Friends | Guild | Requests | Ignore`) featuring live guild name/online counts, MOTD banner, searchable roster (by name, class, rank, zone, public/officer note), `Show Offline` toggle (defaulting to online-only), one-click DM & party invite, permission-gated `+ Invite` and public/officer note editing, and an **Open Guild Roster...** shortcut in `#Guild` chat's `Online (N)` menu.
- **First-time install Welcome / Quick Setup screen** (#61): brand-new installs now open Squawker once on a compact **Welcome** screen (`UI/WelcomeView.lua`) with live Quick Setup toggles (**Hide Blizzard default chat frame**, **Capture Enter, `/` & Reply keys**, **Hide Blizzard Damage Meter**, plus inline Blizzard General Chat health check with one-click **Fix**), quick-start tips, and **Get Started** / **Open Settings** actions. Dismissing via **Get Started**, **Open Settings**, switching tabs, closing the window, or pressing `Esc` marks `welcomeSeen = true` account-wide so it won't prompt again (existing installs upgrading from prior versions are automatically marked seen); revisit anytime via **Show Welcome** in **Settings**.
- **Settings 1.0 polish**: added a **Reset Window Position & Size** button under **Settings → Interface** (recentering Squawker, unlocking the window, and resetting Player Profile & minimap positions without wiping saved chat history), exposed the **Show Battle.net friend online/offline notices** checkbox in Settings, and auto-saved **Watch Keywords** and **Filter Keywords** on focus loss (`OnEditFocusLost`).
- **Bare channel-switch shorthands & sidebar `View Awards`**: submitting bare `/s`, `/y`, `/p`, `/ra`, `/rw`, `/i`, `/g`, `/o`, `/1`–`/20`, `/w <player>`, or `/r` (with no message) in Squawker's compose bar now switches Squawker's sticky send target / matching thread or opens the DM directly instead of falling through to Blizzard's chat box, and right-clicking a Party/Raid thread in the sidebar now includes **View Awards**.
- **Party `Awards` & Role-Normalized MVP tab**: added a 5th Party/Raid sub-tab (`Chat | Roster | Loot | Stats | Awards`) that crowns a role-normalized **Run MVP** (scoring Tanks, Healers, and DPS fairly across Role Impact, Mechanics & Utility, and Survivability, with automatic role inference when group roles aren't assigned), showcases combat & cheeky run awards (*Heavy Hitter*, *Lifesaver*, *Iron Wall*, *Shut It Down*, *Squeaky Clean*, *Untouchable*, *Floor Inspector*, *Fire Enthusiast*, *Loot Goblin*, *Lucky Roller*, and *Chief Yapper*), displays role-normalized MVP standings with hover score breakdowns, works seamlessly on both live groups and archived **Past Parties**, and includes a one-click **Announce** (or **Copy**) button to share the recap in party/raid chat.
- **Hide Blizzard Damage Meter (keep recording)**: added a **Hide Blizzard Damage Meter (keep recording)** option under **Settings → Interface** that keeps the `damageMeterEnabled` CVar enabled so Squawker's Party Stats always record while making Blizzard's on-screen `DamageMeter` / `DamageMeterSessionWindow*` frames invisible and click-through (combat-safe via alpha/mouse hooks, and temporarily visible while Edit Mode is open).

### Fixed
- **Duplicate self/member entries in Party sidebar**: fixed `dedupePartyMembers()` to pass member GUIDs directly to `Util.IsSelfPlayer` and merge duplicate party entries sharing the same full display name (e.g. realm-suffix or missing-GUID variants).
- **Compose bar & `#Guild` typing lag** (#71): eliminated per-keystroke `EditBox:SetPoint` layout invalidation and trim overhead in `updateComposeCounter` for messages under 200 bytes, skipped redundant `RenderSidebar()` on compose focus when no unread counts were cleared, and avoided full `GUILD_ROSTER_UPDATE` chat redraws while typing in `#Guild` unless the Social tab is open or guild online/total/MOTD header state actually changed.
- **Double `/` when pressing `/` after expanding a collapsed window** (#67): prevented WoW's same-frame `WM_CHAR` `'/'` event from appending a second slash after `SquawkerChatSlashFocusBtn` focuses the compose box and pre-fills `"/"`, while preserving deliberate `//` typing and custom `OPENCHATSLASH` keybinds.
- **Aligned `#Rewards` (formerly `#Combat`) & `#System` event routing and labels** (#63): routed `CHAT_MSG_LOOT`, `CHAT_MSG_MONEY`, and `CHAT_MSG_COMBAT_FACTION_CHANGE` (reputation) into the read-only rewards/progression feed (`db.combatMessages`) alongside XP, honor, and misc combat info; renamed the display label from `#Combat` to `#Rewards` (keeping the internal `Combat` channel key for backwards compatibility with saved mute/thread state); added reputation coloring (`rep`) to `COMBAT_KIND_COLORS`; and aligned all header subtitles, compose bar text, empty states, and sidebar tooltips across `#Rewards` and `#System`.
- **12.0 secret-value & combat-taint hardening**: checked `hasanysecretvalues` before string comparison in `Store.SyncEncounterLootDrop` (and guarded `lootListKey` in `LOOT_HISTORY_UPDATE_ENCOUNTER`); guarded `EnableMouse`, `EnableMouseWheel`, `SetHyperlinksEnabled`, and recursive Blizzard Damage Meter child walks behind `InCombatLockdown()` (deferring non-alpha visibility changes until `PLAYER_REGEN_ENABLED`); and wrapped `RandomRoll`, `EMOTE`, `DoEmote`, and third-party `SlashCmdList` handlers in `pcall`.
- **`/r` Battle.net & pinned-DM routing, `Theme.GOLD`, and `#Combat` menu**: fixed `/r` / `/reply` to send via `SendBNetWhisper` for Battle.net DMs and pick the most recent DM instead of pinned DMs; fixed undefined `Theme.GOLD` (`nil` → `Theme.TEXT_GOLD`) in spoken-language and Guild Online pagination menus; and fixed right-clicking `#Combat` lines showing `#System` as the menu title.
- **Hot-path chat refresh & render throttling**: routed combat XP/honor, boss emote, BG alert, system, and guild notice events through the `0.10s` UI refresh throttle instead of forcing synchronous full chat refreshes on every event, throttled `DEFAULT_CHAT_FRAME:AddMessage` capture refreshes to `REFRESH_THROTTLE_SECONDS`, and hoisted `Store.GetActiveAlertKeywords()` out of the 140-row message render loop.
- **Settings scroll height clipping bottom buttons**: computed the Settings pane scroll height dynamically from the laid-out controls (`lowerContentBaseY + resetRowBottom + bottomPadding`) instead of using a hardcoded `BASE_CONTENT_HEIGHT`, so the **Reset Session** and **Reset All Data** buttons are no longer clipped at the bottom when scrolled all the way down.
- **Uncommon+ party loot storage & quality-aware pruning**: party loot now stores only Uncommon (green) or higher drops (switching the Loot tab filter cycle to `Uncommon+` / `Rare+` / `Epic+`), raises `MAX_PARTY_LOOT` to `200`, evicts the oldest lowest-quality item first so Rare/Epic drops are never pushed out by lower-quality drops, and improves uncached item quality resolution via `C_Item.GetItemQualityByID` and `GetLootRollItemInfo`.
- **Active party preserved across WoW quit & rejoin**: stopped calling `Store.SyncActiveParty()` prematurely during `ADDON_LOADED` (before WoW finishes hydrating group state on login) and deferred initial-login archiving by 2s in `PLAYER_ENTERING_WORLD` when `IsInGroup()` is still `false`, preventing Squawker from archiving a still-live party and creating a duplicate empty thread on relog.

### Changed
- **Streamlined slash commands**: reduced `/squawk` (and `/squawker`) down to `/squawk` (toggle window), `/squawk settings` (with `options`/`config` aliases), and `/squawk help` (`?`), removing legacy chat-printing analytics commands (`top`, `who`, `factions`, `zones`) and UI-redundant subcommands (`chat`, `friends`, `analytics`/`stats`/`meter`, `party`, `loot`, `show`, `hide`, `minimap`, `reset`).
- **Polished Chat channels sidebar**: aligned all channel, `All Chat`, and DM labels on a single vertical left gutter; replaced the full-row unread tint, shifting dot, and bordered gold badge boxes with a flush left-edge unread pip, crisp white unread labels, and softer borderless count pills; added subtle hairline dividers and spacing between sections; replaced ASCII `*`, `v`, and `-` glyphs with circular status dots and rotated WoW chevron arrows; and inset active/hover row highlights with a slimmer scrollbar.
- **Native WoW icons for UI controls**: replaced ASCII `v`, `<`/`>`, `x`, and `+` glyphs with shared WoW icon textures across dropdown chevrons (Analytics & Settings), the Chat sidebar collapse toggle (now a flat dark-gold chevron button with unread count), search/filter clear buttons, and the Friends `Add` button, and replaced the `[L]` / `*` party leader prefix on the Party Roster page with the native WoW crown icon (`UI-Group-LeaderIcon`).

## [0.7.0] - 2026-12-04

### Added
- **WoW Keybindings UI integration (`Bindings.xml`)** (#35): added `src/Bindings.xml` and `Core/Bindings.lua` exposing a **Squawker** category in WoW's native Keybindings UI with combat-safe bindings for **Toggle Squawker Window**, **Minimize / Expand Squawker**, **Open Chat**, **Open Friends**, **Open Analytics**, and **Jump to Next Unread Thread** (prioritizing Direct Messages, then Party/Raid, then Channels, excluding muted channels), plus static XML validation in `scripts/test.ps1`.
- **Font family, text outline/shadow, & Blizzard channel color sync** (#41): added **Font Family** (Friz Quadrata, Arial Narrow, Morpheus, Skurri, plus optional `LibSharedMedia-3.0` fonts), **Text Outline / Shadow** (`None`, `Shadow`, `Outline`), and **Sync channel colors with Blizzard** (`ChatTypeInfo`, with live `UPDATE_CHAT_COLOR` updates and fallback to Squawker defaults) under **Settings → Squawker Chat**, updating the chat stream, sidebar, compose input, and DMs live without `/reload`.
- **Unfocused / idle auto-fade opacity & combat auto-collapse** (#36): added an optional **Idle / Unfocused Opacity** stepper (`Off` or `20%–90%`) in **Settings → Interface** that smoothly fades Squawker when the mouse is away and no Squawker input is focused (immediately brightening on hover or input focus, with zero idle `OnUpdate` overhead when `Off`), plus an **Auto-collapse window in combat** toggle that safely minimizes Squawker on `PLAYER_REGEN_DISABLED` and restores it on `PLAYER_REGEN_ENABLED` without overwriting saved collapse preferences.
- **Collapsible Chat sidebar for compact mode** (#38): added a compact `<` / `>` toggle button in the Chat conversation header that collapses the left sidebar to give the message stream and compose bar full width, displays a gold unread count badge (`> N`) when other threads have unread messages, and persists its state in `SquawkerDB`.
- **Whisper target `Tab`-autocomplete in compose** (#39): typing `/w `, `/whisper `, `/tell `, or `/t ` followed by a partial player name and pressing `Tab` (or `Shift+Tab`) now autocompletes and cycles through matching player names in priority order (current party/raid members → online character friends & guildmates → recent character DM partners & recent chatters in `Store`), while preserving existing `Tab` send-target and DM cycling for all other messages.
- **UI interaction sound effects** (#42): added native WoW `SFX` interaction sounds across Squawker (opening/closing/collapsing the main window, Player Profile drawer, and dialogs; switching tabs; clicking buttons, checkboxes, menus, and sidebar threads/sections) via `ns.UISounds` and `Util.PlayUISound`, with a **Play UI interaction sounds** toggle in Settings (enabled by default).
- **Lock Window toggle** (#34): added a **Lock window position & size** option under **Settings → Interface** that disables title-bar dragging and hides the resize grip (persisted in `SquawkerDB` across `/reload`).
- **Sidebar & menu quick actions** (#37): added right-click **Mark All as Read** on **All Chat**, **New Direct Message…** on the **Direct Messages** section header, and **View Combat Stats** on Party/Raid thread context menus.

### Fixed
- **Dropdown / select menus scrolling outside the window**: enabled mouse-wheel capture on the context menu overlay (`SquawkerContextMenuCatcher` dismisses on scroll, `SquawkerContextMenuFrame` absorbs wheel input) and closed open menus when scrolling Settings or `CreateScrollPane` views so anchored dropdowns can no longer drift outside the main window; also anchored the Settings Alert Sound and Timestamps dropdowns to their buttons and deduplicated built-in vs `LibSharedMedia-3.0` font labels/paths (`Morpheus`, `Skurri`).
- **Friends presence status reading & switching**: fixed `Actions.GetSelfPresenceStatus()` to unpack the real 8-value `BNGetInfo()` tuple (`isAFK` at slot 5, `isDND` at slot 6, `appearOffline` at slot 8 instead of slots 10–12), updated `Actions.SetSelfPresenceStatus()` to only invoke the `C_BattleNet.Set*` transitions that actually need to change (preventing same-frame Battle.net RPC races), and listened for `PLAYER_FLAGS_CHANGED` on `"player"` to keep the status button synced.
- **Live `#System` updates for `/dump` & `print()`**: `Actions.HandleDefaultChatAddMessage()` now calls `ChatWindow.OnNewMessage("channel:System", true)` so `/dump` and addon `print()` output renders immediately while viewing `#System` without needing to switch threads.

### Changed
- **Wider Chat filter input & cleaner search boxes**: scaled the per-thread Chat filter box dynamically with the conversation header width (140–280 px, 22 px tall, instead of a fixed 124×20 px) so the `"Filter (-exclude)..."` placeholder and longer queries no longer truncate; updated `Widgets.CreateSearchBox` to span the full right edge for placeholder text while the clear button is hidden and raised the query limit to 128 characters.
- **Aligned Friends header controls**: standardized the right-column action buttons (`Online` status, `+ Add`, `Hide/Show Offline`, and `Ignore`) in the Friends tab to a uniform `92` px width so all right-side buttons and adjacent input fields align cleanly.

## [0.6.0] - 2026-12-03

### Added
- **`Friends` tab (`Chat | Friends | Analytics`, `/squawk friends`)**:
  - Unified Character (`C_FriendList`) and Battle.net (`C_BattleNet`) friends roster grouped into **Online** and **Offline** sections with live online/pending-invite counts on the tab, search, `Hide Offline` toggle, **Pin to Top / Unpin** favorites (with gold pushpin icons, saved account-wide), one-click **DM** (opens straight in Squawker Chat) and **Inv** buttons, and right-click context menus (**Direct Message**, **Invite to Party**, **View Profile**, **Pin to Top/Unpin**, **Edit Friend Note**, and confirmed **Remove Friend**).
  - **`+ Add` Friend** dialog supporting both Character names and `BattleTag#1234` invites, **Presence Status** switcher (**Online / AFK / DND / Appear Offline**), and **Battle.net Broadcast** message bar.
  - **`Requests`** sub-tab for accepting/declining incoming Battle.net friend invites, and **`Ignore`** sub-tab for adding/removing ignored players.
  - **Friend actions everywhere**: added `+Friend` / `Unfriend` button to the **Player Profile** action bar and `Add Friend` / `Remove Friend` / `Edit Friend Note` / `Invite to Party` / `Ignore Player` entries to Chat message, DM sidebar, and Party Roster right-click menus (and fixed right-clicking a player name in chat to open the context menu instead of jumping straight to DM), plus Battle.net friend online/offline notices in `#System`.
- **Compose `/1`–`/9` and `/r` shorthands**: Squawker's compose box now executes numbered channel commands (`/1`–`/20`) and `/r` / `/reply` (replying to the last tell target or most recent DM) natively.
- **Inline raid target icons** (#11): chat streams and Player Profiles now render `{rt1}`–`{rt8}`, `{star}`, `{circle}`, `{diamond}`, `{triangle}`, `{moon}`, `{square}`, `{cross}`/`{x}`, `{skull}`, and localized `ICON_TAG_LIST` tags as inline WoW raid target textures while preserving clean copy text and hyperlinks.
- **AFK / DND auto-replies & `/afk`/`/dnd`** (#12): captures `CHAT_MSG_AFK` and `CHAT_MSG_DND` auto-replies inline in the matching player's DM thread (session-only, without polluting Analytics), and executes `/afk`/`/away` and `/dnd`/`/busy` natively from the compose box.
- **`Tab` target cycling & Reply quick-jump** (#13): pressing `Tab` (or `Shift+Tab`) in the compose bar cycles send targets in `All Chat`, toggles `Say`/`Yell` in `#Local`, toggles `Raid`/`Raid Warning` for raid leaders/assistants, and cycles recent DM threads; when key capture is enabled, pressing WoW's configured Reply keybind (`REPLYMESSAGE`, default `R`) jumps straight into the most recent incoming whisper thread.
- **Addon `print()` / `DEFAULT_CHAT_FRAME` capture** (#14): when **Hide Blizzard Default Chat Frame** is enabled, non-chat messages written to `DEFAULT_CHAT_FRAME:AddMessage` (such as `/dump`, third-party addon output, and Squawker's own `Util.Print` feedback) are captured into `#System` without duplicating native chat events.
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
- **Popup & dropdown dismissal**: pressing `Esc` with a context menu or the Analytics channel dropdown open now closes that menu instead of collapsing Squawker, and the Analytics channel dropdown now closes when clicking outside it.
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
- **Minimized `Enter` key behavior**: pressing `Enter` while Squawker is minimized now expands the window to the `Chat` tab without auto-focusing the compose input; a second `Enter` (or `Enter` while already expanded) focuses the compose box.
- **`/` key capture**: when Enter capture is enabled, pressing `/` now opens and focuses Squawker's compose input pre-filled with `/` instead of opening Blizzard's default chat box (protected Blizzard commands still hand off cleanly on submit).
- **Party header `Members:` strip**: displays first names only so full 5-player groups fit cleanly on one line.

### Fixed
- **Duplicate `Rolling...` loot rows**: matched `START_LOOT_ROLL` and `CHAT_MSG_LOOT` entries by item ID + name (not just exact hyperlink string, which differs between `|cnIQ*:` and `|cff*` / colon fields) and pruned orphaned pending rows so each drop renders as a single row.
- **Shift-click quest linking**: post-hooked `QuestMapLogTitleButton_OnClick` so Shift-clicking a quest in the Quest Log (`L`) inserts its quest hyperlink into Squawker's focused compose box.

## [0.4.0] - 2026-11-30

### Added
- Two-pane **Chat** client (`All Chat`, channels, two-way character & Battle.net DMs, live/archived party & raid threads with `Chat | Roster | Loot` sub-tabs, Blizzard Party Voice controls, leader tools, ready checks, pull timers, and Need/Greed/Pass loot history).
- **Analytics (Yap Meter)** leaderboards, zone breakdowns, faction split bar, and standalone **Player Profiles**.
- **Settings** panel, minimap launcher button, and 12.0 / Midnight secret-value safety guards.
