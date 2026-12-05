-- Run from the repository root with Lua 5.1: lua tests\LootTest.lua
-- Simulate WoW loot events outside the client; exercise Wild's settings and loot handlers.
local SCOURGESTONE = "|cff1eff00|Hitem:12843:0:0:0|h[Corruptor's Scourgestone]|h|r"
local NONE, ITEM, MONEY, CURRENCY = 0, 1, 2, 3
local LOOT_GONE, LOOT_ROLL_PENDING, INVENTORY_FULL, NO_FISH, SYSTEM = 101, 102, 103, 104, 1
local QUEST_PROGRESS, QUEST_OBJECTIVE_DONE, QUEST_DONE, QUEST_LOG_FULL = 201, 202, 203, 204
local ROLL_PENDING_MESSAGE = "That item is still being rolled for."
local ERROR_KEYS = {
    [LOOT_GONE] = "ERR_LOOT_GONE", [LOOT_ROLL_PENDING] = "ERR_LOOT_ROLL_PENDING",
    [INVENTORY_FULL] = "ERR_INV_FULL", [NO_FISH] = "ERR_FISH_NOT_HOOKED", [SYSTEM] = "ERR_SYSTEM",
    [QUEST_PROGRESS] = "ERR_QUEST_ADD_KILL_SII", [QUEST_OBJECTIVE_DONE] = "ERR_QUEST_OBJECTIVE_COMPLETE_S",
    [QUEST_DONE] = "ERR_QUEST_COMPLETE_S", [QUEST_LOG_FULL] = "ERR_QUEST_LOG_FULL",
}

