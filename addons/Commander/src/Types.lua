---@meta
-- LuaLS type definitions for Commander (not loaded by WoW at runtime).

---@alias CommanderRoleSetting "auto"|"tank"|"healer"|"dps"
---@alias CommanderEffectiveRole "tank"|"healer"|"dps"
---@alias CommanderTestMode "off"|"detailed"|"coarse"
---@alias CommanderDispelType "Magic"|"Curse"|"Disease"|"Poison"

---@class CommanderDB
---@field version integer
---@field locked boolean
---@field hideOutOfCombat boolean
---@field soundAlerts boolean
---@field showPackStrip boolean
---@field showWatchdog boolean
---@field showGroupWatch boolean
---@field showDispelWatch boolean
---@field maxRows integer
---@field scale number
---@field point? string
---@field relPoint? string
---@field x? number
---@field y? number

---@class CommanderCharDB
---@field version integer
---@field role CommanderRoleSetting
---@field pinnedHealer? string
---@field pinnedTank? string

---@type CommanderDB?
CommanderDB = nil

---@type CommanderCharDB?
CommanderCharDB = nil

---@class CommanderColor
---@field r number
---@field g number
---@field b number

---@class CommanderThreatEntry
---@field unit string
---@field name string
---@field classFile? string
---@field isPlayer boolean
---@field isTanking boolean
---@field status integer
---@field scaledPct number
---@field rawPct number
---@field rawThreat number

---@class CommanderThreatSnapshot
---@field hasTarget boolean
---@field mode "none"|"detailed"|"coarse"
---@field targetName? string
---@field entries CommanderThreatEntry[]
---@field playerEntry? CommanderThreatEntry
---@field playerRank? integer
---@field tankEntry? CommanderThreatEntry
---@field secondEntry? CommanderThreatEntry
---@field leadRaw? number
---@field secondPct? number
---@field gapToTankRaw? number
---@field status? integer
---@field statusLabel? string
---@field targetOfTarget? string
---@field targetOfTargetClass? string
---@field playerGlobalStatus? integer
---@field stateSecret boolean

---@class CommanderPackMob
---@field unit string
---@field name string
---@field state "secure"|"slipping"|"loose"|"secret"
---@field targetName? string
---@field targetClass? string

---@class CommanderPackSummary
---@field engaged integer
---@field secure integer
---@field slipping integer
---@field loose integer
---@field secretCount integer
---@field mobs? CommanderPackMob[]
---@field firstLoose? CommanderPackMob

---@class CommanderWatchdogState
---@field applicable boolean
---@field active boolean
---@field missing boolean
---@field label? string
---@field icon? string
---@field secret boolean

---@class CommanderHealerEntry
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

---@class CommanderTankEntry
---@field unit string
---@field name string
---@field classFile? string
---@field healthPct? number
---@field healthSecret boolean
---@field isDead boolean
---@field isOffline boolean
---@field inCombat boolean
---@field hasAggro boolean
---@field threatStatus? integer

---@class CommanderDispelEntry
---@field unit string
---@field name string
---@field classFile? string
---@field debuffName string
---@field dispelType CommanderDispelType
---@field icon? string|integer
---@field isPlayer boolean

---@class CommanderUtil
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

---@class CommanderStore
---@field Init fun(): CommanderDB
---@field GetDB fun(): CommanderDB
---@field GetCharDB fun(): CommanderCharDB
---@field Reset fun(): CommanderDB
---@field GetRoleSetting fun(): CommanderRoleSetting
---@field SetRoleSetting fun(role: CommanderRoleSetting): boolean
---@field GetPinnedHealer fun(): string?
---@field SetPinnedHealer fun(name?: string)
---@field GetPinnedTank fun(): string?
---@field SetPinnedTank fun(name?: string)

---@class CommanderThreat
---@field GetStatusLabel fun(status?: integer): string
---@field GetEffectiveRole fun(): CommanderEffectiveRole
---@field GetTargetThreatSnapshot fun(): CommanderThreatSnapshot
---@field ScanPackAggro fun(): CommanderPackSummary
---@field EvaluateAlert fun(prevStatus?: integer, newStatus?: integer, role?: CommanderEffectiveRole): "warning"|"danger"|nil
---@field ResetForTest fun()

---@class CommanderWatchdog
---@field Check fun(role?: CommanderEffectiveRole): CommanderWatchdogState
---@field HasActiveTankStance fun(): boolean
---@field GetDruidFormRole fun(): CommanderEffectiveRole?

---@class CommanderHealerWatch
---@field GetWatchedHealers fun(): CommanderHealerEntry[]

---@class CommanderTankWatch
---@field GetWatchedTanks fun(): CommanderTankEntry[]

---@class CommanderDispelWatch
---@field GetCurableTypes fun(classFile?: string): table<CommanderDispelType, boolean>
---@field GetDispellableDebuffs fun(): CommanderDispelEntry[]

---@class CommanderUI
---@field Init fun()
---@field Refresh fun()
---@field OnTargetChanged fun()
---@field ToggleVisible fun()
---@field SetVisible fun(visible: boolean)
---@field IsVisible fun(): boolean
---@field SetLocked fun(locked: boolean)
---@field SetTestMode fun(mode: CommanderTestMode)
---@field GetTestMode fun(): CommanderTestMode
---@field CycleTestMode fun(): CommanderTestMode
---@field ResetPosition fun()
---@field GetFrame fun(): any
---@field ResetForTest fun()

---@class CommanderSettingsUI
---@field Init fun()
---@field Refresh fun()
---@field Open fun()
---@field GetPanel fun(): any
---@field GetCategoryID fun(): any
---@field ResetForTest fun()

---@class CommanderCommands
---@field Register fun()
---@field Handle fun(msg: any)

---@class CommanderNS
---@field Util CommanderUtil
---@field Store CommanderStore
---@field Threat CommanderThreat
---@field Watchdog CommanderWatchdog
---@field HealerWatch CommanderHealerWatch
---@field TankWatch CommanderTankWatch
---@field DispelWatch CommanderDispelWatch
---@field UI CommanderUI
---@field SettingsUI CommanderSettingsUI
---@field Commands CommanderCommands
---@field Events Frame
