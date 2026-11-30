-- Wild: Quest automation (auto-accept, auto-hand-in, reward selection)
local ADDON_NAME, Wild = ...

-- Argent Officer Pureheart (10840), Argent Officer Garush (10839), and Duke Nicholas Zverenhoff (11039).
local SCOURGESTONE_BATCHES = {
    { itemID = 12840, quantity = 20, quests = { [10840] = 5402, [10839] = 5408, [11039] = 5510 } },
    { itemID = 12841, quantity = 10, quests = { [10840] = 5403, [10839] = 5407, [11039] = 5509 } },
    { itemID = 12843, quantity = 1, quests = { [10840] = 5404, [10839] = 5406, [11039] = 5508 } },
}
local SCOURGESTONE_NPCS, SCOURGESTONE_QUESTS = {}, {}
for _, batch in ipairs(SCOURGESTONE_BATCHES) do
    for npcID, questID in pairs(batch.quests) do
        SCOURGESTONE_NPCS[npcID] = true
        SCOURGESTONE_QUESTS[questID] = batch
    end
end
local SCOURGESTONE_CONFIRM_TIMEOUT = 5
local pendingScourgestone

local function GetScourgestoneNpc(event)
    local guid = UnitGUID(event == "GOSSIP_SHOW" and "npc" or "questnpc")
    if (issecretvalue and issecretvalue(guid)) or not guid then return end
    local npcID = tonumber(guid:match("^Creature%-.-%-(%d+)%-[^-]+$"))
    if SCOURGESTONE_NPCS[npcID] then return guid, npcID end
end

local function GetScourgestoneBatch(questID)
    return Wild.isForever and SCOURGESTONE_QUESTS[questID]
end

local function CountCarried(batch)
    return C_Item.GetItemCount(batch.itemID, false, false, false, false)
end

local function HandleScourgestoneMenu(event, npcID)
    if not npcID then return false end
    local offers, selectQuest = {}, SelectAvailableQuest
    if event == "GOSSIP_SHOW" then
        selectQuest = C_GossipInfo.SelectAvailableQuest
        for _, quest in ipairs(C_GossipInfo.GetAvailableQuests()) do
            offers[quest.questID] = quest.questID
        end
    else
        for index = 1, GetNumAvailableQuests() do
            local _, _, _, _, questID = GetAvailableQuestInfo(index)
            if questID then offers[questID] = index end
        end
    end

    local hasTurnIns = false
    for _, batch in ipairs(SCOURGESTONE_BATCHES) do
        local offer = offers[batch.quests[npcID]]
        if offer then
            hasTurnIns = true
            if CountCarried(batch) >= batch.quantity then
                selectQuest(offer)
                return true
            end
        end
    end
    return hasTurnIns
end

local function IsScourgestoneTurnInConfirmed(turnIn)
    return turnIn.confirmed and CountCarried(turnIn.batch) <= turnIn.count - turnIn.batch.quantity
end

local function ContinueScourgestoneTurnIns()
    local turnIn = pendingScourgestone
    if not turnIn or not turnIn.menu or not IsScourgestoneTurnInConfirmed(turnIn) then return end
    local guid, npcID = GetScourgestoneNpc(turnIn.menu)
    pendingScourgestone = nil
    if guid == turnIn.guid then
        HandleScourgestoneMenu(turnIn.menu, npcID)
    end
end

local function TrackScourgestoneReward(questID, batch)
    local guid, npcID = GetScourgestoneNpc("QUEST_COMPLETE")
    if not guid or batch.quests[npcID] ~= questID then return false end
    if pendingScourgestone and pendingScourgestone.guid == guid
        and pendingScourgestone.questID == questID then return false end

    local count = CountCarried(batch)
    if count < batch.quantity then return false end
    local turnIn = { guid = guid, questID = questID, batch = batch, count = count }
    pendingScourgestone = turnIn
    C_Timer.After(SCOURGESTONE_CONFIRM_TIMEOUT, function()
        if pendingScourgestone ~= turnIn then return end
        pendingScourgestone = nil
        if not IsScourgestoneTurnInConfirmed(turnIn)
            and GetScourgestoneNpc(turnIn.menu or "QUEST_COMPLETE") == turnIn.guid then
            Wild.Warn("Scourgestone hand-in could not be confirmed. Talk to the officer to try again.")
        end
    end)
    return true
end

local function GetConfig()
    return Wild.db and Wild.db.quests
end

