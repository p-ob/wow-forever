# Banker

A lightweight addon for **World of Warcraft: Forever** that shows how many of an item you have in your bank on its tooltip, and lets you deposit matching bag items in one click.

## What It Does

- **Tooltip bank counts:** Hover over any item — in your bags, a loot window, a vendor, the auction house, or a chat link — to see **In Bank** and the quantity stored in your current character's bank. Items you have banked are highlighted in gold and white, while items with `0` appear in muted gray.
- **Alt bank counts:** Whenever another character on the same realm and faction has the item stored in their bank, tooltips also show an **On Alts** line in blue with the total and a class-colored per-character breakdown.
- **Guild bank counts:** If you're in a guild and visit your guild bank on any character, tooltips show **In Guild Bank** in green across all of your characters in that guild whenever your guild has at least 1 of that item stored in viewable tabs.
- **One-click Deposit Matching:** When your bank is open, click the **Deposit Matching** button at the top of the bank window (or run `/banker deposit`) to move any items from your bags that you already have stored in your character bank. Hover over the button to preview which items will be deposited before clicking.
- **Bag Upgrade Helper:** Swap smaller equipped inventory or bank bags for larger bags in your inventory (or bank) without manually shuffling items around. Click the **Upgrade Bags** button at the top of the bank window, or use `/banker bags`, `/banker bankbags`, or `/banker upgrade` (add `preview` to check planned swaps first). Specialty bags (like Herb or Soul bags) are only replaced by larger bags of the same type, and Bind-on-Equip bags pause for your confirmation.
- **Settings Panel (`Esc → Options → AddOns → Banker`):** Choose which tooltip lines to show (including hiding `In Bank: 0`, alt counts, or guild bank counts), toggle the bank window buttons, check your cached character/guild counts, or clear cached data from WoW's native AddOns menu or via `/banker settings`.
- **Automatic sync:** Remembers your bank and guild bank contents between sessions and refreshes automatically whenever you visit your bank, visit your guild bank, or log in.

## Slash Commands

- `/banker settings` — Open Banker in **Options → AddOns** *(also `options` or `config`)*.
- `/banker` or `/banker deposit` — Deposit matching items from your bags while your bank is open.
- `/banker bags [preview]` — Upgrade equipped inventory bags with larger bags.
- `/banker bankbags [preview]` — Upgrade equipped bank bags while your bank is open.
- `/banker upgrade [preview]` — Upgrade inventory bags (and bank bags when your bank is open).
- `/banker help` — Show available commands.

## Getting Started

1. Install the addon (see [Installation](#installation)) and log in.
2. Open your bank once on each character so Banker can snapshot what you have stored (it also checks your bank automatically on login).
3. Hover over any item to see how many are in your bank.

## Installation

1. Download the latest release from the [Releases page](https://github.com/p-ob/wow-forever/releases).
2. Extract the `Banker` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
3. Start the game (or restart it if it was already running) and enable **Banker** at the character select screen if needed.

## Contributing

Developer setup, source layout, and testing notes are in the [repository README](../../README.md) and [`AGENTS.md`](../../AGENTS.md).
