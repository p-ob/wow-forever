---@meta
-- LuaLS type definitions for the shared POBCore library (not loaded by WoW at runtime).

---@class POBCoreSafe
---@field IsSecret fun(value: any): boolean
---@field HasAnySecret fun(...: any): boolean
---@field TryCall fun(fn: any, ...: any): boolean, ...
---@field TryMethod fun(obj: any, methodName: string, ...: any): boolean, ...
---@field TryString fun(fn: any, ...: any): string?
---@field TryNumber fun(fn: any, ...: any): number?
---@field TryBool fun(fn: any, ...: any): boolean?

---@class POBCoreLib
---@field _safeVersion? integer
---@field Safe POBCoreSafe

---@type POBCoreLib
POBCore = POBCore