local function Equal(actual, expected, message)
    assert(actual == expected, (message or "Unexpected value") ..
        ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function NewEnvironment(mode, saved)
    local frames, timers = {}, {}
    local state = {
        link = SCOURGESTONE, faction = { reaction = 7 }, canNeed = true, canGreed = true, rolls = {},
        confirmed = {}, errorSounds = 0,
        time = 10, lootSlots = {}, lootAttempts = {}, lootOpens = {}, lootCloses = 0, nativeLootOpens = 0,
    }
    function state.AdvanceTime(elapsed)
        state.time = state.time + elapsed
        local pending = timers
        timers = {}
        for _, timer in ipairs(pending) do
            if timer.due <= state.time then
                timer.callback()
            else
                timers[#timers + 1] = timer
            end
        end
    end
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
        CreateFrame = function(kind, _, parent)
            local frame = { events = {}, parent = parent, shown = true, alpha = 1 }
            function frame:RegisterEvent(event) self.events[event] = true end
            function frame:UnregisterEvent(event) self.events[event] = nil end
            function frame:IsEventRegistered(event) return self.events[event] == true end
            function frame:SetScript(_, callback) self.callback = callback end
            function frame:GetParent() return self.parent end
            function frame:IsShown() return self.shown end
            function frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
            function frame:GetAlpha() return self.alpha end
            function frame:SetAlpha(alpha) self.alpha = alpha end
            function frame:SetParent(newParent)
                self.parent = newParent
                if self.UpdateVisibility then self:UpdateVisibility() end
            end
            function frame:SetAllPoints() end
            function frame:SetShown(shown)
                self.shown = shown
                if self.UpdateVisibility then self:UpdateVisibility() end
            end
            function frame:Hide() self:SetShown(false) end
            if kind == "MessageFrame" then
                frame.messages = {}
                function frame:AddMessage(text) self.messages[#self.messages + 1] = text end
                function frame:Clear() self.messages = {} end
                function frame:SetIgnoreParentAlpha(ignore) self.ignoreParentAlpha = ignore end
                function frame:GetEffectiveAlpha()
                    return self.alpha * (not self.ignoreParentAlpha and self.parent:GetAlpha() or 1)
                end
                for _, property in ipairs({
                    "FontObject", "FrameStrata", "TimeVisible", "FadeDuration", "FadePower", "Fading",
                    "InsertMode", "JustifyH", "JustifyV",
                }) do
                    frame["Get" .. property] = function() return property end
                    frame["Set" .. property] = function() end
                end
            end
            frames[#frames + 1] = frame
            return frame
        end,
        C_Timer = { After = function(delay, callback)
            if delay == 0 then
                callback()
            else
                timers[#timers + 1] = { due = state.time + delay, callback = callback }
            end
        end },
        Enum = { LootSlotType = { None = NONE, Item = ITEM, Money = MONEY, Currency = CURRENCY } },
        ERR_INV_FULL = "Inventory is full.",
        ERR_LOOT_GONE = "Already looted (%d/%d)",
        ERR_LOOT_ROLL_PENDING = ROLL_PENDING_MESSAGE,
        ERR_FISH_NOT_HOOKED = "No fish are hooked.",
        ERR_QUEST_ADD_KILL_SII = "%s slain: %d/%d",
        ERR_QUEST_OBJECTIVE_COMPLETE_S = "%s (Complete)",
        ERR_QUEST_COMPLETE_S = "%s completed.",
        ERR_QUEST_LOG_FULL = "Your quest log is full.",
        GetGameMessageInfo = function(id) return ERROR_KEYS[id] end,
        SetCVar = function(name, value)
            if name == "autoLootDefault" then state.autoLoot = value == "1" end
        end,
        GetCVarBool = function(name)
            Equal(name, "autoLootDefault")
            return state.autoLoot
        end,
        IsModifiedClick = function(name)
            Equal(name, "AUTOLOOTTOGGLE")
            return state.lootModifier == true
        end,
        GetTime = function() return state.time end,
        GetNumLootItems = function() return #state.lootSlots end,
        GetLootSlotType = function(slot) return state.lootSlots[slot] end,
        LootSlot = function(slot)
            state.lootAttempts[#state.lootAttempts + 1] = slot
            if state.onLootSlot then state.onLootSlot(slot) end
        end,
        CloseLoot = function()
            state.lootCloses = state.lootCloses + 1
            Fire("LOOT_CLOSED")
        end,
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
        hooksecurefunc = function(object, method, hook)
            if type(object) == "string" then object, method, hook = env, object, method end
            local original = assert(object[method])
            object[method] = function(...)
                original(...)
                hook(...)
            end
        end,
    }, { __index = _G })
    env._G = env
    for id, key in pairs(ERROR_KEYS) do env["LE_GAME_" .. key] = id end
    env.UIParent = env.CreateFrame()
    local errors = env.CreateFrame("MessageFrame", nil, env.UIParent)
    env.UIErrorsFrame = errors
    function state.VisibleErrorText()
        local messages = {}
        for _, frame in ipairs(frames) do
            if frame.messages and frame:IsVisible() and frame:GetEffectiveAlpha() > 0 then
                for _, text in ipairs(frame.messages) do messages[#messages + 1] = text end
            end
        end
        return messages
    end
    function state.AddErrorText(text, id) errors:AddMessage(text, 1, 0, 0, 1, id) end
    errors:RegisterEvent("UI_ERROR_MESSAGE")
    errors:RegisterEvent("UI_INFO_MESSAGE")
    errors:SetScript("OnEvent", function(_, event, id, message)
        state.AddErrorText(message, id)
        if event == "UI_ERROR_MESSAGE" then state.errorSounds = state.errorSounds + 1 end
    end)

    local lootFrame = env.CreateFrame("Frame", nil, env.UIParent)
    env.LootFrame = lootFrame
    lootFrame:Hide()
    function lootFrame:UpdateShownState() self:SetShown(self.isInEditMode == true) end
    function state.ShowLootPreview()
        lootFrame.isInEditMode = true
        lootFrame:UpdateShownState()
    end
    function lootFrame:UpdateVisibility()
        local visible = self:IsVisible()
        if visible and not state.lootVisible then
            state.lootOpens[#state.lootOpens + 1] = self.lastOpen
        end
        state.lootVisible = visible
    end
    lootFrame:RegisterEvent("LOOT_OPENED")
    lootFrame:RegisterEvent("LOOT_CLOSED")
    lootFrame:SetScript("OnEvent", function(self, event, autoLoot, fromItem)
        if event == "LOOT_OPENED" then
            state.nativeLootOpens = state.nativeLootOpens + 1
            self.lastOpen = { autoLoot, fromItem }
            self.closeAnimation = nil
            self:SetShown(true)
        else
            local animation = {}
            self.closeAnimation = animation
            env.C_Timer.After(0.1, function()
                if self.closeAnimation == animation then self:Hide() end
            end)
        end
    end)
    local Wild = {}
    for _, file in ipairs({ "Core.lua", "Log.lua", "Loot.lua", "ErrorText.lua" }) do
        setfenv(assert(loadfile(file)), env)("Wild", Wild)
    end
    Fire("ADDON_LOADED", "Wild")
    return state, Fire, Wild
end

local tests = {
    { "other built-in messages are in the list before display and default to hidden", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local state, Fire, Wild = NewEnvironment(mode)
            local known = Wild.GetErrorMessages()
            Equal(#known, 8, mode .. ": list each built-in text, but not the generic system ID")
            local loot = Wild.GetErrorMessages("101")[1]
            Equal(loot.key, "ERR_LOOT_GONE")
            Equal(loot.text, "Already looted (%d/%d)", "Show the localized template")
            Equal(loot.hidden, true)

            Fire("UI_ERROR_MESSAGE", LOOT_GONE, "Already looted (1/1)")
            Fire("UI_ERROR_MESSAGE", INVENTORY_FULL, "Inventory is full.")
            Fire("UI_INFO_MESSAGE", NO_FISH, "No fish are hooked.")
            state.AddErrorText("Inventory is full.")
            Equal(#state.VisibleErrorText(), 0)
            Equal(state.errorSounds, 2, "Keep normal error sounds")
            Equal(#Wild.GetRecentErrorMessages(), 0, "Formatted text is recognized by its ID")

            Equal(Wild.SetErrorMessageHidden("ERR_LOOT_GONE", false), true)
            Fire("UI_ERROR_MESSAGE", LOOT_GONE, "Already looted (2/2)")
            Fire("UI_ERROR_MESSAGE", INVENTORY_FULL, "Inventory is full.")
            Equal(#state.VisibleErrorText(), 1, "Show only the unchecked message")
            Equal(state.VisibleErrorText()[1], "Already looted (2/2)")
        end
    end },
    { "quest progress and completion appear even when regular errors are hidden", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local state, Fire, Wild = NewEnvironment(mode, { errorText = { shown = {} } })
            Fire("UI_INFO_MESSAGE", QUEST_PROGRESS, "Wolves slain: 1/3")
            Fire("UI_INFO_MESSAGE", QUEST_OBJECTIVE_DONE, "Wolves slain (Complete)")
            Fire("UI_INFO_MESSAGE", QUEST_DONE, "The Hunt completed.")
            Fire("UI_ERROR_MESSAGE", QUEST_LOG_FULL, "Your quest log is full.")

            local visible = state.VisibleErrorText()
            Equal(visible[1], "Wolves slain: 1/3", mode .. ": show progress")
            Equal(visible[2], "Wolves slain (Complete)", mode .. ": show objective completion")
            Equal(visible[3], "The Hunt completed.", mode .. ": show quest completion")
            Equal(#visible, 3, mode .. ": do not show the quest log error")
            Equal(#Wild.GetRecentErrorMessages(), 0, "Do not record built-in quest notices as discoveries")
        end
    end },
    { "explicitly hidden quest notices stay hidden after reload", function()
        local _, _, Wild = NewEnvironment("retail")
        Equal(Wild.SetErrorMessageHidden(QUEST_DONE, true), true)

        local state, Fire, Reloaded = NewEnvironment("retail", Wild.db)
        Fire("UI_INFO_MESSAGE", QUEST_DONE, "The Hunt completed.")
        Equal(#state.VisibleErrorText(), 0)
        Equal(Reloaded.SetErrorMessageHidden(QUEST_DONE, false), true)
        Fire("UI_INFO_MESSAGE", QUEST_DONE, "The Hunt completed.")
        Equal(state.VisibleErrorText()[1], "The Hunt completed.")
    end },
    { "a hidden message still tells Quick Loot to restore the window", function()
        local state, Fire = NewEnvironment("retail")
        state.lootSlots = { ITEM }
        Fire("LOOT_READY", true)
        Fire("LOOT_OPENED", true, false)
        Equal(state.lootVisible, false)
        Fire("UI_ERROR_MESSAGE", LOOT_ROLL_PENDING, ROLL_PENDING_MESSAGE)
        Equal(#state.VisibleErrorText(), 0, "Hide the roll error text")
        Equal(state.lootVisible, true, "The same error still restores the loot window")
    end },
    { "an unsupported message is shown, registered once with its ID, and can be hidden by exact text", function()
        local state, Fire, Wild = NewEnvironment("retail")
        Fire("UI_ERROR_MESSAGE", 9000, "A new error.")
        Fire("UI_ERROR_MESSAGE", 9000, "A new error.")
        Equal(#state.VisibleErrorText(), 2)
        local recent = Wild.GetRecentErrorMessages()
        Equal(#recent, 1, "Do not duplicate a discovery")
        Equal(recent[1].text, "A new error.")
        Equal(recent[1].id, 9000)
        local row = Wild.GetErrorMessages("9000")[1]
        Equal(row.text, "A new error.")
        Equal(row.hidden, false)
        Equal(Wild.SetErrorMessageHidden(row.text, true, true), true)

        Fire("UI_ERROR_MESSAGE", 9000, "A new error.")
        Fire("UI_ERROR_MESSAGE", 9000, "A different error.")
        Equal(#state.VisibleErrorText(), 3)
        Equal(state.VisibleErrorText()[3], "A different error.", "Do not hide other text with the same ID")
    end },
    { "custom text can be hidden before it occurs, including messages with no ID", function()
        local state, _, Wild = NewEnvironment("forever", { lootQuickLoot = false })
        Equal(Wild.AddCustomErrorText("Addon: not ready"), true)
        state.AddErrorText("Addon: not ready")
        state.AddErrorText("Addon: not ready")
        Equal(#state.VisibleErrorText(), 0)
        Equal(#Wild.GetRecentErrorMessages(), 0, "Do not log an error that did not appear")
        state.AddErrorText("Addon: not ready yet")
        state.AddErrorText("An external warning", SYSTEM)
        local recent = Wild.GetRecentErrorMessages()
        Equal(#recent, 2, "Generic system IDs and ID-less text are discoverable")
        Equal(recent[1].id, nil)
        Equal(recent[2].id, SYSTEM)
        Equal(Wild.RemoveCustomErrorText("Addon: not ready"), true)
        state.AddErrorText("Addon: not ready")
        Equal(state.VisibleErrorText()[3], "Addon: not ready")
    end },
    { "the former opt-out becomes individual built-in exceptions", function()
        local state, Fire, Wild = NewEnvironment("retail", { hideErrorText = false })
        Fire("UI_ERROR_MESSAGE", INVENTORY_FULL, "Inventory is full.")
        Equal(state.VisibleErrorText()[1], "Inventory is full.")
        Equal(Wild.SetErrorMessageHidden(INVENTORY_FULL, true), true)
        Fire("UI_ERROR_MESSAGE", INVENTORY_FULL, "Inventory is full.")
        Fire("UI_INFO_MESSAGE", NO_FISH, "No fish are hooked.")
        Equal(#state.VisibleErrorText(), 2)
        Equal(state.VisibleErrorText()[2], "No fish are hooked.")
    end },
    { "rapid auto-loot sessions collect all slot types without opening the window", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local state, Fire = NewEnvironment(mode)
            for attempt = 1, 2 do
                state.lootSlots = { ITEM, MONEY, CURRENCY }
                Fire("LOOT_READY", true)
                Fire("LOOT_READY", true)
                Fire("LOOT_OPENED", true, false)
                Equal(#state.lootAttempts, attempt * 3, mode .. ": one pass per interaction")
                Equal(state.nativeLootOpens, attempt, "Blizzard still receives the open event")
                Equal(#state.lootOpens, 0, mode .. ": no panel while results are pending")

                for slot = 3, 1, -1 do
                    state.lootSlots[slot] = NONE
                    Fire("LOOT_SLOT_CLEARED", slot)
                    Equal(state.lootCloses, slot == 1 and attempt or attempt - 1,
                        "Never close with loot left in any slot")
                end
                state.AdvanceTime(0.05)
            end
            state.AdvanceTime(1)
            Equal(#state.lootOpens, 0, "Never replay the window for completed loot")
        end
    end },
    { "successful auto-loot can close synchronously or start with no loot left to show", function()
        local state, Fire = NewEnvironment("retail")
        state.lootSlots = { ITEM }
        state.onLootSlot = function() Fire("LOOT_CLOSED") end
        Fire("LOOT_READY", true)
        Equal(#state.lootOpens, 0)
        Equal(state.lootCloses, 0, "The game already closed the first interaction")

        state.lootSlots = { NONE }
        state.onLootSlot = nil
        Fire("LOOT_READY", true)
        Fire("LOOT_OPENED", true, false)
        Equal(#state.lootOpens, 0, "An empty window must not flash")
        Equal(state.lootCloses, 1, "Close the empty interaction immediately")
    end },
    { "manual loot and disabled Quick Loot use the normal window", function()
        local manual, FireManual = NewEnvironment("retail")
        FireManual("LOOT_READY", true)
        FireManual("LOOT_OPENED", true, false)
        Equal(#manual.lootOpens, 0)

        manual.lootModifier = true
        manual.lootSlots = { ITEM }
        FireManual("LOOT_READY", true)
        FireManual("LOOT_OPENED", true, false)
        Equal(#manual.lootAttempts, 0)
        Equal(manual.lootVisible, true)

        local disabled, FireDisabled = NewEnvironment("forever", { lootQuickLoot = false })
        disabled.lootSlots = { ITEM }
        FireDisabled("LOOT_READY", true)
        FireDisabled("LOOT_OPENED", true, false)
        Equal(#disabled.lootAttempts, 0)
        Equal(disabled.lootVisible, true)
    end },
    { "Edit Mode can show the loot window after successful Auto-Loot", function()
        local state, Fire = NewEnvironment("retail")
        Fire("LOOT_READY", true)
        Fire("LOOT_OPENED", true, false)
        Equal(state.lootVisible, false)
        state.ShowLootPreview()
        Equal(state.lootVisible, true)
    end },
    { "loot that does not clear can still be collected in the native window", function()
        local state, Fire = NewEnvironment("forever", { lootAutoLoot = false })
        state.lootModifier = true
        state.lootSlots = { MONEY, ITEM }
        Fire("LOOT_READY", false)
        Fire("LOOT_OPENED", false, true)
        Equal(#state.lootAttempts, 2, "The modifier can also enable auto-loot")
        Equal(#state.lootOpens, 0)
        state.lootSlots[1] = NONE
        Fire("LOOT_SLOT_CLEARED", 1)

        state.AdvanceTime(1)
        Equal(state.lootCloses, 0, "Leave the uncollected item available")
        Equal(#state.lootOpens, 1, "Show the native window once")
        Equal(state.lootOpens[1][1], false, "Preserve the auto-loot default flag")
        Equal(state.lootOpens[1][2], true, "Preserve the container origin")
    end },
    { "inventory errors and binding prompts reveal loot without waiting for the timeout", function()
        for _, signal in ipairs({ "UI_ERROR_MESSAGE", "LOOT_BIND_CONFIRM" }) do
            local state, Fire = NewEnvironment("retail")
            state.lootSlots = { ITEM }
            Fire("LOOT_READY", true)
            Fire("LOOT_OPENED", true, false)
            Equal(#state.lootOpens, 0)
            Fire("UI_ERROR_MESSAGE", 2, "Unrelated error")
            Equal(#state.lootOpens, 0)
            Fire(signal, 1, signal == "UI_ERROR_MESSAGE" and "Inventory is full." or nil)
            Equal(state.lootVisible, true, signal .. " needs manual input")
            Equal(state.lootCloses, 0)
        end
    end },
    { "disabling Quick Loot gives the current interaction back to the native window", function()
        local state, Fire, Wild = NewEnvironment("retail")
        state.lootSlots = { ITEM }
        Fire("LOOT_READY", true)
        Fire("LOOT_OPENED", true, false)
        Equal(#state.lootOpens, 0)
        Wild.SetQuickLoot(false)
        Equal(state.lootVisible, true)
        state.AdvanceTime(1)
        Equal(#state.lootOpens, 1, "The old timeout cannot open the window again")

        Fire("LOOT_CLOSED")
        state.AdvanceTime(0.2)
        Fire("LOOT_READY", true)
        Fire("LOOT_OPENED", true, false)
        Equal(#state.lootOpens, 2, "Later windows open normally")
        Equal(#state.lootAttempts, 1, "Wild does not loot again after disabling")
    end },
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
