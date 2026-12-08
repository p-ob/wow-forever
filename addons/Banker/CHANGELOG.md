# Changelog

All notable changes to **Banker** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Initial **Banker** addon showing a right-aligned `In Bank` count on item tooltips for the current character (highlighted in gold/white when banked, muted gray when `0`).
- Per-character bank caching updated on bank open, slot changes, bank close, and login.
- One-click **Deposit Matching** button on the bank window (with live match count and hover item preview) plus `/banker deposit` slash command to move bag items that already exist in your character bank.
- **In Guild Bank** tooltip line (shown in green when `> 0`) with per-guild tab caching updated automatically when visiting the guild bank.
