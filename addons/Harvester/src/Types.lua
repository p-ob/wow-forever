---@meta
-- LuaLS type definitions for Harvester (not loaded by WoW at runtime).

---@alias HarvesterCategory "mining"|"herbalism"|"fishing"|"treasure"
---@alias HarvesterFilterMode "auto"|"all"|"mining"|"herbalism"|"fishing"|"treasure"

---@class HarvesterNode
---@field id integer
---@field mapID integer
---@field x number
---@field y number
---@field name string
---@field category HarvesterCategory
---@field icon integer
---@field count integer
---@field lastSeen integer
---@field variants? table<string, integer>

---@class HarvesterCatalogEntry
---@field name string
---@field category HarvesterCategory
---@field icon integer
---@field minSkill? integer

---@class HarvesterColor
---@field r number
---@field g number
---@field b number

---@class HarvesterProfessionState
---@field mining? integer
---@field herbalism? integer
---@field fishing? integer
---@field hasAny boolean

---@class HarvesterMissingTracking
---@field category HarvesterCategory
---@field label string
---@field index integer
---@field texture? integer

---@class HarvesterRoute
---@field mapID integer
---@field nodeIds integer[]
---@field currentIndex integer
---@field totalYards number
---@field isSingleTarget boolean

---@class HarvesterDB
---@field version integer
---@field nextNodeId integer
---@field filterMode? HarvesterFilterMode -- legacy field migrated into HarvesterCharDB
---@field showWorldMapPins boolean
---@field showMinimapPins boolean
---@field showRouteLines boolean
---@field syncSuperTrack boolean
---@field relativeArrows boolean
---@field shareEnabled boolean
---@field locked boolean
---@field arriveYards number
---@field dedupeYards number
---@field proximityMode boolean
---@field showRadiusYards number
---@field visitRadiusYards number
---@field visitedCooldownSec number
---@field hudScale number
---@field farmHudScale number
---@field farmHudAlpha number
---@field farmHudDotAlpha number
---@field farmHudHideTerrain boolean
---@field visionEnabled boolean
---@field visionClutter boolean
---@field visionCallout boolean
---@field visionSound boolean
---@field proximityAlert boolean
---@field proximityAlertYards number
---@field waypointPoint? string
---@field waypointRelPoint? string
---@field waypointX? number
---@field waypointY? number
---@field nodes table<integer, HarvesterNode[]>

---@class HarvesterCharDB
---@field version integer
---@field filterMode HarvesterFilterMode

---@type HarvesterDB?
HarvesterDB = nil

---@type HarvesterCharDB?
HarvesterCharDB = nil

---@class HarvesterUtil
---@field IsSecret fun(v: any): boolean
---@field SafeStr fun(v: any, fallback?: string): string
---@field SafeNum fun(v: any, fallback?: number): number
---@field Trim fun(s: string): string
---@field NormalizeAngle fun(radians: number): number
---@field GetMapSizeYards fun(mapID: integer): number, number
---@field YardsBetween fun(mapID: integer, x1: number, y1: number, x2: number, y2: number): number
---@field BearingToTarget fun(px: number, py: number, tx: number, ty: number, mapID?: integer): number
---@field CompassDirection fun(px: number, py: number, tx: number, ty: number, mapID?: integer): string
---@field RelativeAngle fun(px: number, py: number, tx: number, ty: number, facing: number, mapID?: integer): number
---@field FormatCoords fun(x: number, y: number): string
---@field FormatYards fun(yards: number): string
---@field Print fun(msg: string)

---@class HarvesterCatalog
---@field CATEGORY_COLORS table<HarvesterCategory, HarvesterColor>
---@field CATEGORY_LABELS table<HarvesterCategory, string>
---@field SPOT_LABELS table<HarvesterCategory, string>
---@field CATEGORY_ICONS table<HarvesterCategory, integer>
---@field NODES table<string, HarvesterCatalogEntry>
---@field ResolveNode fun(name: string?, categoryHint?: HarvesterCategory): HarvesterCategory?, string, integer
---@field CategoryFromSpell fun(spellID: integer?, spellName?: string): HarvesterCategory?

