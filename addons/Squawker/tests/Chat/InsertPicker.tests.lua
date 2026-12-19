---@diagnostic disable: undefined-global, duplicate-set-field, assign-type-mismatch, missing-fields, param-type-mismatch, need-check-nil, inject-field
local Mock = require("wow_mock")

return function(T)
    T.suite("Chat/InsertPicker", {
        {
            name = "GetInsertPickerEntries collects quests with zone headers, completion tags, and search filtering",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local questRows = {
                    { isHeader = true, title = "Westfall" },
                    { questID = 101, title = "The Defias Brotherhood", level = 18, isHeader = false, isHidden = false },
                    { questID = 102, title = "Goretusk Liver Pie", level = 12, isHeader = false, isHidden = false },
                    { questID = 103, title = "Hidden Tracking Quest", level = 1, isHeader = false, isHidden = true },
                    { isHeader = true, title = "Elwynn Forest" },
                    { questID = 104, title = "Kobold Camp Cleanup", level = 3, isHeader = false, isHidden = false },
                }
                _G.C_QuestLog = {
                    GetNumQuestLogEntries = function() return #questRows, 3 end,
                    GetInfo = function(i) return questRows[i] end,
                    IsComplete = function(qid) return qid == 102 end,
                }
                _G.GetQuestLink = function(qid)
                    if qid == 101 then return "|cffffff00|Hquest:101:18|h[The Defias Brotherhood]|h|r" end
                    if qid == 102 then return "|cffffff00|Hquest:102:12|h[Goretusk Liver Pie]|h|r" end
                    if qid == 104 then return "|cffffff00|Hquest:104:3|h[Kobold Camp Cleanup]|h|r" end
                    return nil
                end

                local all = ChatUI.GetInsertPickerEntries("quests", "")
                T.assertEqual(#all, 3, "skips headers and hidden quests")
                T.assertEqual(all[1].name, "The Defias Brotherhood", "first quest title")
                T.assertEqual(all[1].subtext, "[18] Westfall", "level and zone header included")
                T.assertContains(all[2].subtext, "Ready", "completed quest tagged Ready")
                T.assertEqual(all[3].subtext, "[3] Elwynn Forest", "zone header updated for second section")

                local byZone = ChatUI.GetInsertPickerEntries("quests", "westfall")
                T.assertEqual(#byZone, 2, "filters by zone header")

                local byTitle = ChatUI.GetInsertPickerEntries("quests", "kobold")
                T.assertEqual(#byTitle, 1, "filters by quest title")
                T.assertEqual(byTitle[1].id, "quest:104", "matched quest id")
            end,
        },
        {
            name = "GetInsertPickerEntries deduplicates bag stacks, sorts by quality then name, and filters equipped gear by slot",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local linenLink = "|cffffffff|Hitem:2589::::::::10:::::::|h[Linen Cloth]|h|r"
                local swordLink = "|cff0070dd|Hitem:5191::::::::10:::::::|h[Cruel Barb]|h|r"
                local potionLink = "|cffffffff|Hitem:118::::::::10:::::::|h[Minor Healing Potion]|h|r"

                _G.BACKPACK_CONTAINER = 0
                _G.NUM_BAG_SLOTS = 1
                _G.C_Container = {
                    GetContainerNumSlots = function(bag) return bag == 0 and 3 or 1 end,
                    GetContainerItemInfo = function(bag, slot)
                        if bag == 0 and slot == 1 then
                            return { hyperlink = linenLink, itemName = "Linen Cloth", stackCount = 20, quality = 1, iconFileID = 111 }
                        elseif bag == 0 and slot == 2 then
                            return { hyperlink = swordLink, itemName = "Cruel Barb", stackCount = 1, quality = 3, iconFileID = 222 }
                        elseif bag == 0 and slot == 3 then
                            return { hyperlink = potionLink, itemName = "Minor Healing Potion", stackCount = 5, quality = 1, iconFileID = 333 }
                        elseif bag == 1 and slot == 1 then
                            return { hyperlink = linenLink, itemName = "Linen Cloth", stackCount = 15, quality = 1, iconFileID = 111 }
                        end
                        return nil
                    end,
                }

                local bags = ChatUI.GetInsertPickerEntries("bags", "")
                T.assertEqual(#bags, 3, "deduplicates identical bag item links")
                T.assertEqual(bags[1].name, "Cruel Barb", "higher quality item sorted first")
                T.assertEqual(bags[1].colorHex, "0070dd", "extracts quality hex from link")
                T.assertEqual(bags[2].name, "Linen Cloth", "alphabetical within same quality")
                T.assertEqual(bags[2].subtext, "x35", "combined stack count across bags")
                T.assertEqual(bags[3].subtext, "x5", "single stack count preserved")

                local helmLink = "|cff1eff00|Hitem:2955::::::::10:::::::|h[First Mate Hat]|h|r"
                _G.GetInventoryItemLink = function(_, slot)
                    if slot == 1 then return helmLink end
                    if slot == 16 then return swordLink end
                    return nil
                end
                _G.GetInventoryItemTexture = function(_, slot)
                    return slot == 1 and 444 or 555
                end

                local equipped = ChatUI.GetInsertPickerEntries("equipped", "")
                T.assertEqual(#equipped, 2, "returns equipped slots")
                T.assertEqual(equipped[1].subtext, "Head", "slot 1 labeled Head")
                T.assertEqual(equipped[2].subtext, "Main Hand", "slot 16 labeled Main Hand")

                local bySlot = ChatUI.GetInsertPickerEntries("equipped", "main hand")
                T.assertEqual(#bySlot, 1, "filters equipped gear by slot label")
                T.assertEqual(bySlot[1].name, "Cruel Barb", "matched main hand weapon")
            end,
        },
        {
            name = "BuildLocationLinkText and GetUserWaypointLinkText format zone, coordinates, and map pins safely",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                _G.GetRealZoneText = function() return "Elwynn Forest" end
                _G.GetSubZoneText = function() return "Goldshire" end
                _G.C_Map = {
                    GetBestMapForUnit = function() return 1429 end,
                    GetPlayerMapPosition = function()
                        return { GetXY = function() return 0.4234, 0.6581 end }
                    end,
                    HasUserWaypoint = function() return true end,
                    GetUserWaypointHyperlink = function() return "|cffffff00|Hworldmap:1429:4234:6581|h[Map Pin]|h|r" end,
                }

                T.assertEqual(ChatUI.BuildLocationLinkText(), "Goldshire, Elwynn Forest (42.3, 65.8)", "formats subzone, zone, and coords")
                T.assertContains(ChatUI.GetUserWaypointLinkText(), "Hworldmap:1429", "returns active waypoint hyperlink")

                -- Inside instance (no player coords, subzone matches zone)
                _G.GetRealZoneText = function() return "The Deadmines" end
                _G.GetSubZoneText = function() return "The Deadmines" end
                _G.C_Map.GetPlayerMapPosition = function() return nil end
                _G.C_Map.HasUserWaypoint = function() return false end

                T.assertEqual(ChatUI.BuildLocationLinkText(), "The Deadmines", "falls back to zone name without duplicate subzone or coords")
                T.assertNil(ChatUI.GetUserWaypointLinkText(), "nil when no user waypoint set")
            end,
        },
        {
            name = "Drag-and-drop resolves item, spell, merchant, and mount cursor payloads into compose box and clears cursor",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.state.activeThreadId = "channel:General"
                ChatUI.ConfigureComposeBar("write", "Message...", false)

                local cleared = 0
                _G.ClearCursor = function() cleared = cleared + 1 end

                -- Drop an item onto an existing draft
                ChatUI.ui.composeInput:SetText("WTS")
                local itemLink = "|cff1eff00|Hitem:1234::::::::10:::::::|h[Green Sword]|h|r"
                _G.GetCursorInfo = function() return "item", 1234, itemLink end

                local onReceiveDrag = ChatUI.ui.inputWrap:GetScript("OnReceiveDrag")
                onReceiveDrag(ChatUI.ui.inputWrap)

                T.assertEqual(ChatUI.ui.composeInput:GetText(), "WTS " .. itemLink .. " ", "inserts item link with smart spacing")
                T.assertEqual(cleared, 1, "clears cursor after successful drop")
                T.assertEqual(ChatUI.state.drafts["channel:General"], "WTS " .. itemLink .. " ", "updates active draft")

                -- Drop a spell
                local spellLink = "|cff71d5ff|Hspell:133|h[Fireball]|h|r"
                _G.C_Spell = { GetSpellLink = function(id) return id == 133 and spellLink or nil end }
                _G.GetCursorInfo = function() return "spell", 1, "spell", 133 end
                T.assertTrue(ChatUI.HandleComposeCursorDrop(), "handles spell drop")
                T.assertEqual(ChatUI.ui.composeInput:GetText(), "WTS " .. itemLink .. " " .. spellLink .. " ", "appends spell without double space")
                T.assertEqual(cleared, 2, "clears cursor after spell drop")

                -- Drop a merchant item
                local merchLink = "|cffffffff|Hitem:159::::::::1:::::::|h[Refreshing Spring Water]|h|r"
                _G.GetMerchantItemLink = function(idx) return idx == 2 and merchLink or nil end
                _G.GetCursorInfo = function() return "merchant", 2 end
                T.assertEqual(ChatUI.ResolveCursorLink(), merchLink, "resolves merchant item link")

                -- Drop a mount
                local mountSpell = "|cff71d5ff|Hspell:472|h[Pinto]|h|r"
                _G.C_MountJournal = { GetMountInfoByID = function(id) return "Pinto", id == 7 and 472 or nil end }
                _G.C_Spell.GetSpellLink = function(id) return id == 472 and mountSpell or nil end
                _G.GetCursorInfo = function() return "mount", 7 end
                T.assertEqual(ChatUI.ResolveCursorLink(), mountSpell, "resolves mount spell link")

                -- Unsupported cursor type does nothing
                _G.GetCursorInfo = function() return "macro", 1 end
                T.assertFalse(ChatUI.HandleComposeCursorDrop(), "ignores unsupported cursor types")
                T.assertEqual(cleared, 2, "does not clear cursor when ignored")

                -- Readonly mode rejects drops
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Archived")
                _G.GetCursorInfo = function() return "item", 1234, itemLink end
                T.assertFalse(ChatUI.HandleComposeCursorDrop(), "rejects drops when compose bar is readonly")
            end,
        },
        {
            name = "Insert picker UI toggles from + button, supports click, Shift-click, Enter, Tab, Location, and closes in readonly mode",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.state.activeThreadId = "channel:General"
                ChatUI.ConfigureComposeBar("write", "Message...", false)

                local q1 = "|cffffff00|Hquest:201:10|h[Riverpaw Gnoll Bounty]|h|r"
                local q2 = "|cffffff00|Hquest:202:12|h[Bounty on Murlocs]|h|r"
                _G.C_QuestLog = {
                    GetNumQuestLogEntries = function() return 2, 2 end,
                    GetInfo = function(i)
                        if i == 1 then return { questID = 201, title = "Riverpaw Gnoll Bounty", level = 10, isHeader = false } end
                        return { questID = 202, title = "Bounty on Murlocs", level = 12, isHeader = false }
                    end,
                    IsComplete = function() return false end,
                }
                _G.GetQuestLink = function(qid) return qid == 201 and q1 or q2 end
                _G.GetRealZoneText = function() return "Elwynn Forest" end
                _G.GetSubZoneText = function() return "" end
                _G.C_Map = {
                    GetBestMapForUnit = function() return 1429 end,
                    GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end,
                    HasUserWaypoint = function() return false end,
                }

                -- Click '+' button opens picker and focuses search
                ChatUI.ui.insertBtn:GetScript("OnClick")(ChatUI.ui.insertBtn)
                T.assertTrue(ChatUI.IsInsertPickerShown(), "picker opens on + click")
                T.assertTrue(ChatUI.HasInsertPickerFocus(), "search box receives focus on open")

                local pUI = ChatUI._GetInsertPickerUI()
                T.assertEqual(#pUI.filtered, 2, "shows both quests initially")

                -- Shift-click row inserts link and keeps picker open
                _G.IsShiftKeyDown = function() return true end
                pUI.rowPool[1]:GetScript("OnClick")(pUI.rowPool[1])
                T.assertTrue(ChatUI.IsInsertPickerShown(), "Shift-click keeps picker open")
                T.assertEqual(ChatUI.ui.composeInput:GetText(), q1 .. " ", "inserts first quest link")

                -- Filter and press Enter (no Shift) inserts first match and closes picker
                _G.IsShiftKeyDown = function() return false end
                pUI.searchBox.editBox:SetText("murloc")
                T.assertEqual(#pUI.filtered, 1, "search filters down to matching quest")
                pUI.searchBox.editBox:GetScript("OnEnterPressed")(pUI.searchBox.editBox)
                T.assertFalse(ChatUI.IsInsertPickerShown(), "Enter closes picker")
                T.assertEqual(ChatUI.ui.composeInput:GetText(), q1 .. " " .. q2 .. " ", "appends second quest link")

                -- Reopen, Tab cycles to Bags tab, and Location button inserts current location
                ChatUI.OpenInsertPicker(ChatUI.ui.insertBtn)
                pUI.searchBox.editBox:GetScript("OnTabPressed")(pUI.searchBox.editBox)
                T.assertEqual(pUI.activeTab, "bags", "Tab cycles from quests to bags")

                ChatUI.ui.composeInput:SetText("")
                pUI.locationBtn:GetScript("OnClick")(pUI.locationBtn)
                T.assertFalse(ChatUI.IsInsertPickerShown(), "Location click closes picker")
                T.assertEqual(ChatUI.ui.composeInput:GetText(), "Elwynn Forest (50.0, 50.0) ", "inserts formatted location")

                -- Clicking search clear button clears query and keeps focus in search box
                ChatUI.OpenInsertPicker(ChatUI.ui.insertBtn)
                pUI.searchBox.editBox:SetText("murloc")
                pUI.searchBox.clearBtn:GetScript("OnClick")(pUI.searchBox.clearBtn)
                T.assertEqual(pUI.searchBox:GetText(), "", "clear button clears search query")
                T.assertTrue(ChatUI.HasInsertPickerFocus(), "clear button retains search focus while picker is open")

                -- Switching compose bar to readonly closes picker and hides + button
                T.assertTrue(ChatUI.IsInsertPickerShown(), "picker open before readonly")
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Read-only")
                T.assertFalse(ChatUI.IsInsertPickerShown(), "readonly mode closes picker")
                T.assertFalse(ChatUI.ui.insertBtn:IsShown(), "readonly mode hides + button")

                -- Closing when already closed does not dismiss unrelated tooltips
                local tooltipHidden = 0
                local origHide = GameTooltip.Hide
                GameTooltip.Hide = function(self)
                    tooltipHidden = tooltipHidden + 1
                    if origHide then origHide(self) end
                end
                ChatUI.ConfigureComposeBar("readonly", nil, false, nil, nil, "Read-only")
                GameTooltip.Hide = origHide
                T.assertEqual(tooltipHidden, 0, "does not hide unrelated tooltip when picker is already closed")
            end,
        },
        {
            name = "Insert picker supports active button state, tab counts, empty-tab fallback, cross-tab search, arrow navigation, and Shift-click feedback",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.state.activeThreadId = "channel:General"
                ChatUI.ConfigureComposeBar("write", "Message...", false)

                local q1 = "|cffffff00|Hquest:301:10|h[Kobold Camp Cleanup]|h|r"
                local q2 = "|cffffff00|Hquest:302:11|h[Investigate Echo Ridge]|h|r"
                local hearthLink = "|cffffffff|Hitem:6948::::::::10:::::::|h[Hearthstone]|h|r"

                _G.BACKPACK_CONTAINER = 0
                _G.NUM_BAG_SLOTS = 0
                _G.C_Container = {
                    GetContainerNumSlots = function() return 1 end,
                    GetContainerItemInfo = function()
                        return { hyperlink = hearthLink, itemName = "Hearthstone", stackCount = 1, quality = 1, iconFileID = 134414 }
                    end,
                }
                _G.C_QuestLog = {
                    GetNumQuestLogEntries = function() return 0, 0 end,
                    GetInfo = function() return nil end,
                    IsComplete = function() return false end,
                }
                _G.GetQuestLink = function() return nil end

                -- Opening with 0 quests and 1 bag item skips the empty Quests tab to Bags
                ChatUI.OpenInsertPicker(ChatUI.ui.insertBtn)
                local pUI = ChatUI._GetInsertPickerUI()
                T.assertTrue(ChatUI.ui.insertBtn._isActive, "link button shows active highlight while picker is open")
                T.assertTrue(type(ChatUI.ui.insertBtn._borders) == "table" and #ChatUI.ui.insertBtn._borders == 4, "link button retains border textures for hover/active tinting")
                T.assertEqual(pUI.activeTab, "bags", "auto-switches past empty quests tab to bags")
                T.assertEqual(pUI.tabCounts.quests, 0, "tracks quest count")
                T.assertEqual(pUI.tabCounts.bags, 1, "tracks bag count")
                T.assertEqual(pUI.tabs.bags._label:GetText(), "Bags (1)", "renders count on tab label")

                -- Now populate quests, reopen on Quests, and verify arrow nav + cross-tab search
                ChatUI.CloseInsertPicker()
                T.assertFalse(ChatUI.ui.insertBtn._isActive, "link button clears active highlight on close")

                _G.C_QuestLog = {
                    GetNumQuestLogEntries = function() return 2, 2 end,
                    GetInfo = function(i)
                        if i == 1 then return { questID = 301, title = "Kobold Camp Cleanup", level = 10, isHeader = false } end
                        return { questID = 302, title = "Investigate Echo Ridge", level = 11, isHeader = false }
                    end,
                    IsComplete = function() return false end,
                }
                _G.GetQuestLink = function(qid) return qid == 301 and q1 or q2 end

                pUI.activeTab = "quests"
                ChatUI.OpenInsertPicker(ChatUI.ui.insertBtn)
                T.assertEqual(pUI.activeTab, "quests", "stays on quests when quests exist")
                T.assertEqual(pUI.selectedIndex, 1, "selects first row initially")

                -- Press DOWN arrow to select 2nd quest, then Shift+Enter to insert without closing
                pUI.searchBox.editBox:GetScript("OnArrowPressed")(pUI.searchBox.editBox, "DOWN")
                T.assertEqual(pUI.selectedIndex, 2, "Down arrow advances selection to row 2")
                _G.IsShiftKeyDown = function() return true end
                pUI.searchBox.editBox:GetScript("OnEnterPressed")(pUI.searchBox.editBox)
                T.assertTrue(ChatUI.IsInsertPickerShown(), "Shift+Enter keeps picker open")
                T.assertEqual(ChatUI.ui.composeInput:GetText(), q2 .. " ", "Enter inserts arrow-selected row")
                T.assertContains(pUI.hintFS:GetText(), "Added to chat", "shows multi-insert confirmation feedback")

                -- Typing a bag item while on Quests auto-switches to Bags
                _G.IsShiftKeyDown = function() return false end
                pUI.searchBox.editBox:SetText("hearth")
                T.assertEqual(pUI.activeTab, "bags", "typing bag item query auto-switches from quests to bags")
                T.assertEqual(#pUI.filtered, 1, "finds Hearthstone across tabs")
                pUI.searchBox.editBox:GetScript("OnEnterPressed")(pUI.searchBox.editBox)
                T.assertFalse(ChatUI.IsInsertPickerShown(), "Enter closes picker")
                T.assertEqual(ChatUI.ui.composeInput:GetText(), q2 .. " " .. hearthLink .. " ", "appends bag item link")
            end,
        },
        {
            name = "Abilities tab collects player and pet spellbook abilities, skips unlearned/off-spec, and supports filtering and insertion",
            fn = function()
                Mock.Reset()
                local ns = Mock.LoadSquawkerChatUI()
                ns.Store.Init()
                local ChatUI = ns._ChatUI

                local frostboltLink = "|cff71d5ff|Hspell:116:0|h[Frostbolt]|h|r"
                local polymorphLink = "|cff71d5ff|Hspell:118:0|h[Polymorph]|h|r"
                local biteLink = "|cff71d5ff|Hspell:17253:0|h[Bite]|h|r"

                _G.Enum = _G.Enum or {}
                _G.Enum.SpellBookSpellBank = { Player = 0, Pet = 1 }
                _G.Enum.SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 4, Flyout = 5 }

                _G.C_SpellBook = {
                    GetNumSpellBookSkillLines = function() return 3 end,
                    GetSpellBookSkillLineInfo = function(idx)
                        if idx == 1 then
                            return { name = "Frost", itemIndexOffset = 0, numSpellBookItems = 2, shouldHide = false }
                        elseif idx == 2 then
                            return { name = "Arcane", itemIndexOffset = 2, numSpellBookItems = 2, shouldHide = false }
                        elseif idx == 3 then
                            return { name = "Fire", itemIndexOffset = 4, numSpellBookItems = 1, offSpecID = 63, shouldHide = false }
                        end
                    end,
                    GetSpellBookItemInfo = function(slot, bank)
                        if bank == 0 then
                            if slot == 1 then
                                return { itemType = 1, spellID = 116, name = "Frostbolt", subName = "Rank 6", iconID = 135846 }
                            elseif slot == 2 then
                                return { itemType = 2, spellID = 999, name = "Future Spell", subName = "" }
                            elseif slot == 3 then
                                return { itemType = 1, spellID = 118, name = "Polymorph", subName = "Rank 2", iconID = 136071 }
                            elseif slot == 4 then
                                return { itemType = 1, spellID = 118, name = "Polymorph", subName = "Rank 2", iconID = 136071 }
                            end
                        elseif bank == 1 and slot == 1 then
                            return { itemType = 4, spellID = 17253, name = "Bite", subName = "Rank 3", iconID = 132127 }
                        end
                        return nil
                    end,
                    GetSpellBookItemLink = function(slot, bank)
                        if bank == 0 and slot == 1 then return frostboltLink end
                        if bank == 0 and (slot == 3 or slot == 4) then return polymorphLink end
                        if bank == 1 and slot == 1 then return biteLink end
                        return nil
                    end,
                    HasPetSpells = function() return 1, "PET" end,
                }

                local abilities = ChatUI.GetInsertPickerEntries("abilities")
                T.assertEqual(#abilities, 3, "collects 2 unique player spells + 1 pet spell (skips future, off-spec, and duplicate)")
                T.assertEqual(abilities[1].name, "Bite", "sorted alphabetically (Bite first)")
                T.assertEqual(abilities[1].subtext, "Rank 3 · Pet", "pet spell includes rank and Pet subtext")
                T.assertEqual(abilities[2].name, "Frostbolt", "Frostbolt second")
                T.assertEqual(abilities[2].subtext, "Rank 6 · Frost", "player spell includes rank and school subtext")
                T.assertEqual(abilities[3].name, "Polymorph", "Polymorph third")

                local frostMatches = ChatUI.GetInsertPickerEntries("abilities", "frost")
                T.assertEqual(#frostMatches, 1, "filters abilities by name or school")
                T.assertEqual(frostMatches[1].link, frostboltLink, "returns Frostbolt hyperlink")

                -- Cross-tab search from empty Quests tab finds and inserts ability
                _G.C_QuestLog = nil
                _G.C_Container = nil
                _G.GetInventoryItemLink = nil
                local pane = CreateFrame("Frame", nil, UIParent)
                ChatUI.BuildComposeBar(pane)
                ChatUI.state.activeThreadId = "channel:General"
                ChatUI.ConfigureComposeBar("write", "Message...", false)
                ChatUI.OpenInsertPicker(ChatUI.ui.insertBtn)
                local pUI = ChatUI._GetInsertPickerUI()
                T.assertEqual(pUI.activeTab, "abilities", "auto-selects abilities tab when quests/bags/equipped are empty")
                pUI.searchBox.editBox:SetText("poly")
                T.assertEqual(#pUI.filtered, 1, "filters down to Polymorph")
                pUI.searchBox.editBox:GetScript("OnEnterPressed")(pUI.searchBox.editBox)
                T.assertEqual(ChatUI.ui.composeInput:GetText(), polymorphLink .. " ", "inserts ability hyperlink into compose")

                -- Reconciling optimistic pending send when WoW server strips spell hyperlink & brackets to plain text
                ChatUI.AddPendingSend("channel:Guild", frostboltLink, "Guild")
                T.assertTrue(ChatUI.ConsumePendingSend("channel:Guild", "Frostbolt"), "reconciles stripped spell link echo without duplicate")

                -- Custom target opts (used by Social -> Guild Chat) route inserts and state updates without touching main compose
                local customInserted = {}
                local stateChanges = {}
                local customAnchor = CreateFrame("Button", nil, UIParent)
                ChatUI.OpenInsertPicker(customAnchor, {
                    onInsert = function(link)
                        table.insert(customInserted, link)
                        return true
                    end,
                    onStateChange = function(isOpen)
                        table.insert(stateChanges, isOpen)
                    end,
                    anchorPoint = "BOTTOMLEFT",
                    anchorRelPoint = "TOPLEFT",
                })
                T.assertEqual(stateChanges[1], true, "custom onStateChange notified on open")
                pUI.searchBox.editBox:SetText("poly")
                pUI.searchBox.editBox:GetScript("OnEnterPressed")(pUI.searchBox.editBox)
                T.assertEqual(customInserted[1], polymorphLink, "custom onInsert received selected link")
                T.assertEqual(stateChanges[2], false, "custom onStateChange notified on close")

                -- Escape on custom InsertPicker restores custom focus target instead of Main Chat
                local customFocused = 0
                ChatUI.OpenInsertPicker(customAnchor, {
                    onFocusAfterClose = function()
                        customFocused = customFocused + 1
                    end,
                })
                pUI.searchBox.editBox:GetScript("OnEscapePressed")(pUI.searchBox.editBox)
                T.assertEqual(customFocused, 1, "Escape invokes custom onFocusAfterClose")
            end,
        },
    })
end
