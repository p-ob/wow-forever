---@meta
-- LuaLS type definitions for Banker (not loaded by WoW at runtime).

---@class BankerGuildBankRecord
---@field tabs table<integer, table<integer, integer>>
---@field lastScan? integer

---@class BankerCharacterRecord
---@field name string
---@field realm string
---@field class? string
---@field faction? string
---@field bankItems table<integer, integer>
---@field lastBankScan? integer

---@class BankerAltCountEntry
---@field key string
---@field name string
---@field count integer
---@field class? string

---@class BankerSettings
---@field showZeroBankCount boolean
---@field showAltCounts boolean
---@field showGuildBankCount boolean
---@field showBankButtons boolean

---@class BankerDB
---@field version integer
---@field characters table<string, BankerCharacterRecord>
---@field guildBanks table<string, BankerGuildBankRecord>
---@field settings? BankerSettings
---@field cacheClearedAt? integer

---@class BankerCharDB
---@field version integer
---@field bankItems table<integer, integer>
---@field lastBankScan? integer
---@field guildBanks table<string, BankerGuildBankRecord>
---@field migratedToAccountDB? boolean

---@type BankerDB?
BankerDB = nil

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
---@field Init fun(): BankerDB
---@field GetDB fun(): BankerDB
---@field GetCurrentCharacterKey fun(): string?
---@field GetCurrentCharacterRecord fun(): BankerCharacterRecord?
---@field SetBankItems fun(items: table<integer, integer>, scannedAt?: integer)
---@field SetItemCount fun(itemID: integer, count: integer)
---@field GetCachedCount fun(itemID: integer): integer
---@field HasScannedBank fun(): boolean
---@field GetCachedItemIDs fun(): integer[]
---@field GetAltBankCounts fun(itemID: integer): BankerAltCountEntry[], integer
---@field SetGuildBankTabItems fun(guildKey: string, tabIndex: integer, items: table<integer, integer>, scannedAt?: integer)
---@field ClearGuildBankTab fun(guildKey: string, tabIndex: integer)
---@field PruneGuildBankTabs fun(guildKey: string, maxTabs: integer)
---@field GetGuildBankCount fun(guildKey: string, itemID: integer): integer
---@field GetSettings fun(): BankerSettings
---@field GetSetting fun(key: string): boolean
---@field SetSetting fun(key: string, value: boolean)
---@field ResetSettings fun()
---@field GetCacheSummary fun(): integer, integer, boolean
---@field ClearCache fun()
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
---@field FormatAltSummary fun(entries: BankerAltCountEntry[], total: integer): string
---@field FormatAltLine fun(entries: BankerAltCountEntry[], total: integer): string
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

---@class BankerEquippedBagSlot
---@field kind "bags"|"bank"
---@field bagID integer
---@field invSlot integer
---@field slotIndex integer
---@field label string
---@field currentSlots integer
---@field bagFamily integer
---@field itemID? integer
---@field itemName string
---@field hyperlink? string

---@class BankerCandidateBag
---@field bagID integer
---@field slot integer
---@field itemID integer
---@field slotCount integer
---@field bagFamily integer
---@field isNormal boolean
---@field isBoE boolean
---@field itemName string
---@field hyperlink? string

---@class BankerBagUpgradePlan
---@field target BankerEquippedBagSlot
---@field candidate BankerCandidateBag

---@class BankerBagUpgrader
---@field BankUsesPlayerBags fun(): boolean
---@field GetPlayerEquippedBagSlots fun(): BankerEquippedBagSlot[]
---@field GetBankEquippedBagSlots fun(): BankerEquippedBagSlot[]
---@field GetBagItemSlotCount fun(bagID: integer, slot: integer, itemID: integer): integer?
---@field FindCandidateBags fun(): BankerCandidateBag[]
---@field PlanUpgrades fun(scope?: "bags"|"bank"|"all"): BankerBagUpgradePlan[]
---@field IsUpgrading fun(): boolean
---@field OnBindConfirm fun()
---@field OnItemDataLoaded fun(itemID: any): boolean
---@field Cancel fun()
---@field ResetCache fun()
---@field FormatPlanLine fun(plan: BankerBagUpgradePlan): string
---@field PreviewUpgrades fun(scope?: "bags"|"bank"|"all"): BankerBagUpgradePlan[]
---@field UpgradeBags fun(scope?: "bags"|"bank"|"all", onComplete?: fun(upgradedCount: integer, failedReason?: string)): boolean

---@class BankerBankButton
---@field EnsureButton fun(): any
---@field EnsureUpgradeButton fun(): any
---@field Refresh fun()
---@field GetButton fun(): any
---@field GetUpgradeButton fun(): any
---@field ResetForTest fun()

---@class BankerSettingsUI
---@field Init fun()
---@field Refresh fun()
---@field RefreshIfShown fun()
---@field Open fun()
---@field GetPanel fun(): any
---@field GetCategoryID fun(): any
---@field ResetForTest fun()

---@class BankerNS
---@field Util BankerUtil
---@field Store BankerStore
---@field Scanner BankerScanner
---@field GuildBankScanner BankerGuildBankScanner
---@field Tooltip BankerTooltip
---@field Depositor BankerDepositor
---@field BagUpgrader BankerBagUpgrader
---@field BankButton BankerBankButton
---@field SettingsUI BankerSettingsUI
---@field Commands BankerCommands
---@field Events Frame