---@class HarvesterProfessions
---@field GetState fun(): HarvesterProfessionState
---@field ShouldShowCategory fun(category: HarvesterCategory, db: HarvesterDB, profState?: HarvesterProfessionState): boolean
---@field GetMissingTrackings fun(profState?: HarvesterProfessionState): HarvesterMissingTracking[]
---@field EnableTracking fun(index: integer): boolean
---@field EnableAllMissing fun(): integer

---@class HarvesterStore
---@field DEFAULTS HarvesterDB
---@field CHAR_DEFAULTS HarvesterCharDB
---@field Init fun(): HarvesterDB
---@field GetDB fun(): HarvesterDB
---@field GetCharDB fun(): HarvesterCharDB
---@field GetFilterMode fun(): HarvesterFilterMode
---@field SetFilterMode fun(mode: HarvesterFilterMode): boolean
---@field RecordNode fun(mapID: integer, x: number, y: number, name: string, category: HarvesterCategory, icon: integer, opts?: { gathered?: boolean }): HarvesterNode, boolean, boolean
---@field MergeSharedNode fun(mapID: integer, x: number, y: number, name: string, category: HarvesterCategory, icon: integer): HarvesterNode, boolean
---@field GetNodesForMap fun(mapID: integer, filterFn?: fun(node: HarvesterNode): boolean): HarvesterNode[]
---@field GetNodeById fun(mapID: integer, nodeId: integer): HarvesterNode?
---@field GetNearestNode fun(mapID: integer, px: number, py: number, filterFn?: fun(node: HarvesterNode): boolean): HarvesterNode?, number?
---@field ClearMap fun(mapID: integer): integer
---@field DeleteNode fun(mapID: integer, nodeId: integer): boolean
---@field MarkVisited fun(nodeId: integer)
---@field IsVisited fun(nodeId: integer): boolean
---@field GetVisitedRemainingSec fun(nodeId: integer): number
---@field ClearVisited fun()
---@field CheckProximityVisits fun(mapID: integer, px: number, py: number): boolean
---@field IsNodeVisibleAt fun(node: HarvesterNode, playerMapID?: integer, px?: number, py?: number): boolean
---@field GetAllNodes fun(filterFn?: fun(node: HarvesterNode): boolean): HarvesterNode[]
---@field GetVariantList fun(node: HarvesterNode): { name: string, count: integer }[]
---@field CountAllNodes fun(): integer, integer
---@field ExportMap fun(mapID: integer): string
---@field ImportString fun(payload: string): integer, integer, string?

---@class HarvesterShare
---@field PREFIX string
---@field Init fun()
---@field BroadcastNode fun(node: HarvesterNode, variantName?: string): integer
---@field ShareMap fun(mapID: integer, channel: string, target?: string): integer, string?
---@field OnAddonMessage fun(prefix: string?, text: string?, channel: string?, sender: string?)

---@class HarvesterRouteMod
---@field BuildLoop fun(mapID: integer, nodes: HarvesterNode[], startX?: number, startY?: number): HarvesterRoute?
---@field StartRoute fun(mapID: integer, startX?: number, startY?: number): HarvesterRoute?, string?
---@field SetSingleTarget fun(node: HarvesterNode): HarvesterRoute
---@field IsNodeInRoute fun(nodeId: integer?): boolean
---@field ToggleNode fun(node: HarvesterNode, startX?: number, startY?: number): HarvesterRoute?, boolean
---@field GetActiveRoute fun(): HarvesterRoute?
---@field GetCurrentTarget fun(): HarvesterNode?, integer?, integer?
---@field NextWaypoint fun(): HarvesterNode?
---@field PrevWaypoint fun(): HarvesterNode?
---@field StopRoute fun()
---@field UpdateProgress fun(mapID: integer, px: number, py: number): boolean

---@class HarvesterRecorder
---@field OnSpellCastSent fun(unit: string?, target: string?, castGUID: string?, spellID: integer?)
---@field OnSpellCastSucceeded fun(unit: string?, castGUID: string?, spellID: integer?)
---@field OnUIErrorMessage fun(errorType: integer?, message: string?)
---@field CaptureTooltipName fun()
---@field ResetPending fun()

