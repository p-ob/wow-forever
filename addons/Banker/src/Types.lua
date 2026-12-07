---@meta
-- LuaLS type definitions for Banker (not loaded by WoW at runtime).

---@class BankerCharDB
---@field version integer
---@field bankItems table<integer, integer>
---@field lastBankScan? integer

---@type BankerCharDB?
BankerCharDB = nil

---@class BankerStore
---@field Init fun(): BankerCharDB
---@field GetDB fun(): BankerCharDB
---@field SetBankItems fun(items: table<integer, integer>, scannedAt?: integer)
---@field SetItemCount fun(itemID: integer, count: integer)
---@field GetCachedCount fun(itemID: integer): integer
---@field HasScannedBank fun(): boolean
---@field GetCachedItemIDs fun(): integer[]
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

---@class BankerTooltip
---@field ExtractItemID fun(tooltip: any, data?: table): integer?
---@field FormatLine fun(count: integer): string
---@field OnTooltipItem fun(tooltip: any, data?: table)
---@field Init fun()
---@field IsInitialized fun(): boolean
---@field ResetForTest fun()

---@class BankerNS
---@field Store BankerStore
---@field Scanner BankerScanner
---@field Tooltip BankerTooltip
---@field Events Frame
