---@meta
-- LuaLS type definitions for Scrivener (not loaded by WoW at runtime).

---@alias ScrivenerScope "session"|"character"|"account"
---@alias ScrivenerCategoryId "highlights"|"deeds"|"chronicle"|"roster"|"movement"|"combat"|"economy"|"world"
---@alias ScrivenerFormatType "count"|"duration"|"money"|"distance"|"max_duration"|"max_money"
---@alias ScrivenerChronicleKind "level"|"boss"|"loot"|"death"|"close_call"|"dungeon"|"deed"|"note"
---@alias ScrivenerTravelMode "foot"|"mounted"|"swim"|"ghost"|"taxi"|"transport"
---@alias ScrivenerTrailLayer "both"|"session"|"desire"
---@alias ScrivenerTrailColorMode "heat"|"class"
---@alias ScrivenerTrailWindow "all"|"30d"|"7d"|"today"
---@alias ScrivenerTrailEdgeValue integer|table
---@alias ScrivenerVoyageKind "boat"|"zeppelin"

---@class ScrivenerVoyageEndpoint
---@field mapID integer
---@field x number
---@field y number
---@field radius number

---@class ScrivenerVoyageRouteDef
---@field id string
---@field kind ScrivenerVoyageKind
---@field label string
---@field a ScrivenerVoyageEndpoint
---@field b ScrivenerVoyageEndpoint
---@field wx1 number
---@field wy1 number
---@field wx2 number
---@field wy2 number
---@field arc number

---@class ScrivenerVoyageSummary
---@field route ScrivenerVoyageRouteDef
---@field count integer

---@class ScrivenerTrailPoint
---@field x number
---@field y number
---@field mode ScrivenerTravelMode
---@field seq integer
---@field ts? number
---@field discontinuous? boolean

---@class ScrivenerDesireEdge
---@field x1 number
---@field y1 number
---@field x2 number
---@field y2 number
---@field count integer
---@field classFile? string

---@class ScrivenerZoneContributor
---@field key string
---@field name string
---@field realm? string
---@field classFile? string
---@field edges integer

---@class ScrivenerChronicleEntry
---@field ts number
---@field kind ScrivenerChronicleKind
---@field text string
---@field zone? string
---@field level? number
---@field charName? string
---@field classFile? string

---@class ScrivenerStatDef
---@field key string
---@field label string
---@field category "movement"|"combat"|"economy"|"world"
---@field group string
---@field format ScrivenerFormatType
---@field description? string
---@field aggregate? "sum"|"max"

---@class ScrivenerDeedTier
---@field id string
---@field tier integer
---@field tierName "Bronze"|"Silver"|"Gold"|"Mythic"
---@field title string
---@field target number

---@class ScrivenerDeedLine
---@field id string
---@field statKey string
---@field category "movement"|"combat"|"economy"|"world"
---@field name string
---@field verb string
---@field tiers ScrivenerDeedTier[]

---@class ScrivenerDeedUnlock
---@field unlockedAt number

---@class ScrivenerDeedProgress
---@field line ScrivenerDeedLine
---@field statDef ScrivenerStatDef
---@field value number
---@field unlockedCount integer
---@field highestTier? ScrivenerDeedTier
---@field nextTier? ScrivenerDeedTier
---@field progressRatio number
---@field unlocks table<string, ScrivenerDeedUnlock>
---@class ScrivenerCategoryDef
---@field id ScrivenerCategoryId
---@field label string

---@class ScrivenerBucket
---@field counters table<string, number>
---@field records table<string, number>
---@field zones table<string, number>
---@field xpByZone table<string, number>
---@field dungeons table<string, number>
---@field dungeonTime table<string, number>
---@field dungeonXp table<string, number>
---@field spells table<string, number>
---@field emotes table<string, number>
---@field levelSplits table<string, number>

---@class ScrivenerTrailsSessionSnapshot
---@field segments table<integer, ScrivenerTrailPoint[][]>
---@field voyages table<string, integer>
---@field seq integer

---@class ScrivenerTrackerSessionSnapshot
---@field killStreak number
---@field deathlessElapsed number
---@field levelElapsed number
---@field lastInstance? string

---@class ScrivenerSessionSnapshot
---@field bucket ScrivenerBucket
---@field chronicle ScrivenerChronicleEntry[]
---@field trails? ScrivenerTrailsSessionSnapshot
---@field tracker? ScrivenerTrackerSessionSnapshot
---@field savedAt number

---@class ScrivenerCharProfile
---@field name string
---@field realm string
---@field classFile? string
---@field level? number
---@field firstSeen number
---@field lastSeen number
---@field seededFromWoW? boolean
---@field currentLevelElapsed? number
---@field currentKillStreak? number
---@field currentDeathlessElapsed? number
---@field pendingReload? boolean
---@field lastSession? ScrivenerSessionSnapshot
---@field chronicle? ScrivenerChronicleEntry[]
---@field deeds? table<string, ScrivenerDeedUnlock>
---@field trails? table<integer, table<integer, ScrivenerTrailEdgeValue>>
---@field flightTrails? table<integer, table<integer, ScrivenerTrailEdgeValue>>
---@field voyages? table<string, integer>
---@field data ScrivenerBucket

