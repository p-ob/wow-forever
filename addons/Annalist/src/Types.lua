---@meta
-- LuaLS type definitions for Annalist (not loaded by WoW at runtime).

---@alias AnnalistScope "session"|"character"|"account"
---@alias AnnalistCategoryId "highlights"|"deeds"|"chronicle"|"roster"|"movement"|"combat"|"economy"|"world"
---@alias AnnalistFormatType "count"|"duration"|"money"|"distance"|"max_duration"|"max_money"
---@alias AnnalistChronicleKind "level"|"boss"|"loot"|"death"|"close_call"|"dungeon"|"deed"|"note"
---@alias AnnalistTravelMode "foot"|"mounted"|"swim"|"ghost"|"taxi"|"transport"
---@alias AnnalistTrailLayer "both"|"session"|"desire"
---@alias AnnalistTrailColorMode "heat"|"class"
---@alias AnnalistTrailWindow "all"|"30d"|"7d"|"today"
---@alias AnnalistTrailEdgeValue integer|table
---@alias AnnalistVoyageKind "boat"|"zeppelin"

---@class AnnalistVoyageEndpoint
---@field mapID integer
---@field x number
---@field y number
---@field radius number

---@class AnnalistVoyageRouteDef
---@field id string
---@field kind AnnalistVoyageKind
---@field label string
---@field a AnnalistVoyageEndpoint
---@field b AnnalistVoyageEndpoint
---@field wx1 number
---@field wy1 number
---@field wx2 number
---@field wy2 number
---@field arc number

---@class AnnalistVoyageSummary
---@field route AnnalistVoyageRouteDef
---@field count integer

---@class AnnalistTrailPoint
---@field x number
---@field y number
---@field mode AnnalistTravelMode
---@field seq integer
---@field ts? number
---@field discontinuous? boolean

---@class AnnalistDesireEdge
---@field x1 number
---@field y1 number
---@field x2 number
---@field y2 number
---@field count integer
---@field classFile? string

---@class AnnalistZoneContributor
---@field key string
---@field name string
---@field realm? string
---@field classFile? string
---@field edges integer

---@class AnnalistChronicleEntry
---@field ts number
---@field kind AnnalistChronicleKind
---@field text string
---@field zone? string
---@field level? number
---@field charName? string
---@field classFile? string

---@class AnnalistStatDef
---@field key string
---@field label string
---@field category "movement"|"combat"|"economy"|"world"
---@field group string
---@field format AnnalistFormatType
---@field description? string
---@field aggregate? "sum"|"max"

---@class AnnalistDeedTier
---@field id string
---@field tier integer
---@field tierName "Bronze"|"Silver"|"Gold"|"Mythic"
---@field title string
---@field target number

---@class AnnalistDeedLine
---@field id string
---@field statKey string
---@field category "movement"|"combat"|"economy"|"world"
---@field name string
---@field verb string
---@field tiers AnnalistDeedTier[]

---@class AnnalistDeedUnlock
---@field unlockedAt number

---@class AnnalistDeedProgress
---@field line AnnalistDeedLine
---@field statDef AnnalistStatDef
---@field value number
---@field unlockedCount integer
---@field highestTier? AnnalistDeedTier
---@field nextTier? AnnalistDeedTier
---@field progressRatio number
---@field unlocks table<string, AnnalistDeedUnlock>
---@class AnnalistCategoryDef
---@field id AnnalistCategoryId
---@field label string

---@class AnnalistBucket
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

---@class AnnalistTrailsSessionSnapshot
---@field segments table<integer, AnnalistTrailPoint[][]>
---@field voyages table<string, integer>
---@field seq integer

---@class AnnalistTrackerSessionSnapshot
---@field killStreak number
---@field deathlessElapsed number
---@field levelElapsed number
---@field lastInstance? string

---@class AnnalistSessionSnapshot
---@field bucket AnnalistBucket
---@field chronicle AnnalistChronicleEntry[]
---@field trails? AnnalistTrailsSessionSnapshot
---@field tracker? AnnalistTrackerSessionSnapshot
---@field savedAt number

---@class AnnalistCharProfile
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
---@field lastSession? AnnalistSessionSnapshot
---@field chronicle? AnnalistChronicleEntry[]
---@field deeds? table<string, AnnalistDeedUnlock>
---@field trails? table<integer, table<integer, AnnalistTrailEdgeValue>>
---@field flightTrails? table<integer, table<integer, AnnalistTrailEdgeValue>>
---@field voyages? table<string, integer>
---@field data AnnalistBucket

---@class AnnalistWindowPos
---@field point FramePoint
---@field relativePoint FramePoint
---@field x number
---@field y number

