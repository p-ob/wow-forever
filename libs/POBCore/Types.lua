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

---@class POBCoreLib
---@field _safeVersion? integer
---@field _identityVersion? integer
---@field Safe POBCoreSafe
---@field Identity POBCoreIdentity

---@type POBCoreLib
POBCore = POBCore
