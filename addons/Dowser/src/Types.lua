---@meta
-- LuaLS type definitions for Dowser (not loaded by WoW at runtime).

---@alias DowserCategory "mining"|"herbalism"|"fishing"|"treasure"
---@alias DowserFilterMode "auto"|"all"|"mining"|"herbalism"|"fishing"|"treasure"

---@class DowserNode
---@field id integer
---@field mapID integer
---@field x number
---@field y number
---@field name string
---@field category DowserCategory
---@field icon integer
---@field count integer
---@field lastSeen integer
---@field variants? table<string, integer>

---@class DowserCatalogEntry
---@field name string
---@field category DowserCategory
---@field icon integer
---@field minSkill? integer

---@class DowserColor
---@field r number
---@field g number
---@field b number

---@class DowserProfessionState
---@field mining? integer
---@field herbalism? integer
---@field fishing? integer
---@field hasAny boolean

---@class DowserMissingTracking
---@field category DowserCategory
---@field label string
---@field index integer
---@field texture? integer

---@class DowserRoute
---@field mapID integer
---@field nodeIds integer[]
---@field currentIndex integer
---@field totalYards number
---@field isSingleTarget boolean

---@class DowserDB
---@field version integer
---@field nextNodeId integer
---@field filterMode? DowserFilterMode -- legacy field migrated into DowserCharDB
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
---@field nodes table<integer, DowserNode[]>

---@class DowserCharDB
---@field version integer
---@field filterMode DowserFilterMode

---@type DowserDB?
DowserDB = nil

---@type DowserCharDB?
DowserCharDB = nil

---@class DowserUtil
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

---@class DowserCatalog
---@field CATEGORY_COLORS table<DowserCategory, DowserColor>
---@field CATEGORY_LABELS table<DowserCategory, string>
---@field SPOT_LABELS table<DowserCategory, string>
---@field CATEGORY_ICONS table<DowserCategory, integer>
---@field NODES table<string, DowserCatalogEntry>
---@field ResolveNode fun(name: string?, categoryHint?: DowserCategory): DowserCategory?, string, integer
---@field CategoryFromSpell fun(spellID: integer?, spellName?: string): DowserCategory?

---@class DowserProfessions
---@field GetState fun(): DowserProfessionState
---@field ShouldShowCategory fun(category: DowserCategory, db: DowserDB, profState?: DowserProfessionState): boolean
---@field GetMissingTrackings fun(profState?: DowserProfessionState): DowserMissingTracking[]
---@field EnableTracking fun(index: integer): boolean
---@field EnableAllMissing fun(): integer

---@class DowserStore
---@field DEFAULTS DowserDB
---@field CHAR_DEFAULTS DowserCharDB
---@field Init fun(): DowserDB
---@field GetDB fun(): DowserDB
---@field GetCharDB fun(): DowserCharDB
---@field GetFilterMode fun(): DowserFilterMode
---@field SetFilterMode fun(mode: DowserFilterMode): boolean
---@field RecordNode fun(mapID: integer, x: number, y: number, name: string, category: DowserCategory, icon: integer, opts?: { gathered?: boolean }): DowserNode, boolean, boolean
---@field MergeSharedNode fun(mapID: integer, x: number, y: number, name: string, category: DowserCategory, icon: integer): DowserNode, boolean
---@field GetNodesForMap fun(mapID: integer, filterFn?: fun(node: DowserNode): boolean): DowserNode[]
---@field GetNodeById fun(mapID: integer, nodeId: integer): DowserNode?
---@field GetNearestNode fun(mapID: integer, px: number, py: number, filterFn?: fun(node: DowserNode): boolean): DowserNode?, number?
---@field ClearMap fun(mapID: integer): integer
---@field DeleteNode fun(mapID: integer, nodeId: integer): boolean
---@field MarkVisited fun(nodeId: integer)
---@field IsVisited fun(nodeId: integer): boolean
---@field GetVisitedRemainingSec fun(nodeId: integer): number
---@field ClearVisited fun()
---@field CheckProximityVisits fun(mapID: integer, px: number, py: number): boolean
---@field IsNodeVisibleAt fun(node: DowserNode, playerMapID?: integer, px?: number, py?: number): boolean
---@field GetAllNodes fun(filterFn?: fun(node: DowserNode): boolean): DowserNode[]
---@field GetVariantList fun(node: DowserNode): { name: string, count: integer }[]
---@field CountAllNodes fun(): integer, integer
---@field ExportMap fun(mapID: integer): string
---@field ImportString fun(payload: string): integer, integer, string?

