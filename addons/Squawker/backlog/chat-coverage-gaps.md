# Squawker Backlog: Chat Coverage Gaps (Raid, Guild, Other Chat Types)

> **Status:** Completed (Archived — all P1/P2 items and G5 shipped; only optional P3 items `R6` and `O5` remain) · **Created:** 2026-11-29 · **Scope:** `addons/Squawker/src`
>
> Squawker's "Party" layer is really a general **Group** layer: it already handles Party, Raid, and Instance chat, rosters, and leader tools. This file tracks the **gaps** found in an audit of raid, guild, and other chat coverage.

## Legend

| Priority | Meaning |
| --- | --- |
| **P1** | Visible gap or likely user confusion; small effort |
| **P2** | Quality-of-life polish; moderate value |
| **P3** | Nice-to-have / situational (mainly matters with Blizzard chat hidden) |

Each item has a checkbox. Tick it when the item ships, and note the PR or commit next to it.

---

## Already Covered (Baseline — No Action Needed)

| Area | Where |
| --- | --- |
| Incoming `CHAT_MSG_PARTY[_LEADER]`, `RAID[_LEADER]`, `RAID_WARNING`, `INSTANCE_CHAT[_LEADER]`, `GUILD`, `OFFICER` | [Events.lua](../src/Core/Events.lua) `SIMPLE_CHAT_EVENTS` |
| Outgoing group routing `INSTANCE_CHAT` → `RAID` → `PARTY` | [Chat/Actions.lua](../src/Chat/Actions.lua) `Actions.SendGroupChat` |
| Raid roster snapshot (`raid1..raid40`), leader/assistant, markers, offline, departed | [Party/Store.lua](../src/Party/Store.lua) `snapshotGroupMembers` |
| Raid-aware leader tools (To Raid/To Party, Promote/Demote Assistant, Master Looter, Ready Check, Pull Timer, Reset Instances) | [Party/Window.lua](../src/Party/Window.lua), [Party/Actions.lua](../src/Party/Actions.lua), [Party/RosterTab.lua](../src/Party/RosterTab.lua) |
| Party/raid Blizzard Voice | [Party/Voice.lua](../src/Party/Voice.lua) |
| `#Guild` auto-listed in sidebar when `IsInGuild()`; Guild/Officer send from compose bar | [Chat/Sidebar.lua](../src/Chat/Sidebar.lua), [Chat/Compose.lua](../src/Chat/Compose.lua) |

---

## 1. Raids

### [x] R1 — Raid Warning is indistinguishable from normal Raid chat · **P1**
- **Today:** `CHAT_MSG_RAID_WARNING` maps to `"Raid"` in `SIMPLE_CHAT_EVENTS` ([Events.lua](../src/Core/Events.lua)), so `/rw` messages render the same as normal raid chat (`[Raid]` tag in [Chat/Messages.lua](../src/Chat/Messages.lua) party render).
- **Proposal:** Record `chatType = "RaidWarning"`, add `ns.CHANNEL_COLORS.RaidWarning` (for example `ff4800`), and render a bold `[RW]` tag in both Squawker - Chat and the Party hub `Chat` tab. Optionally play an alert sound through the existing `ns.AlertSounds`.
- **Acceptance:** A `/rw` from the raid leader shows a distinct `[RW]` tag and color in the live raid thread and is kept in the archived run.

### [x] R2 — Cannot *send* a Raid Warning from Squawker · **P1**
- **Today:** `Actions.GetAvailableSendTargets()` and `Actions.SendGroupChat()` never offer `RAID_WARNING`.
- **Proposal:** When `IsInRaid()` and `Actions.CanManageGroup()` are both true, add a `Raid Warning` target to the All Chat send menu, plus an `RW` toggle or prefix (for example a leading `!rw `) in the live raid thread compose bar.
- **Acceptance:** A raid leader or assistant can send `/rw` from Squawker. The option is hidden for normal raid members and for parties.

### [x] R3 — `MAX_PARTY_MESSAGES = 60` is too small for raids · **P1**
- **Today:** [Constants.lua](../src/Core/Constants.lua) caps every group thread at 60 messages ([Party/Store.lua](../src/Party/Store.lua) `Store.RecordPartyMessage`). A 20–40 player raid exceeds that within minutes.
- **Proposal:** Split the cap into `MAX_PARTY_MESSAGES` (for example 100) and `MAX_RAID_MESSAGES` (for example 300), or make it configurable in Settings → Storage & Data. Update the storage readout and README's "20 archived parties (60 msgs each)" text.
- **Acceptance:** A full raid night keeps a meaningful scrollback. SavedVariables growth stays bounded and is documented.

