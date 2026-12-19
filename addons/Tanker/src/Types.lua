---@meta
-- LuaLS type definitions for Tanker (not loaded by WoW at runtime).

---@alias TankerRoleSetting "auto"|"tank"|"dps"
---@alias TankerEffectiveRole "tank"|"dps"
---@alias TankerTestMode "off"|"detailed"|"coarse"

---@class TankerDB
---@field version integer
---@field locked boolean
---@field hideOutOfCombat boolean
---@field soundAlerts boolean
---@field showPackStrip boolean
---@field showWatchdog boolean
---@field showHealerWatch boolean
---@field maxRows integer
---@field scale number
---@field point? string
---@field relPoint? string
---@field x? number
---@field y? number
---@field role? TankerRoleSetting -- legacy v1 field migrated into TankerCharDB
---@field pinnedHealer? string -- legacy v1 field migrated into TankerCharDB

---@class TankerCharDB
---@field version integer
---@field role TankerRoleSetting
---@field pinnedHealer? string

---@type TankerDB?
TankerDB = nil

---@type TankerCharDB?
TankerCharDB = nil

---@class TankerColor
---@field r number
---@field g number
---@field b number

---@class TankerThreatEntry
---@field unit string
---@field name string
---@field classFile? string
---@field isPlayer boolean
---@field isTanking boolean
---@field status integer
---@field scaledPct number
---@field rawPct number
---@field rawThreat number

---@class TankerThreatSnapshot
---@field hasTarget boolean
---@field mode "none"|"detailed"|"coarse"
---@field targetName? string
---@field entries TankerThreatEntry[]
---@field playerEntry? TankerThreatEntry
---@field playerRank? integer
---@field tankEntry? TankerThreatEntry
---@field secondEntry? TankerThreatEntry
---@field leadRaw? number
---@field secondPct? number
---@field gapToTankRaw? number
---@field status? integer
---@field statusLabel? string
---@field targetOfTarget? string
---@field targetOfTargetClass? string
---@field playerGlobalStatus? integer
---@field stateSecret boolean

---@class TankerPackMob
---@field unit string
---@field name string
---@field state "secure"|"slipping"|"loose"|"secret"
---@field targetName? string
---@field targetClass? string

---@class TankerPackSummary
---@field engaged integer
---@field secure integer
---@field slipping integer
---@field loose integer
---@field secretCount integer
---@field mobs? TankerPackMob[]
---@field firstLoose? TankerPackMob

---@class TankerWatchdogState
---@field applicable boolean
---@field active boolean
---@field missing boolean
---@field label? string
---@field icon? string
---@field secret boolean

---@class TankerHealerEntry
---@field unit string
---@field name string
---@field classFile? string
---@field manaPct? number
---@field manaSecret boolean
---@field isDead boolean
---@field isOffline boolean
---@field isDrinking boolean
---@field hasAggro boolean
---@field threatStatus? integer

---@class TankerUtil
---@field IsSecret fun(value: any): boolean
---@field HasAnySecret fun(...: any): boolean
---@field SafeUnitName fun(unit: string): string?
---@field SafeUnitClass fun(unit: string): string?
---@field SafeUnitIsUnit fun(unit1: string, unit2: string): boolean?
---@field GetClassColor fun(classFile?: string): number, number, number
---@field ColorText fun(text: string, r: number, g: number, b: number): string
---@field ClassColorText fun(text: string, classFile?: string): string
---@field SetClassIcon fun(texture: any, classFile?: string): boolean
---@field FormatRoleIcon fun(role?: string, size?: integer): string
---@field GetThreatColor fun(status?: integer): number, number, number
---@field FormatNumber fun(value?: number): string
---@field FormatPercent fun(value?: number): string
---@field Trim fun(text: any): string
---@field PrintMessage fun(message: string)

---@class TankerStore
---@field Init fun(): TankerDB
---@field GetDB fun(): TankerDB
---@field GetCharDB fun(): TankerCharDB
---@field Reset fun(): TankerDB
---@field GetRoleSetting fun(): TankerRoleSetting
---@field SetRoleSetting fun(role: TankerRoleSetting): boolean
---@field GetPinnedHealer fun(): string?
---@field SetPinnedHealer fun(name?: string)

---@class TankerThreat
---@field GetStatusLabel fun(status?: integer): string
---@field GetEffectiveRole fun(): TankerEffectiveRole
---@field GetTargetThreatSnapshot fun(): TankerThreatSnapshot
---@field ScanPackAggro fun(): TankerPackSummary
---@field EvaluateAlert fun(prevStatus?: integer, newStatus?: integer, role?: TankerEffectiveRole): "warning"|"danger"|nil
---@field ResetForTest fun()

---@class TankerWatchdog
---@field Check fun(): TankerWatchdogState
---@field HasActiveTankStance fun(): boolean

---@class TankerHealerWatch
---@field GetWatchedHealers fun(): TankerHealerEntry[]

---@class TankerUI
---@field Init fun()
---@field Refresh fun()
---@field OnTargetChanged fun()
---@field ToggleVisible fun()
---@field SetVisible fun(visible: boolean)
---@field IsVisible fun(): boolean
---@field SetLocked fun(locked: boolean)
---@field SetTestMode fun(mode: TankerTestMode)
---@field GetTestMode fun(): TankerTestMode
---@field CycleTestMode fun(): TankerTestMode
---@field ResetPosition fun()
---@field GetFrame fun(): any
---@field ResetForTest fun()

---@class TankerCommands
---@field Register fun()
---@field Handle fun(msg: any)

---@class TankerNS
---@field Util TankerUtil
---@field Store TankerStore
---@field Threat TankerThreat
---@field Watchdog TankerWatchdog
---@field HealerWatch TankerHealerWatch
---@field UI TankerUI
---@field Commands TankerCommands
---@field Events Frame