---@class DowserShare
---@field PREFIX string
---@field Init fun()
---@field BroadcastNode fun(node: DowserNode, variantName?: string): integer
---@field ShareMap fun(mapID: integer, channel: string, target?: string): integer, string?
---@field OnAddonMessage fun(prefix: string?, text: string?, channel: string?, sender: string?)

---@class DowserRouteMod
---@field BuildLoop fun(mapID: integer, nodes: DowserNode[], startX?: number, startY?: number): DowserRoute?
---@field StartRoute fun(mapID: integer, startX?: number, startY?: number): DowserRoute?, string?
---@field SetSingleTarget fun(node: DowserNode): DowserRoute
---@field IsNodeInRoute fun(nodeId: integer?): boolean
---@field ToggleNode fun(node: DowserNode, startX?: number, startY?: number): DowserRoute?, boolean
---@field GetActiveRoute fun(): DowserRoute?
---@field GetCurrentTarget fun(): DowserNode?, integer?, integer?
---@field NextWaypoint fun(): DowserNode?
---@field PrevWaypoint fun(): DowserNode?
---@field StopRoute fun()
---@field UpdateProgress fun(mapID: integer, px: number, py: number): boolean

---@class DowserRecorder
---@field OnSpellCastSent fun(unit: string?, target: string?, castGUID: string?, spellID: integer?)
---@field OnSpellCastSucceeded fun(unit: string?, castGUID: string?, spellID: integer?)
---@field OnUIErrorMessage fun(errorType: integer?, message: string?)
---@field CaptureTooltipName fun()
---@field ResetPending fun()

---@class DowserPins
---@field Init fun()
---@field RefreshAll fun()
---@field RefreshWorldMap fun()
---@field UpdateMinimap fun()
---@field PingNode fun(node: DowserNode?): string?

---@class DowserWaypointHUD
---@field Init fun()
---@field Refresh fun()
---@field Update fun(skipArrivalCheck?: boolean)
---@field SetLocked fun(locked: boolean)
---@field ClearSuperTrack fun()

---@class DowserFarmHUD
---@field Init fun()
---@field Toggle fun(): boolean
---@field Enable fun(): boolean
---@field Disable fun(): boolean
---@field IsEnabled fun(): boolean

---@class DowserCompassArrow
---@field angle number
---@field minDist number
---@field primary DowserNode
---@field nodes DowserNode[]
---@field count integer

---@class DowserProximityAlertResult
---@field node DowserNode
---@field nodes DowserNode[]
---@field dist number
---@field direction string
---@field arrows DowserCompassArrow[]
---@field merged? boolean

---@class DowserVision
---@field Init fun()
---@field Toggle fun(): boolean
---@field Enable fun(): boolean
---@field Disable fun(): boolean
---@field Shutdown fun()
---@field IsEnabled fun(): boolean
---@field SetClutter fun(on: boolean): boolean
---@field OnSoftInteractChanged fun(oldTarget: any, newTarget: any): { name: string, category: DowserCategory, icon: integer }?
---@field OnNamePlateAdded fun(unit: any)
---@field OnNamePlateRemoved fun(unit: any)
---@field ClusterArrows fun(mapID: integer, px: number, py: number, nodes: DowserNode[], facing?: number, relativeArrows?: boolean): DowserCompassArrow[]
---@field UpdateProximityCompass fun(mapID?: integer, px?: number, py?: number): DowserCompassArrow[]?
---@field CheckProximityAlert fun(mapID?: integer, px?: number, py?: number): DowserProximityAlertResult?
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

---@class DowserUI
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

---@class DowserSettingsUI
---@field Init fun()
---@field Refresh fun()
---@field Open fun()
---@field GetPanel fun(): any
---@field GetCategoryID fun(): any
---@field ResetForTest fun()

---@class DowserCommands
---@field Register fun()
---@field Handle fun(msg: string?)

---@class DowserNS
---@field Util DowserUtil
---@field Catalog DowserCatalog
---@field Professions DowserProfessions
---@field Store DowserStore
---@field Share DowserShare
---@field Route DowserRouteMod
---@field Recorder DowserRecorder
---@field Pins DowserPins
---@field WaypointHUD DowserWaypointHUD
---@field FarmHUD DowserFarmHUD
---@field Vision DowserVision
---@field UI DowserUI
---@field SettingsUI DowserSettingsUI
---@field Commands DowserCommands
---@field RefreshAll fun()