### [x] R4 — 40-player roster ergonomics · **P2**
- **Today:** [Party/RosterTab.lua](../src/Party/RosterTab.lua) renders one flat list of 48px cards. That works for 5 players, but means a lot of scrolling for 40. The sidebar `Live Group` also lists up to 40 members inline ([Chat/Sidebar.lua](../src/Chat/Sidebar.lua) `appendPartyMembers`), and the thread header shows only the first 12.
- **Proposal:** In raids, group cards by subgroup (`GetRaidRosterInfo` → subgroup 1–8) under collapsible headers, and/or use a compact 22px row mode. Collapse sidebar members by default in raids.
- **Acceptance:** A 40-player raid roster is scannable without excessive scrolling.

### [x] R5 — Blizzard chat health check doesn't audit Raid / Instance / Raid Warning · **P2**
- **Today:** `RECOMMENDED_BLIZZ_MESSAGES` in [Chat/BlizzardChat.lua](../src/Chat/BlizzardChat.lua) only checks `PARTY`. `FixBlizzardChatConfig` *adds* `RAID`/`RAID_LEADER`/`INSTANCE_CHAT*` only as side effects of fixing `PARTY`, and never adds `RAID_WARNING`.
- **Proposal:** Audit `RAID`, `RAID_WARNING`, and `INSTANCE_CHAT` as separate entries (or as a grouped "Group" check that verifies all sub-types).
- **Acceptance:** If Raid is unchecked in Blizzard's General tab, the Settings check and warning banner flag it, and **Fix** restores it.

### [ ] R6 — (Optional) Raid-only leader tools · **P3**
- World markers (`PlaceRaidMarker` / `ClearRaidMarker`), "Everyone is Assistant" toggle, raid-difficulty dropdown. Verify each API in `docs/api.json` first (`.\scripts\query-api.ps1 -Search "RaidMarker"`).

---

## 2. Guilds & Officer Chat

### [x] G1 — `#Officer` discoverability and permission gating · **P1**
- **Today:**
  - [Chat/Sidebar.lua](../src/Chat/Sidebar.lua) auto-adds `Guild` when in a guild but **never auto-adds `Officer`**. It only appears after an officer message gets recorded.
  - `joinedSet["officer"] = true` is set for **every** guild member, not just officers.
  - `Actions.GetAvailableSendTargets()` ([Chat/Actions.lua](../src/Chat/Actions.lua)) omits `Officer` from the All Chat send menu.
- **Proposal:** Gate with `C_GuildInfo.IsGuildOfficer()` (verified present on Forever). If true, auto-add `#Officer` and add the `Officer` send target. If false, keep `#Officer` read-only or hidden.
- **Acceptance:** Officers always see `#Officer` and can post. Non-officers never see a postable Officer channel.

### [x] G2 — Guild/Officer history mixes across alts in different guilds · **P1**
- **Today:** DMs and parties are scoped per character (`ownerGuid`), but `Guild`/`Officer` messages go into the shared realm-wide feed. Alts in **different guilds** end up in one merged `#Guild` stream, and officer chat from one guild shows up on an alt in another guild.
- **Proposal:** Stamp guild messages with an `owner` (as whispers do) **or** with a guild key (`GetGuildInfo("player")` name). Filter `#Guild`/`#Officer` to the current character's guild.
- **Acceptance:** Logging onto an alt in a different guild shows only that guild's history in `#Guild` and `#Officer`.
- **Note:** Officer chat is the most sensitive case. Treat it like whispers (protected from pruning? per-character only?).

### [x] G3 — `#Guild` thread header has no guild context · **P2**
- **Today:** `#Guild` sits under `WORLD` as a plain channel. The `Live Group` thread gets a member strip, but Guild gets nothing.
- **Proposal:** The header shows `<Guild Name>` · `N online` (from the existing guild presence cache in [Social/Presence.lua](../src/Social/Presence.lua)) and the MOTD (`C_GuildInfo.GetMOTD()`). Consider a dedicated `GUILD` sidebar section (Guild + Officer) above `WORLD`.
- **Acceptance:** Opening `#Guild` shows the guild name, online count, and MOTD.