-- ============================================================
-- Toggle key: hold modifier to temporarily invert automation
-- ============================================================
local TOGGLE_KEY_FUNCS = { [1] = function() return false end, [2] = IsAltKeyDown, [3] = IsControlKeyDown, [4] = IsShiftKeyDown }

local function IsAllowed(cfg)
    local keyHeld = TOGGLE_KEY_FUNCS[cfg.toggleKey or 1]()
    -- XOR: if enabled and key held → disabled; if disabled and key held → enabled
    -- But in Wild, the feature being enabled is the prerequisite for the event handler to run,
    -- so toggleKey simply inverts "should we act right now"
    return not keyHeld
end

-- ============================================================
-- Quest scope & trivial filtering
-- ============================================================
-- Classify the current quest from QUEST_DETAIL context
local function ShouldAcceptCurrentQuest(cfg)
    local questID = GetQuestID()
    -- Trivial check
    if not cfg.acceptTrivial and questID and C_QuestLog.IsQuestTrivial(questID) then return false end
    -- Type checks
    if QuestIsDaily() then return cfg.acceptDaily end
    if QuestIsWeekly() then return cfg.acceptWeekly end
    -- No API for "repeatable" on detail frame; daily/weekly covers most cases.
    -- Anything else is a normal quest.
    return cfg.acceptNormal
end

-- Classify a gossip-offered quest
local function ShouldAcceptGossipQuest(cfg, questInfo)
    if not cfg.acceptTrivial and questInfo.isTrivial then return false end
    if questInfo.frequency == Enum.QuestFrequency.Daily then return cfg.acceptDaily end
    if questInfo.frequency == Enum.QuestFrequency.Weekly then return cfg.acceptWeekly end
    if questInfo.isRepeatable then return cfg.acceptRepeatable end
    return cfg.acceptNormal
end

-- ============================================================
-- Reward selection: pick the item worth the most vendor gold.
-- Falls back to the first choice if prices are unavailable.
-- ============================================================
local function SelectBestReward()
    local numChoices = GetNumQuestChoices()
    if numChoices == 0 then return end

    -- If only one reward, just pick it
    if numChoices == 1 then
        GetQuestReward(1)
        return
    end

    local bestIndex, bestValue = 1, 0
    for i = 1, numChoices do
        local link = GetQuestItemLink("choice", i)
        if link then
            local itemID = tonumber(link:match("item:(%d+)"))
            local sellPrice = Wild.GetEffectiveSellPrice(itemID, { hyperlink = link })
            if sellPrice and sellPrice > bestValue then
                bestValue = sellPrice
                bestIndex = i
            end
        end
    end
    GetQuestReward(bestIndex)
end

-- ============================================================
-- Event handler
-- ============================================================
local frame = CreateFrame("Frame")
frame:RegisterEvent("QUEST_DETAIL")
frame:RegisterEvent("QUEST_PROGRESS")
frame:RegisterEvent("QUEST_COMPLETE")
frame:RegisterEvent("QUEST_ACCEPT_CONFIRM")
frame:RegisterEvent("QUEST_GREETING")
frame:RegisterEvent("GOSSIP_SHOW")
if Wild.isForever then
    frame:RegisterEvent("QUEST_TURNED_IN")
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:RegisterEvent("GOSSIP_CLOSED")
    frame:RegisterEvent("QUEST_FINISHED")
    frame:RegisterEvent("PLAYER_LEAVING_WORLD")
end

