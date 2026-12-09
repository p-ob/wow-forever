---@meta
-- LuaLS type definitions for Banker (not loaded by WoW at runtime).

---@class BankerGuildBankRecord
---@field tabs table<integer, table<integer, integer>>
---@field lastScan? integer

---@class BankerCharDB
---@field version integer
---@field bankItems table<integer, integer>
---@field lastBankScan? integer
---@field guildBanks table<string, BankerGuildBankRecord>

---@type BankerCharDB?
BankerCharDB = nil

---@class BankerUtil
---@field IsSecret fun(value: any): boolean
---@field AppendBagID fun(list: integer[], seen: table<integer, boolean>, bagID: any)
---@field ExtractItemIDFromLink fun(link: any): integer?
---@field ReadContainerSlot fun(bagID: integer, slot: integer): integer?, integer, boolean, string?, string?, boolean
---@field GetMaxStackSize fun(itemID: integer): integer?
---@field Pluralize fun(count: integer, singular: string, plural?: string): string
---@field PrintMessage fun(message: string)
---@field ResetCache fun()

---@class BankerCommands
---@field Register fun()

---@class BankerStore
---@field Init fun(): BankerCharDB
---@field GetDB fun(): BankerCharDB
---@field SetBankItems fun(items: table<integer, integer>, scannedAt?: integer)
---@field SetItemCount fun(itemID: integer, count: integer)
---@field GetCachedCount fun(itemID: integer): integer
---@field HasScannedBank fun(): boolean
---@field GetCachedItemIDs fun(): integer[]
---@field SetGuildBankTabItems fun(guildKey: string, tabIndex: integer, items: table<integer, integer>, scannedAt?: integer)
---@field ClearGuildBankTab fun(guildKey: string, tabIndex: integer)
---@field PruneGuildBankTabs fun(guildKey: string, maxTabs: integer)
---@field GetGuildBankCount fun(guildKey: string, itemID: integer): integer
---@field Reset fun()

---@class BankerScanner
---@field IsSecret fun(value: any): boolean
---@field IsBankOpen fun(): boolean
---@field SetBankOpen fun(open: boolean)
---@field HasScannedThisSession fun(): boolean
---@field GetCharacterBankBagIDs fun(): integer[]
---@field ScanBank fun(): boolean
---@field GetLiveBankCount fun(itemID: integer): integer?
---@field RefreshFromLiveCounts fun(): boolean
---@field GetBankCount fun(itemID: integer): integer
---@field ResetSession fun()

---@class BankerGuildBankScanner
---@field IsGuildBankAvailable fun(): boolean
---@field IsGuildBankOpen fun(): boolean
---@field SetGuildBankOpen fun(open: boolean)
---@field ResetSession fun()
---@field GetCurrentGuildKey fun(): string?
---@field InvalidateGuildKey fun()
---@field QueryAllTabs fun()
---@field ScanTab fun(tab: integer): boolean
---@field ScanGuildBank fun(): boolean
---@field OnGuildBankSlotsChanged fun()
---@field GetGuildBankCount fun(itemID: integer): integer

---@class BankerTooltip
---@field ExtractItemID fun(tooltip: any, data?: table): integer?
---@field FormatLine fun(count: integer): string
---@field FormatGuildLine fun(count: integer): string
---@field OnTooltipItem fun(tooltip: any, data?: table)
---@field Init fun()
---@field IsInitialized fun(): boolean
---@field ResetForTest fun()

---@class BankerDepositEntry
---@field bagID integer
---@field slot integer
---@field itemID integer
---@field stackCount integer
---@field itemName? string
---@field hyperlink? string

---@class BankerDepositor
---@field GetPlayerBagIDs fun(): integer[]
---@field FindMatchingBagSlots fun(): BankerDepositEntry[]
---@field GetDepositPreview fun(): BankerDepositEntry[], integer
---@field IsDepositing fun(): boolean
---@field Cancel fun()
---@field DepositMatching fun(onComplete?: fun(depositedStacks: integer, depositedItems: integer, skippedFull: integer)): boolean
---@field RegisterSlashCommand fun()

---@class BankerBankButton
---@field EnsureButton fun(): any
---@field Refresh fun()
---@field GetButton fun(): any
---@field ResetForTest fun()

---@class BankerNS
---@field Util BankerUtil
---@field Store BankerStore
---@field Scanner BankerScanner
---@field GuildBankScanner BankerGuildBankScanner
---@field Tooltip BankerTooltip
---@field Depositor BankerDepositor
---@field BankButton BankerBankButton
---@field Commands BankerCommands
---@field Events Frame
