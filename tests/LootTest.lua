-- Run from the repository root with Lua 5.1: lua tests\LootTest.lua
-- Simulate WoW roll events outside the client; exercise Wild's actual settings and loot handler.
local SCOURGESTONE = "|cff1eff00|Hitem:12843:0:0:0|h[Corruptor's Scourgestone]|h|r"

local function Equal(actual, expected, message)
    assert(actual == expected, (message or "Unexpected value") ..
        ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function NewEnvironment(mode, saved)
    local frames = {}
    local state = {
        link = SCOURGESTONE, faction = { reaction = 7 }, canNeed = true, canGreed = true, rolls = {},
        confirmed = {},
    }
    local function ShowConfirmation(id, action)
        if state.suppressPrompt then return end
        local button = {
            IsForbidden = function() return false end,
            IsProtected = function() return state.protectedButton end,
            IsVisible = function() return true end,
            IsEnabled = function() return not state.disabledButton end,
            Click = function()
                state.confirmed[#state.confirmed + 1] = { id, action }
                state.popup = nil
            end,
        }
        state.popup = {
            data = id, data2 = action,
            GetButton1 = function() return button end,
            IsForbidden = function() return false end,
        }
    end
    local env
    local function Fire(event, ...)
        if event == "CONFIRM_LOOT_ROLL" then
            env.ConfirmLootRollDialog_Show(...)
        elseif event == "CONFIRM_DISENCHANT_ROLL" then
            env.ConfirmDisenchantRollDialog_Show(...)
        end
        for _, frame in ipairs(frames) do
            if frame.events[event] then frame.callback(frame, event, ...) end
        end
    end
    env = setmetatable({
        WOW_PROJECT_ID = mode == "forever" and 18 or 1,
        WOW_PROJECT_MAINLINE = 1, WOW_PROJECT_CAMELOT = 18,
        WildDB = saved,
        CreateFrame = function()
            local frame = { events = {} }
            function frame:RegisterEvent(event) self.events[event] = true end
            function frame:UnregisterEvent(event) self.events[event] = nil end
            function frame:SetScript(_, callback) self.callback = callback end
            frames[#frames + 1] = frame
            return frame
        end,
        C_Timer = { After = function(_, callback) callback() end },
        SetCVar = function() end,
        SetModifiedClick = function() end,
        GetLootRollItemLink = function() return state.link end,
        GetLootRollItemInfo = function()
            return 133445, "Corruptor's Scourgestone", 1, 2, true, state.canNeed, state.canGreed
        end,
        C_Reputation = { GetFactionDataByID = function(id)
            Equal(id, 529, "Read Argent Dawn reputation")
            return state.faction
        end },
        RollOnLoot = function(id, action)
            state.rolls[#state.rolls + 1] = { id, action }
            if not state.deferPrompt then Fire("CONFIRM_LOOT_ROLL", id, action) end
        end,
        ConfirmLootRollDialog_Show = ShowConfirmation,
        ConfirmDisenchantRollDialog_Show = ShowConfirmation,
        StaticPopup_FindVisible = function(name)
            Equal(name, "CONFIRM_LOOT_ROLL")
            return state.popup
        end,
        hooksecurefunc = function(name, hook)
            local original = assert(env[name])
            env[name] = function(...)
                original(...)
                hook(...)
            end
        end,
    }, { __index = _G })
    local Wild = {}
    for _, file in ipairs({ "Core.lua", "Log.lua", "Loot.lua" }) do
        setfenv(assert(loadfile(file)), env)("Wild", Wild)
    end
    Fire("ADDON_LOADED", "Wild")
    return state, Fire
end

local tests = {
    { "needs below Exalted and greeds at Exalted even when Quick Loot is off", function()
        local state, Fire = NewEnvironment("forever", { lootQuickLoot = false, lootAutoLoot = false })
        Fire("START_LOOT_ROLL", 71)
        Equal(#state.rolls, 1)
        Equal(state.rolls[1][1], 71)
        Equal(state.rolls[1][2], 1, "Need at Revered")

        state.faction.reaction = 8
        Fire("START_LOOT_ROLL", 72)
        Equal(#state.rolls, 2)
        Equal(state.rolls[2][1], 72)
        Equal(state.rolls[2][2], 2, "Greed after reaching Exalted")
    end },
    { "leaves the roll manual when the selected choice is unavailable", function()
        local state, Fire = NewEnvironment("forever")
        state.canNeed = false
        Fire("START_LOOT_ROLL", 71)
        state.faction.reaction = 8
        state.canNeed, state.canGreed = true, false
        Fire("START_LOOT_ROLL", 72)
        Equal(#state.rolls, 0)
    end },
    { "does not guess when reputation or item identity is missing", function()
        local state, Fire = NewEnvironment("forever")
        state.faction = nil
        Fire("START_LOOT_ROLL", 71)
        state.faction = { reaction = 0 }
        Fire("START_LOOT_ROLL", 72)
        state.faction.reaction = 7
        state.link = nil
        Fire("START_LOOT_ROLL", 73)
        state.link = "|cff1eff00|Hitem:12841:0:0:0|h[Invader's Scourgestone]|h|r"
        Fire("START_LOOT_ROLL", 74)
        Equal(#state.rolls, 0)
    end },
    { "does not roll in Retail or when a saved setting disables the rule", function()
        local retail, FireRetail = NewEnvironment("retail")
        FireRetail("START_LOOT_ROLL", 71)
        Equal(#retail.rolls, 0)
        local disabled, FireDisabled = NewEnvironment("forever", { lootRollScourgestone = false })
        FireDisabled("START_LOOT_ROLL", 72)
        Equal(#disabled.rolls, 0)
    end },
    { "only confirms Need rolls started by Wild when the player opts in", function()
        local manual, FireManual = NewEnvironment("forever")
        FireManual("START_LOOT_ROLL", 71)
        Equal(#manual.confirmed, 0)
        Equal(manual.popup.data, 71, "The default leaves the binding prompt open")

        local state, Fire = NewEnvironment("forever", { lootConfirmScourgestoneNeed = true })
        Fire("CONFIRM_LOOT_ROLL", 72, 1)
        Equal(#state.confirmed, 0, "A manual Need roll stays manual")
        Fire("START_LOOT_ROLL", 73)
        Equal(#state.confirmed, 1)
        Equal(state.confirmed[1][1], 73)
        Equal(state.confirmed[1][2], 1)
        Equal(state.popup, nil, "The native button closes the prompt")

        state.faction.reaction = 8
        Fire("START_LOOT_ROLL", 74)
        Equal(#state.confirmed, 1, "The Greed prompt stays manual")
        Equal(state.popup.data2, 2)
    end },
    { "a deferred confirmation must match a pending roll and can only be used once", function()
        local state, Fire = NewEnvironment("forever", { lootConfirmScourgestoneNeed = true })
        state.deferPrompt = true
        Fire("START_LOOT_ROLL", 71)
        Fire("CONFIRM_LOOT_ROLL", 72, 1)
        Equal(#state.confirmed, 0)
        Fire("CONFIRM_LOOT_ROLL", 71, 1)
        Equal(#state.confirmed, 1)
        Equal(state.confirmed[1][1], 71)
        Fire("CONFIRM_LOOT_ROLL", 71, 1)
        Equal(#state.confirmed, 1)
    end },
    { "does not confirm a canceled roll or an unavailable button", function()
        local state, Fire = NewEnvironment("forever", { lootConfirmScourgestoneNeed = true })
        state.deferPrompt = true
        Fire("START_LOOT_ROLL", 71)
        Fire("CANCEL_LOOT_ROLL", 71)
        Fire("CONFIRM_LOOT_ROLL", 71, 1)
        Equal(#state.confirmed, 0)

        for i, blocked in ipairs({ "disabledButton", "protectedButton" }) do
            local rollID = 71 + i
            state[blocked] = true
            Fire("START_LOOT_ROLL", rollID)
            Fire("CONFIRM_LOOT_ROLL", rollID, 1)
            Equal(#state.confirmed, 0)
            Equal(state.popup.data, rollID)
            state[blocked] = nil
        end
    end },
    { "general confirmation accepts manual Need and Greed for any item in both clients", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local state, Fire = NewEnvironment(mode, {
                lootConfirmRolls = true, lootRollScourgestone = false, lootQuickLoot = false, lootAutoLoot = false,
            })
            state.link = "|cff0070dd|Hitem:10001:0:0:0|h[Other loot]|h|r"
            Fire("CONFIRM_LOOT_ROLL", 71, 1)
            Fire("CONFIRM_LOOT_ROLL", 72, 2)
            Equal(#state.confirmed, 2, mode)
            Equal(state.confirmed[1][1], 71)
            Equal(state.confirmed[1][2], 1)
            Equal(state.confirmed[2][1], 72)
            Equal(state.confirmed[2][2], 2)
            Equal(#state.rolls, 0, "Confirmation must not initiate a roll")
        end
    end },
    { "general confirmation leaves other choices and unavailable or unmatched prompts open", function()
        local state, Fire = NewEnvironment("retail", { lootConfirmRolls = true })
        Fire("CONFIRM_DISENCHANT_ROLL", 71, 3)
        Equal(#state.confirmed, 0)
        Fire("CONFIRM_LOOT_ROLL", 72, 4)
        Equal(#state.confirmed, 0)

        state.disabledButton = true
        Fire("CONFIRM_LOOT_ROLL", 73, 1)
        Equal(#state.confirmed, 0, "The button is disabled")
        state.disabledButton = false
        state.suppressPrompt = true
        Fire("CONFIRM_LOOT_ROLL", 74, 1)
        Fire("CONFIRM_LOOT_ROLL", 73, 2)
        Equal(#state.confirmed, 0, "The visible popup is for a different roll or choice")
        Equal(state.popup.data, 73)
        Equal(state.popup.data2, 1)
    end },
}

for _, test in ipairs(tests) do
    test[2]()
    print("PASS: " .. test[1])
end
print(#tests .. " loot tests passed")