---@alias AnnalistTrailColorKey "foot"|"mounted"|"swim"|"ghost"|"taxi"|"transport"|"boatVoyage"|"zepVoyage"

---@class AnnalistSettings
---@field showMinimapButton boolean
---@field minimapAngle number
---@field activeScope AnnalistScope
---@field activeCategory AnnalistCategoryId
---@field windowPos? AnnalistWindowPos
---@field rosterSortKey? string
---@field showDeedToasts? boolean
---@field showMapTrails? boolean
---@field mapTrailScope? AnnalistScope
---@field mapTrailLayer? AnnalistTrailLayer
---@field mapTrailColorMode? AnnalistTrailColorMode
---@field mapTrailWindow? AnnalistTrailWindow
---@field mapTrailFalloffDays? integer
---@field mapTrailColors? table<AnnalistTrailColorKey, number[]>
---@field showTransitTrails? boolean
---@field includeTaxiTrails? boolean

---@class AnnalistDB
---@field version integer
---@field settings AnnalistSettings
---@field accountDeeds? table<string, AnnalistDeedUnlock>
---@field critterStatMigrated? boolean
---@field characters table<string, AnnalistCharProfile>

---@class AnnalistCatalogModule
---@field CATEGORIES AnnalistCategoryDef[]
---@field ROSTER_METRICS string[]
---@field STATS AnnalistStatDef[]
---@field STAT_BY_KEY table<string, AnnalistStatDef>
---@field HEARTHSTONE_SPELLS table<integer, boolean>
---@field DUNGEON_PARENT_ZONE table<string, string>
---@field GetRegionZone fun(zoneName: string): string
---@field FormatCount fun(n: number): string
---@field FormatDuration fun(seconds: number): string
---@field FormatMoney fun(copper: number): string
---@field FormatDistance fun(yards: number): string
---@field FormatValue fun(formatType: AnnalistFormatType, value: number): string
---@field GetStatsForCategory fun(categoryId: string): AnnalistStatDef[]
---@field GetTopEntries fun(map: table<string, number>?, limit?: integer): { key: string, value: number }[]
---@field BuildFunFacts fun(bucket: AnnalistBucket, scope: AnnalistScope): string[]

---@class AnnalistStoreModule
---@field Now fun(): number
---@field CreateEmptyBucket fun(): AnnalistBucket
---@field Init fun(): AnnalistDB
---@field GetDB fun(): AnnalistDB
---@field GetSettings fun(): AnnalistSettings
---@field GetCharKey fun(): string
---@field GetCharacterProfile fun(): AnnalistCharProfile
---@field GetSessionBucket fun(): AnnalistBucket
---@field GetBucketForScope fun(scope: AnnalistScope): AnnalistBucket
---@field Increment fun(key: string, amount?: number)
---@field SeedCounter fun(key: string, value: number): boolean
---@field SeedRecord fun(key: string, value: number): boolean
---@field RecordMax fun(key: string, value: number)
---@field RecordCharacterMax fun(key: string, value: number)
---@field RecordSessionMax fun(key: string, value: number)
---@field IncrementMap fun(mapName: "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits", entryKey: string, amount?: number)
---@field IncrementCharacterMap fun(mapName: "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits", entryKey: string, amount?: number)
---@field IncrementSessionMap fun(mapName: "zones"|"xpByZone"|"dungeons"|"dungeonTime"|"dungeonXp"|"spells"|"emotes"|"levelSplits", entryKey: string, amount?: number)
---@field GetStatValue fun(bucket: AnnalistBucket, statDef: AnnalistStatDef): number
---@field ResetSession fun()
---@field ResetSettings fun()
---@field SaveSessionSnapshot fun(isReload?: boolean)
---@field RestoreSessionSnapshot fun(): boolean
---@field ClearSessionSnapshot fun()
---@field GetCharacterCount fun(): integer
---@field GetAllCharacters fun(): { key: string, profile: AnnalistCharProfile }[]
---@field AddChronicleEntry fun(kind: AnnalistChronicleKind, text: string, zone?: string): AnnalistChronicleEntry?
---@field GetChronicleForScope fun(scope: AnnalistScope): AnnalistChronicleEntry[]

---@class AnnalistTrackerModule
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
---@field ExportSessionState fun(): AnnalistTrackerSessionSnapshot
---@field RestoreSessionState fun(snapshot?: AnnalistTrackerSessionSnapshot)
---@field GetState fun(): table

---@class AnnalistUIModule
---@field Init fun()
---@field Show fun()
---@field Hide fun()
---@field Toggle fun()
---@field IsShown fun(): boolean
---@field Refresh fun()
---@field GetFrame fun(): Frame?

---@class AnnalistMinimapButtonModule
---@field Init fun()
---@field Refresh fun()
---@field SetShown fun(shown: boolean)
---@field IsShown fun(): boolean
---@field ResetPosition fun()

