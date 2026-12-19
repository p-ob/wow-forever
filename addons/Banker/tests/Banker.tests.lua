---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

local function loadBanker()
    Mock.Reset()
    _G.POBCore = nil
    _G.BankerDB = nil
    _G.BankerCharDB = nil
    _G.issecretvalue = nil
    _G.UnitGUID = nil
    _G.GetPlayerInfoByGUID = nil
    _G.UnitFullName = nil
    _G.UnitName = function() return "TestChar" end
    _G.UnitClass = nil
    _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
    _G.C_ClassColor = nil
    _G.RAID_CLASS_COLORS = nil
    _G.C_Bank = nil
    _G.C_Container = nil
    _G.C_GuildBank = nil
    _G.C_Item = nil
    _G.C_Timer = nil
    _G.C_TooltipInfo = nil
    _G.CONTAINER_SLOTS = nil
    _G.GetInventoryItemID = nil
    _G.GetInventoryItemLink = nil
    _G.PickupInventoryItem = nil
    _G.GetCursorInfo = nil
    _G.ClearCursor = nil
    _G.InCombatLockdown = nil
    _G.ItemLocation = nil
    _G.IsInGuild = nil
    _G.GetGuildInfo = nil
    _G.GetRealmName = function() return "Camelot" end
    _G.GetNumGuildBankTabs = nil
    _G.GetGuildBankTabInfo = nil
    _G.GetCurrentGuildBankTab = nil
    _G.QueryGuildBankTab = nil
    _G.GetGuildBankItemInfo = nil
    _G.GetGuildBankItemLink = nil
    _G.BankFrame = nil
    _G.DEFAULT_CHAT_FRAME = nil
    _G.SlashCmdList = {}
    _G.SLASH_BANKER1 = nil
    _G.Settings = nil
    _G.InterfaceOptions_AddCategory = nil
    _G.InterfaceOptionsFrame_OpenToCategory = nil
    _G.TooltipDataProcessor = nil
    _G.GameTooltip = nil
    _G.ItemRefTooltip = nil
    _G.ShoppingTooltip1 = nil
    _G.ShoppingTooltip2 = nil
    _G.Enum = {
        BankType = { Character = 0, Account = 2 },
        BagIndex = {
            Backpack = 0,
            Bag_1 = 1,
            Bag_2 = 2,
            Bag_3 = 3,
            Bag_4 = 4,
            ReagentBag = 5,
            Characterbanktab = -2,
            CharacterBankTab_1 = 6,
            CharacterBankTab_2 = 7,
        },
        TooltipDataType = { Item = 0 },
    }

    local registeredEvents = {}
    local onEventHandler = nil
    local function makeMockTexture()
        return {
            desaturated = false,
            shown = true,
            SetAllPoints = function() end,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            SetSize = function() end,
            SetWidth = function() end,
            SetHeight = function() end,
            SetColorTexture = function() end,
            SetTexture = function() end,
            SetTexCoord = function() end,
            SetDesaturated = function(self, val)
                self.desaturated = val and true or false
            end,
            SetVertexColor = function() end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            IsShown = function(self) return self.shown end,
        }
    end
    local function makeMockFontString()
        return {
            text = "",
            shown = false,
            SetAllPoints = function() end,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            SetWidth = function() end,
            SetJustifyH = function() end,
            SetTextColor = function() end,
            SetShadowOffset = function() end,
            SetShadowColor = function() end,
            SetText = function(self, t)
                self.text = t
            end,
            Show = function(self)
                self.shown = true
            end,
            Hide = function(self)
                self.shown = false
            end,
        }
    end
    _G.CreateFrame = function(frameType)
        local scripts = {}
        if frameType == "Button" then
            local btn = {
                enabled = true,
                shown = false,
                frameLevel = 1,
                scripts = scripts,
                SetSize = function() end,
                SetWidth = function() end,
                SetHeight = function() end,
                SetPoint = function() end,
                ClearAllPoints = function() end,
                EnableMouse = function() end,
                RegisterForClicks = function() end,
                SetHighlightTexture = function() end,
                SetFontObject = function() end,
                SetAlpha = function() end,
                SetFrameLevel = function(self, level)
                    self.frameLevel = level
                end,
                Enable = function(self) self.enabled = true end,
                Disable = function(self) self.enabled = false end,
                SetEnabled = function(self, enabled)
                    self.enabled = enabled
                end,
                IsEnabled = function(self)
                    return self.enabled
                end,
                CreateTexture = makeMockTexture,
                CreateFontString = makeMockFontString,
                Show = function(self)
                    self.shown = true
                end,
                Hide = function(self)
                    self.shown = false
                end,
                IsShown = function(self)
                    return self.shown
                end,
                SetScript = function(_, scriptType, fn)
                    scripts[scriptType] = fn
                end,
                GetScript = function(_, scriptType)
                    return scripts[scriptType]
                end,
            }
            return btn
        end

        return {
            scripts = scripts,
            shown = true,
            SetSize = function() end,
            SetWidth = function() end,
            SetHeight = function() end,
            SetPoint = function() end,
            ClearAllPoints = function() end,
            EnableMouse = function() end,
            SetAlpha = function() end,
            CreateTexture = makeMockTexture,
            CreateFontString = makeMockFontString,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            IsShown = function(self) return self.shown end,
            RegisterEvent = function(_, ev)
                registeredEvents[ev] = true
            end,
            SetScript = function(_, scriptType, fn)
                scripts[scriptType] = fn
                if scriptType == "OnEvent" then
                    onEventHandler = fn
                end
            end,
            GetScript = function(_, scriptType)
                return scripts[scriptType]
            end,
        }
    end

    local ns = {}
    Mock.LoadModule("libs/POBCore/Safe.lua", "Banker", ns)
    Mock.LoadPOBUI("Banker")
    Mock.LoadModule("addons/Banker/src/Util.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/Store.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/Scanner.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/GuildBankScanner.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/Tooltip.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/Depositor.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/BagUpgrader.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/BankButton.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/SettingsUI.lua", "Banker", ns)
    Mock.LoadModule("addons/Banker/src/Commands.lua", "Banker", ns)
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
            name = "Store initializes account-wide BankerDB and tracks current character item counts",
            fn = function()
                local ns = loadBanker()

                local db = ns.Store.Init()
                T.assertEqual(db.version, 2, "initializes db version")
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
        {
            name = "Depositor finds matching bag items, skips locked items, and deposits into character bank",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                }
                _G.C_Item = {
                    GetItemMaxStackSizeByID = function()
                        return 20
                    end,
                }

                local containers = {
                    -- Player bags
                    [0] = {
                        numSlots = 4,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 12, isLocked = false, itemName = "Linen Cloth" },
                            [2] = { itemID = 9999, stackCount = 1, isLocked = false, itemName = "Hearthstone" },
                            [3] = { itemID = 2589, stackCount = 5, isLocked = true, itemName = "Linen Cloth" },
                        },
                    },
                    [1] = {
                        numSlots = 4,
                        slots = {
                            [2] = { itemID = 4306, stackCount = 8, isLocked = false, itemName = "Silk Cloth" },
                        },
                    },
                    -- Character bank tab 1
                    [6] = {
                        numSlots = 4,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 10, isLocked = false, itemName = "Linen Cloth" },
                            [2] = { itemID = 4306, stackCount = 20, isLocked = false, itemName = "Silk Cloth" },
                        },
                    },
                }

                local usedCalls = {}
                local messages = {}
                _G.DEFAULT_CHAT_FRAME = {
                    AddMessage = function(_, msg)
                        messages[#messages + 1] = msg
                    end,
                }
                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    UseContainerItem = function(bagID, slot, unitToken, bankType, reagentBankOpen)
                        usedCalls[#usedCalls + 1] = {
                            bagID = bagID,
                            slot = slot,
                            unitToken = unitToken,
                            bankType = bankType,
                            reagentBankOpen = reagentBankOpen,
                        }
                        containers[bagID].slots[slot] = nil
                    end,
                }

                -- Closed bank returns no matches
                T.assertEqual(#ns.Depositor.FindMatchingBagSlots(), 0, "returns no matches while bank is closed")

                fireEvent("BANKFRAME_OPENED")
                local matches = ns.Depositor.FindMatchingBagSlots()
                T.assertEqual(#matches, 2, "finds two unlocked matching stacks")
                T.assertEqual(matches[1].itemID, 2589, "first match is Linen Cloth")
                T.assertEqual(matches[2].itemID, 4306, "second match is Silk Cloth")

                local doneStacks, doneItems, doneSkipped = nil, nil, nil
                local started = ns.Depositor.DepositMatching(function(s, i, skipped)
                    doneStacks, doneItems, doneSkipped = s, i, skipped
                end)

                T.assertTrue(started, "starts deposit run")
                T.assertEqual(#usedCalls, 2, "deposits both matching stacks")
                T.assertEqual(usedCalls[1].bagID, 0, "first call uses backpack")
                T.assertEqual(usedCalls[1].slot, 1, "first call uses slot 1")
                T.assertEqual(usedCalls[1].bankType, _G.Enum.BankType.Character, "targets character bank")
                T.assertEqual(usedCalls[2].bagID, 1, "second call uses bag 1")
                T.assertEqual(usedCalls[2].slot, 2, "second call uses slot 2")
                T.assertEqual(doneStacks, 2, "reports 2 deposited stacks")
                T.assertEqual(doneItems, 20, "reports 20 deposited items")
                T.assertEqual(doneSkipped, 0, "reports 0 skipped")
                T.assertTrue(#messages > 0, "prints summary message to chat")
            end,
        },
        {
            name = "Depositor stops cleanly when bank is full except for partial stacks with room",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                }
                _G.C_Item = {
                    GetItemMaxStackSizeByID = function()
                        return 20
                    end,
                }

                local containers = {
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 5, isLocked = false }, -- bank has partial stack (15/20)
                            [2] = { itemID = 4306, stackCount = 5, isLocked = false }, -- bank stack is full (20/20), 0 free slots
                        },
                    },
                    [6] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 15, isLocked = false },
                            [2] = { itemID = 4306, stackCount = 20, isLocked = false },
                        },
                    },
                }

                local usedSlots = {}
                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    UseContainerItem = function(bagID, slot)
                        usedSlots[#usedSlots + 1] = bagID .. ":" .. slot
                        containers[bagID].slots[slot] = nil
                    end,
                }

                fireEvent("BANKFRAME_OPENED")
                local doneStacks, doneItems, doneSkipped = nil, nil, nil
                ns.Depositor.DepositMatching(function(s, i, skipped)
                    doneStacks, doneItems, doneSkipped = s, i, skipped
                end)

                T.assertEqual(#usedSlots, 1, "only deposits item that fits in partial bank stack")
                T.assertEqual(usedSlots[1], "0:1", "deposits Linen Cloth into partial stack")
                T.assertEqual(doneStacks, 1, "reports 1 deposited stack")
                T.assertEqual(doneItems, 5, "reports 5 deposited items")
                T.assertEqual(doneSkipped, 1, "reports 1 skipped due to full bank")
            end,
        },
        {
            name = "Depositor cancels queued steps immediately when bank closes",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                }
                local pendingTimer = nil
                _G.C_Timer = {
                    After = function(_, fn)
                        pendingTimer = fn
                    end,
                }

                local containers = {
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 10, isLocked = false },
                            [2] = { itemID = 2589, stackCount = 5, isLocked = false },
                        },
                    },
                    [6] = {
                        numSlots = 4,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 5, isLocked = false },
                        },
                    },
                }

                local moveCount = 0
                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    UseContainerItem = function(bagID, slot)
                        moveCount = moveCount + 1
                        containers[bagID].slots[slot] = nil
                    end,
                }

                fireEvent("BANKFRAME_OPENED")
                ns.Depositor.DepositMatching()
                T.assertEqual(moveCount, 1, "processes first item immediately")
                T.assertTrue(ns.Depositor.IsDepositing(), "remains in depositing state while timer is queued")
                T.assertTrue(type(pendingTimer) == "function", "schedules next deposit step via C_Timer")

                -- Close the bank before the timer fires
                fireEvent("BANKFRAME_CLOSED")
                T.assertFalse(ns.Depositor.IsDepositing(), "clears depositing state on bank close")

                -- Firing the stale timer callback must NOT call UseContainerItem
                pendingTimer()
                T.assertEqual(moveCount, 1, "does not deposit after bank closes")
            end,
        },
        {
            name = "BankButton updates count/enabled state on BankFrame and /banker deposit triggers deposit",
            fn = function()
                local ns, _, fireEvent = loadBanker()

                _G.BankFrame = {
                    GetFrameLevel = function()
                        return 10
                    end,
                }
                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                }

                local containers = {
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 6, isLocked = false, itemName = "Linen Cloth" },
                        },
                    },
                    [6] = {
                        numSlots = 4,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 4, isLocked = false, itemName = "Linen Cloth" },
                        },
                    },
                }

                local moved = 0
                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    UseContainerItem = function(bagID, slot)
                        moved = moved + 1
                        containers[bagID].slots[slot] = nil
                    end,
                }

                fireEvent("ADDON_LOADED", "Banker")
                T.assertEqual(_G.SLASH_BANKER1, "/banker", "registers /banker slash command")

                fireEvent("BANKFRAME_OPENED")
                local btn = ns.BankButton.GetButton()
                T.assertTrue(btn ~= nil, "creates Deposit Matching button on BankFrame")
                T.assertTrue(btn.shown, "shows button when bank is open")
                T.assertTrue(btn.enabled, "enables button when matching items exist")
                T.assertEqual(btn._badgeText, "1", "displays matching stack count badge")
                T.assertFalse(btn._icon.desaturated, "icon is full color when enabled")

                -- Trigger via slash command
                _G.SlashCmdList["BANKER"]("deposit")
                T.assertEqual(moved, 1, "/banker deposit moves matching item")
                T.assertFalse(btn.enabled, "disables button once no matching items remain")
                T.assertEqual(btn._badgeText, "", "clears badge when 0 matches remain")
                T.assertTrue(btn._icon.desaturated, "icon is desaturated when disabled")

                fireEvent("BANKFRAME_CLOSED")
                T.assertFalse(btn.shown, "hides button when bank closes")
            end,
        },
        {
            name = "GuildBankScanner queries viewable tabs, caches per guild, and Tooltip shows In Guild Bank only when > 0",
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

                local inGuild = true
                local guildName = "Knights of Camelot"
                _G.IsInGuild = function()
                    return inGuild
                end
                _G.GetGuildInfo = function()
                    return guildName
                end
                _G.GetRealmName = function()
                    return "Forever"
                end
                _G.C_GuildBank = {
                    IsGuildBankEnabled = function()
                        return true
                    end,
                }
                _G.GetNumGuildBankTabs = function()
                    return 3
                end
                _G.GetGuildBankTabInfo = function(tab)
                    if tab == 3 then
                        return "Officers", 123, false -- not viewable
                    end
                    return "Tab " .. tostring(tab), 123, true
                end
                _G.GetCurrentGuildBankTab = function()
                    return 1
                end

                local queriedTabs = {}
                _G.QueryGuildBankTab = function(tab)
                    queriedTabs[#queriedTabs + 1] = tab
                end

                local gbSlots = {
                    [1] = {
                        [1] = { texture = 111, count = 20, link = "|cffffffff|Hitem:2589::::::::60:::::::|h[Linen Cloth]|h|r" },
                        [2] = { texture = 111, count = 5, link = "|cffffffff|Hitem:2589::::::::60:::::::|h[Linen Cloth]|h|r" },
                    },
                    [2] = {
                        [1] = { texture = 222, count = 10, link = "|cffffffff|Hitem:2589::::::::60:::::::|h[Linen Cloth]|h|r" },
                    },
                    [3] = {
                        [1] = { texture = 333, count = 99, link = "|cffffffff|Hitem:2589::::::::60:::::::|h[Linen Cloth]|h|r" },
                    },
                }

                _G.GetGuildBankItemInfo = function(tab, slot)
                    local entry = gbSlots[tab] and gbSlots[tab][slot]
                    if entry then
                        return entry.texture, entry.count
                    end
                    return nil, 0
                end
                _G.GetGuildBankItemLink = function(tab, slot)
                    local entry = gbSlots[tab] and gbSlots[tab][slot]
                    return entry and entry.link or nil
                end

                fireEvent("ADDON_LOADED", "Banker")
                fireEvent("GUILDBANKFRAME_OPENED")
                -- Sequential tab queries: tab 1 queried on open, tab 2 after tab 1 completes
                fireEvent("GUILDBANKBAGSLOTS_CHANGED")
                fireEvent("GUILDBANKBAGSLOTS_CHANGED")

                T.assertEqual(#queriedTabs, 2, "queries only viewable guild bank tabs")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 35, "sums stacks across viewable tabs and skips unviewable tab 3")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(9999), 0, "returns 0 for item not in guild bank")

                -- Tooltip shows In Bank + In Guild Bank for item present in guild bank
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

                postCallFn(fakeTooltip, { id = 2589 })
                T.assertEqual(#doubleLines, 2, "adds both In Bank and In Guild Bank lines when guild count > 0")
                T.assertEqual(doubleLines[2].left, "In Guild Bank", "sets In Guild Bank label")
                T.assertEqual(doubleLines[2].right, "35", "sets right-aligned guild bank count")
                T.assertEqual(doubleLines[2].lg, 1.0, "uses guild-green label color")

                -- Item with 0 in guild bank omits In Guild Bank line
                postCallFn(fakeTooltip, { id = 9999 })
                T.assertEqual(#doubleLines, 3, "omits In Guild Bank line when guild bank count is 0")

                -- Switching guilds isolates cached counts (invalidated via PLAYER_GUILD_UPDATE)
                guildName = "Other Guild"
                fireEvent("PLAYER_GUILD_UPDATE", "player")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 0, "does not show previous guild's items after switching guilds")

                -- Leaving guild returns 0
                guildName = "Knights of Camelot"
                inGuild = false
                fireEvent("PLAYER_GUILD_UPDATE", "player")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 0, "returns 0 when not in a guild")

                fireEvent("GUILDBANKFRAME_CLOSED")
                T.assertFalse(ns.GuildBankScanner.IsGuildBankOpen(), "clears guild bank open flag on close")
            end,
        },
        {
            name = "Depositor stale timer callback does not clobber a newer deposit run",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                }
                local timers = {}
                _G.C_Timer = {
                    After = function(_, fn)
                        timers[#timers + 1] = fn
                    end,
                }

                local containers = {
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 10, isLocked = false },
                            [2] = { itemID = 2589, stackCount = 5, isLocked = false },
                        },
                    },
                    [6] = {
                        numSlots = 4,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 5, isLocked = false },
                        },
                    },
                }

                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    UseContainerItem = function(bagID, slot)
                        containers[bagID].slots[slot] = nil
                    end,
                }

                -- Start run 1, then close bank before timer 1 fires
                fireEvent("BANKFRAME_OPENED")
                ns.Depositor.DepositMatching()
                local staleTimer = timers[1]
                fireEvent("BANKFRAME_CLOSED")

                -- Reopen bank and start run 2 with a fresh item
                containers[0].slots[1] = { itemID = 2589, stackCount = 4, isLocked = false }
                containers[0].slots[2] = { itemID = 2589, stackCount = 3, isLocked = false }
                fireEvent("BANKFRAME_OPENED")
                T.assertTrue(ns.Depositor.DepositMatching(), "starts second deposit run")
                T.assertTrue(ns.Depositor.IsDepositing(), "second run is active")

                -- Firing run 1's stale timer must NOT clear run 2's depositing state
                staleTimer()
                T.assertTrue(ns.Depositor.IsDepositing(), "stale timer does not cancel active newer run")
            end,
        },
        {
            name = "Depositor counts only actually transferred quantity on partial merge and GetDepositPreview reflects capacity",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                }
                _G.C_Item = {
                    GetItemMaxStackSizeByID = function()
                        return 20
                    end,
                }

                local containers = {
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 10, isLocked = false, itemName = "Linen Cloth" }, -- only 1 can fit
                            [2] = { itemID = 4306, stackCount = 5, isLocked = false, itemName = "Silk Cloth" },   -- 0 can fit
                        },
                    },
                    [6] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 19, isLocked = false }, -- 1 room left
                            [2] = { itemID = 4306, stackCount = 20, isLocked = false }, -- 0 room left, 0 free slots
                        },
                    },
                }

                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    UseContainerItem = function(bagID, slot)
                        -- Simulate partial merge: only 1 of 10 Linen Cloth moves into bank slot 1
                        if bagID == 0 and slot == 1 then
                            containers[0].slots[1].stackCount = 9
                            containers[6].slots[1].stackCount = 20
                        end
                    end,
                }

                fireEvent("BANKFRAME_OPENED")

                local preview, skippedPreview = ns.Depositor.GetDepositPreview()
                T.assertEqual(#preview, 1, "capacity-aware preview includes only stacks that can move")
                T.assertEqual(preview[1].itemID, 2589, "preview includes Linen Cloth")
                T.assertEqual(preview[1].stackCount, 1, "preview reports only the 1 item that fits")
                T.assertEqual(skippedPreview, 2, "preview notes both partial overflow and full-bank skip")

                local doneStacks, doneItems, doneSkipped = nil, nil, nil
                ns.Depositor.DepositMatching(function(s, i, skipped)
                    doneStacks, doneItems, doneSkipped = s, i, skipped
                end)

                T.assertEqual(doneStacks, 1, "counts 1 stack with transferred items")
                T.assertEqual(doneItems, 1, "counts only the 1 actually transferred item, not all 10")
                T.assertEqual(doneSkipped, 2, "records full bank for remaining items")
            end,
        },
        {
            name = "GuildBankScanner preserves shared tabs when an alt lacks view permission and updates emptied tabs only after query completes",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.IsInGuild = function() return true end
                _G.GetGuildInfo = function() return "Knights" end
                _G.GetRealmName = function() return "Forever" end
                _G.C_GuildBank = { IsGuildBankEnabled = function() return true end }
                _G.GetNumGuildBankTabs = function() return 2 end
                _G.GetCurrentGuildBankTab = function() return 1 end
                _G.QueryGuildBankTab = function() end

                local tab2Viewable = true
                _G.GetGuildBankTabInfo = function(tab)
                    if tab == 2 then
                        return "Tab 2", 123, tab2Viewable
                    end
                    return "Tab 1", 123, true
                end

                local gbSlots = {
                    [1] = { [1] = { texture = 1, count = 10, link = "|Hitem:2589|h[Linen]|h" } },
                    [2] = { [1] = { texture = 1, count = 20, link = "|Hitem:4306|h[Silk]|h" } },
                }
                _G.GetGuildBankItemInfo = function(tab, slot)
                    local e = gbSlots[tab] and gbSlots[tab][slot]
                    return e and e.texture or nil, e and e.count or 0
                end
                _G.GetGuildBankItemLink = function(tab, slot)
                    local e = gbSlots[tab] and gbSlots[tab][slot]
                    return e and e.link or nil
                end

                -- Initial visit caches both tabs
                fireEvent("GUILDBANKFRAME_OPENED")
                fireEvent("GUILDBANKBAGSLOTS_CHANGED") -- tab 1 done
                fireEvent("GUILDBANKBAGSLOTS_CHANGED") -- tab 2 done
                fireEvent("GUILDBANKFRAME_CLOSED")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 10, "caches tab 1 Linen")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(4306), 20, "caches tab 2 Silk")

                -- Reopen when both tabs are empty before server data arrives:
                -- selected tab 1 must NOT be wiped before GUILDBANKBAGSLOTS_CHANGED!
                gbSlots[1] = {}
                gbSlots[2] = {}
                fireEvent("GUILDBANKFRAME_OPENED")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 10, "retains cached tab 1 while query is pending")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(4306), 20, "retains cached tab 2 while query is pending")

                -- Tab 1 query completes (confirmed empty) -> tab 1 cleared, tab 2 still retained
                fireEvent("GUILDBANKBAGSLOTS_CHANGED")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 0, "clears confirmed-empty tab 1 after query completes")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(4306), 20, "still retains pending tab 2")

                -- Tab 2 query completes (confirmed empty) -> non-selected tab 2 cleared!
                fireEvent("GUILDBANKBAGSLOTS_CHANGED")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(4306), 0, "clears confirmed-empty non-selected tab 2 after query completes")
                fireEvent("GUILDBANKFRAME_CLOSED")

                -- Re-seed tab 2, then open guild bank on an alt without view permission on tab 2 -> must preserve shared cache
                ns.Store.SetGuildBankTabItems("Knights@Forever", 2, { [4306] = 15 })
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(4306), 15, "seeded tab 2 count")
                tab2Viewable = false
                fireEvent("GUILDBANKFRAME_OPENED")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(4306), 15, "preserves shared tab snapshot when current char lacks view permission")
            end,
        },
        {
            name = "Depositor waits for locked slot to settle under latency and reports accurate counts",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                }
                _G.C_Item = {
                    GetItemMaxStackSizeByID = function()
                        return 20
                    end,
                }

                local containers = {
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 10, isLocked = false, itemName = "Linen Cloth" },
                        },
                    },
                    [6] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 5, isLocked = false, itemName = "Linen Cloth" },
                        },
                    },
                }

                local timers = {}
                _G.C_Timer = {
                    After = function(_, fn)
                        timers[#timers + 1] = fn
                    end,
                }

                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    UseContainerItem = function(bagID, slot)
                        -- Simulate high latency: item becomes locked immediately, moves later
                        local entry = containers[bagID].slots[slot]
                        if entry then
                            entry.isLocked = true
                        end
                    end,
                }

                fireEvent("BANKFRAME_OPENED")

                local doneStacks, doneItems, doneSkipped
                local started = ns.Depositor.DepositMatching(function(s, i, skipped)
                    doneStacks, doneItems, doneSkipped = s, i, skipped
                end)
                T.assertTrue(started, "starts deposit run")
                T.assertEqual(#timers, 1, "schedules first confirmation tick")

                -- Tick 1: still locked in flight (even if stackCount partially changed) -> must wait
                containers[0].slots[1].stackCount = 6
                local t1 = table.remove(timers, 1)
                t1()
                T.assertTrue(ns.Depositor.IsDepositing(), "keeps waiting while slot is locked even after partial stackCount change")
                T.assertEqual(doneStacks, nil, "does not prematurely complete")
                T.assertEqual(#timers, 1, "schedules retry tick")

                -- Server completes move before tick 2
                containers[0].slots[1] = nil
                containers[6].slots[1].stackCount = 15

                local t2 = table.remove(timers, 1)
                t2()
                T.assertFalse(ns.Depositor.IsDepositing(), "finishes once slot clears")
                T.assertEqual(doneStacks, 1, "counts 1 deposited stack after latency wait")
                T.assertEqual(doneItems, 10, "counts all 10 deposited items")
                T.assertEqual(doneSkipped, 0, "no skipped stacks")
            end,
        },
        {
            name = "Depositor skips items disallowed by C_Bank.IsItemAllowedInBankType and memoizes max stack size",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local maxStackCalls = 0
                _G.C_Item = {
                    GetItemMaxStackSizeByID = function()
                        maxStackCalls = maxStackCalls + 1
                        return 20
                    end,
                }
                _G.ItemLocation = {
                    CreateFromBagAndSlot = function(_, bagID, slot)
                        return { bagID = bagID, slotIndex = slot }
                    end,
                }
                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                    IsItemAllowedInBankType = function(_, loc)
                        -- Disallow bag 0 slot 2
                        return not (loc.bagID == 0 and loc.slotIndex == 2)
                    end,
                }

                local containers = {
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 5, isLocked = false },
                            [2] = { itemID = 2589, stackCount = 5, isLocked = false },
                        },
                    },
                    [6] = {
                        numSlots = 3,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 20, isLocked = false },
                            [2] = { itemID = 2589, stackCount = 10, isLocked = false },
                        },
                    },
                }

                local bankInfoReads = 0
                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        if bagID == 6 then
                            bankInfoReads = bankInfoReads + 1
                        end
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                }

                fireEvent("BANKFRAME_OPENED")
                bankInfoReads = 0

                local ready, skipped = ns.Depositor.GetDepositPreview()
                T.assertEqual(#ready, 1, "skips disallowed bag slot")
                T.assertEqual(ready[1].slot, 1, "keeps allowed bag slot")
                T.assertEqual(skipped, 0, "no skipped full slots")
                T.assertEqual(bankInfoReads, 3, "GetDepositPreview scans bank slots only once (not twice)")
                T.assertEqual(maxStackCalls, 1, "memoizes GetItemMaxStackSizeByID per itemID")
            end,
        },
        {
            name = "Events debounce bank slot bursts and do not wipe cache when closing bank",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.C_Bank = {
                    FetchPurchasedBankTabIDs = function()
                        return { 6 }
                    end,
                }

                local bankSlots = {
                    [1] = { itemID = 2589, stackCount = 15 },
                }
                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return bagID == 6 and 2 or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        if bagID == 6 then
                            return bankSlots[slot]
                        end
                        return nil
                    end,
                }

                local buttonRefreshes = 0
                local origRefresh = ns.BankButton.Refresh
                ns.BankButton.Refresh = function()
                    buttonRefreshes = buttonRefreshes + 1
                    origRefresh()
                end

                local timers = {}
                _G.C_Timer = {
                    After = function(_, fn)
                        timers[#timers + 1] = fn
                    end,
                }

                fireEvent("BANKFRAME_OPENED")
                T.assertEqual(ns.Store.GetCachedCount(2589), 15, "caches initial bank scan")
                buttonRefreshes = 0

                -- Burst of 4 events in one frame should scan immediately and coalesce button refresh
                bankSlots[1] = { itemID = 2589, stackCount = 20 }
                fireEvent("PLAYERBANKSLOTS_CHANGED", 1)
                fireEvent("PLAYERBANKSLOTS_CHANGED", 2)
                fireEvent("BAG_UPDATE_DELAYED")
                fireEvent("BANK_TABS_CHANGED")
                T.assertEqual(ns.Store.GetCachedCount(2589), 20, "captures updated bank count synchronously before close")
                T.assertEqual(#timers, 1, "coalesces BankButton.Refresh burst into a single timer")
                T.assertEqual(buttonRefreshes, 0, "defers button refresh until coalesced timer fires")

                timers[1]()
                T.assertEqual(buttonRefreshes, 1, "runs BankButton.Refresh once when coalesced timer fires")

                -- Slot change right before BANKFRAME_CLOSED is still saved even if timer never runs
                bankSlots[1] = { itemID = 2589, stackCount = 25 }
                fireEvent("PLAYERBANKSLOTS_CHANGED", 1)
                -- Simulate client unloading bank slots before BANKFRAME_CLOSED fires
                bankSlots[1] = nil
                fireEvent("BANKFRAME_CLOSED")
                T.assertEqual(ns.Store.GetCachedCount(2589), 25, "retains latest bank count captured before BANKFRAME_CLOSED")
            end,
        },
        {
            name = "GuildBankScanner scans only changed tab normally and protects cached tabs after timeout",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.IsInGuild = function() return true end
                _G.GetGuildInfo = function() return "Knights" end
                _G.GetRealmName = function() return "Forever" end
                _G.C_GuildBank = { IsGuildBankEnabled = function() return true end }
                _G.GetNumGuildBankTabs = function() return 2 end
                _G.GetGuildBankTabInfo = function(tab)
                    return "Tab " .. tab, 123, true
                end

                local queriedTabs = {}
                _G.QueryGuildBankTab = function(tab)
                    queriedTabs[#queriedTabs + 1] = tab
                end

                local gbSlots = {
                    [1] = { [1] = { texture = 1, count = 5, link = "|Hitem:2589|h[Linen]|h" } },
                    [2] = { [1] = { texture = 1, count = 9, link = "|Hitem:4306|h[Silk]|h" } },
                }
                local tabReadCounts = { [1] = 0, [2] = 0 }
                _G.GetGuildBankItemInfo = function(tab, slot)
                    tabReadCounts[tab] = (tabReadCounts[tab] or 0) + 1
                    local e = gbSlots[tab] and gbSlots[tab][slot]
                    return e and e.texture or nil, e and e.count or 0
                end
                _G.GetGuildBankItemLink = function(tab, slot)
                    local e = gbSlots[tab] and gbSlots[tab][slot]
                    return e and e.link or nil
                end

                local timers = {}
                _G.C_Timer = {
                    After = function(_, fn)
                        timers[#timers + 1] = fn
                    end,
                }

                -- Normal visit (no timeout): GUILDBANKBAGSLOTS_CHANGED scans only the hydrated tab
                fireEvent("GUILDBANKFRAME_OPENED")
                T.assertEqual(#queriedTabs, 1, "queries tab 1 first")
                tabReadCounts[1] = 0
                tabReadCounts[2] = 0
                fireEvent("GUILDBANKBAGSLOTS_CHANGED") -- tab 1 completes -> queries tab 2
                T.assertTrue(tabReadCounts[1] > 0, "scans tab 1 when tab 1 completes")
                T.assertEqual(tabReadCounts[2], 0, "does not rescan tab 2 when tab 1 completes")

                tabReadCounts[1] = 0
                tabReadCounts[2] = 0
                fireEvent("GUILDBANKBAGSLOTS_CHANGED") -- tab 2 completes
                T.assertEqual(tabReadCounts[1], 0, "does not rescan tab 1 when tab 2 completes")
                T.assertTrue(tabReadCounts[2] > 0, "scans tab 2 when tab 2 completes")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(4306), 9, "caches tab 2 count")
                fireEvent("GUILDBANKFRAME_CLOSED")

                -- Reopen with tab 1 stalled and tab 2 not yet loaded (empty slots)
                queriedTabs = {}
                timers = {}
                gbSlots[1] = {}
                gbSlots[2] = {}
                fireEvent("GUILDBANKFRAME_OPENED")
                T.assertEqual(#timers, 1, "schedules stall timeout for tab 1")

                -- Tab 1 times out -> advances to tab 2
                timers[1]()
                T.assertEqual(#queriedTabs, 2, "advances to tab 2 after tab 1 query times out")
                T.assertEqual(queriedTabs[2], 2, "second query is tab 2")

                -- Late reply for tab 1 arrives while tab 2 is still empty -> must NOT wipe cached tab 2!
                gbSlots[1] = { [1] = { texture = 1, count = 12, link = "|Hitem:2589|h[Linen]|h" } }
                fireEvent("GUILDBANKBAGSLOTS_CHANGED")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 12, "picks up late reply items for tab 1")
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(4306), 9, "does not wipe cached tab 2 on untagged event after timeout")
            end,
        },
        {
            name = "Secret isLocked skips slot, Depositor rechecks freed capacity mid-run, and GuildBankScanner retries nil guild name",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                -- 1) Secret isLocked must be treated as locked (skipped)
                local SECRET = { __secret = true }
                _G.issecretvalue = function(v)
                    return v == SECRET
                end
                _G.C_Bank = { FetchPurchasedBankTabIDs = function() return { 6 } end }
                _G.C_Item = { GetItemMaxStackSizeByID = function() return 20 end }

                local containers = {
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 5, isLocked = SECRET },
                            [2] = { itemID = 2589, stackCount = 4, isLocked = false },
                        },
                    },
                    [6] = {
                        numSlots = 1,
                        slots = {
                            [1] = { itemID = 2589, stackCount = 20, isLocked = false }, -- bank full initially
                        },
                    },
                }

                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    UseContainerItem = function(bagID, slot)
                        -- Move into bank slot 2 once space exists
                        if containers[6].numSlots >= 2 and containers[6].slots[2] == nil then
                            containers[6].slots[2] = containers[bagID].slots[slot]
                            containers[bagID].slots[slot] = nil
                        end
                    end,
                }

                fireEvent("BANKFRAME_OPENED")
                local matches = ns.Depositor.FindMatchingBagSlots()
                T.assertEqual(#matches, 1, "skips bag slot whose isLocked is a secret value")
                T.assertEqual(matches[1].slot, 2, "keeps unlocked bag slot")

                -- 2) Depositor rechecks live bank capacity before skipping if space opens mid-run
                containers[0].slots[1] = { itemID = 2589, stackCount = 5, isLocked = false }
                local timers = {}
                _G.C_Timer = {
                    After = function(_, fn)
                        timers[#timers + 1] = fn
                    end,
                }

                local doneStacks, doneItems, doneSkipped
                ns.Depositor.DepositMatching(function(s, i, skipped)
                    doneStacks, doneItems, doneSkipped = s, i, skipped
                end)
                -- Slot 1 was skipped because bank was full (1/1); now a second bank slot becomes free before slot 2 runs
                containers[6].numSlots = 2
                while #timers > 0 do
                    local fn = table.remove(timers, 1)
                    fn()
                end
                T.assertEqual(doneStacks, 1, "rechecks live capacity and deposits slot 2 once space opens")
                T.assertEqual(doneItems, 4, "deposits all 4 items from slot 2")
                T.assertEqual(doneSkipped, 1, "counts only slot 1 as skipped")

                -- 3) GuildBankScanner does not cache temporary nil from GetGuildInfo("player")
                _G.issecretvalue = nil
                local loadedGuildName = nil
                _G.IsInGuild = function() return true end
                _G.GetGuildInfo = function() return loadedGuildName end
                _G.GetRealmName = function() return "Forever" end

                ns.Store.SetGuildBankTabItems("Knights@Forever", 1, { [2589] = 33 })
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 0, "returns 0 while GetGuildInfo is not yet loaded")

                loadedGuildName = "Knights"
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 33, "retries and resolves guild key once GetGuildInfo loads")
            end,
        },
        {
            name = "BankButton hover tooltip truncates preview at 8 item types and slash commands handle help/closed/unknown",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local messages = {}
                _G.DEFAULT_CHAT_FRAME = {
                    AddMessage = function(_, msg)
                        messages[#messages + 1] = msg
                    end,
                }

                -- Slash command edge cases
                _G.SlashCmdList["BANKER"]("help")
                local afterHelp = #messages
                _G.SlashCmdList["BANKER"]("bogus")
                _G.SlashCmdList["BANKER"]("deposit")
                T.assertTrue(afterHelp >= 1, "help prints at least one line")
                T.assertEqual(#messages, afterHelp + 2, "prints help, unknown command, and bank-closed messages")
                T.assertTrue(string.find(messages[1], "Commands:", 1, true) ~= nil, "help mentions Commands")
                T.assertTrue(string.find(messages[afterHelp + 1], "Unknown command", 1, true) ~= nil, "unknown command warns user")
                T.assertTrue(string.find(messages[afterHelp + 2], "Open your bank first", 1, true) ~= nil, "deposit warns when bank closed")

                -- BankButton hover preview truncation (> 8 distinct item types)
                _G.BankFrame = { GetFrameLevel = function() return 5 end }
                _G.C_Bank = { FetchPurchasedBankTabIDs = function() return { 6 } end }
                _G.C_Item = { GetItemMaxStackSizeByID = function() return 20 end }

                local bagSlots = {}
                local bankSlots = {}
                for i = 1, 10 do
                    local id = 1000 + i
                    bagSlots[i] = { itemID = id, stackCount = 2, isLocked = false, itemName = "Item " .. i }
                    bankSlots[i] = { itemID = id, stackCount = 5, isLocked = false, itemName = "Item " .. i }
                end
                _G.C_Container = {
                    GetContainerNumSlots = function(bagID)
                        if bagID == 0 then return 10 end
                        if bagID == 6 then return 20 end
                        return 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        if bagID == 0 then return bagSlots[slot] end
                        if bagID == 6 then return bankSlots[slot] end
                        return nil
                    end,
                }

                local lines = {}
                local doubleLines = {}
                _G.GameTooltip = {
                    SetOwner = function() end,
                    SetText = function() end,
                    AddLine = function(_, text)
                        lines[#lines + 1] = text
                    end,
                    AddDoubleLine = function(_, left, right)
                        doubleLines[#doubleLines + 1] = { left = left, right = right }
                    end,
                    Show = function() end,
                    Hide = function() end,
                    IsOwned = function() return false end,
                }

                fireEvent("BANKFRAME_OPENED")
                local btn = ns.BankButton.GetButton()
                T.assertTrue(btn ~= nil, "creates deposit button")
                btn.scripts.OnEnter(btn)

                T.assertEqual(#doubleLines, 8, "limits preview rows to MAX_PREVIEW_ITEMS (8)")
                local foundOverflow = false
                for i = 1, #lines do
                    if string.find(lines[i], "...and 2 more item types", 1, true) then
                        foundOverflow = true
                    end
                end
                T.assertTrue(foundOverflow, "shows overflow summary for remaining item types")
            end,
        },
        {
            name = "BankButton raises its frame level above BankFrame.NineSlice and TitleContainer",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                _G.BankFrame = {
                    GetFrameLevel = function() return 10 end,
                    NineSlice = { GetFrameLevel = function() return 500 end },
                    TitleContainer = { GetFrameLevel = function() return 510 end },
                }

                fireEvent("BANKFRAME_OPENED")
                local btn = ns.BankButton.GetButton()
                T.assertTrue(btn ~= nil, "creates deposit button")
                T.assertEqual(btn.frameLevel, 520, "raises button above NineSlice and TitleContainer")
            end,
        },
        {
            name = "BagUpgrader plans inventory and bank bag upgrades respecting bag family and size",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                -- Bag definitions: itemID -> { slots, family, subClassID, name, isBoE }
                local bagDefs = {
                    [100] = { slots = 8, family = 0, subClassID = 0, name = "8-Slot Bag" },
                    [101] = { slots = 10, family = 0, subClassID = 0, name = "10-Slot Bag" },
                    [102] = { slots = 12, family = 0, subClassID = 0, name = "12-Slot Silk Bag", isBoE = true },
                    [103] = { slots = 14, family = 0, subClassID = 0, name = "14-Slot Mageweave Bag" },
                    [200] = { slots = 12, family = 32, subClassID = 2, name = "12-Slot Herb Bag" },
                    [201] = { slots = 16, family = 32, subClassID = 2, name = "16-Slot Herb Bag" },
                }

                local equipped = {
                    [31] = { bagID = 1, itemID = 101 }, -- Bag 1: 10-slot normal
                    [32] = { bagID = 2, itemID = 200 }, -- Bag 2: 12-slot Herb
                    [33] = { bagID = 3, itemID = nil }, -- Bag 3: Empty
                    [34] = { bagID = 4, itemID = 102 }, -- Bag 4: 12-slot normal
                    [65] = { bagID = 7, itemID = 100 }, -- Bank Bag 1: 8-slot normal
                    [66] = { bagID = 8, itemID = nil }, -- Bank Bag 2: Empty
                }

                local bagIDToInv = { [1] = 31, [2] = 32, [3] = 33, [4] = 34, [6] = 64, [7] = 65, [8] = 66 }
                local containers = {
                    [0] = {
                        numSlots = 16,
                        family = 0,
                        slots = {
                            [1] = { itemID = 103, stackCount = 1, itemName = "14-Slot Mageweave Bag" },
                            [2] = { itemID = 102, stackCount = 1, itemName = "12-Slot Silk Bag" },
                            [3] = { itemID = 201, stackCount = 1, itemName = "16-Slot Herb Bag" },
                            [4] = { itemID = 101, stackCount = 1, itemName = "10-Slot Bag" },
                        },
                    },
                    [1] = { numSlots = 10, family = 0, slots = {} },
                    [2] = { numSlots = 12, family = 32, slots = {} },
                    [3] = { numSlots = 0, family = 0, slots = {} },
                    [4] = { numSlots = 12, family = 0, slots = {} },
                    [6] = { numSlots = 48, family = 0, slots = {} }, -- Built-in main bank
                    [7] = { numSlots = 8, family = 0, slots = {} },
                    [8] = { numSlots = 0, family = 0, slots = {} },
                }

                _G.C_Bank = {
                    ShouldUsePlayerBagsInBank = function() return true end,
                    FetchPurchasedBankTabIDs = function() return { 6, 7, 8 } end,
                }
                _G.C_Container = {
                    ContainerIDToInventoryID = function(bagID) return bagIDToInv[bagID] end,
                    GetContainerNumSlots = function(bagID)
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerNumFreeSlots = function(bagID)
                        local c = containers[bagID]
                        if not c then return 0, 0 end
                        return c.numSlots, c.family
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    GetBagName = function(bagID)
                        local inv = bagIDToInv[bagID]
                        local eq = inv and equipped[inv]
                        local def = eq and eq.itemID and bagDefs[eq.itemID]
                        return def and def.name or nil
                    end,
                }
                _G.GetInventoryItemID = function(_, invSlot)
                    return equipped[invSlot] and equipped[invSlot].itemID or nil
                end
                _G.C_Item = {
                    GetItemInfoInstant = function(itemID)
                        local def = bagDefs[itemID]
                        if not def then return nil end
                        return itemID, "Container", "Bag", "INVTYPE_BAG", 133633, 1, def.subClassID
                    end,
                    GetItemFamily = function(itemID)
                        return bagDefs[itemID] and bagDefs[itemID].family or 0
                    end,
                    GetItemInfo = function(itemID)
                        local def = bagDefs[itemID]
                        if not def then return nil end
                        return def.name, nil, 1, 1, 0, "Container", "Bag", 1, "INVTYPE_BAG", 133633, 0, 1, def.subClassID, def.isBoE and 2 or 0
                    end,
                }
                _G.C_TooltipInfo = {
                    GetBagItem = function(bagID, slot)
                        local info = containers[bagID] and containers[bagID].slots[slot]
                        local def = info and bagDefs[info.itemID]
                        if not def then return nil end
                        return { lines = { { leftText = def.name }, { leftText = tostring(def.slots) .. " Slot Bag" } } }
                    end,
                }

                -- Bank closed: only inventory upgrades planned.
                local invPlans = ns.BagUpgrader.PlanUpgrades("bags")
                T.assertEqual(#invPlans, 3, "plans 3 inventory upgrades (empty Bag 3, 10-slot Bag 1, 12-slot Herb Bag 2)")
                T.assertEqual(invPlans[1].target.bagID, 3, "fills empty Bag 3 first")
                T.assertEqual(invPlans[1].candidate.slotCount, 14, "assigns largest normal bag (14-slot) to empty slot")
                T.assertEqual(invPlans[2].target.bagID, 1, "upgrades 10-slot Bag 1 second")
                T.assertEqual(invPlans[2].candidate.slotCount, 12, "assigns 12-slot normal bag to Bag 1")
                T.assertTrue(invPlans[2].candidate.isBoE, "marks unbound BoE candidate")
                T.assertEqual(invPlans[3].target.bagID, 2, "upgrades 12-slot Herb Bag 2 with 16-slot Herb Bag")
                T.assertEqual(invPlans[3].candidate.itemID, 201, "matches specialty bag family")

                -- Bank open: scope 'bank' plans bank bag upgrades too (skipping built-in main bank tab 6).
                fireEvent("BANKFRAME_OPENED")
                local bankPlans = ns.BagUpgrader.PlanUpgrades("bank")
                T.assertEqual(#bankPlans, 2, "plans 2 bank bag upgrades (empty Bank Bag 2, 8-slot Bank Bag 1)")
                T.assertEqual(bankPlans[1].target.bagID, 8, "fills empty Bank Bag 2 first")
                T.assertEqual(bankPlans[2].target.bagID, 7, "upgrades 8-slot Bank Bag 1 second")
            end,
        },
        {
            name = "BagUpgrader executes direct swap, candidate-inside-target move, and Classic empty-first fallback",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local bagDefs = {
                    [100] = { slots = 8, name = "8-Slot Bag" },
                    [101] = { slots = 10, name = "10-Slot Bag" },
                    [102] = { slots = 12, name = "12-Slot Bag" },
                }

                -- Simulate Classic empty-bag-first enforcement: PickupInventoryItem rejects non-empty bag!
                local enforceEmptyBeforeUnequip = true
                local cursor = nil -- { itemID, stackCount, itemName, fromBag, fromSlot }

                local bagIDToInv = { [1] = 31, [2] = 32, [6] = 64, [7] = 65 }
                local invToBagID = { [31] = 1, [32] = 2, [65] = 7 }
                local equipped = { [31] = 101, [32] = 102, [65] = 100 }
                local containers = {
                    [0] = { numSlots = 4, slots = { [1] = { itemID = 9001, stackCount = 1, itemName = "Hearthstone" } } },
                    -- Bag 1 (10-slot) has an item AND the new 12-slot bag sitting INSIDE it!
                    [1] = {
                        numSlots = 10,
                        slots = {
                            [1] = { itemID = 9002, stackCount = 5, itemName = "Linen Cloth" },
                            [2] = { itemID = 102, stackCount = 1, itemName = "12-Slot Bag" },
                        },
                    },
                    [2] = { numSlots = 12, slots = {} },
                    -- Built-in main bank (48 slots)
                    [6] = { numSlots = 48, slots = {} },
                    -- Bank Bag 1 (tabID 7, 8-slot) has 1 item in it
                    [7] = {
                        numSlots = 8,
                        slots = {
                            [1] = { itemID = 9003, stackCount = 2, itemName = "Copper Ore" },
                        },
                    },
                }

                local function countOccupied(bagID)
                    local c = containers[bagID]
                    if not c then return 0 end
                    local n = 0
                    for s = 1, c.numSlots do
                        if c.slots[s] then n = n + 1 end
                    end
                    return n
                end

                _G.C_Bank = {
                    ShouldUsePlayerBagsInBank = function() return true end,
                    FetchPurchasedBankTabIDs = function() return { 6, 7 } end,
                }
                _G.C_Container = {
                    ContainerIDToInventoryID = function(bagID) return bagIDToInv[bagID] end,
                    GetContainerNumSlots = function(bagID) return containers[bagID] and containers[bagID].numSlots or 0 end,
                    GetContainerNumFreeSlots = function(bagID)
                        local c = containers[bagID]
                        if not c then return 0, 0 end
                        return c.numSlots - countOccupied(bagID), 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    PickupContainerItem = function(bagID, slot)
                        local c = containers[bagID]
                        if not c then return end
                        if cursor == nil then
                            local item = c.slots[slot]
                            if item then
                                cursor = { itemID = item.itemID, stackCount = item.stackCount, itemName = item.itemName, fromBag = bagID, fromSlot = slot }
                            end
                        else
                            local existing = c.slots[slot]
                            if cursor.fromBag and cursor.fromSlot then
                                containers[cursor.fromBag].slots[cursor.fromSlot] = existing
                            end
                            c.slots[slot] = { itemID = cursor.itemID, stackCount = cursor.stackCount, itemName = cursor.itemName }
                            cursor = nil
                        end
                    end,
                }
                _G.GetInventoryItemID = function(_, invSlot) return equipped[invSlot] end
                _G.PickupInventoryItem = function(invSlot)
                    if not cursor then return end
                    local bagID = invToBagID[invSlot]
                    local newDef = bagDefs[cursor.itemID]
                    if not bagID or not newDef then return end
                    if enforceEmptyBeforeUnequip and countOccupied(bagID) > 0 then
                        -- Server rejects unequipping non-empty bag; cursor keeps the item.
                        return
                    end
                    local oldItemID = equipped[invSlot]
                    if cursor.fromBag and cursor.fromSlot then
                        containers[cursor.fromBag].slots[cursor.fromSlot] = nil
                    end
                    equipped[invSlot] = cursor.itemID
                    containers[bagID].numSlots = newDef.slots
                    if oldItemID then
                        cursor = { itemID = oldItemID, stackCount = 1, itemName = bagDefs[oldItemID].name }
                    else
                        cursor = nil
                    end
                end
                _G.GetCursorInfo = function()
                    if cursor then return "item", cursor.itemID end
                    return nil
                end
                _G.ClearCursor = function() cursor = nil end
                _G.C_Item = {
                    GetItemInfoInstant = function(itemID)
                        if bagDefs[itemID] then
                            return itemID, "Container", "Bag", "INVTYPE_BAG", 133633, 1, 0
                        end
                        return itemID, "Trade Goods", "Cloth", "", 132889, 7, 5
                    end,
                    GetItemFamily = function() return 0 end,
                }
                _G.C_TooltipInfo = {
                    GetBagItem = function(bagID, slot)
                        local info = containers[bagID] and containers[bagID].slots[slot]
                        local def = info and bagDefs[info.itemID]
                        if not def then return nil end
                        return { lines = { { leftText = tostring(def.slots) .. " Slot Bag" } } }
                    end,
                }

                fireEvent("BANKFRAME_OPENED")

                local completedCount, completedReason
                local started = ns.BagUpgrader.UpgradeBags("all", function(count, reason)
                    completedCount = count
                    completedReason = reason
                end)

                T.assertTrue(started, "starts bag upgrade run")
                T.assertEqual(completedReason, nil, "completes without error")
                -- Cascading upgrade: 12-slot replaces 10-slot Bag 1, then the freed 10-slot replaces 8-slot Bank Bag 1!
                T.assertEqual(completedCount, 2, "upgrades Bag 1 (10->12) and cascades freed 10-slot into Bank Bag 1 (8->10)")
                T.assertEqual(equipped[31], 102, "Bag 1 now has 12-slot bag equipped")
                T.assertEqual(containers[1].numSlots, 12, "Bag 1 now has 12 slots")
                T.assertEqual(equipped[65], 101, "Bank Bag 1 now has the freed 10-slot bag equipped")
                T.assertEqual(containers[7].numSlots, 10, "Bank Bag 1 now has 10 slots")
            end,
        },
        {
            name = "BagUpgrader pauses cleanly on EQUIP_BIND_CONFIRM and refuses in combat",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local messages = {}
                _G.DEFAULT_CHAT_FRAME = {
                    AddMessage = function(_, msg) messages[#messages + 1] = msg end,
                }

                -- Combat refusal
                _G.InCombatLockdown = function() return true end
                T.assertFalse(ns.BagUpgrader.UpgradeBags("bags"), "refuses to run during combat")
                _G.InCombatLockdown = function() return false end

                -- BoE bind confirmation pause
                local equipped = { [31] = 101 }
                local containers = {
                    [0] = { numSlots = 4, slots = { [1] = { itemID = 102, stackCount = 1, itemName = "BoE 12-Slot Bag" } } },
                    [1] = { numSlots = 10, slots = {} },
                }
                _G.C_Container = {
                    ContainerIDToInventoryID = function(bagID) return bagID == 1 and 31 or nil end,
                    GetContainerNumSlots = function(bagID) return containers[bagID] and containers[bagID].numSlots or 0 end,
                    GetContainerNumFreeSlots = function(bagID) return containers[bagID] and containers[bagID].numSlots or 0, 0 end,
                    GetContainerItemInfo = function(bagID, slot) return containers[bagID] and containers[bagID].slots[slot] or nil end,
                    PickupContainerItem = function() end,
                }
                _G.GetInventoryItemID = function(_, invSlot) return equipped[invSlot] end
                _G.PickupInventoryItem = function()
                    fireEvent("EQUIP_BIND_CONFIRM", 31)
                end
                _G.C_Item = {
                    GetItemInfoInstant = function(itemID)
                        if itemID == 101 or itemID == 102 then
                            return itemID, "Container", "Bag", "INVTYPE_BAG", 133633, 1, 0
                        end
                        return nil
                    end,
                    GetItemFamily = function() return 0 end,
                }
                _G.C_TooltipInfo = {
                    GetBagItem = function()
                        return { lines = { { leftText = "12 Slot Bag" } } }
                    end,
                }

                local doneCount, doneReason
                ns.BagUpgrader.UpgradeBags("bags", function(count, reason)
                    doneCount = count
                    doneReason = reason
                end)

                T.assertEqual(doneCount, 0, "stops before counting unconfirmed BoE swap")
                T.assertEqual(doneReason, "bind_confirm", "reports bind_confirm pause reason")
            end,
        },
        {
            name = "Commands and BankButton wire up bag upgrade commands and bank UI button",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local previewScopes = {}
                local upgradeScopes = {}
                ns.BagUpgrader.PreviewUpgrades = function(scope)
                    previewScopes[#previewScopes + 1] = scope
                    return {}
                end
                ns.BagUpgrader.UpgradeBags = function(scope)
                    upgradeScopes[#upgradeScopes + 1] = scope
                    return true
                end
                ns.BagUpgrader.PlanUpgrades = function()
                    return {
                        {
                            target = { kind = "bags", bagID = 1, invSlot = 31, slotIndex = 1, label = "Bag 1", currentSlots = 10, bagFamily = 0, itemName = "10-Slot Bag" },
                            candidate = { bagID = 0, slot = 1, itemID = 102, slotCount = 12, bagFamily = 0, isNormal = true, isBoE = false, itemName = "12-Slot Bag" },
                        },
                    }
                end

                local slash = _G.SlashCmdList["BANKER"]
                slash("bags")
                slash("bags preview")
                slash("bankbags")
                slash("bankbags preview")
                slash("upgrade")
                slash("upgrade check")

                T.assertEqual(upgradeScopes[1], "bags", "/banker bags calls UpgradeBags('bags')")
                T.assertEqual(upgradeScopes[2], "bank", "/banker bankbags calls UpgradeBags('bank')")
                T.assertEqual(upgradeScopes[3], "all", "/banker upgrade calls UpgradeBags('all')")
                T.assertEqual(previewScopes[1], "bags", "/banker bags preview calls PreviewUpgrades('bags')")
                T.assertEqual(previewScopes[2], "bank", "/banker bankbags preview calls PreviewUpgrades('bank')")
                T.assertEqual(previewScopes[3], "all", "/banker upgrade check calls PreviewUpgrades('all')")

                _G.BankFrame = { GetFrameLevel = function() return 10 end }
                fireEvent("BANKFRAME_OPENED")
                local upBtn = ns.BankButton.GetUpgradeButton()
                T.assertTrue(upBtn ~= nil, "creates Upgrade Bags button on BankFrame")
                T.assertTrue(upBtn.enabled, "enables Upgrade Bags button when upgrades are available")
                T.assertEqual(upBtn._badgeText, "1", "displays available upgrade count badge")

                upBtn.scripts.OnClick(upBtn)
                T.assertEqual(upgradeScopes[4], "all", "clicking Upgrade Bags button calls UpgradeBags('all')")
            end,
        },
        {
            name = "BankButton refreshes Upgrade Bags button when uncached bag item finishes loading",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local loaded = false
                local requestedIDs = {}
                _G.BankFrame = { GetFrameLevel = function() return 10 end }
                _G.C_Container = {
                    ContainerIDToInventoryID = function(bagID) return bagID == 1 and 31 or nil end,
                    GetContainerNumSlots = function(bagID)
                        if bagID == 0 then return 4 end
                        if bagID == 1 then return 10 end
                        return 0
                    end,
                    GetContainerNumFreeSlots = function(bagID)
                        if bagID == 0 then return 3, 0 end
                        if bagID == 1 then return 10, 0 end
                        return 0, 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        if bagID == 0 and slot == 1 then
                            return { itemID = 4242, stackCount = 1, itemName = "12-Slot Bag" }
                        end
                        return nil
                    end,
                }
                _G.GetInventoryItemID = function(_, invSlot) return invSlot == 31 and 101 or nil end
                _G.C_Item = {
                    GetItemInfoInstant = function(itemID)
                        if itemID == 4242 or itemID == 101 then
                            return itemID, "Container", "Bag", "INVTYPE_BAG", 133633, 1, 0
                        end
                        return nil
                    end,
                    GetItemFamily = function() return 0 end,
                    RequestLoadItemDataByID = function(itemID)
                        requestedIDs[#requestedIDs + 1] = itemID
                    end,
                }
                _G.C_TooltipInfo = {
                    GetBagItem = function()
                        if not loaded then
                            return { lines = {} }
                        end
                        return { lines = { { leftText = "12 Slot Bag" } } }
                    end,
                }

                fireEvent("BANKFRAME_OPENED")
                local upBtn = ns.BankButton.GetUpgradeButton()
                T.assertFalse(upBtn.enabled, "starts disabled while bag item data is uncached")
                T.assertEqual(requestedIDs[1], 4242, "requests async item data load for uncached bag")

                -- Unrelated item load should not enable it.
                fireEvent("ITEM_DATA_LOAD_RESULT", 9999, true)
                T.assertFalse(upBtn.enabled, "ignores unrelated item load events")

                -- Now the bag finishes loading.
                loaded = true
                fireEvent("ITEM_DATA_LOAD_RESULT", 4242, true)
                T.assertTrue(upBtn.enabled, "enables Upgrade Bags button once bag item data loads")
                T.assertEqual(upBtn._badgeText, "1", "updates badge count after item data loads")
            end,
        },
        {
            name = "BagUpgrader restores staged items after swap and waits for locked old bag before cascading",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local bagDefs = {
                    [100] = { slots = 8, name = "8-Slot Bag" },
                    [101] = { slots = 10, name = "10-Slot Bag" },
                    [102] = { slots = 12, name = "12-Slot Bag" },
                }

                local timers = {}
                _G.C_Timer = {
                    After = function(_, fn)
                        timers[#timers + 1] = fn
                    end,
                }

                local cursor = nil
                local oldBagLockTicksRemaining = 2
                local bagIDToInv = { [1] = 31, [6] = 64, [7] = 65 }
                local invToBagID = { [31] = 1, [65] = 7 }
                local equipped = { [31] = 101, [65] = 100 }
                local containers = {
                    -- Backpack is completely full except slot 1 holds the 12-slot bag
                    [0] = {
                        numSlots = 2,
                        slots = {
                            [1] = { itemID = 102, stackCount = 1, itemName = "12-Slot Bag" },
                            [2] = { itemID = 9001, stackCount = 1, itemName = "Hearthstone" },
                        },
                    },
                    -- Bag 1 (10-slot) holds Linen Cloth which must overflow to bank tab 6
                    [1] = {
                        numSlots = 10,
                        slots = {
                            [1] = { itemID = 9002, stackCount = 5, itemName = "Linen Cloth" },
                        },
                    },
                    [6] = { numSlots = 48, slots = {} },
                    [7] = { numSlots = 8, slots = {} },
                }

                local function countOccupied(bagID)
                    local c = containers[bagID]
                    if not c then return 0 end
                    local n = 0
                    for s = 1, c.numSlots do
                        if c.slots[s] then n = n + 1 end
                    end
                    return n
                end

                _G.C_Bank = {
                    ShouldUsePlayerBagsInBank = function() return true end,
                    FetchPurchasedBankTabIDs = function() return { 6, 7 } end,
                }
                _G.C_Container = {
                    ContainerIDToInventoryID = function(bagID) return bagIDToInv[bagID] end,
                    GetContainerNumSlots = function(bagID) return containers[bagID] and containers[bagID].numSlots or 0 end,
                    GetContainerNumFreeSlots = function(bagID)
                        local c = containers[bagID]
                        if not c then return 0, 0 end
                        return c.numSlots - countOccupied(bagID), 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        local item = containers[bagID] and containers[bagID].slots[slot]
                        if not item then return nil end
                        return {
                            itemID = item.itemID,
                            stackCount = item.stackCount,
                            itemName = item.itemName,
                            isLocked = item.isLocked == true,
                        }
                    end,
                    PickupContainerItem = function(bagID, slot)
                        local c = containers[bagID]
                        if not c then return end
                        if cursor == nil then
                            local item = c.slots[slot]
                            if item then
                                cursor = { itemID = item.itemID, stackCount = item.stackCount, itemName = item.itemName, fromBag = bagID, fromSlot = slot }
                            end
                        else
                            local existing = c.slots[slot]
                            if cursor.fromBag and cursor.fromSlot then
                                containers[cursor.fromBag].slots[cursor.fromSlot] = existing
                            end
                            local placed = {
                                itemID = cursor.itemID,
                                stackCount = cursor.stackCount,
                                itemName = cursor.itemName,
                                isLocked = cursor.lockOnPlace == true,
                            }
                            c.slots[slot] = placed
                            cursor = nil
                        end
                    end,
                }
                _G.GetInventoryItemID = function(_, invSlot) return equipped[invSlot] end
                _G.PickupInventoryItem = function(invSlot)
                    if not cursor then return end
                    local bagID = invToBagID[invSlot]
                    local newDef = bagDefs[cursor.itemID]
                    if not bagID or not newDef then return end
                    if countOccupied(bagID) > 0 then
                        return -- enforce empty before unequip
                    end
                    local oldItemID = equipped[invSlot]
                    if cursor.fromBag and cursor.fromSlot then
                        containers[cursor.fromBag].slots[cursor.fromSlot] = nil
                    end
                    equipped[invSlot] = cursor.itemID
                    containers[bagID].numSlots = newDef.slots
                    if oldItemID then
                        cursor = {
                            itemID = oldItemID,
                            stackCount = 1,
                            itemName = bagDefs[oldItemID].name,
                            lockOnPlace = (oldItemID == 101),
                        }
                    else
                        cursor = nil
                    end
                end
                _G.GetCursorInfo = function()
                    if cursor then return "item", cursor.itemID end
                    return nil
                end
                _G.ClearCursor = function() cursor = nil end
                _G.C_Item = {
                    GetItemInfoInstant = function(itemID)
                        if bagDefs[itemID] then
                            return itemID, "Container", "Bag", "INVTYPE_BAG", 133633, 1, 0
                        end
                        return itemID, "Trade Goods", "Cloth", "", 132889, 7, 5
                    end,
                    GetItemFamily = function() return 0 end,
                }
                _G.C_TooltipInfo = {
                    GetBagItem = function(bagID, slot)
                        local info = containers[bagID] and containers[bagID].slots[slot]
                        local def = info and bagDefs[info.itemID]
                        if not def then return nil end
                        return { lines = { { leftText = tostring(def.slots) .. " Slot Bag" } } }
                    end,
                }

                fireEvent("BANKFRAME_OPENED")

                local doneCount, doneReason
                ns.BagUpgrader.UpgradeBags("all", function(count, reason)
                    doneCount = count
                    doneReason = reason
                end)

                local guard = 0
                while #timers > 0 and guard < 60 do
                    guard = guard + 1
                    local fn = table.remove(timers, 1)
                    -- Unlock the placed 10-slot bag after 2 ticks to simulate latency settling.
                    local placedOld = containers[0].slots[1]
                    if placedOld and placedOld.itemID == 101 and placedOld.isLocked then
                        oldBagLockTicksRemaining = oldBagLockTicksRemaining - 1
                        if oldBagLockTicksRemaining <= 0 then
                            placedOld.isLocked = false
                        end
                    end
                    fn()
                end

                T.assertEqual(doneReason, nil, "completes without error")
                T.assertEqual(doneCount, 2, "waits for locked 10-slot bag to settle and cascades it into Bank Bag 1")
                T.assertEqual(containers[1].slots[1] and containers[1].slots[1].itemID, 9002, "restores Linen Cloth back into upgraded Bag 1 from bank overflow")
                T.assertEqual(containers[6].slots[1], nil, "leaves no staged Linen Cloth stranded in bank")
                T.assertEqual(equipped[65], 101, "Bank Bag 1 upgraded to freed 10-slot bag")
            end,
        },
        {
            name = "BagUpgrader stops without clearing player cursor mid-run and blocks Depositor reciprocally",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                fireEvent("ADDON_LOADED", "Banker")

                local timers = {}
                _G.C_Timer = {
                    After = function(_, fn)
                        timers[#timers + 1] = fn
                    end,
                }

                local clearedCursor = false
                local cursorItem = nil
                local containers = {
                    [0] = { numSlots = 4, slots = { [1] = { itemID = 102, stackCount = 1, itemName = "12-Slot Bag" } } },
                    [1] = { numSlots = 10, slots = { [1] = { itemID = 9002, stackCount = 1, itemName = "Linen Cloth" } } },
                }

                _G.BankFrame = { GetFrameLevel = function() return 10 end }
                _G.C_Bank = { FetchPurchasedBankTabIDs = function() return { 6 } end }
                _G.C_Container = {
                    ContainerIDToInventoryID = function(bagID) return bagID == 1 and 31 or nil end,
                    GetContainerNumSlots = function(bagID)
                        if bagID == 6 then return 48 end
                        return containers[bagID] and containers[bagID].numSlots or 0
                    end,
                    GetContainerNumFreeSlots = function(bagID)
                        if bagID == 6 then return 47, 0 end
                        return containers[bagID] and containers[bagID].numSlots or 0, 0
                    end,
                    GetContainerItemInfo = function(bagID, slot)
                        if bagID == 6 and slot == 1 then
                            return { itemID = 9002, stackCount = 5, itemName = "Linen Cloth" }
                        end
                        return containers[bagID] and containers[bagID].slots[slot] or nil
                    end,
                    PickupContainerItem = function() end,
                }
                _G.GetInventoryItemID = function(_, invSlot) return invSlot == 31 and 101 or nil end
                _G.PickupInventoryItem = function() end
                _G.GetCursorInfo = function()
                    if cursorItem then return "item", cursorItem end
                    return nil
                end
                _G.ClearCursor = function()
                    clearedCursor = true
                    cursorItem = nil
                end
                _G.C_Item = {
                    GetItemInfoInstant = function(itemID)
                        if itemID == 101 or itemID == 102 then
                            return itemID, "Container", "Bag", "INVTYPE_BAG", 133633, 1, 0
                        end
                        return itemID, "Trade Goods", "Cloth", "", 132889, 7, 5
                    end,
                    GetItemFamily = function() return 0 end,
                }
                _G.C_TooltipInfo = {
                    GetBagItem = function()
                        return { lines = { { leftText = "12 Slot Bag" } } }
                    end,
                }

                fireEvent("BANKFRAME_OPENED")

                local doneReason
                ns.BagUpgrader.UpgradeBags("bags", function(_, reason)
                    doneReason = reason
                end)

                -- While upgrading: Depositor.DepositMatching is blocked and Deposit button is disabled!
                T.assertTrue(ns.BagUpgrader.IsUpgrading(), "BagUpgrader is active")
                T.assertFalse(ns.Depositor.DepositMatching(), "Depositor refuses to run while BagUpgrader is active")
                local depositBtn = ns.BankButton.GetButton()
                T.assertFalse(depositBtn.enabled, "Deposit Matching button is disabled while upgrading bags")

                -- Advance through direct swap verification ticks so it enters empty_target, then player picks up an item!
                while #timers > 0 and doneReason == nil do
                    local fn = table.remove(timers, 1)
                    if clearedCursor then
                        -- Direct swap timed out and cleared its own cursor; now simulate player picking up an item before empty_target acts.
                        clearedCursor = false
                        cursorItem = 7777
                    end
                    fn()
                end

                T.assertTrue(doneReason ~= nil and string.find(doneReason, "Cursor is busy", 1, true) ~= nil, "stops when player holds an item on cursor mid-run")
                T.assertFalse(clearedCursor, "does not clear the player's cursor")
                T.assertEqual(cursorItem, 7777, "preserves the player's held cursor item")
            end,
        },
        {
            name = "Store migrates legacy BankerCharDB into account-wide BankerDB and prefers newer guild bank scans",
            fn = function()
                local ns = loadBanker()

                _G.UnitName = function() return "Arthas" end
                _G.GetRealmName = function() return "Camelot" end
                _G.UnitClass = function() return "Paladin", "PALADIN" end
                _G.UnitFactionGroup = function() return "Alliance", "Alliance" end

                _G.BankerCharDB = {
                    version = 1,
                    bankItems = { [2589] = 14, [4306] = 0 },
                    lastBankScan = 1000,
                    guildBanks = {
                        ["Knights@Camelot"] = {
                            tabs = { [1] = { [2589] = 50 } },
                            lastScan = 900,
                        },
                    },
                }

                ns.Store.Init()
                T.assertTrue(_G.BankerCharDB.migratedToAccountDB, "marks legacy DB migrated")
                T.assertEqual(ns.Store.GetCachedCount(2589), 14, "migrates personal bank items")
                T.assertTrue(ns.Store.HasScannedBank(), "migrates lastBankScan")
                T.assertEqual(ns.Store.GetGuildBankCount("Knights@Camelot", 2589), 50, "migrates guild bank cache")

                -- Now log onto an alt with an older legacy guild bank cache; it must not overwrite the newer scan
                _G.UnitName = function() return "Jaina" end
                _G.UnitClass = function() return "Mage", "MAGE" end
                _G.BankerCharDB = {
                    version = 1,
                    bankItems = { [2589] = 6 },
                    lastBankScan = 800,
                    guildBanks = {
                        ["Knights@Camelot"] = {
                            tabs = { [1] = { [2589] = 10 } },
                            lastScan = 500,
                        },
                    },
                }

                ns.Store.Init()
                T.assertEqual(ns.Store.GetCachedCount(2589), 6, "migrates alt personal bank items")
                T.assertEqual(ns.Store.GetGuildBankCount("Knights@Camelot", 2589), 50, "keeps newer guild bank scan")

                -- Logging onto a third alt with an even newer legacy guild bank cache updates it
                _G.UnitName = function() return "Uther" end
                _G.BankerCharDB = {
                    version = 1,
                    bankItems = {},
                    lastBankScan = 1200,
                    guildBanks = {
                        ["Knights@Camelot"] = {
                            tabs = { [1] = { [2589] = 75 } },
                            lastScan = 1200,
                        },
                    },
                }
                ns.Store.Init()
                T.assertEqual(ns.Store.GetGuildBankCount("Knights@Camelot", 2589), 75, "adopts newer guild bank scan")
            end,
        },
        {
            name = "Store shares guild bank cache and alt bank counts across same-realm same-faction alts",
            fn = function()
                local ns = loadBanker()

                _G.GetRealmName = function() return "Camelot" end
                _G.IsInGuild = function() return true end
                _G.GetGuildInfo = function() return "Knights" end

                -- Main (Alliance, Camelot) scans personal bank and guild bank
                _G.UnitName = function() return "Main" end
                _G.UnitClass = function() return "Warrior", "WARRIOR" end
                _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
                ns.Store.Init()
                ns.Store.SetBankItems({ [2589] = 20 }, 1000)
                ns.Store.SetGuildBankTabItems("Knights@Camelot", 1, { [2589] = 100 }, 1000)

                -- Bankalt (Alliance, Camelot)
                _G.UnitName = function() return "Bankalt" end
                _G.UnitClass = function() return "Mage", "MAGE" end
                _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
                ns.Store.Init()
                ns.Store.SetBankItems({ [2589] = 35 }, 1001)

                -- Opposite faction alt (Horde, Camelot) should be excluded
                _G.UnitName = function() return "Orcbank" end
                _G.UnitClass = function() return "Shaman", "SHAMAN" end
                _G.UnitFactionGroup = function() return "Horde", "Horde" end
                ns.Store.Init()
                ns.Store.SetBankItems({ [2589] = 99 }, 1002)

                -- Different realm alt (Alliance, OtherRealm) should be excluded
                _G.UnitName = function() return "Remote" end
                _G.GetRealmName = function() return "OtherRealm" end
                _G.UnitClass = function() return "Rogue", "ROGUE" end
                _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
                ns.Store.Init()
                ns.Store.SetBankItems({ [2589] = 88 }, 1003)

                -- Switch to a fresh Alliance alt on Camelot
                _G.UnitName = function() return "NewAlt" end
                _G.GetRealmName = function() return "Camelot" end
                _G.UnitClass = function() return "Priest", "PRIEST" end
                _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
                ns.Store.Init()
                ns.GuildBankScanner.InvalidateGuildKey()

                -- Immediately sees guild bank count without visiting guild bank
                T.assertEqual(ns.GuildBankScanner.GetGuildBankCount(2589), 100, "shares guild bank cache across alts in same guild")

                -- Sees only same-realm, same-faction alts sorted by count desc
                local entries, total = ns.Store.GetAltBankCounts(2589)
                T.assertEqual(total, 55, "sums only same-realm same-faction alt bank counts")
                T.assertEqual(#entries, 2, "excludes self, opposite faction, and other realm")
                T.assertEqual(entries[1].name, "Bankalt", "highest count alt first")
                T.assertEqual(entries[1].count, 35, "first alt count")
                T.assertEqual(entries[2].name, "Main", "second alt next")
                T.assertEqual(entries[2].count, 20, "second alt count")
            end,
        },
        {
            name = "Tooltip displays On Alts summary with class colors, truncation, and single-line fallback",
            fn = function()
                local ns = loadBanker()

                _G.GetRealmName = function() return "Camelot" end
                _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
                _G.C_ClassColor = {
                    GetClassColor = function(classFile)
                        local hexes = {
                            WARRIOR = "ffc69b6d",
                            MAGE = "ff3fc7eb",
                            PRIEST = "ffffffff",
                            ROGUE = "fffff468",
                        }
                        if hexes[classFile] then
                            return { GenerateHexColor = function() return hexes[classFile] end }
                        end
                        return nil
                    end,
                }

                -- Seed 4 alts
                local alts = {
                    { name = "Alpha", class = "WARRIOR", count = 30 },
                    { name = "Bravo", class = "MAGE", count = 15 },
                    { name = "Charlie", class = "PRIEST", count = 10 },
                    { name = "Delta", class = "ROGUE", count = 5 },
                }
                for i = 1, #alts do
                    _G.UnitName = function() return alts[i].name end
                    _G.UnitClass = function() return alts[i].class, alts[i].class end
                    ns.Store.Init()
                    ns.Store.SetBankItems({ [2589] = alts[i].count }, 1000 + i)
                end

                -- Switch to current character with 4 in bank
                _G.UnitName = function() return "Current" end
                _G.UnitClass = function() return "Paladin", "PALADIN" end
                ns.Store.Init()
                ns.Store.SetBankItems({ [2589] = 4 }, 2000)

                local doubleLines = {}
                local doubleTooltip = {
                    AddDoubleLine = function(_, left, right)
                        doubleLines[#doubleLines + 1] = { left = left, right = right }
                    end,
                }

                ns.Tooltip.OnTooltipItem(doubleTooltip, { id = 2589 })
                T.assertEqual(#doubleLines, 2, "adds In Bank and On Alts lines")
                T.assertEqual(doubleLines[1].left, "In Bank", "first line is In Bank")
                T.assertEqual(doubleLines[1].right, "4", "current char count")
                T.assertEqual(doubleLines[2].left, "On Alts", "second line is On Alts")
                T.assertEqual(
                    doubleLines[2].right,
                    "60 (|cffc69b6dAlpha|r: 30, |cff3fc7ebBravo|r: 15, |cffffffffCharlie|r: 10, +1 more)",
                    "formats top 3 class-colored alts with +N more"
                )

                -- Item with 0 on alts omits On Alts line
                doubleLines = {}
                ns.Tooltip.OnTooltipItem(doubleTooltip, { id = 9999 })
                T.assertEqual(#doubleLines, 1, "omits On Alts line when no alts have the item")

                -- Single-alt formatting omits duplicate count after name
                local singleSummary = ns.Tooltip.FormatAltSummary({ { key = "Alpha@Camelot", name = "Alpha", count = 12, class = "WARRIOR" } }, 12)
                T.assertEqual(singleSummary, "12 (|cffc69b6dAlpha|r)", "single alt shows count once")

                -- Single-line fallback tooltip
                local singleLines = {}
                local singleTooltip = {
                    AddLine = function(_, text)
                        singleLines[#singleLines + 1] = text
                    end,
                }
                ns.Tooltip.OnTooltipItem(singleTooltip, { id = 2589 })
                T.assertEqual(#singleLines, 2, "fallback tooltip adds In Bank and On Alts")
                T.assertTrue(string.find(singleLines[2], "On Alts:", 1, true) ~= nil, "fallback formats On Alts line")
            end,
        },
        {
            name = "Store distinguishes Forever surnames and UnitGUIDs, retains cached identity when secret, and enforces strict realm/faction filtering",
            fn = function()
                local ns = loadBanker()

                -- 1) Unavailable/secret identity defers migration and character writes
                local secretSentinel = {}
                _G.issecretvalue = function(v) return v == secretSentinel end
                _G.UnitGUID = function() return secretSentinel end
                _G.UnitName = function() return secretSentinel end
                _G.BankerCharDB = {
                    version = 1,
                    bankItems = { [2589] = 11 },
                    lastBankScan = 500,
                    guildBanks = {},
                }

                ns.Store.Init()
                T.assertNil(_G.BankerCharDB.migratedToAccountDB, "defers migration when identity is secret")
                ns.Store.SetBankItems({ [2589] = 99 }, 600)
                T.assertEqual(ns.Store.GetCachedCount(2589), 0, "does not write to a placeholder key when identity is unavailable")
                T.assertNil(_G.BankerDB.characters["Player@Camelot"], "never creates Player@Realm placeholder")

                -- 2) Two characters with the same first name and different Forever surnames stay distinct
                _G.UnitGUID = function() return "Player-1-0001" end
                _G.UnitName = function() return "Aria", "Thornfield" end
                _G.UnitClass = function() return "Mage", "MAGE" end
                _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
                _G.GetRealmName = function() return "Camelot" end

                ns.Store.Init()
                T.assertTrue(_G.BankerCharDB.migratedToAccountDB, "migrates legacy DB once valid identity is available")
                T.assertEqual(ns.Store.GetCachedCount(2589), 11, "loads migrated items under real GUID key")
                T.assertEqual(ns.Store.GetCurrentCharacterRecord().name, "Aria Thornfield", "combines first name and Forever surname")

                -- While identity APIs temporarily become secret, retains cached identity and never shows self in On Alts
                _G.UnitGUID = function() return secretSentinel end
                _G.UnitName = function() return secretSentinel end
                T.assertEqual(ns.Store.GetCachedCount(2589), 11, "retains cached identity when UnitGUID/UnitName become secret")
                local selfAltEntries, selfAltTotal = ns.Store.GetAltBankCounts(2589)
                T.assertEqual(selfAltTotal, 0, "does not report current character under On Alts when identity is temporarily secret")
                T.assertEqual(#selfAltEntries, 0, "no false alt entries")

                -- Switch to second character sharing the same first name ("Aria Ashford")
                _G.UnitGUID = function() return "Player-1-0002" end
                _G.UnitName = function() return "Aria", "Ashford" end
                _G.UnitClass = function() return "Priest", "PRIEST" end
                ns.Store.Init()
                ns.Store.SetBankItems({ [2589] = 7 }, 1000)

                local entries, total = ns.Store.GetAltBankCounts(2589)
                T.assertEqual(total, 11, "sees other Aria with different surname/GUID as an alt")
                T.assertEqual(#entries, 1, "one matching alt")
                T.assertEqual(entries[1].name, "Aria Thornfield", "preserves full surname on alt display name")

                -- 3) Records with missing realm or faction are excluded (strict realm/faction matching)
                _G.BankerDB.characters["Player-1-0099"] = {
                    name = "NoFaction",
                    realm = "Camelot",
                    faction = nil,
                    bankItems = { [2589] = 50 },
                    lastBankScan = 900,
                }
                _G.BankerDB.characters["Player-1-0098"] = {
                    name = "NoRealm",
                    realm = "",
                    faction = "Alliance",
                    bankItems = { [2589] = 40 },
                    lastBankScan = 900,
                }
                entries, total = ns.Store.GetAltBankCounts(2589)
                T.assertEqual(total, 11, "excludes alt records with unknown realm or faction")
                T.assertEqual(#entries, 1, "only strict same-realm same-faction alt included")

                -- If current character's faction is unknown, returns empty alt counts
                ns.Store.Reset()
                _G.UnitGUID = function() return "Player-1-0003" end
                _G.UnitName = function() return "UnknownFaction" end
                _G.UnitFactionGroup = function() return nil end
                _G.GetRealmName = function() return "Camelot" end
                _G.BankerDB.characters["Player-1-0001"] = {
                    name = "Aria Thornfield",
                    realm = "Camelot",
                    faction = "Alliance",
                    bankItems = { [2589] = 11 },
                    lastBankScan = 900,
                }
                entries, total = ns.Store.GetAltBankCounts(2589)
                T.assertEqual(total, 0, "returns 0 when current character faction is unknown")
                T.assertEqual(#entries, 0, "returns empty list when current character faction is unknown")
            end,
        },
        {
            name = "SettingsUI registers native Blizzard Options panel, wires /banker settings, and controls tooltip and bank button options",
            fn = function()
                local ns, _, fireEvent = loadBanker()
                local registeredPanel = nil
                local addedCategory = nil
                local openedCategoryID = nil
                Mock.Stub("Settings", {
                    RegisterCanvasLayoutCategory = function(panel, name)
                        registeredPanel = panel
                        return {
                            name = name,
                            GetID = function() return 63 end,
                        }
                    end,
                    RegisterAddOnCategory = function(cat)
                        addedCategory = cat
                    end,
                    OpenToCategory = function(id)
                        openedCategoryID = id
                    end,
                })

                fireEvent("ADDON_LOADED", "Banker")

                T.assertTrue(registeredPanel ~= nil, "registers Banker canvas with Blizzard Settings")
                T.assertTrue(addedCategory ~= nil, "adds Banker category to Blizzard AddOns")
                T.assertEqual(ns.SettingsUI.GetCategoryID(), 63, "captures Banker category ID")

                -- /banker settings opens Blizzard Options straight to Banker
                _G.SlashCmdList["BANKER"]("settings")
                T.assertEqual(openedCategoryID, 63, "/banker settings opens Banker category")

                -- Toggle showZeroBankCount off -> hides "In Bank: 0" line on tooltip
                local p = ns.SettingsUI.GetPanel()
                p.toggles["showZeroBankCount"].scripts["OnClick"](p.toggles["showZeroBankCount"])
                T.assertFalse(ns.Store.GetSetting("showZeroBankCount"), "toggles showZeroBankCount off")

                local lines = {}
                local tip = {
                    AddDoubleLine = function(_, left, right)
                        lines[#lines + 1] = left .. ":" .. right
                    end,
                }
                ns.Tooltip.OnTooltipItem(tip, { id = 9999 })
                T.assertEqual(#lines, 0, "omits In Bank: 0 line when showZeroBankCount is false")

                -- Reset defaults restores showZeroBankCount
                p.resetDefaultsBtn.scripts["OnClick"](p.resetDefaultsBtn)
                T.assertTrue(ns.Store.GetSetting("showZeroBankCount"), "Reset Defaults restores showZeroBankCount")
                ns.Tooltip.OnTooltipItem(tip, { id = 9999 })
                T.assertEqual(#lines, 1, "restores In Bank: 0 line after reset")

                -- Toggling showBankButtons off hides bank frame buttons even when bank is open
                _G.BankFrame = { GetFrameLevel = function() return 10 end }
                ns.Scanner.SetBankOpen(true)
                ns.BankButton.Refresh()
                T.assertTrue(ns.BankButton.GetButton().shown, "bank button shown when showBankButtons is true")
                p.toggles["showBankButtons"].scripts["OnClick"](p.toggles["showBankButtons"])
                T.assertFalse(ns.Store.GetSetting("showBankButtons"), "toggles showBankButtons off")
                T.assertFalse(ns.BankButton.GetButton().shown, "hides bank button when showBankButtons is false")

                -- Clear Cached Data requires two-click confirmation, wipes cached data, preserves settings, and blocks stale legacy alt re-import
                ns.Store.SetBankItems({ [2589] = 10 }, 1000)
                ns.Store.SetGuildBankTabItems("GuildA@Camelot", 1, { [2589] = 20 }, 1000)
                T.assertTrue(p.cacheSummaryText.text:find("|cffffffff1|r guild bank", 1, true) ~= nil, "summary refreshes automatically when guild bank cache updates while panel is shown")

                -- First click arms confirmation without wiping data
                p.clearCacheBtn.scripts["OnClick"](p.clearCacheBtn)
                T.assertEqual(ns.Store.GetCachedCount(2589), 10, "first click arms confirmation without clearing cached items")
                T.assertTrue(p.clearCacheHintText.text:find("account-wide", 1, true) ~= nil, "confirmation hint spells out account-wide scope")

                -- Second click confirms and clears all cached data while preserving settings
                p.clearCacheBtn.scripts["OnClick"](p.clearCacheBtn)
                T.assertEqual(ns.Store.GetCachedCount(2589), 0, "second click clears cached bank items")
                T.assertEqual(ns.Store.GetGuildBankCount("GuildA@Camelot", 2589), 0, "second click clears cached guild bank items")
                T.assertFalse(ns.Store.GetSetting("showBankButtons"), "Clear Cached Data preserves user settings")

                -- An unmigrated alt logging in after ClearCache must not re-import pre-clear legacy BankerCharDB snapshots
                _G.UnitGUID = function() return "Player-1-0099" end
                _G.UnitName = function() return "LegacyAlt" end
                _G.BankerCharDB = {
                    version = 1,
                    bankItems = { [2589] = 42 },
                    lastBankScan = 500,
                    guildBanks = {
                        ["GuildA@Camelot"] = {
                            tabs = { [1] = { [2589] = 99 } },
                            lastScan = 500,
                        },
                    },
                }
                ns.Store.Init()
                T.assertEqual(ns.Store.GetCachedCount(2589), 0, "pre-clear legacy alt bank items are not re-imported after ClearCache")
                T.assertEqual(ns.Store.GetGuildBankCount("GuildA@Camelot", 2589), 0, "pre-clear legacy guild bank cache is not re-imported after ClearCache")
                T.assertTrue(_G.BankerCharDB.migratedToAccountDB, "legacy BankerCharDB is still marked migrated")

                -- RefreshIfShown does not update summary while panel is hidden
                p:Hide()
                local hiddenSummary = p.cacheSummaryText.text
                ns.Store.SetBankItems({ [2589] = 7 }, 2000)
                T.assertEqual(p.cacheSummaryText.text, hiddenSummary, "does not refresh summary while options panel is hidden")
            end,
        },
    })
end