### [x] G4 — Guild MOTD / achievements / login notices not captured · **P3**
- `GUILD_MOTD` event, `CHAT_MSG_GUILD_ACHIEVEMENT`, and guild member online/offline system lines are not shown in `#Guild`.
- **Proposal:** Show the MOTD as a pinned or system line in `#Guild`, and show achievements as muted system lines. Login/logout notices can be optional (noisy).

### [x] G5 — Full Guild hub · **P3** *(Shipped in #90 / PR #92)*
- Implemented a four-view Guild hub (`Roster | Chat | Bank | Info`) inside the **Social → Guild** tab with roster sorting and officer controls, embedded Guild/Officer chat, live + cached Guild Bank viewer with search and logs, and MOTD/Info/Event Log.

---

## 3. Other Chat Types (mostly matters when "Hide Blizzard Default Chat Frame" is on)

> With Blizzard chat hidden, anything Squawker doesn't capture is effectively **invisible** to the user. These items are low priority with Blizzard chat visible, but become **P2** when hiding is enabled.

### [x] O1 — Emotes & skill level ups not captured · **P2**
- `CHAT_MSG_EMOTE` (custom `/me`), `CHAT_MSG_TEXT_EMOTE` (`/wave`, etc.), and `CHAT_MSG_SKILL` (skill level ups) are now captured into a dedicated read-only `#System` channel (`channel:System`, per-character, capped at `MAX_SYSTEM_MESSAGES = 200`), rendered in skill blue / emote orange without polluting Analytics, and merged into `All Chat` unless `#System` is muted.

### [x] O2 — System messages (`/roll`, etc.) not displayed · **P2**
- `CHAT_MSG_SYSTEM` is only used to detect offline-whisper errors ([Events.lua](../src/Core/Events.lua) → `HandleSystemOfflineMessage`).
- **Proposal:** Parse `/roll` results (`RANDOM_ROLL_RESULT` global string pattern) and append them as system lines in the active Party/Raid thread (useful for loot-roll disputes in the Party hub). Consider a lightweight `System` stream for everything else.

### [x] O3 — Battleground system alerts · **P3**
- `CHAT_MSG_BG_SYSTEM_ALLIANCE` / `_HORDE` / `_NEUTRAL` are not captured. Route them into the live Instance/BG group thread as system lines.

### [x] O4 — NPC dialogue · **P3**
- `CHAT_MSG_MONSTER_SAY` / `_YELL` / `_EMOTE` / `_WHISPER` and `CHAT_MSG_RAID_BOSS_EMOTE` / `_WHISPER` are not captured. Boss emotes matter most in raids (mechanic callouts).
- **Proposal:** Route raid boss emotes into the live raid thread. Other NPC chat stays optional or ignored. **Secret-value guard:** NPC/boss names can be secret during encounters (see `AGENTS.md`); guard with `hasanysecretvalues`.

### [ ] O5 — Communities (`C_Club` / `CHAT_MSG_COMMUNITIES_CHANNEL`) · **P3**
- `C_Club` exists on Forever (verified), but Communities usage in Classic-era play is likely low. Track for demand only.

---

## Cross-Cutting Notes

- **Secret values:** Every new event handler must follow the existing `hasanysecretvalues(...)` guard pattern in [Events.lua](../src/Core/Events.lua). Raid encounters are the most likely source of secret names and text (boss emotes, `UnitName`).
- **Chat lockdown:** `C_ChatInfo.InChatMessagingLockdown()` is already respected in `Actions.SendChat`. Raid Warning sending (R2) must go through the same path.
- **API verification:** Before using any API named here, confirm it with `.\scripts\query-api.ps1 -Global <Name>`. Already confirmed: `C_GuildInfo` (incl. `IsGuildOfficer`, `GetMOTD`, `GuildRoster`) and `C_Club`. **Not** present: `C_ChatInfo.CanSpeakInOfficerChat`.
- **Docs:** When shipping any item, update [README.md](../README.md) (feature list and storage caps) and add tests under `tests/` mirroring the touched module.

## Suggested Order

1. **R1 + R2** (Raid Warning receive and send): small, high-visibility.
2. **R3** (raid message cap).
3. **G1 + G2** (Officer gating, per-guild scoping): correctness and privacy.
4. **R5** (health check), **G3** (guild header).
5. **O1 + O2** (emotes, `/roll`): especially for hidden-Blizzard-chat users.
6. Remaining P3 items as demand appears.
