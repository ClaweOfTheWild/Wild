-- Wild: Loot settings and group loot rolls
local ADDON_NAME, Wild = ...

-- ============================================================
-- Auto-Loot: toggles the game's built-in autoLootDefault CVar
-- The modifier key to skip auto-loot uses the AUTOLOOTTOGGLE
-- binding, which the game handles natively.
-- ============================================================

local function ApplyAutoLoot()
    if not Wild.db then return end
    SetCVar("autoLootDefault", Wild.db.lootAutoLoot and "1" or "0")
end

function Wild.SetAutoLoot(enabled)
    if not Wild.db then return end
    Wild.db.lootAutoLoot = enabled
    ApplyAutoLoot()
    Wild.NotifySettingsChanged("lootAutoLoot")
end

function Wild.SetAutoLootModifier(modifier)
    if not Wild.db then return end
    Wild.db.lootAutoLootModifier = modifier
    SetModifiedClick("AUTOLOOTTOGGLE", modifier)
    SaveBindings(GetCurrentBindingSet())
    Wild.NotifySettingsChanged("lootAutoLootModifier")
end

local LOOT_ERROR_TYPES = {
    LE_GAME_ERR_LOOT_BAD_FACING,
    LE_GAME_ERR_LOOT_CANT_LOOT_THAT,
    LE_GAME_ERR_LOOT_DIDNT_KILL,
    LE_GAME_ERR_LOOT_GONE,
    LE_GAME_ERR_LOOT_LOCKED,
    LE_GAME_ERR_LOOT_NO_UI,
    LE_GAME_ERR_LOOT_NOTSTANDING,
    LE_GAME_ERR_LOOT_ROLL_PENDING,
    LE_GAME_ERR_LOOT_STUNNED,
    LE_GAME_ERR_LOOT_TOO_FAR,
}
local lootErrorsHidden = false

function Wild.UpdateLootErrorText()
    local frame = UIErrorsFrame
    if not frame or not frame.SetMessageTypeEnabled then return end
    local hide = Wild.IsFeatureEnabled("hidelooterrors")
    if hide == lootErrorsHidden then return end

    -- Filter Blizzard's display without stopping UI_ERROR_MESSAGE delivery to other frames.
    for _, errorType in pairs(LOOT_ERROR_TYPES) do
        frame:SetMessageTypeEnabled(errorType, not hide)
    end
    lootErrorsHidden = hide
end

-- ============================================================
-- Quick Loot: collect at LOOT_READY and defer the native window
-- until loot clears or the player needs to collect it manually.
-- ============================================================

local LOOT_WINDOW_TIMEOUT = 0.5
local QUICK_LOOT_EVENTS = {
    "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_BIND_CONFIRM", "UI_ERROR_MESSAGE",
}
local quickLootFrame = CreateFrame("Frame", nil, UIParent)
quickLootFrame:SetAllPoints(UIParent)
quickLootFrame:Hide()
local activeLoot

local function IsLootWindowHidden()
    return LootFrame and LootFrame:GetParent() == quickLootFrame
end

local function RestoreLootWindow()
    if IsLootWindowHidden() then LootFrame:SetParent(UIParent) end
end

local function ConcealLootWindow()
    local window = LootFrame
    if window and window:GetParent() == UIParent and not window:IsVisible()
        and not window.isInEditMode and window:IsEventRegistered("LOOT_OPENED") then
        -- The hidden parent suppresses rendering and input without replacing Blizzard's handler.
        window:SetParent(quickLootFrame)
    end
end

if LootFrame and LootFrame.UpdateShownState then
    hooksecurefunc(LootFrame, "UpdateShownState", function(window)
        if window.isInEditMode then RestoreLootWindow() end
    end)
end

local function CloseEmptyLoot(loot)
    if not loot.opened or not LootFrame:IsShown() then return false end
    for slot = 1, GetNumLootItems() do
        if GetLootSlotType(slot) ~= Enum.LootSlotType.None then return false end
    end

    loot.opened = nil
    CloseLoot()
    return true