---@class ScrivenerWindowPos
---@field point FramePoint
---@field relativePoint FramePoint
---@field x number
---@field y number

---@alias ScrivenerTrailColorKey "foot"|"mounted"|"swim"|"ghost"|"taxi"|"transport"|"boatVoyage"|"zepVoyage"

---@class ScrivenerSettings
---@field showMinimapButton boolean
---@field minimapAngle number
---@field activeScope ScrivenerScope
---@field activeCategory ScrivenerCategoryId
---@field windowPos? ScrivenerWindowPos
---@field rosterSortKey? string
---@field showDeedToasts? boolean
---@field showMapTrails? boolean
---@field mapTrailScope? ScrivenerScope
---@field mapTrailLayer? ScrivenerTrailLayer
---@field mapTrailColorMode? ScrivenerTrailColorMode
---@field mapTrailWindow? ScrivenerTrailWindow
---@field mapTrailFalloffDays? integer
---@field mapTrailColors? table<ScrivenerTrailColorKey, number[]>
---@field showTransitTrails? boolean
---@field includeTaxiTrails? boolean

---@class ScrivenerDB
---@field version integer
---@field settings ScrivenerSettings
---@field accountDeeds? table<string, ScrivenerDeedUnlock>
---@field critterStatMigrated? boolean
---@field characters table<string, ScrivenerCharProfile>

---@class ScrivenerCatalogModule
---@field CATEGORIES ScrivenerCategoryDef[]
---@field ROSTER_METRICS string[]
---@field STATS ScrivenerStatDef[]
---@field STAT_BY_KEY table<string, ScrivenerStatDef>
---@field HEARTHSTONE_SPELLS table<integer, boolean>
---@field DUNGEON_PARENT_ZONE table<string, string>
---@field GetRegionZone fun(zoneName: string): string
---@field FormatCount fun(n: number): string
---@field FormatDuration fun(seconds: number): string
---@field FormatMoney fun(copper: number): string
---@field FormatDistance fun(yards: number): string
---@field FormatValue fun(formatType: ScrivenerFormatType, value: number): string
---@field GetStatsForCategory fun(categoryId: string): ScrivenerStatDef[]
---@field GetTopEntries fun(map: table<string, number>?, limit?: integer): { key: string, value: number }[]
---@field BuildFunFacts fun(bucket: ScrivenerBucket, scope: ScrivenerScope): string[]

---@class ScrivenerStoreModule
---@field Now fun(): number
---@field CreateEmptyBucket fun(): ScrivenerBucket
---@field Init fun(): ScrivenerDB
---@field GetDB fun(): ScrivenerDB
---@field GetSettings fun(): ScrivenerSettings
---@field GetCharKey fun(): string
---@field GetCharacterProfile fun(): ScrivenerCharProfile
---@field GetSessionBucket fun(): ScrivenerBucket
---@field GetBucketForScope fun(scope: ScrivenerScope): ScrivenerBucket
---@field Increment fun(key: string, amount?: number)
---@field SeedCounter fun(key: string, value: number): boolean
---@field SeedRecord fun(key: string, value: number): boolean
---@field RecordMax fun(key: string, value: number)
---@field RecordCharacterMax fun(key: string, value: number)
---@field RecordSessionMax fun(key: string, value: number)
---@field IncrementMap fun(mapName: "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits", entryKey: string, amount?: number)
---@field IncrementCharacterMap fun(mapName: "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits", entryKey: string, amount?: number)
---@field IncrementSessionMap fun(mapName: "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits", entryKey: string, amount?: number)
---@field GetStatValue fun(bucket: ScrivenerBucket, statDef: ScrivenerStatDef): number
---@field ResetSession fun()
---@field ResetSettings fun()
---@field SaveSessionSnapshot fun(isReload?: boolean)
---@field RestoreSessionSnapshot fun(): boolean
---@field ClearSessionSnapshot fun()
---@field GetCharacterCount fun(): integer
---@field GetAllCharacters fun(): { key: string, profile: ScrivenerCharProfile }[]
---@field AddChronicleEntry fun(kind: ScrivenerChronicleKind, text: string, zone?: string): ScrivenerChronicleEntry?
---@field GetChronicleForScope fun(scope: ScrivenerScope): ScrivenerChronicleEntry[]

---@class ScrivenerTrackerModule
---@field Init fun()
---@field Shutdown fun()
---@field OnEvent fun(event: string, ...: any)
---@field OnTick fun(dt?: number)
---@field OnJump fun()
---@field OnEmote fun(emote: any)
---@field OnReload fun()
---@field OnRepair fun()
---@field OnTakeTaxi fun()
---@field OnOpenBags fun()
---@field OnOpenMap fun()
---@field OnVendorItem fun()
---@field ExportSessionState fun(): ScrivenerTrackerSessionSnapshot
---@field RestoreSessionState fun(snapshot?: ScrivenerTrackerSessionSnapshot)
---@field GetState fun(): table