---@class HarvesterPins
---@field Init fun()
---@field RefreshAll fun()
---@field RefreshWorldMap fun()
---@field UpdateMinimap fun()
---@field PingNode fun(node: HarvesterNode?): string?

---@class HarvesterWaypointHUD
---@field Init fun()
---@field Refresh fun()
---@field Update fun(skipArrivalCheck?: boolean)
---@field SetLocked fun(locked: boolean)
---@field ClearSuperTrack fun()

---@class HarvesterFarmHUD
---@field Init fun()
---@field Toggle fun(): boolean
---@field Enable fun(): boolean
---@field Disable fun(): boolean
---@field IsEnabled fun(): boolean

---@class HarvesterCompassArrow
---@field angle number
---@field minDist number
---@field primary HarvesterNode
---@field nodes HarvesterNode[]
---@field count integer

---@class HarvesterProximityAlertResult
---@field node HarvesterNode
---@field nodes HarvesterNode[]
---@field dist number
---@field direction string
---@field arrows HarvesterCompassArrow[]
---@field merged? boolean

---@class HarvesterVision
---@field Init fun()
---@field Toggle fun(): boolean
---@field Enable fun(): boolean
---@field Disable fun(): boolean
---@field Shutdown fun()
---@field IsEnabled fun(): boolean
---@field SetClutter fun(on: boolean): boolean
---@field OnSoftInteractChanged fun(oldTarget: any, newTarget: any): { name: string, category: HarvesterCategory, icon: integer }?
---@field OnNamePlateAdded fun(unit: any)
---@field OnNamePlateRemoved fun(unit: any)
---@field ClusterArrows fun(mapID: integer, px: number, py: number, nodes: HarvesterNode[], facing?: number, relativeArrows?: boolean): HarvesterCompassArrow[]
---@field UpdateProximityCompass fun(mapID?: integer, px?: number, py?: number): HarvesterCompassArrow[]?
---@field CheckProximityAlert fun(mapID?: integer, px?: number, py?: number): HarvesterProximityAlertResult?
---@field ResetProximityAlerts fun()
---@field OnSpellCastSent fun(unit: string?, spellID: integer?)
---@field OnCombatStart fun()
---@field OnCombatEnd fun()
---@field OnGhostStateChanged fun()
---@field OnTaxiStateChanged fun()
---@field OnEnteringWorld fun()
---@field HideCallout fun()
---@field HideProximityRing fun()
---@field Refresh fun()
---@field GetCalloutFrame fun(): any
---@field GetProximityRingFrame fun(): any
---@field GetNodeHighlightFrame fun(): any

---@class HarvesterUI
---@field Init fun()
---@field Toggle fun(): boolean
---@field Show fun()
---@field Hide fun()
---@field IsShown fun(): boolean
---@field SetCollapsed fun(collapsed: boolean)
---@field ToggleCollapse fun(): boolean
---@field IsCollapsed fun(): boolean
---@field Refresh fun()
---@field GetZoneName fun(mapID: integer): string
---@field GetFrame fun(): any

---@class HarvesterSettingsUI
---@field Init fun()
---@field Refresh fun()
---@field Open fun()
---@field GetPanel fun(): any
---@field GetCategoryID fun(): any
---@field ResetForTest fun()

---@class HarvesterCommands
---@field Register fun()
---@field Handle fun(msg: string?)

---@class HarvesterNS
---@field Util HarvesterUtil
---@field Catalog HarvesterCatalog
---@field Professions HarvesterProfessions
---@field Store HarvesterStore
---@field Share HarvesterShare
---@field Route HarvesterRouteMod
---@field Recorder HarvesterRecorder
---@field Pins HarvesterPins
---@field WaypointHUD HarvesterWaypointHUD
---@field FarmHUD HarvesterFarmHUD
---@field Vision HarvesterVision
---@field UI HarvesterUI
---@field SettingsUI HarvesterSettingsUI
---@field Commands HarvesterCommands
---@field RefreshAll fun()