end

local function StartQuickLoot()
    if activeLoot or not Wild.db or not Wild.db.lootQuickLoot then return end

    local loot = { automatic = GetCVarBool("autoLootDefault") ~= IsModifiedClick("AUTOLOOTTOGGLE") }
    activeLoot = loot
    if not loot.automatic then return end

    ConcealLootWindow()
    if IsLootWindowHidden() then
        C_Timer.After(LOOT_WINDOW_TIMEOUT, function()
            if activeLoot ~= loot or not IsLootWindowHidden() then return end
            if not loot.opened then activeLoot = nil end
            if not CloseEmptyLoot(loot) then RestoreLootWindow() end
        end)
    end

    for slot = GetNumLootItems(), 1, -1 do
        if activeLoot ~= loot then break end
        LootSlot(slot)
    end
end

-- Reset before Containers can open another bag item from the same close event.
quickLootFrame:RegisterEvent("LOOT_CLOSED")
quickLootFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "LOOT_READY" then
        StartQuickLoot()
    elseif event == "LOOT_CLOSED" then
        activeLoot = nil
    elseif IsLootWindowHidden() then
        if event == "LOOT_OPENED" then
            if activeLoot and activeLoot.automatic then
                activeLoot.opened = true
                CloseEmptyLoot(activeLoot)
            else
                RestoreLootWindow()
            end
        elseif activeLoot and event == "LOOT_SLOT_CLEARED" then
            CloseEmptyLoot(activeLoot)
        elseif activeLoot and event == "LOOT_BIND_CONFIRM" then
            RestoreLootWindow()
        elseif activeLoot and event == "UI_ERROR_MESSAGE" then
            local _, message = ...
            if not (issecretvalue and issecretvalue(message)) and message
                and (message == ERR_INV_FULL or message == ERR_ITEM_MAX_COUNT or message == ERR_LOOT_ROLL_PENDING) then
                RestoreLootWindow()
            end
        end
    end
end)

function Wild.SetQuickLoot(enabled)
    if not Wild.db then return end
    Wild.db.lootQuickLoot = enabled
    for _, event in ipairs(QUICK_LOOT_EVENTS) do
        if enabled then
            quickLootFrame:RegisterEvent(event)
        else
            quickLootFrame:UnregisterEvent(event)
        end
    end
    if not enabled then
        activeLoot = nil
        RestoreLootWindow()
    end
    Wild.NotifySettingsChanged("lootQuickLoot")
end

local CORRUPTOR_SCOURGESTONE_ITEM_ID = 12843
local ARGENT_DAWN_FACTION_ID = 529
local EXALTED_REACTION = 8
local ROLL_NEED, ROLL_GREED = 1, 2
local pendingScourgestoneNeeds = {}

local function IsScourgestoneRoll(rollID)
    local link = GetLootRollItemLink(rollID)
    return type(link) == "string" and not (issecretvalue and issecretvalue(link))
        and tonumber(link:match("|Hitem:(%d+)[:|]")) == CORRUPTOR_SCOURGESTONE_ITEM_ID
end

local function AutoRollScourgestone(rollID)
    if not Wild.IsFeatureEnabled("scourgeroll") or not IsScourgestoneRoll(rollID) then return end

    local faction = C_Reputation.GetFactionDataByID(ARGENT_DAWN_FACTION_ID)
    local reaction = faction and faction.reaction
    if (issecretvalue and issecretvalue(reaction)) or type(reaction) ~= "number"
        or reaction < 1 or reaction > EXALTED_REACTION or reaction % 1 ~= 0 then
        Wild.Log("Loot", "Left Corruptor's Scourgestone roll open: Argent Dawn standing is unavailable.")
        return
    end

    local _, _, _, _, bindsOnPickup, canNeed, canGreed = GetLootRollItemInfo(rollID)
    local action, available = ROLL_NEED, canNeed
    if reaction == EXALTED_REACTION then action, available = ROLL_GREED, canGreed end
    if (issecretvalue and issecretvalue(available)) or not available then
        local choice = action == ROLL_NEED and "Need" or "Greed"
        Wild.Log("Loot", "Left Corruptor's Scourgestone roll open: " .. choice .. " is not available.")
        return
    end

    if action == ROLL_NEED and Wild.IsFeatureEnabled("scourgeconfirm")
        and not (issecretvalue and issecretvalue(bindsOnPickup)) and bindsOnPickup then
        pendingScourgestoneNeeds[rollID] = true
    end
    RollOnLoot(rollID, action)