---@class AnnalistCommandsModule
---@field Register fun()
---@field Handle fun(msg?: string)
---@field Print fun(text: string)
---@field PrintSummary fun(scope?: AnnalistScope)

---@class AnnalistSeederModule
---@field ParseStatisticNumber fun(raw: any): number?
---@field ParseStatisticMoney fun(raw: any): number?
---@field SeedFromWoW fun(force?: boolean): integer
---@field OnTimePlayed fun(totalSeconds: any, levelSeconds: any)

---@class AnnalistDeedsModule
---@field TIER_COLORS table<integer, number[]>
---@field LINES AnnalistDeedLine[]
---@field GetTotalDeedCount fun(): integer
---@field GetUnlockedMap fun(scope: AnnalistScope): table<string, AnnalistDeedUnlock>
---@field GetProgressList fun(scope: AnnalistScope): AnnalistDeedProgress[], integer, integer
---@field Evaluate fun(opts?: { silent?: boolean }): { line: AnnalistDeedLine, tier: AnnalistDeedTier, scope: "character"|"account" }[]
---@field ShowToast fun(line: AnnalistDeedLine, tier: AnnalistDeedTier, scope: "character"|"account")

---@class AnnalistTrailsModule
---@field GRID_SIZE integer
---@field GRID_STRIDE integer
---@field EDGE_SHIFT integer
---@field VOYAGE_ROUTES AnnalistVoyageRouteDef[]
---@field EncodeEdge fun(gx1: integer, gy1: integer, gx2: integer, gy2: integer): integer
---@field DecodeEdge fun(edgeKey: integer): number, number, number, number
---@field Init fun()
---@field ResetSession fun()
---@field ClearCharacterTrails fun(mapID?: integer)
---@field PruneExpired fun(nowOverride?: number): integer
---@field BreakSegment fun()
---@field SuppressVoyage fun(nowOverride?: number)
---@field OnWorldTransition fun(nowOverride?: number): AnnalistVoyageRouteDef?
---@field Sample fun(nowOverride?: number): boolean
---@field GetSessionSegments fun(mapID: integer): AnnalistTrailPoint[][]
---@field GetAllSessionSegments fun(): table<integer, AnnalistTrailPoint[][]>
---@field ExportSessionSnapshot fun(): AnnalistTrailsSessionSnapshot
---@field ImportSessionSnapshot fun(snapshot?: AnnalistTrailsSessionSnapshot)
---@field GetDesireEdges fun(mapID: integer, scope: AnnalistScope): AnnalistDesireEdge[], integer
---@field GetAllDesireMapIDs fun(scope: AnnalistScope): integer[]
---@field GetTransitEdges fun(mapID: integer, scope: AnnalistScope): AnnalistDesireEdge[], integer
---@field GetAllTransitMapIDs fun(scope: AnnalistScope): integer[]
---@field GetVoyages fun(scope: AnnalistScope): AnnalistVoyageSummary[], integer
---@field GetZoneContributors fun(mapID: integer): AnnalistZoneContributor[]
---@field GetMapStats fun(mapID: integer, scope: AnnalistScope): integer, integer, integer

---@class AnnalistMapOverlayModule
---@field DEFAULT_COLORS table<AnnalistTrailColorKey, number[]>
---@field GetRouteColor fun(key: AnnalistTrailColorKey): number, number, number, number
---@field SetRouteColor fun(key: AnnalistTrailColorKey, r: number, g: number, b: number, a?: number)
---@field ResetRouteColors fun()
---@field Init fun()
---@field Refresh fun()
---@field SetEnabled fun(enabled: boolean)
---@field IsEnabled fun(): boolean
---@field CycleScope fun(): AnnalistScope
---@field CycleLayer fun(): AnnalistTrailLayer
---@field CycleColorMode fun(): AnnalistTrailColorMode
---@field CycleWindow fun(): AnnalistTrailWindow

---@class AnnalistSettingsUIModule
---@field Init fun()
---@field Refresh fun()
---@field Open fun()
---@field GetPanel fun(): Frame?

---@class AnnalistNS
---@field Catalog AnnalistCatalogModule
---@field Store AnnalistStoreModule
---@field Deeds AnnalistDeedsModule
---@field Seeder AnnalistSeederModule
---@field Trails AnnalistTrailsModule
---@field MapOverlay AnnalistMapOverlayModule
---@field Tracker AnnalistTrackerModule
---@field UI AnnalistUIModule
---@field SettingsUI AnnalistSettingsUIModule
---@field MinimapButton AnnalistMinimapButtonModule
---@field Commands AnnalistCommandsModule

---@type AnnalistDB?
AnnalistDB = AnnalistDB
