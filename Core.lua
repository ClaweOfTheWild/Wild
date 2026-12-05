-- Wild: Core addon initialization
local ADDON_NAME, Wild = ...

Wild.isForever = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
Wild.isRetail = WOW_PROJECT_MAINLINE ~= nil and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE

function Wild.GetClientMode()
    if Wild.isForever then return "forever" end
    if Wild.isRetail then return "retail" end
    return "unsupported"
end

function Wild.GetPlayerName()
    if Wild.isForever then return GetUnitName("player") end
    return UnitName("player")
end

function Wild.GetCharKey()
    return Wild.GetPlayerName() .. "-" .. GetRealmName()
end

function Wild.GetLedgerScope()
    local client = Wild.GetClientMode()
    if client == "retail" then return client end
    if client == "forever" and C_GameRules and C_GameRules.IsHardcoreActive then
        local hardcore = C_GameRules.IsHardcoreActive()
        if not (issecretvalue and issecretvalue(hardcore)) and type(hardcore) == "boolean" then
            return hardcore and "hardcore" or "standard"
        end
    end
end

function Wild.GetPlayerBags()
    local bags = { BACKPACK_CONTAINER }
    for bag = 1, NUM_BAG_SLOTS do bags[#bags + 1] = bag end
    if Enum.BagIndex.ReagentBag and (not Wild.db or Wild.db.includeReagentBag ~= false) then
        bags[#bags + 1] = Enum.BagIndex.ReagentBag
    end
    return bags
end

function Wild.GetPlayerStorageBags()
    local bags = { unpack(Wild.GetPlayerBags()) }
    if Enum.BagIndex.ReagentBag and Wild.db and Wild.db.includeReagentBag == false then
        bags[#bags + 1] = Enum.BagIndex.ReagentBag
    end
    -- The keyring is read-only storage, never an automation selection.
    if Wild.isForever and Enum.BagIndex.Keyring ~= nil then
        bags[#bags + 1] = Enum.BagIndex.Keyring
    end
    return bags
end

local function GetBankBags(prefix)
    local bags = {}
    local index = 1
    while Enum.BagIndex[prefix .. index] ~= nil do
        bags[#bags + 1] = Enum.BagIndex[prefix .. index]
        index = index + 1
    end
    return bags
end

function Wild.GetCharacterBankBags()
    local bags = GetBankBags("CharacterBankTab_")
    if #bags == 0 then
        if Enum.BagIndex.Bank ~= nil then bags[#bags + 1] = Enum.BagIndex.Bank end
        for _, bag in ipairs(GetBankBags("BankBag_")) do bags[#bags + 1] = bag end
    end
    return bags
end

function Wild.GetAccountBankBags()
    return GetBankBags("AccountBankTab_")
end

Wild.INBOX_SORT_OPTIONS = {
    { "inbox", "Inbox order" },
    { "name", "Item name (A-Z)" },
    { "sender", "Sender (A-Z)" },
    { "size", "Stack size (largest first)" },
}

local function IsInboxSortOrder(value)
    for _, option in ipairs(Wild.INBOX_SORT_OPTIONS) do
        if option[1] == value then return true end
    end
    return false
end

-- Default saved variables
local defaults = {
    includeReagentBag = true,
    lfg = {
        quickApply = true,
        autoConfirmRole = false,
        autoAcceptRoleCheck = false,
        keystoneButtons = true,
        keystoneAnchor = "RIGHT",
    },
    screenCenterCircle = false,
    screenCenterCircleSize = 40,
    screenCenterCircleColor = { r = 1, g = 1, b = 1, a = 0.7 },
    screenCenterCircleThickness = 2,
    screenCenterCircleOffsetX = 0,
    screenCenterCircleOffsetY = 0,
    errorText = { shown = {}, custom = {}, recent = {} },
    castHistory = {
        enabled = false,
        iconSize = 48,
        showText = true,
        textSize = 12,
        historyLength = 8,
        fadeAfter = 5,
        trackSpacing = 8,
        direction = "RIGHT",
        position = { point = "CENTER", relativePoint = "CENTER", x = 0, y = -180 },
        locked = true,
    },
    bankCharacter = {
        enabled = false,
    },
    bankWarband = {
        enabled = false,
        depositWarbound = false,
        depositReagents = false,
    },
    bankGuild = {
        enabled = false,
    },
    vendorAutoRepair = false,
    vendorRepairUseGuild = false,
    lootQuickLoot = true,
    lootAutoLoot = true,
    lootAutoLootModifier = "SHIFT",
    lootConfirmRolls = false,
    lootRollScourgestone = true,
    lootConfirmScourgestoneNeed = false,
    containers = {
        autoOpenNew = false,
    },
    reputationCollapseMode = "off",
    reputationCollapsedHeaders = {},
    currencyCollapseMode = "off",
    currencyCollapsedHeaders = {},
    delveAutoSelectPower = true,
    tooltip = {
        enabled = true,
        lines = {
            itemID = "always",
            itemType = "settings",
            itemLevel = "never",
            sellPrice = "never",
            equipSlot = "never",
            quality = "never",
            stackSize = "never",
            expansionID = "never",
            bindType = "never",
            isReagent = "never",
            collectionStatus = "never",
            intentMatch = "never",
            crossCharCount = "never",
        },
    },
    auctionHouse = {
        enabled = false,
        filters = {},
        minLevel = 0,
        maxLevel = 0,
    },
    craftingOrders = {
        enabled = false,
        filters = {},
        minLevel = 0,
        maxLevel = 0,
    },
    dungeonBar = {
        enabled = false,
        autoShowInInstance = false,
        position = nil,
        pullPresets = { 3, 5, 8, 10 },
        showReadyCheck = true,
        showCancelPull = true,
        showCustomPull = false,
        customPullSeconds = 10,
        showDisband = false,
        showTooltips = false,
    },
    quests = {
        autoAccept = false,
        acceptNormal = true,       -- accept regular (one-time) quests
        acceptDaily = true,        -- accept daily quests
        acceptWeekly = true,       -- accept weekly quests
        acceptRepeatable = true,   -- accept repeatable quests
        acceptTrivial = false,     -- accept grey / low-level quests
        toggleKey = 4,             -- 1 = none, 2 = ALT, 3 = CTRL, 4 = SHIFT — hold to invert automation
        autoHandIn = false,
        autoSelectReward = true,   -- pick highest-value reward when handing in
    },
    gossip = {
        autoSelectSingle = false,  -- auto-select when only one gossip option
        autoSelectQuest = false,   -- auto-select gossip options typed as quest
        autoSelectDelve = false,   -- auto-select gossip options typed as delve
        autoSkip = false,          -- auto-select gossip options that offer a skip
        skipIfQuest = true,        -- also skip gossip if there are quest or delve dialogs
        darkmoonTeleport = false,  -- always accept the Darkmoon Faire teleport dialog
        toggleKey = 4,             -- 1 = none, 2 = ALT, 3 = CTRL, 4 = SHIFT — hold to bypass automation
    },
    dialogKey = {
        enabled = false,
        key = "SPACE",
        destroy = false,
    },
    autoReply = {
        enabled = false,
        message = "I'm currently in a Mythic+ dungeon and can't respond right now. I'll get back to you after the key!",
        replyWhispers = true,      -- reply to /whisper
        replyBNetWhispers = true,  -- reply to Battle.net whispers
        onlyInProgress = true,     -- only while the key timer is running (not during downtime inside)
    },
    darkmoonFaire = {
        showProfessionHelper = false, -- show a shopping list when entering a DMF staging area
    },
    soiree = {
        enabled = false,
    },
    durability = {
        showEquipped = false,
        showEquippedTotal = false,
        totalPosition = nil,
        showBags = false,
    },
    speed = {
        enabled = false,
        position = nil,
    },
    mail = {
        autoOpen = false,
        autoCollectGold = false,
        deleteAfterGold = false,
        autoSend = false,
        showInboxBrowser = false,
        inboxSort = "inbox",
        keepUnread = false,
    },
    volumeControl = {
        enabled = false,
        autoHideDelay = 5,
        buttonPos = nil,
    },
    itemSearch = {
        showButton = false,
        locked = false,
    },
    intents = {},
    intentBypassModifier = "SHIFT",
    actors = {
        characters = {},
        labels = {},
    },
    advanced = {
        debug = false,
        ruleDelay = 0.3,          -- seconds to wait before processing the next intent/rule
        passDelay = 0.3,          -- seconds to wait before retrying the same rule after bags settle
        bankStartDelay = 0.3,     -- seconds before bank intent processing begins after bank opens
        guildBankStartDelay = 0.3, -- seconds before guild bank intent processing begins
        sellInterval = 0.3,       -- seconds between selling individual items at a vendor
        sellStartDelay = 0.3,     -- seconds before sell processing begins after merchant opens
        mailStartDelay = 0.3,     -- seconds before mail send processing begins after mailbox opens
        mailBatchDelay = 0.3,     -- seconds between mail batches (groups of 12 attachments)
        destroyStartDelay = 0.3,  -- seconds before destroy processing begins after trigger
        preloadTimeout = 0.3,     -- safety timeout for item data preloading (seconds)
    },
    log = {
        entries = {},
        nextIndex = 1,
    },
}

local CLIENT_DATA_SCHEMA_VERSION = 1
local clientDataDefaults = {
    datastore = {
        characters = {},
        guilds = {},
        warband = {},
        sentMail = {},
        outgoingMail = {},
    },
    containerItems = {},
}

local function CopySettingValue(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, child in pairs(value) do
        copy[key] = CopySettingValue(child)
    end
    return copy
end

-- Deep merge: apply default values for missing keys, recursing into tables
local function ApplyDefaults(target, source)
    for k, v in pairs(source) do
        if type(v) == "table" and not v[1] then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            ApplyDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = CopySettingValue(v)
        end
    end
end

local function ArchiveUntaggedClientData(db)
    local items
    if type(db.containers) == "table" then items = db.containers.items end
    if db.datastore == nil and items == nil then return end

    -- Older files can already have been copied between clients.
    db.legacyClientData = db.legacyClientData or {}
    table.insert(db.legacyClientData, { datastore = db.datastore, containerItems = items })
    db.datastore = nil
    if items ~= nil then db.containers.items = nil end
end

local function InitializeClientData(db)
    local client = Wild.GetClientMode()
    if client == "unsupported" then return end
    db.clientData = db.clientData or {}
    db.clientData[client] = db.clientData[client] or {}
    local versions = db.clientData[client]
    versions[CLIENT_DATA_SCHEMA_VERSION] = versions[CLIENT_DATA_SCHEMA_VERSION] or {}
    ApplyDefaults(versions[CLIENT_DATA_SCHEMA_VERSION], clientDataDefaults)
end

local function GetClientDataVersions(db)
    local client = Wild.GetClientMode()
    if client == "unsupported" then return end
    return db and db.clientData and db.clientData[client]
end

function Wild.GetClientData()
    local versions = GetClientDataVersions(Wild.db)
    return versions and versions[CLIENT_DATA_SCHEMA_VERSION]
end

-- Initialize saved variables on login
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, addon)
    if addon ~= ADDON_NAME then return end

    if not WildDB then
        WildDB = {}
    end

    if not WildDB.intents then WildDB.intents = {} end

    -- Migrate legacy collection conditions to unified item.isKnown
    local LEGACY_KNOWN_ATTRS = {
        ["item.isKnownToy"] = true,
        ["item.isKnownMount"] = true,
        ["item.isKnownPet"] = true,
        ["item.isPetMaxed"] = true,
        ["item.isKnownAppearance"] = true,
        ["item.isRecipe"] = true,
    }
    for _, intent in ipairs(WildDB.intents) do
        -- Retire the recipe shortcut marker without changing its saved rule.
        intent.recipeSelling = nil
        -- Migrate flat conditions to groups
        if intent.conditions and not intent.groups then
            for _, cond in ipairs(intent.conditions) do
                if LEGACY_KNOWN_ATTRS[cond.attr] then
                    cond.attr = "item.isKnown"
                end
            end
            if #intent.conditions > 0 then
                intent.groups = { { mode = "include", conditions = intent.conditions } }
            else
                intent.groups = {}
            end
            intent.conditions = nil
        elseif intent.groups then
            for _, group in ipairs(intent.groups) do
                if group.conditions then
                    for _, cond in ipairs(group.conditions) do
                        if LEGACY_KNOWN_ATTRS[cond.attr] then
                            cond.attr = "item.isKnown"
                        end
                    end
                end
            end
        end
    end

    -- Migrate goldTarget / keep from intent root into groups
    for _, intent in ipairs(WildDB.intents) do
        local migrated = false
        -- Migrate goldTarget into a gold-kind include group
        if intent.goldTarget and intent.goldTarget > 0 then
            if not intent.groups then intent.groups = {} end
            table.insert(intent.groups, 1, { mode = "include", kind = "gold", gold = intent.goldTarget })
            migrated = true
        end
        intent.goldTarget = nil
        -- Migrate keep into existing item include groups as count
        local keep = intent.keep
        if keep and keep > 0 then
            for _, g in ipairs(intent.groups or {}) do
                if g.mode ~= "exclude" and g.kind ~= "gold" then
                    if g.count == nil then
                        g.count = keep
                    end
                end
            end
            migrated = true
        end
        intent.keep = nil
        -- Ensure all include item groups have kind = "items"
        for _, g in ipairs(intent.groups or {}) do
            if g.mode ~= "exclude" and not g.kind then
                g.kind = "items"
            end
        end

        -- Migrate hold condition-based item groups to simplified kind="item"
        if intent.action == "hold" then
            for _, g in ipairs(intent.groups or {}) do
                if g.kind == "items" and g.conditions and #g.conditions == 1 then
                    local c = g.conditions[1]
                    if c.attr == "item.id" and c.op == "=" and c.value then
                        g.kind = "item"
                        g.itemID = tonumber(c.value)
                        g.conditions = nil
                    end
                end
            end
        end
    end

    ArchiveUntaggedClientData(WildDB)
    ApplyDefaults(WildDB, defaults)
    InitializeClientData(WildDB)
    Wild.db = WildDB
    if not IsInboxSortOrder(Wild.db.mail.inboxSort) then
        Wild.db.mail.inboxSort = defaults.mail.inboxSort
        Wild.Print("|cffff6600Wild:|r Invalid saved attachment sort order. The grid uses Inbox order.")
    end
    if Wild.InitializeErrorText then Wild.InitializeErrorText() end

    self:UnregisterEvent("ADDON_LOADED")
end)

-- ============================================================
-- Character data collection (runs after PLAYER_LOGIN)
-- ============================================================

local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_LOGIN")
loginFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        if not Wild.db then return end

        -- Ensure actors structure exists
        if not Wild.db.actors then Wild.db.actors = { characters = {}, labels = {} } end
        if not Wild.db.actors.characters then Wild.db.actors.characters = {} end
        if not Wild.db.actors.labels then Wild.db.actors.labels = {} end

        -- Ensure "Everyone" label exists
        local hasEveryone = false
        for _, lbl in ipairs(Wild.db.actors.labels) do
            if lbl.name == "Everyone" then hasEveryone = true; break end
        end
        if not hasEveryone then
            table.insert(Wild.db.actors.labels, 1, { name = "Everyone" })
        end

        -- Small delay to let all data load
        C_Timer.After(2, function()
            Wild.CollectCurrentCharacter()
        end)

        -- Listen for events that affect character labels
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE")
        self:RegisterEvent("SKILL_LINES_CHANGED")
        self:UnregisterEvent("PLAYER_LOGIN")
        return
    end

    -- Debounce updates from rapid-fire events
    if self._pendingUpdate then return end
    self._pendingUpdate = true
    C_Timer.After(1, function()
        self._pendingUpdate = nil
        Wild.CollectCurrentCharacter()
    end)
end)

function Wild.CollectCurrentCharacter()
    if not Wild.db or not Wild.db.actors then return end

    local name = Wild.GetPlayerName()
    local realm = GetRealmName()
    local fullName = Wild.GetCharKey()
    local _, classFile = UnitClass("player")
    local _, race = UnitRace("player")
    local faction = UnitFactionGroup("player")
    local level = UnitLevel("player")
    local avgIlvl = GetAverageItemLevel()

    -- Gather professions
    local profs = {}
    local prof1, prof2 = GetProfessions()
    local professionsReady = prof1 ~= nil or prof2 == nil
    for _, idx in ipairs({ prof1, prof2 }) do
        if idx then
            local profName, _, _, _, _, _, skillLine = GetProfessionInfo(idx)
            if skillLine then
                profs[skillLine] = profName or true
            else
                professionsReady = false
            end
        end
    end

    local chars = Wild.db.actors.characters
    local existing = chars[fullName] or {}

    chars[fullName] = {
        name = name,
        realm = realm,
        class = classFile,
        race = race,
        faction = faction,
        level = level,
        ilvl = math.floor(avgIlvl or 0),
        professions = profs,
        labels = existing.labels or {},
        lastSeen = time(),
    }

    -- Ensure "Everyone" label is always assigned
    local charLabels = chars[fullName].labels
    local hasEveryone = false
    for _, lbl in ipairs(charLabels) do
        if lbl == "Everyone" then hasEveryone = true; break end
    end
    if not hasEveryone then
        table.insert(charLabels, 1, "Everyone")
    end
    if Wild.RecordCharacterProfile then
        Wild.RecordCharacterProfile(chars[fullName], avgIlvl ~= nil, professionsReady)
    end
end

-- NOTE: Inventory snapshot system has moved to CharacterData.lua
-- See Wild.SnapshotBags(), Wild.SnapshotBank(), Wild.SnapshotWarbandBank(),
-- Wild.SnapshotGuildBank(), Wild.GetItemTotal(), Wild.FindItems()

function Wild.GetActorLabels(charKey)
    if not Wild.db or not Wild.db.actors then return {} end
    local char = Wild.db.actors.characters[charKey]
    if not char then return {} end

    -- Combine auto-discovered labels with custom labels
    local labels = {}

    -- Class
    local classLabel = Wild.CLASS_LABELS and Wild.CLASS_LABELS[char.class] or char.class
    if classLabel then labels[#labels + 1] = classLabel end

    -- Race
    if char.race then labels[#labels + 1] = char.race end

    -- Faction
    if char.faction then labels[#labels + 1] = char.faction end

    -- Professions
    if char.professions then
        for skillLine, profName in pairs(char.professions) do
            if type(profName) == "string" then
                labels[#labels + 1] = profName
            elseif Wild.PROFESSION_SKILL_LINES and Wild.PROFESSION_SKILL_LINES[skillLine] then
                labels[#labels + 1] = Wild.PROFESSION_SKILL_LINES[skillLine]
            end
        end
    end

    -- Custom labels
    if char.labels then
        for _, lbl in ipairs(char.labels) do
            labels[#labels + 1] = lbl
        end
    end

    return labels
end

function Wild.GetAllActorOptions()
    -- Returns a flat list of all possible actor values grouped by type
    local options = {}
    local seen = {}

    -- "Everyone" is always available as a built-in label
    seen["Everyone"] = true
    options[#options + 1] = { value = "Everyone", category = "Labels" }

    -- Custom labels
    local labels = Wild.db and Wild.db.actors and Wild.db.actors.labels or {}
    for _, lbl in ipairs(labels) do
        if not seen[lbl.name] then
            seen[lbl.name] = true
            options[#options + 1] = { value = lbl.name, category = "Labels" }
        end
    end

    -- Auto labels: classes
    if Wild.CLASS_FILES then
        for _, classFile in ipairs(Wild.CLASS_FILES) do
            local name = Wild.CLASS_LABELS and Wild.CLASS_LABELS[classFile] or classFile
            if name and not seen[name] then
                seen[name] = true
                options[#options + 1] = { value = name, category = "Classes" }
            end
        end
    end

    -- Auto labels: factions
    for _, faction in ipairs({ "Alliance", "Horde", "Neutral" }) do
        if not seen[faction] then
            seen[faction] = true
            options[#options + 1] = { value = faction, category = "Factions" }
        end
    end

    -- Auto labels: professions
    if Wild.PROFESSION_SKILL_LINES then
        local sorted = {}
        for _, name in pairs(Wild.PROFESSION_SKILL_LINES) do
            sorted[#sorted + 1] = name
        end
        table.sort(sorted)
        for _, name in ipairs(sorted) do
            if not seen[name] then
                seen[name] = true
                options[#options + 1] = { value = name, category = "Professions" }
            end
        end
    end

    -- Characters
    local chars = Wild.db and Wild.db.actors and Wild.db.actors.characters or {}
    local charKeys = {}
    for key in pairs(chars) do charKeys[#charKeys + 1] = key end
    table.sort(charKeys)
    for _, key in ipairs(charKeys) do
        if not seen[key] then
            seen[key] = true
            local data = chars[key]
            local classLabel = Wild.CLASS_LABELS and Wild.CLASS_LABELS[data.class] or data.class or ""
            options[#options + 1] = { value = key, display = key .. "  |cff888888(" .. classLabel .. ")|r", category = "Characters" }
        end
    end

    return options
end

-- Expose addon table
Wild.name = ADDON_NAME
Wild.defaults = defaults

-- ============================================================
-- Public API — Chat output with item icons
-- ============================================================

local ITEM_ICON_FALLBACK = "Interface\\Icons\\INV_Misc_QuestionMark"

function Wild.EscapeChatText(text)
    return (text:gsub("|", "||"))
end

function Wild.Print(message)
    local formatted = message:gsub("(|Hitem:(%d+)[^|]*|h.-|h)", function(link, itemID)
        local icon = C_Item.GetItemIconByID(tonumber(itemID)) or ITEM_ICON_FALLBACK
        return "|T" .. icon .. ":0:0|t " .. link
    end)
    print(formatted)
end

-- ============================================================
-- Item-action evidence and result aggregation
-- ============================================================

function Wild.CaptureBagItemCounts(bags, byItemID)
    local counts = {}
    for _, bag in ipairs(bags) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local key = not byItemID and info.hyperlink or info.itemID
                counts[key] = (counts[key] or 0) + (info.stackCount or 1)
            end
        end
    end
    return counts
end

function Wild.CapturePlayerItemCounts(byItemID)
    return Wild.CaptureBagItemCounts(Wild.GetPlayerStorageBags(), byItemID)
end

-- Optional snapshots let overlapping batches share one physical scan.
function Wild.CreateItemActionBatch(readSource, readTarget, sourceBefore)
    return {
        readSource = readSource, sourceBefore = sourceBefore or readSource(),
        readTarget = readTarget, targetBefore = readTarget and readTarget(),
        entries = {}, confirmed = {},
    }
end

function Wild.RecordItemAction(batch, info, count, unitCopper)
    batch.entries[#batch.entries + 1] = {
        key = info.hyperlink or info.link or info.itemID,
        link = info.hyperlink or info.link, itemID = info.itemID,
        count = count, unitCopper = unitCopper or 0, confirmed = 0,
    }
end

function Wild.ConfirmItemActionBatch(batch, sourceAfter)
    sourceAfter = sourceAfter or batch.readSource()
    local targetAfter = batch.readTarget and batch.readTarget()
    local available = {}
    local results = {}
    local complete = true
    for _, entry in ipairs(batch.entries) do
        local key = entry.key
        if available[key] == nil then
            local removed = (batch.sourceBefore[key] or 0) - (sourceAfter[key] or 0)
            if targetAfter then
                local received = (targetAfter[key] or 0) - (batch.targetBefore[key] or 0)
                removed = math.min(removed, received)
            end
            -- Repeated events must not report the same observed movement twice.
            available[key] = math.max(0, removed - (batch.confirmed[key] or 0))
        end
        local count = math.min(entry.count - entry.confirmed, available[key])
        if count > 0 then
            entry.confirmed = entry.confirmed + count
            batch.confirmed[key] = (batch.confirmed[key] or 0) + count
            available[key] = available[key] - count
            results[#results + 1] = {
                key = key, link = entry.link, itemID = entry.itemID,
                count = count, copper = entry.unitCopper * count,
            }
        end
        if entry.confirmed < entry.count then complete = false end
    end
    return results, complete
end

function Wild.GetUnconfirmedItemActionEntries(batch)
    local entries = {}
    for _, entry in ipairs(batch.entries) do
        local count = entry.count - (entry.confirmed or 0)
        if count > 0 then
            Wild.MergeItemActionEntries(entries, {
                { key = entry.key or entry.link or entry.itemID, link = entry.link, itemID = entry.itemID, count = count },
            })
        end
    end
    return entries
end

function Wild.MergeItemActionEntries(results, entries)
    for _, entry in ipairs(entries) do
        local existing
        for _, result in ipairs(results) do
            if result.key == entry.key and result.source == entry.source and result.target == entry.target then
                existing = result
                break
            end
        end
        if existing then
            existing.count = existing.count + entry.count
            existing.copper = existing.copper + (entry.copper or 0)
        else
            results[#results + 1] = {
                key = entry.key, link = entry.link, itemID = entry.itemID,
                count = entry.count, copper = entry.copper or 0,
                source = entry.source, target = entry.target,
            }
        end
    end
end

-- ============================================================
-- Dotted-key navigation helpers
-- ============================================================

local function GetNestedValue(tbl, path)
    for segment in path:gmatch("[^%.]+") do
        if type(tbl) ~= "table" then return nil end
        local key = segment:match("^%d+$") and tonumber(segment) or segment
        tbl = tbl[key]
    end
    return tbl
end

local function SetNestedValue(tbl, path, value)
    local segments = {}
    for segment in path:gmatch("[^%.]+") do
        segments[#segments + 1] = segment:match("^%d+$") and tonumber(segment) or segment
    end
    for i = 1, #segments - 1 do
        local seg = segments[i]
        if type(tbl[seg]) ~= "table" then
            tbl[seg] = {}
        end
        tbl = tbl[seg]
    end
    tbl[segments[#segments]] = value
end

-- ============================================================
-- Feature registry
-- ============================================================

local FEATURES = {
    lfg              = { key = "lfg.quickApply" },
    autoconfirmrole  = { key = "lfg.autoConfirmRole" },
    autorolecheck    = { key = "lfg.autoAcceptRoleCheck" },
    autoacceptqueue  = { key = "lfg.autoAcceptRoleCheck" },

    circle           = { key = "screenCenterCircle",    onToggle = function() Wild.UpdateScreenCenterCircle() end },
    casthistory      = { key = "castHistory.enabled",   onToggle = function() Wild.UpdateCastHistory() end },
    repair           = { key = "vendorAutoRepair" },
    loot             = { key = "lootQuickLoot",         onToggle = function(v) Wild.SetQuickLoot(v) end },
    autoloot         = { key = "lootAutoLoot",          onToggle = function(v) Wild.SetAutoLoot(v) end },
    lootconfirm      = { key = "lootConfirmRolls" },
    scourgeroll      = { key = "lootRollScourgestone" },
    scourgeconfirm   = { key = "lootConfirmScourgestoneNeed" },
    bank             = { key = "bankWarband.enabled" },
    bankcharacter    = { key = "bankCharacter.enabled" },
    bankguild        = { key = "bankGuild.enabled" },
    reputation       = { key = "reputationAutoCollapse" },
    delve            = { key = "delveAutoSelectPower" },
    tooltip          = { key = "tooltip.enabled" },
    auctionhouse     = { key = "auctionHouse.enabled" },
    craftingorders   = { key = "craftingOrders.enabled" },
    mail             = { key = "mail.autoOpen" },
    mailgold         = { key = "mail.autoCollectGold" },
    maildeletegold   = { key = "mail.deleteAfterGold" },
    mailautosend     = { key = "mail.autoSend" },
    inbox            = { key = "mail.showInboxBrowser", onToggle = function() Wild.UpdateInboxBrowser() end },
    inboxkeepunread  = { key = "mail.keepUnread" },
    dungeonbar       = { key = "dungeonBar.enabled" },
    autoreply        = { key = "autoReply.enabled" },
    autoaccept       = { key = "quests.autoAccept" },
    autohandin       = { key = "quests.autoHandIn" },
    volume           = { key = "volumeControl.enabled", onToggle = function() Wild.UpdateVolumeControl() end },
    durability       = { key = "durability.showEquipped", onToggle = function() Wild.UpdateDurabilityOverlays() end },
    durabilityequipped = { key = "durability.showEquipped", onToggle = function() Wild.UpdateDurabilityOverlays() end },
    durabilitytotal  = { key = "durability.showEquippedTotal", onToggle = function() Wild.UpdateDurabilityOverlays() end },
    durabilitybags   = { key = "durability.showBags", onToggle = function() Wild.UpdateDurabilityOverlays() end },
    speed            = { key = "speed.enabled", onToggle = function() Wild.UpdateSpeedIndicator() end },
    dialog           = { key = "dialogKey.enabled", onToggle = function() Wild.UpdateDialogKey() end },
    soiree           = { key = "soiree.enabled", onToggle = function() Wild.UpdateSoireeAdvisor() end },
}

Wild.FEATURES = FEATURES

local RETAIL_ONLY_SETTINGS = {
    lfg = "Retail group-finder automation and keystones",
    autoReply = "Mythic+ auto-reply",
    delveAutoSelectPower = "Delve power automation",
    ["gossip.autoSelectDelve"] = "Delve gossip automation",
    soiree = "Saltheril's Soiree advisor",
}

function Wild.IsSettingAvailable(key)
    if type(key) ~= "string" then return false, "A setting key must be a string." end
    if not Wild.isForever and (key == "lootRollScourgestone" or key == "lootConfirmScourgestoneNeed") then
        return false, "Corruptor's Scourgestone roll settings are only available in WoW Forever."
    end
    if Wild.isForever then
        for prefix, label in pairs(RETAIL_ONLY_SETTINGS) do
            if key == prefix or key:sub(1, #prefix + 1) == prefix .. "." then
                return false, label .. " is not available in WoW Forever."
            end
        end
    end
    return true
end

function Wild.IsFeatureAvailable(feature)
    local info = type(feature) == "string" and FEATURES[feature:lower()]
    if not info then return false, "Unknown feature: " .. tostring(feature) end
    return Wild.IsSettingAvailable(info.key)
end

-- ============================================================
-- Public API — Effective sell price
-- Returns per-item copper using the native tooltip sell-price line.
-- ============================================================

local function GetTooltipSellPrice(data)
    if not data then return nil end
    if TooltipUtil and TooltipUtil.SurfaceArgs then TooltipUtil.SurfaceArgs(data) end
    for _, line in ipairs(data.lines or {}) do
        if line.type == Enum.TooltipDataLineType.SellPrice and line.price ~= nil then
            return line.price
        end
    end
end

function Wild.GetEffectiveSellPrice(itemID, containerInfo)
    if containerInfo and containerInfo.bag and containerInfo.slot
       and C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local price = GetTooltipSellPrice(C_TooltipInfo.GetBagItem(containerInfo.bag, containerInfo.slot))
        if price ~= nil then
            -- Bag tooltips price the whole stack; callers expect a unit price.
            local count = containerInfo.stackCount
            if not count then
                local info = C_Container.GetContainerItemInfo(containerInfo.bag, containerInfo.slot)
                count = info and info.stackCount
            end
            if count and count > 0 then return price / count end
        end
    end

    local link = containerInfo and containerInfo.hyperlink
    if link and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local price = GetTooltipSellPrice(C_TooltipInfo.GetHyperlink(link))
        if price ~= nil then return price end
    end

    local _, _, _, _, _, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(link or itemID)
    return sellPrice or 0
end

-- ============================================================
-- Public API — Feature toggles
-- ============================================================

function Wild.IsFeatureEnabled(feature)
    if not Wild.db then return false end
    if not Wild.IsFeatureAvailable(feature) then return false end
    local info = FEATURES[feature:lower()]
    if not info then return false end
    return GetNestedValue(Wild.db, info.key) and true or false
end

function Wild.SetFeatureEnabled(feature, enabled, source)
    if not Wild.db then return end
    local info = FEATURES[feature:lower()]
    if not info then
        print("|cffff6600Wild:|r Unknown feature: " .. tostring(feature))
        return false
    end
    local available, reason = Wild.IsFeatureAvailable(feature)
    if enabled and not available then
        Wild.Print("|cffff6600Wild:|r " .. reason)
        return false
    end
    SetNestedValue(Wild.db, info.key, enabled)
    if info.onToggle then info.onToggle(enabled) end
    Wild.NotifySettingsChanged(info.key, source)
    return true
end

-- ============================================================
-- Public API — Generic settings
-- ============================================================

local INTENT_BYPASS_KEYS = {
    NONE = function() return false end,
    SHIFT = function() return IsShiftKeyDown() end,
    CTRL = function() return IsControlKeyDown() end,
    ALT = function() return IsAltKeyDown() end,
}

function Wild.NormalizeContainerItemID(itemID)
    local MAX_ITEM_ID = 2147483647
    if type(itemID) == "string" and itemID:match("^%d+$") then itemID = tonumber(itemID) end
    if type(itemID) == "number" and itemID >= 1 and itemID <= MAX_ITEM_ID and itemID % 1 == 0 then
        return itemID
    end
    return nil, "Container item ID must be a whole number from 1 to " .. MAX_ITEM_ID .. "."
end

function Wild.GetSetting(key)
    if not Wild.db then return nil end
    local itemKey = key:match("^containers%.items%.(.*)$")
    if key == "containers" or key == "containers.items" or itemKey then
        local data = Wild.GetClientData()
        local items = data and data.containerItems
        if key == "containers" then
            local settings = CopySettingValue(Wild.db.containers)
            settings.items = items
            return settings
        end
        if itemKey then return GetNestedValue(items, itemKey) end
        return items
    end
    return GetNestedValue(Wild.db, key)
end

function Wild.GetDefaultSetting(key)
    if key == "containers.items" then return {} end
    local value = CopySettingValue(GetNestedValue(defaults, key))
    if key == "containers" then value.items = {} end
    return value
end

local function SetContainerSettings(key, value)
    if type(value) ~= "table" then
        Wild.Print("|cffff6600Wild:|r Container settings must be a table.")
        return false
    end
    local choices = key == "containers.items" and value or value.items
    if choices ~= nil then
        local data = Wild.GetClientData()
        if not data then
            Wild.Print("|cffff6600Wild:|r Container choices are not available on this client.")
            return false
        end
        if type(choices) ~= "table" then
            Wild.Print("|cffff6600Wild:|r Container choices must be a table of item IDs and booleans.")
            return false
        end
        local items = {}
        for key, enabled in pairs(choices) do
            local itemID, reason = Wild.NormalizeContainerItemID(key)
            if not itemID or type(enabled) ~= "boolean" then
                Wild.Print("|cffff6600Wild:|r " .. (reason or "Container auto-open must be true or false."))
                return false
            end
            items[itemID] = enabled
        end
        data.containerItems = items
    end
    if key == "containers" then
        local settings = CopySettingValue(value)
        settings.items = nil
        ApplyDefaults(settings, defaults.containers)
        Wild.db.containers = settings
    end
    return true
end

function Wild.NotifySettingsChanged(key, source)
    if Wild.RefreshSettingsWindow then Wild.RefreshSettingsWindow(key, source) end
    if Wild.UpdateItemSearchLauncher and (not key or key == "itemSearch" or key:match("^itemSearch%.")) then
        Wild.UpdateItemSearchLauncher()
    end
    if Wild.OnMailPlanSettingsChanged then Wild.OnMailPlanSettingsChanged(key) end
end

function Wild.UpdateSettingsVisibility(visible)
    Wild.settingsVisible = visible == true
    if Wild.UpdateDialogKey then Wild.UpdateDialogKey() end
end

function Wild.SetSetting(key, value, source)
    if not Wild.db then return end
    local available, reason = Wild.IsSettingAvailable(key)
    if not available and value ~= false then
        Wild.Print("|cffff6600Wild:|r " .. reason)
        return false
    end
    if key == "dialogKey.key" and Wild.SetDialogKey then
        return Wild.SetDialogKey(value, source)
    end
    local containerID = key:match("^containers%.items%.(.*)$")
    if containerID then
        if Wild.SetContainerAutoOpen then return Wild.SetContainerAutoOpen(containerID, value, source) end
        Wild.Print("|cffff6600Wild:|r Container settings have not loaded yet.")
        return false
    end
    if key == "volumeControl.autoHideDelay" and
       (type(value) ~= "number" or value ~= value or value < 0 or value == math.huge) then
        Wild.Print("|cffff6600Wild:|r Volume timeout must be a finite number of seconds, 0 or greater. Use 0 to keep the panel open.")
        return false
    end
    if (key == "itemSearch.showButton" or key == "itemSearch.locked") and type(value) ~= "boolean" then
        Wild.Print("|cffff6600Wild:|r Item Search button settings require true or false.")
        return false
    end
    if key == "intentBypassModifier" and not INTENT_BYPASS_KEYS[value] then
        Wild.Print("|cffff6600Wild:|r Use Shift, Ctrl, Alt, or None for the intent rule bypass key.")
        return false
    end
    if key == "mail" and type(value) == "table" and value.inboxSort == nil then
        value = CopySettingValue(value)
        value.inboxSort = defaults.mail.inboxSort
    end
    if (key == "mail.inboxSort" and not IsInboxSortOrder(value)) or
        (key == "mail" and type(value) == "table" and not IsInboxSortOrder(value.inboxSort)) then
        Wild.Print("|cffff6600Wild:|r Choose an attachment sort order: inbox, name, sender, or size.")
        return false
    end
    if key == "containers" or key == "containers.items" then
        if not SetContainerSettings(key, value) then return false end
    else
        SetNestedValue(Wild.db, key, value)
    end
    if key:match("^dialogKey%.") and Wild.UpdateDialogKey then Wild.UpdateDialogKey() end
    if (key == "soiree" or key:match("^soiree%.")) and Wild.UpdateSoireeAdvisor then Wild.UpdateSoireeAdvisor() end
    if (key == "mail" or key == "mail.showInboxBrowser") and Wild.UpdateInboxBrowser then Wild.UpdateInboxBrowser() end
    if (key == "mail" or key == "mail.inboxSort") and Wild.UpdateInboxBrowserSort then Wild.UpdateInboxBrowserSort() end
    if (key == "volumeControl" or key:match("^volumeControl%.")) and Wild.UpdateVolumeControl then
        Wild.UpdateVolumeControl()
    end
    Wild.NotifySettingsChanged(key, source)
    if (key == "containers" or key == "containers.items" or key == "includeReagentBag") and Wild.ScanContainers then
        Wild.ScanContainers()
    end
    return true
end

local intentVisits = {}

-- A visit shares one key decision across duplicate open events and intent processors.
function Wild.OpenIntentVisit(interaction)
    local visit = intentVisits[interaction]
    if not visit then
        local isKeyDown = INTENT_BYPASS_KEYS[Wild.GetSetting("intentBypassModifier")]
        visit = { bypassed = isKeyDown and isKeyDown() and true or false }
        intentVisits[interaction] = visit
    end
    return visit
end

function Wild.CloseIntentVisit(interaction)
    local visit = intentVisits[interaction]
    if not visit then return false end
    intentVisits[interaction] = nil
    visit.closed = true
    return visit.bypassed
end

function Wild.ResetSettings()
    if not Wild.db then return end
    local clientData, legacyClientData = Wild.db.clientData, Wild.db.legacyClientData
    local versions = GetClientDataVersions(Wild.db)
    if versions then versions[CLIENT_DATA_SCHEMA_VERSION] = nil end
    wipe(Wild.db)
    Wild.db.clientData, Wild.db.legacyClientData = clientData, legacyClientData
    ApplyDefaults(Wild.db, defaults)
    InitializeClientData(Wild.db)
    if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
    if Wild.UpdateCastHistory then Wild.UpdateCastHistory() end
    if Wild.UpdateSpeedIndicator then Wild.UpdateSpeedIndicator() end
    if Wild.UpdateVolumeControl then Wild.UpdateVolumeControl() end
    if Wild.UpdateDialogKey then Wild.UpdateDialogKey() end
    if Wild.UpdateSoireeAdvisor then Wild.UpdateSoireeAdvisor() end
    if Wild.UpdateInboxBrowser then Wild.UpdateInboxBrowser() end
    if Wild.SetQuickLoot then Wild.SetQuickLoot(Wild.db.lootQuickLoot) end
    Wild.NotifySettingsChanged()
    print("|cff00ccffWild:|r All settings reset to defaults.")
end
