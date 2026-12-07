---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function loadBanker()
    Mock.Reset()
    _G.BankerCharDB = nil
    _G.issecretvalue = nil
    _G.C_Bank = nil
    _G.C_Container = nil
    _G.C_Item = nil
    _G.TooltipDataProcessor = nil
    _G.GameTooltip = nil
    _G.ItemRefTooltip = nil
    _G.ShoppingTooltip1 = nil
    _G.ShoppingTooltip2 = nil
    _G.Enum = {
        BankType = { Character = 0, Account = 2 },
        BagIndex = {
            Characterbanktab = -2,
            CharacterBankTab_1 = 6,
            CharacterBankTab_2 = 7,
        },
        TooltipDataType = { Item = 0 },
    }

    local registeredEvents = {}
    local onEventHandler = nil
    _G.CreateFrame = function()
        return {
            RegisterEvent = function(_, ev)
                registeredEvents[ev] = true
            end,
            SetScript = function(_, scriptType, fn)
                if scriptType == "OnEvent" then
                    onEventHandler = fn
                end
            end,
        }
    end

    local ns = {}
    Mock.LoadModule("addons/Banker/src/Store.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/Scanner.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/Tooltip.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/Events.lua", "Banker", ns)

    local function fireEvent(event, ...)
        if onEventHandler then
            onEventHandler(ns.Events, event, ...)
        end
    end

    return ns, registeredEvents, fireEvent
end