---@class ScrivenerUIModule
---@field Init fun()
---@field Show fun()
---@field Hide fun()
---@field Toggle fun()
---@field IsShown fun(): boolean
---@field Refresh fun()
---@field GetFrame fun(): Frame?

---@class ScrivenerMinimapButtonModule
---@field Init fun()
---@field Refresh fun()
---@field SetShown fun(shown: boolean)
---@field IsShown fun(): boolean
---@field ResetPosition fun()

---@class ScrivenerCommandsModule
---@field Register fun()
---@field Handle fun(msg?: string)
---@field Print fun(text: string)
---@field PrintSummary fun(scope?: ScrivenerScope)

---@class ScrivenerSeederModule
---@field ParseStatisticNumber fun(raw: any): number?
---@field ParseStatisticMoney fun(raw: any): number?
---@field SeedFromWoW fun(force?: boolean): integer
---@field OnTimePlayed fun(totalSeconds: any, levelSeconds: any)

---@class ScrivenerDeedsModule
---@field TIER_COLORS table<integer, number[]>
---@field LINES ScrivenerDeedLine[]
---@field GetTotalDeedCount fun(): integer
---@field GetUnlockedMap fun(scope: ScrivenerScope): table<string, ScrivenerDeedUnlock>
---@field GetProgressList fun(scope: ScrivenerScope): ScrivenerDeedProgress[], integer, integer
---@field Evaluate fun(opts?: { silent?: boolean }): { line: ScrivenerDeedLine, tier: ScrivenerDeedTier, scope: "character"|"account" }[]
---@field ShowToast fun(line: ScrivenerDeedLine, tier: ScrivenerDeedTier, scope: "character"|"account")

---@class ScrivenerTrailsModule
---@field GRID_SIZE integer
---@field GRID_STRIDE integer
---@field EDGE_SHIFT integer
---@field VOYAGE_ROUTES ScrivenerVoyageRouteDef[]
---@field EncodeEdge fun(gx1: integer, gy1: integer, gx2: integer, gy2: integer): integer
---@field DecodeEdge fun(edgeKey: integer): number, number, number, number
---@field Init fun()
---@field ResetSession fun()
---@field ClearCharacterTrails fun(mapID?: integer)
---@field PruneExpired fun(nowOverride?: number): integer
---@field BreakSegment fun()
---@field SuppressVoyage fun(nowOverride?: number)
---@field OnWorldTransition fun(nowOverride?: number): ScrivenerVoyageRouteDef?
---@field Sample fun(nowOverride?: number): boolean
---@field GetSessionSegments fun(mapID: integer): ScrivenerTrailPoint[][]
---@field GetAllSessionSegments fun(): table<integer, ScrivenerTrailPoint[][]>
---@field ExportSessionSnapshot fun(): ScrivenerTrailsSessionSnapshot
---@field ImportSessionSnapshot fun(snapshot?: ScrivenerTrailsSessionSnapshot)
---@field GetDesireEdges fun(mapID: integer, scope: ScrivenerScope): ScrivenerDesireEdge[], integer
---@field GetAllDesireMapIDs fun(scope: ScrivenerScope): integer[]
---@field GetTransitEdges fun(mapID: integer, scope: ScrivenerScope): ScrivenerDesireEdge[], integer
---@field GetAllTransitMapIDs fun(scope: ScrivenerScope): integer[]
---@field GetVoyages fun(scope: ScrivenerScope): ScrivenerVoyageSummary[], integer
---@field GetZoneContributors fun(mapID: integer): ScrivenerZoneContributor[]
---@field GetMapStats fun(mapID: integer, scope: ScrivenerScope): integer, integer, integer

---@class ScrivenerMapOverlayModule
---@field DEFAULT_COLORS table<ScrivenerTrailColorKey, number[]>
---@field GetRouteColor fun(key: ScrivenerTrailColorKey): number, number, number, number
---@field SetRouteColor fun(key: ScrivenerTrailColorKey, r: number, g: number, b: number, a?: number)
---@field ResetRouteColors fun()
---@field Init fun()
---@field Refresh fun()
---@field SetEnabled fun(enabled: boolean)
---@field IsEnabled fun(): boolean
---@field CycleScope fun(): ScrivenerScope
---@field CycleLayer fun(): ScrivenerTrailLayer
---@field CycleColorMode fun(): ScrivenerTrailColorMode
---@field CycleWindow fun(): ScrivenerTrailWindow

---@class ScrivenerSettingsUIModule
---@field Init fun()
---@field Refresh fun()
---@field Open fun()
---@field GetPanel fun(): Frame?

---@class ScrivenerNS
---@field Catalog ScrivenerCatalogModule
---@field Store ScrivenerStoreModule
---@field Deeds ScrivenerDeedsModule
---@field Seeder ScrivenerSeederModule
---@field Trails ScrivenerTrailsModule
---@field MapOverlay ScrivenerMapOverlayModule
---@field Tracker ScrivenerTrackerModule
---@field UI ScrivenerUIModule
---@field SettingsUI ScrivenerSettingsUIModule
---@field MinimapButton ScrivenerMinimapButtonModule
---@field Commands ScrivenerCommandsModule

---@type ScrivenerDB?
ScrivenerDB = ScrivenerDB