frame:SetScript("OnEvent", function(self, event, ...)
    local cfg = GetConfig()
    if not cfg or not IsAllowed(cfg) then
        pendingScourgestone = nil
        return
    end
    if not cfg.autoHandIn then pendingScourgestone = nil end

    if event == "QUEST_TURNED_IN" then
        local questID = ...
        if pendingScourgestone and pendingScourgestone.questID == questID then
            pendingScourgestone.confirmed = true
            ContinueScourgestoneTurnIns()
        end
        return
    elseif event == "BAG_UPDATE_DELAYED" then
        ContinueScourgestoneTurnIns()
        return
    elseif event == "GOSSIP_CLOSED" or event == "QUEST_FINISHED" then
        -- A reward can close the quest panel before the server offers a new menu.
        local menu = event == "GOSSIP_CLOSED" and "GOSSIP_SHOW" or "QUEST_GREETING"
        if pendingScourgestone and pendingScourgestone.menu == menu then
            pendingScourgestone = nil
        end
        return
    elseif event == "PLAYER_LEAVING_WORLD" or event == "QUEST_DETAIL" or event == "QUEST_PROGRESS" then
        pendingScourgestone = nil
    end

    if Wild.isForever and cfg.autoHandIn and (event == "GOSSIP_SHOW" or event == "QUEST_GREETING") then
        local guid, npcID = GetScourgestoneNpc(event)
        if pendingScourgestone then
            if guid == pendingScourgestone.guid then
                -- Wait for both the quest result and the bag change before using the fresh menu.
                pendingScourgestone.menu = event
                ContinueScourgestoneTurnIns()
                return
            end
            pendingScourgestone = nil
        end
        if HandleScourgestoneMenu(event, npcID) then return end
    end

    if event == "QUEST_DETAIL" then
        -- Auto-accept quest (including dailies, weeklies, repeatables)
        if cfg.autoAccept then
            if QuestGetAutoAccept and QuestGetAutoAccept() then
                -- Auto-accept quest (many dailies/repeatables): acknowledge and close
                if AcknowledgeAutoAcceptQuest then
                    AcknowledgeAutoAcceptQuest()
                end
                if QuestIsFromAreaTrigger and QuestIsFromAreaTrigger() then
                    CloseQuest()
                end
                return
            end
            if ShouldAcceptCurrentQuest(cfg) then
                AcceptQuest()
            end
        end

    elseif event == "QUEST_ACCEPT_CONFIRM" then
        -- Confirm quest acceptance (escort/repeatable quests that need extra confirmation)
        if cfg.autoAccept then
            ConfirmAcceptQuest()
        end

    elseif event == "GOSSIP_SHOW" then
        -- Gossip-based NPC interaction (Darkmoon Faire, daily hubs, etc.)
        -- First try to hand in completed quests, then accept available ones
        if cfg.autoHandIn then
            local activeQuests = C_GossipInfo.GetActiveQuests()
            for _, quest in ipairs(activeQuests) do
                if quest.isComplete then
                    C_GossipInfo.SelectActiveQuest(quest.questID)
                    return
                end
            end
        end
        if cfg.autoAccept then
            local availableQuests = C_GossipInfo.GetAvailableQuests()
            for _, quest in ipairs(availableQuests) do
                if not GetScourgestoneBatch(quest.questID) and ShouldAcceptGossipQuest(cfg, quest) then
                    C_GossipInfo.SelectAvailableQuest(quest.questID)
                    return
                end
            end
        end

    elseif event == "QUEST_GREETING" then
        -- NPC offers multiple quests (common at daily hubs)
        if cfg.autoHandIn then
            local active = GetNumActiveQuests()
            for i = active, 1, -1 do
                local _, isComplete = GetActiveTitle(i)
                if isComplete then
                    SelectActiveQuest(i)
                    return
                end
            end
        end
        if cfg.autoAccept then
            local available = GetNumAvailableQuests()
            for i = 1, available do
                local isTrivial, isDaily, isRepeatable, _, questID = GetAvailableQuestInfo(i)
                if GetScourgestoneBatch(questID) or (not cfg.acceptTrivial and isTrivial) then
                    -- skip
                elseif isDaily and isDaily ~= 0 then
                    if cfg.acceptDaily then SelectAvailableQuest(i); return end
                elseif isRepeatable and isRepeatable ~= 0 then
                    if cfg.acceptRepeatable then SelectAvailableQuest(i); return end
                else
                    if cfg.acceptNormal then SelectAvailableQuest(i); return end
                end
            end
        end

    elseif event == "QUEST_PROGRESS" then
        -- Auto-hand-in: click Continue when objectives are complete
        if cfg.autoHandIn then
            if IsQuestCompletable() then
                CompleteQuest()
            end
        end

    elseif event == "QUEST_COMPLETE" then
        -- Auto-hand-in: complete the quest, selecting a reward if needed
        if cfg.autoHandIn then
            local numChoices = GetNumQuestChoices()
            if numChoices > 0 and not cfg.autoSelectReward then return end

            local questID = Wild.isForever and GetQuestID()
            local batch = GetScourgestoneBatch(questID)
            if batch then
                if not TrackScourgestoneReward(questID, batch) then return end
            else
                pendingScourgestone = nil
            end

            if numChoices == 0 then
                -- No choice rewards, just finish
                GetQuestReward()
            else
                SelectBestReward()
            end
        end
    end
end)
