# Changelog

All notable changes to **Banker** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed
- Placed the **Deposit Matching** bank button cleanly to the left of the bank Search box and raised its frame level above `BankFrame.NineSlice` / `TitleContainer` so it is never hidden behind the 12.0 bank frame chrome.

### Changed

- Replaced the wide **Deposit Matching** text button on the bank frame with a compact `22×22` icon button anchored beside the bank Search box, showing a matching-stack count badge and desaturating when nothing matches.
- Deduplicated shared secret-value, bag/slot, link-parsing, and formatting helpers into `Util.lua`, and moved `/banker` slash command registration into `Commands.lua`.
- Improved **Deposit Matching** reliability under network latency by waiting for locked in-flight bag slots to settle before confirming counts, respecting `C_Bank.IsItemAllowedInBankType`, tracking bank capacity incrementally, memoizing max stack sizes, and avoiding redundant bank scans in `GetDepositPreview()`.
- Improved **Guild Bank** and **Bank** scanning performance and safety by coalescing rapid bank-slot event bursts, scanning only the updated guild bank tab on `GUILDBANKBAGSLOTS_CHANGED`, adding a query stall timeout, caching the active guild key across tooltip hovers, and skipping risky cache-wiping scans on `BANKFRAME_CLOSED` / `GUILDBANKFRAME_CLOSED`.

### Added

- **Native Options panel (`Esc → Options → AddOns → Banker`)**: Added a Blizzard AddOns settings panel (accessible via `/banker settings`) to toggle zero-count (`In Bank: 0`), alt (`On Alts`), and guild bank (`In Guild Bank`) tooltip lines, toggle the Bank window Deposit/Upgrade buttons, view cached bank summary counts, run quick bag upgrade/deposit actions, or clear cached bank data (#232).
- **Account-wide bank & guild bank sharing (`BankerDB`):** Automatically migrates existing per-character caches into an account-wide database so guild bank tooltip counts are shared across all characters in the same guild, and item tooltips now display an **On Alts** line showing bank counts across same-realm, same-faction characters (with class-colored names).
- **Bag Upgrade Helper** (`BagUpgrader.lua`): automatically swaps smaller (or empty) equipped inventory and bank bag slots with larger bags found in your inventory or open bank, moving bags out of the target bag and emptying items to free slots (including open bank overflow) when needed, preserving specialty bag families, and pausing cleanly on Bind-on-Equip confirmations. Accessible via the new **Upgrade Bags** bank window button (with hover preview and badge count) and `/banker bags [preview]`, `/banker bankbags [preview]`, and `/banker upgrade [preview]`.
- Custom **Banker** addon logo (`assets/logo.png`) and in-game `64×64` icon (`src/icon.tga`), replacing the placeholder icon.
- Initial **Banker** addon showing a right-aligned `In Bank` count on item tooltips for the current character (highlighted in gold/white when banked, muted gray when `0`).
- Per-character bank caching updated on bank open, slot changes, bank close, and login.
- One-click **Deposit Matching** button on the bank window (with live match count and hover item preview) plus `/banker deposit` slash command to move bag items that already exist in your character bank.
- **In Guild Bank** tooltip line (shown in green when `> 0`) with per-guild tab caching updated automatically when visiting the guild bank.