return function(T)
    T.suite("Banker", {
        {
            name = "Store initializes SavedVariablesPerCharacter and tracks item counts",
            fn = function()
                local ns = loadBanker()

                local db = ns.Store.Init()
                T.assertEqual(db.version, 1, "initializes db version")
                T.assertFalse(ns.Store.HasScannedBank(), "not scanned before first bank visit")
                T.assertEqual(ns.Store.GetCachedCount(1234), 0, "unknown item returns 0")

                ns.Store.SetBankItems({ [1234] = 14, [5678] = 3, [9999] = 0 }, 1000)
                T.assertTrue(ns.Store.HasScannedBank(), "marked as scanned")
                T.assertEqual(ns.Store.GetCachedCount(1234), 14, "stores positive count")
                T.assertEqual(ns.Store.GetCachedCount(5678), 3, "stores second item")
                T.assertEqual(ns.Store.GetCachedCount(9999), 0, "ignores zero count")

                ns.Store.SetItemCount(1234, 0)
                T.assertEqual(ns.Store.GetCachedCount(1234), 0, "removes item when count set to 0")
            end,
        },
        {
            name = "Scanner scans bank tabs via C_Bank and accumulates stacks across slots",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function(bankType)
                        if bankType == _G.Enum.BankType.Character then
                            return { 6, 7 }
                        end
                        return {}
                    end,
                }

                local bankBags = {
                    [6] = {
                        [1] = { itemID = 2589, stackCount = 20 },
                        [2] = { itemID = 2589, stackCount = 7 },
                        [3] = { itemID = 4306, stackCount = 5 },
                    },
                    [7] = {
                        [1] = { itemID = 4306, stackCount = 10 },
                    },
                }

                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return bankBags[bagID] and 28 or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return bankBags[bagID] and bankBags[bagID][slot] or nil
                    end,
                }

                -- Scanning while closed should be a no-op
                T.assertFalse(ns.Scanner.ScanBank(), "does not scan when bank is closed")

                -- Opening the bank triggers a full scan
                fireEvent("BANKFRAME_OPENED")
                T.assertTrue(ns.Scanner.IsBankOpen(), "bank open flag set")
                T.assertEqual(ns.Store.GetCachedCount(2589), 27, "accumulates linen cloth stacks")
                T.assertEqual(ns.Store.GetCachedCount(4306), 15, "accumulates silk cloth across tabs")

                -- Modifying a bank slot while open updates the cache
                bankBags[7][1] = nil
                fireEvent("PLAYERBANKSLOTS_CHANGED", 1)
                T.assertEqual(ns.Store.GetCachedCount(4306), 5, "updates count after withdrawal")

                -- Closing the bank clears bankOpen
                fireEvent("BANKFRAME_CLOSED")
                T.assertFalse(ns.Scanner.IsBankOpen(), "bank open flag cleared on close")
            end,
        },
        {
            name = "Scanner falls back to Enum.BagIndex when C_Bank returns no purchased tabs",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return {}
                    end,
                }
                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return bagID == -2 and 24 or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        if bagID == -2 and slot == 1 then
                            return { itemID = 7068, stackCount = 4 }
                        end
                        return nil
                    end,
                }

                fireEvent("BANKFRAME_OPENED")
                T.assertEqual(ns.Store.GetCachedCount(7068), 4, "scans fallback Characterbanktab container")
            end,
        },
        {
            name = "Scanner combines live C_Item.GetItemCount with saved cache on login",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                -- Pre-seed cache from a previous session
                ns.Store.SetBankItems({ [100] = 12, [200] = 5 }, 500)

                -- Case 1: client has not populated live bank counts yet (returns bags-only)
                _G.C_Item = {
                    GetItemCount = function(_, includeBank)
                        if includeBank then
                            return 3
                        end
                        return 3
                    end,
                }

                fireEvent("PLAYER_ENTERING_WORLD")
                T.assertEqual(ns.Scanner.GetBankCount(100), 12, "preserves cached count when live bank data is not ready")

                -- Case 2: client has live bank counts populated
                _G.C_Item = {
                    GetItemCount = function(itemID, includeBank)
                        if itemID == 100 then
                            return includeBank and 18 or 3 -- 15 in bank
                        elseif itemID == 200 then
                            return includeBank and 2 or 2 -- 0 in bank
                        end
                        return 0
                    end,
                }

                T.assertTrue(ns.Scanner.RefreshFromLiveCounts(), "refreshes cache when live counts are populated")
                T.assertEqual(ns.Scanner.GetBankCount(100), 15, "uses live bank count")
                T.assertEqual(ns.Scanner.GetBankCount(200), 0, "clears stale item once live data is confirmed")
                T.assertEqual(ns.Store.GetCachedCount(100), 15, "syncs live count back to cache")
                T.assertEqual(ns.Store.GetCachedCount(200), 0, "removes zeroed item from cache")
            end,
        },
        {
            name = "Tooltip adds right-aligned In Bank line via TooltipDataProcessor for both positive and zero counts",
            fn = function()
                local ns, _, fireEvent = loadBanker()

                local postCallFn = nil
                _G.TooltipDataProcessor = {
                    AddTooltipPostCall = function(dataType, fn)
                        if dataType == _G.Enum.TooltipDataType.Item then
                            postCallFn = fn
                        end
                    end,
                }

                _G.C_Item = {
                    GetItemCount = function(itemID, includeBank)
                        if itemID == 2589 then
                            return includeBank and 24 or 10 -- 14 in bank
                        end
                        return includeBank and 5 or 5 -- 0 in bank
                    end,
                }

                fireEvent("ADDON_LOADED", "Banker")
                T.assertTrue(type(postCallFn) == "function", "registers TooltipDataProcessor post-call")

                local doubleLines = {}
                local fakeTooltip = {
                    AddDoubleLine = function(_, left, right, lr, lg, lb, rr, rg, rb)
                        doubleLines[#doubleLines + 1] = {
                            left = left,
                            right = right,
                            lr = lr,
                            lg = lg,
                            lb = lb,
                            rr = rr,
                            rg = rg,
                            rb = rb,
                        }
                    end,
                }

                -- Item with 14 in bank adds highlighted gold/white line
                postCallFn(fakeTooltip, { id = 2589 })
                T.assertEqual(#doubleLines, 1, "adds one line for banked item")
                T.assertEqual(doubleLines[1].left, "In Bank", "sets left label")
                T.assertEqual(doubleLines[1].right, "14", "sets right-aligned count")
                T.assertEqual(doubleLines[1].lr, 1.0, "uses gold label color for positive count")
                T.assertEqual(doubleLines[1].rr, 1.0, "uses crisp white value color for positive count")

                -- Item with 0 in bank adds muted gray line
                postCallFn(fakeTooltip, { id = 9999 })
                T.assertEqual(#doubleLines, 2, "also adds line when bank count is 0")
                T.assertEqual(doubleLines[2].left, "In Bank", "sets left label for zero count")
                T.assertEqual(doubleLines[2].right, "0", "sets right-aligned zero")
                T.assertEqual(doubleLines[2].lr, 0.6, "uses muted gray label for zero count")
                T.assertEqual(doubleLines[2].rr, 0.6, "uses muted gray value for zero count")
            end,
        },
        {
            name = "Tooltip falls back to OnTooltipSetItem hook and AddLine when needed",
            fn = function()
                local ns, _, fireEvent = loadBanker()

                local hookedFn = nil
                local addedLines = {}
                _G.GameTooltip = {
                    HasScript = function(_, scriptName)
                        return scriptName == "OnTooltipSetItem"
                    end,
                    HookScript = function(_, scriptName, fn)
                        if scriptName == "OnTooltipSetItem" then
                            hookedFn = fn
                        end
                    end,
                    GetItem = function()
                        return "Linen Cloth", "|cffffffff|Hitem:2589::::::::60:::::::|h[Linen Cloth]|h|r"
                    end,
                    AddLine = function(_, text)
                        addedLines[#addedLines + 1] = text
                    end,
                }

                ns.Store.Init()
                ns.Store.SetBankItems({ [2589] = 9 }, 100)

                fireEvent("ADDON_LOADED", "Banker")
                T.assertTrue(type(hookedFn) == "function", "hooks GameTooltip OnTooltipSetItem")

                hookedFn(_G.GameTooltip)
                T.assertEqual(#addedLines, 1, "adds line via legacy hook")
                T.assertEqual(addedLines[1], "|cffffd100In Bank:|r 9", "extracts itemID from hyperlink")
            end,
        },
        {
            name = "Handles secret values safely without throwing errors",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local secretToken = {}
                _G.issecretvalue = function(v)
                    return v == secretToken
                end

                _G.C_Item = {
                    GetItemCount = function()
                        return secretToken
                    end,
                }

                T.assertNil(ns.Scanner.GetLiveBankCount(2589), "returns nil when GetItemCount is secret")
                T.assertEqual(ns.Scanner.GetBankCount(secretToken), 0, "returns 0 when itemID is secret")

                local added = 0
                local fakeTooltip = {
                    AddLine = function()
                        added = added + 1
                    end,
                    GetItem = function()
                        return secretToken, secretToken
                    end,
                }
                ns.Tooltip.OnTooltipItem(fakeTooltip, { id = secretToken })
                ns.Tooltip.OnTooltipItem(fakeTooltip, { id = secretToken, hyperlink = secretToken })
                T.assertEqual(added, 0, "skips tooltip line when tooltip item data or hyperlink is secret")
            end,
        },
    })
end
