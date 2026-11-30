-- Run from the repository root with Lua 5.1: lua tests\QuestsTest.lua
local function Equal(actual, expected, message)
    assert(actual == expected, (message or "Unexpected value") ..
        ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function CreatureGUID(npcID)
    return "Creature-0-1-2-3-" .. npcID .. "-0000000001"
end

local function NewEnvironment(npcID, isForever)
    local cfg = { autoHandIn = true, toggleKey = 4 }
    local Wild = { db = { quests = cfg }, isForever = isForever ~= false }
    local state = {
        guid = CreatureGUID(npcID), available = {}, bags = {}, bank = {},
        selected = {}, continued = 0, rewarded = 0, warnings = {},
    }
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:SetScript(_, callback) self.callback = callback end
    local function Select(questID) state.selected[#state.selected + 1] = questID end
    local env = setmetatable({
        CreateFrame = function() return frame end,
        IsAltKeyDown = function() return false end,
        IsControlKeyDown = function() return false end,
        IsShiftKeyDown = function() return state.paused end,
        UnitGUID = function() return state.guid end,
        Enum = { QuestFrequency = { Daily = 2, Weekly = 3 } },
        C_Item = {
            GetItemCount = function(itemID, includeBank, _, includeReagentBank, includeAccountBank)
                local bank = (includeBank or includeReagentBank or includeAccountBank) and state.bank[itemID] or 0
                return (state.bags[itemID] or 0) + bank
            end,
        },
        C_GossipInfo = {
            GetActiveQuests = function() return {} end,
            GetAvailableQuests = function()
                local offers = {}
                for i, id in ipairs(state.available) do offers[i] = { questID = id, repeatable = true } end
                return offers
            end,
            SelectAvailableQuest = Select,
        },
        GetNumActiveQuests = function() return 0 end,
        GetNumAvailableQuests = function() return #state.available end,
        GetAvailableQuestInfo = function(index) return false, 1, true, false, state.available[index] end,
        SelectAvailableQuest = function(index)
            assert(state.available[index], "Quest greeting requires an available row index")
            Select(state.available[index])
        end,
        GetQuestID = function() return state.questID end,
        IsQuestCompletable = function() return not state.incomplete end,
        CompleteQuest = function() state.continued = state.continued + 1 end,
        GetNumQuestChoices = function() return 0 end,
        GetQuestReward = function() state.rewarded = state.rewarded + 1 end,
        C_Timer = {
            After = function(_, callback) state.onTimeout = callback end,
        },
    }, { __index = _G })
    Wild.Warn = function(message) state.warnings[#state.warnings + 1] = message end
    setfenv(assert(loadfile("Quests.lua")), env)("Wild", Wild)
    local function Fire(event, ...)
        assert(frame.events[event], "Quest handler must register " .. event)
        frame.callback(frame, event, ...)
    end
    return cfg, state, Fire
end

local tests = {
    { "each officer offers the correct quest for each exact batch", function()
        for _, officer in ipairs({
            { 10840, 5402, 5403, 5404 }, -- Pureheart
            { 10839, 5408, 5407, 5406 }, -- Garush
            { 11039, 5510, 5509, 5508 }, -- Zverenhoff
        }) do
            for i, batch in ipairs({ { 12840, 20 }, { 12841, 10 }, { 12843, 1 } }) do
                local _, state, Fire = NewEnvironment(officer[1])
                state.available = { officer[4], officer[3], officer[2] }
                state.bags[batch[1]] = batch[2]
                Fire("GOSSIP_SHOW")
                Equal(#state.selected, 1)
                Equal(state.selected[1], officer[i + 1], "Select by quest ID, not list order")
            end
        end
    end },
    { "turns in full batches of one type before moving to the next", function()
        local batches = { { 5402, 12840, 39 }, { 5402, 12840, 19 }, { 5403, 12841, 9 }, { 5404, 12843, 0 } }
        for _, menu in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING" }) do
            local _, state, Fire = NewEnvironment(10840)
            state.available = { 5404, 5403, 5402 }
            state.bags = { [12840] = 59, [12841] = 19, [12843] = 1 }
            Fire(menu)

            for i, batch in ipairs(batches) do
                Equal(state.selected[i], batch[1], menu .. " batch " .. i)
                state.questID = batch[1]
                Fire("QUEST_PROGRESS")
                Fire("QUEST_COMPLETE")
                Equal(state.continued, i, "Continued quests")
                Equal(state.rewarded, i, "Reward requests")
                Fire("QUEST_FINISHED")

                if i % 2 == 1 then
                    Fire(menu)
                    Fire("QUEST_TURNED_IN", batch[1])
                    Equal(#state.selected, i, "Wait for the stones to leave the bags")
                    state.bags[batch[2]] = batch[3]
                    Fire("BAG_UPDATE_DELAYED")
                else
                    state.bags[batch[2]] = batch[3]
                    Fire("BAG_UPDATE_DELAYED")
                    Fire(menu)
                    Fire("QUEST_TURNED_IN", 5401)
                    Equal(#state.selected, i, "Wait for confirmation of this quest")
                    Fire("QUEST_TURNED_IN", batch[1])
                end
            end
            Equal(#state.selected, 4, "Leave the menu open with only partial batches")
        end
    end },
    { "quest greeting selects a row by quest ID and skips stones stored in the bank", function()
        local _, state, Fire = NewEnvironment(10839)
        state.available = { 5408, 5406, 5407 }
        state.bags = { [12840] = 19, [12841] = 10 }
        state.bank = { [12840] = 20, [12843] = 1 }
        Fire("QUEST_GREETING")
        Equal(#state.selected, 1)
        Equal(state.selected[1], 5407)
    end },
    { "leaves the officer menu alone if no carried batch qualifies", function()
        local cfg, state, Fire = NewEnvironment(11039)
        cfg.autoAccept, cfg.acceptNormal, cfg.acceptRepeatable = true, true, true
        state.available = { 5510, 5509, 5508, 5251 }
        state.bags = { [12840] = 19, [12841] = 9 }
        state.bank = { [12840] = 20, [12841] = 10, [12843] = 1 }
        Fire("GOSSIP_SHOW")
        Fire("QUEST_GREETING")
        Equal(#state.selected, 0)
    end },
    { "auto-accept alone and the pause key do not start a hand-in", function()
        local cfg, state, Fire = NewEnvironment(10840)
        cfg.autoHandIn, cfg.autoAccept, cfg.acceptNormal, cfg.acceptRepeatable = false, true, true, true
        state.available = { 5402 }
        state.bags = { [12840] = 20 }
        Fire("GOSSIP_SHOW")
        cfg.autoHandIn, state.paused = true, true
        Fire("GOSSIP_SHOW")
        Equal(#state.selected, 0)
    end },
    { "does not advance from a closed menu or reopen an interaction itself", function()
        local _, state, Fire = NewEnvironment(10840)
        state.available = { 5402, 5403 }
        state.bags = { [12840] = 20, [12841] = 10 }
        Fire("GOSSIP_SHOW")
        state.questID = 5402
        Fire("QUEST_PROGRESS")
        Fire("QUEST_COMPLETE")
        Fire("QUEST_FINISHED")
        Fire("GOSSIP_SHOW")
        Fire("GOSSIP_CLOSED", false)
        state.bags[12840] = 0
        Fire("QUEST_TURNED_IN", 5402)
        Fire("BAG_UPDATE_DELAYED")
        Equal(#state.selected, 1, "Do not select after the menu closes")
        Fire("GOSSIP_SHOW")
        Equal(state.selected[2], 5403, "Resume when the player opens the menu")
    end },
    { "stops instead of retrying when the full batch cannot be confirmed", function()
        local _, state, Fire = NewEnvironment(10840)
        state.available = { 5402 }
        state.bags[12840] = 40
        Fire("GOSSIP_SHOW")
        state.questID = 5402
        Fire("QUEST_PROGRESS")
        Fire("QUEST_COMPLETE")
        Fire("QUEST_COMPLETE")
        Equal(state.rewarded, 1, "Request each reward once")
        Fire("QUEST_FINISHED")
        state.bags[12840] = 39
        Fire("QUEST_TURNED_IN", 5402)
        Fire("GOSSIP_SHOW")
        Fire("BAG_UPDATE_DELAYED")
        state.onTimeout()
        Equal(#state.selected, 1, "Do not select another batch without a matching bag change")
        Equal(#state.warnings, 1, "Tell the player the hand-in could not be confirmed")
    end },
    { "leaves the decision to the quest server when the quest is not completable", function()
        local _, state, Fire = NewEnvironment(10839)
        state.available = { 5406 }
        state.bags = { [12843] = 1 }
        Fire("GOSSIP_SHOW")
        Equal(state.selected[1], 5406)
        state.questID, state.incomplete = 5406, true
        Fire("QUEST_PROGRESS")
        Equal(state.continued, 0)
        Equal(state.rewarded, 0)
    end },
    { "normal quests still work and the Scourgestone hand-in is Forever only", function()
        local cfg, state, Fire = NewEnvironment(11039)
        cfg.autoAccept, cfg.acceptNormal = true, true
        state.available = { 5503 } -- Argent Dawn Commission
        Fire("GOSSIP_SHOW")
        Equal(state.selected[1], 5503)

        local _, retail, FireRetail = NewEnvironment(11039, false)
        retail.available = { 5510 }
        retail.bags = { [12840] = 20 }
        FireRetail("GOSSIP_SHOW")
        Equal(#retail.selected, 0)
    end },
}

local failures = 0
for _, test in ipairs(tests) do
    local passed, message = pcall(test[2])
    if passed then
        print("PASS: " .. test[1])
    else
        failures = failures + 1
        print("FAIL: " .. test[1] .. ": " .. tostring(message))
    end
end
assert(failures == 0, failures .. " of " .. #tests .. " quest tests failed")
print(#tests .. " quest tests passed")