end

local function ConfirmLootRollPopup(rollID, rollType)
    if (issecretvalue and (issecretvalue(rollID) or issecretvalue(rollType)))
        or type(rollID) ~= "number" then return end

    local pendingNeed = pendingScourgestoneNeeds[rollID]
    if pendingNeed then pendingScourgestoneNeeds[rollID] = nil end
    if rollType ~= ROLL_NEED and rollType ~= ROLL_GREED then return end
    if not Wild.IsFeatureEnabled("lootconfirm")
        and not (pendingNeed and rollType == ROLL_NEED and Wild.IsFeatureEnabled("scourgeroll")
            and Wild.IsFeatureEnabled("scourgeconfirm") and IsScourgestoneRoll(rollID)) then return end

    local popup = StaticPopup_FindVisible("CONFIRM_LOOT_ROLL")
    if not popup or popup:IsForbidden() then
        Wild.Log("Loot", "Could not confirm the loot roll: the popup is unavailable.")
        return
    end
    local popupRollID, popupRollType = popup.data, popup.data2
    if (issecretvalue and (issecretvalue(popupRollID) or issecretvalue(popupRollType)))
        or popupRollID ~= rollID or popupRollType ~= rollType then
        Wild.Log("Loot", "Could not confirm the loot roll: the visible popup does not match.")
        return
    end

    local button = popup:GetButton1()
    if button and not button:IsForbidden() and not button:IsProtected()
        and button:IsVisible() and button:IsEnabled() then
        button:Click("LeftButton")
    else
        Wild.Log("Loot", "Could not confirm the loot roll: the confirm button is unavailable.")
    end
end

if Wild.IsFeatureAvailable("scourgeroll") then
    local rollFrame = CreateFrame("Frame")
    rollFrame:RegisterEvent("START_LOOT_ROLL")
    rollFrame:RegisterEvent("CANCEL_LOOT_ROLL")
    rollFrame:RegisterEvent("CANCEL_ALL_LOOT_ROLLS")
    rollFrame:RegisterEvent("PLAYER_LEAVING_WORLD")
    rollFrame:SetScript("OnEvent", function(_, event, rollID)
        if event == "START_LOOT_ROLL" then
            pendingScourgestoneNeeds[rollID] = nil
            AutoRollScourgestone(rollID)
        elseif event == "CANCEL_LOOT_ROLL" then
            pendingScourgestoneNeeds[rollID] = nil
        else
            pendingScourgestoneNeeds = {}
        end
    end)
end

if ConfirmLootRollDialog_Show then
    -- Blizzard sets the roll ID and choice after it shows the popup.
    hooksecurefunc("ConfirmLootRollDialog_Show", ConfirmLootRollPopup)
end

-- ============================================================
-- Initialise on load
-- ============================================================

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, addon)
    if addon ~= ADDON_NAME then return end

    C_Timer.After(0, function()
        if not Wild.db then return end
        ApplyAutoLoot()
        Wild.UpdateLootErrorText()
        -- Restore modifier binding
        local mod = Wild.db.lootAutoLootModifier or "SHIFT"
        SetModifiedClick("AUTOLOOTTOGGLE", mod)
        -- Enable/disable quick loot listener
        Wild.SetQuickLoot(Wild.db.lootQuickLoot)
    end)

    self:UnregisterEvent("ADDON_LOADED")
end)
