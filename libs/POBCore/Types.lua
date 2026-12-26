---@meta
-- LuaLS type definitions for the shared POBCore library (not loaded by WoW at runtime).

---@class POBCoreSafe
---@field IsSecret fun(value: any): boolean
---@field HasAnySecret fun(...: any): boolean
---@field TryCall fun(fn: any, ...: any): boolean, ...
---@field TryString fun(fn: any, ...: any): string?
---@field TryNumber fun(fn: any, ...: any): number?
---@field TryBool fun(fn: any, ...: any): boolean?

---@class POBCoreIdentity
---@field CompactRealm fun(realm: any): string?
---@field GetOwnRealm fun(): string?, string?
---@field GetUnitFullName fun(unit: string): string?, string?, string?
---@field GetUnitChatKeys fun(unit: string): string[]
---@field IsSelfOwnerKey fun(ownerKey?: string): boolean

---@class POBCoreOutdatedInfo
---@field reason "version"|"protocol"
---@field localVersion? string
---@field peerVersion? string
---@field localProtocol? integer
---@field peerProtocol? integer
---@field sender? string

---@class POBCoreVersionTrackerOpts
---@field addonName? string
---@field localVersion? string
---@field protocolVersion? integer
---@field shouldNotify? fun(): boolean
---@field onOutdated? fun(info: POBCoreOutdatedInfo)

---@class POBCoreVersionTracker
---@field GetLocalVersion fun(self: POBCoreVersionTracker): string?
---@field ObserveVersion fun(self: POBCoreVersionTracker, peerVersion: any, sender?: string): boolean
---@field ObserveProtocol fun(self: POBCoreVersionTracker, peerProtocol: any, sender?: string): boolean
---@field IsOutdated fun(self: POBCoreVersionTracker): boolean
---@field GetLatestPeerVersion fun(self: POBCoreVersionTracker): string?
---@field GetHighestPeerProtocol fun(self: POBCoreVersionTracker): integer?
---@field HasNotified fun(self: POBCoreVersionTracker): boolean
---@field Reset fun(self: POBCoreVersionTracker)

---@class POBCoreVersion
---@field Parse fun(raw: any): integer?, integer?, integer?
---@field Normalize fun(raw: any): string?
---@field Compare fun(a: any, b: any): integer?
---@field IsNewer fun(peerVersion: any, localVersion: any): boolean
---@field GetAddonVersion fun(addonName: any): string?
---@field CreateTracker fun(opts?: POBCoreVersionTrackerOpts): POBCoreVersionTracker

---@class POBCoreLib
---@field _safeVersion? integer
---@field _identityVersion? integer
---@field _versionModuleVersion? integer
---@field Safe POBCoreSafe
---@field Identity POBCoreIdentity
---@field Version POBCoreVersion

---@type POBCoreLib
POBCore = POBCore
