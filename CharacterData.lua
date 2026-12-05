-- Wild: Cross-character inventory datastore
local ADDON_NAME, Wild = ...

-- ============================================================
-- Location constants
-- ============================================================

local LOCATION_BAGS    = "bags"
local LOCATION_REAGENT_BAG = "reagentBag"
local LOCATION_KEYRING = "keyring"
local LOCATION_EQUIPPED = "equipped"
local LOCATION_BANK    = "bank"
local LOCATION_REAGENT_BANK = "reagentBank"
local LOCATION_WARBAND = "warband"
local LOCATION_GUILD   = "guild"
local LOCATION_MAIL = "mail"

-- Expose for external use
Wild.LOCATION_BAGS    = LOCATION_BAGS
Wild.LOCATION_BANK    = LOCATION_BANK
Wild.LOCATION_WARBAND = LOCATION_WARBAND
Wild.LOCATION_GUILD   = LOCATION_GUILD
Wild.LOCATION_MAIL    = LOCATION_MAIL

local LOCATION_LABELS = {
    [LOCATION_BAGS] = "Bags",
    [LOCATION_REAGENT_BAG] = "Reagent Bag",
    [LOCATION_KEYRING] = "Keyring",
    [LOCATION_EQUIPPED] = "Equipped",
    [LOCATION_BANK] = "Bank",
    [LOCATION_REAGENT_BANK] = "Reagent Bank",
    [LOCATION_WARBAND] = "Bank",
    [LOCATION_GUILD] = "Bank",
    [LOCATION_MAIL] = "Mail",
}

--- Return a display label for an inventory location, such as "Mail".
function Wild.GetInventoryLocationLabel(location)
    return LOCATION_LABELS[location]
end

-- ============================================================
-- Internal helpers
-- ============================================================

local GetCharKey = Wild.GetCharKey
local REAGENT_BAG = Enum.BagIndex.ReagentBag
local KEYRING = Enum.BagIndex.Keyring
local REAGENT_BANK_BAG = Enum.BagIndex.Reagentbank
local ACCOUNT_BANK_TABS = Wild.GetAccountBankBags()
local GUILD_BANK_SLOTS_PER_TAB = 98
local SECONDS_PER_DAY = 86400
local SENT_MAIL_RETENTION = 30 * SECONDS_PER_DAY
local Lower = strlower or string.lower
local isBankOpen, isGuildBankOpen, isMailboxOpen
local currentReads = {}

local function GetGuildKey()
    local guildName = GetGuildInfo("player")
    if not guildName or guildName == "" then return nil end
    return guildName .. "-" .. GetRealmName()
end

local function GetDatastore()
    local data = Wild.GetClientData()
    return data and data.datastore
end

local function EnsureCharacterStore(ds, charKey)
    if not ds.characters[charKey] then
        ds.characters[charKey] = {
            bags = {},
            bank = {},
            bagsUpdated = 0,
            bankUpdated = 0,
        }
    end
    return ds.characters[charKey]
end

local function SetCurrentRead(location, record)
    if currentReads[location] == record then return end
    currentReads[location] = record
    if Wild.RefreshCharacterLedger then Wild.RefreshCharacterLedger(location) end
end

local function SaveStorage(ds, location, items, observedAt, isComplete)
    local store = EnsureCharacterStore(ds, GetCharKey())
    store[location], store[location .. "Updated"] = items, observedAt
    store[location .. "Complete"] = isComplete
    store[location .. "Scope"] = Wild.GetLedgerScope()
    SetCurrentRead(location, items)
end

local function CopyRecord(record)
    local copy = {}
    for key, value in pairs(record) do
        copy[key] = type(value) == "table" and CopyRecord(value) or value
    end
    return copy
end

-- Called only by the live character collector, never by the Actors editor.
function Wild.RecordCharacterProfile(character, hasItemLevel, professionsReady)
    local ds, scope = GetDatastore(), Wild.GetLedgerScope()
    if not ds or not scope or not character.level or character.level < 1 then
        SetCurrentRead("profile", nil)
        return
    end
    local profile = {
        scope = scope, observedAt = character.lastSeen,
        name = character.name, realm = character.realm, class = character.class, race = character.race,
        faction = character.faction, level = character.level, ilvl = hasItemLevel and character.ilvl or nil,
        professions = professionsReady and CopyRecord(character.professions) or nil,
    }
    local store = EnsureCharacterStore(ds, GetCharKey())
    local previous = store.profile
    if previous and previous.scope == scope then
        for _, field in ipairs({ "class", "race", "faction", "ilvl", "professions" }) do
            if previous[field] ~= nil and profile[field] == nil then
                SetCurrentRead("profile", nil)
                return
            end
        end
    end
    store.profile = profile
    SetCurrentRead("profile", profile)
end

local function GetRecordedItemName(item)
    if item.name and item.name ~= "" and item.name ~= "?" then return item.name end
    return item.link and item.link:match("|h%[(.-)%]|h")
end

function Wild.GetRecordedItemName(item)
    return GetRecordedItemName(item) or C_Item.GetItemNameByID(item.itemID)
end

local function PopulateItemDetails(item)
    local name, _, quality, itemLevel, _, itemType, itemSubType,
          _, equipLoc, _, sellPrice, classID, subclassID, bindType, expansionID =
        C_Item.GetItemInfo(item.link or item.itemID)
    item.name = name or GetRecordedItemName(item) or "?"
    item.quality = item.quality or quality
    item.ilvl = (item.link and C_Item.GetDetailedItemLevelInfo(item.link)) or itemLevel
    item.itemType = itemType
    item.itemSubType = itemSubType
    item.equipLoc = equipLoc
    item.classID = classID
    item.subclassID = subclassID
    item.bindType = bindType
    item.expansionID = expansionID
    item.sellPrice = Wild.GetEffectiveSellPrice(item.itemID, {
        itemID = item.itemID, hyperlink = item.link, stackCount = item.count, bag = item.bag, slot = item.slot,
    }) or sellPrice
    return item
end

local function AppendContainerItems(items, bagID)
    local numSlots = C_Container.GetContainerNumSlots(bagID) or 0
    for slot = 1, numSlots do
        local info = C_Container.GetContainerItemInfo(bagID, slot)
        if info and info.itemID then
            items[#items + 1] = PopulateItemDetails({
                itemID = info.itemID, link = info.hyperlink, name = info.itemName,
                quality = info.quality, count = info.stackCount or 1, isBound = info.isBound or false,
                icon = info.iconFileID, bag = bagID, slot = slot,
            })
        end
    end
    return numSlots
end

local function ReadBankContainers(bags, extraBag, requireLoaded)
    local items, slots = {}, 0
    for _, bag in ipairs(bags) do
        local read = AppendContainerItems(items, bag)
        if requireLoaded and read == 0 then return end
        slots = slots + read
    end
    if extraBag then slots = slots + AppendContainerItems(items, extraBag) end
    -- An empty bank still has slots; zero slots can mean its data is not ready.
    if slots > 0 then return items end
end

--- Replace the active character's carried-item snapshot, including read-only bags.
function Wild.SnapshotBags()
    local ds = GetDatastore()
    if not ds then return end
    local items = {}
    for _, bag in ipairs(Wild.GetPlayerStorageBags()) do
        local slots = AppendContainerItems(items, bag)
        if bag == BACKPACK_CONTAINER and slots == 0 then
            SetCurrentRead(LOCATION_BAGS, nil)
            return
        end
    end
    SaveStorage(ds, LOCATION_BAGS, items, time(), true)
end

--- Replace the active character's equipment snapshot.
function Wild.SnapshotEquipment()
    local ds = GetDatastore()
    if not ds then return end
    local items = {}
    for slot = INVSLOT_FIRST_EQUIPPED or 1, INVSLOT_LAST_EQUIPPED or 19 do
        local itemID = GetInventoryItemID("player", slot)
        if itemID then
            items[#items + 1] = PopulateItemDetails({
                itemID = itemID, link = GetInventoryItemLink("player", slot),
                count = GetInventoryItemCount("player", slot) or 1, slot = slot,
            })
        end
    end
    SaveStorage(ds, LOCATION_EQUIPPED, items, time(), true)
end

--- Replace the personal bank snapshot only when the client exposes its contents.
function Wild.SnapshotBank()
    local ds = GetDatastore()
    local bankType = Enum.BankType and Enum.BankType.Character
    if not ds or not C_Bank or not C_Bank.CanViewBank or not C_Bank.FetchPurchasedBankTabIDs
        or not bankType or not C_Bank.CanViewBank(bankType) then
        SetCurrentRead(LOCATION_BANK, nil)
        return
    end
    local tabs = C_Bank.FetchPurchasedBankTabIDs(bankType)
    local items = tabs and #tabs > 0 and ReadBankContainers(tabs, REAGENT_BANK_BAG, true)
    if not items then
        SetCurrentRead(LOCATION_BANK, nil)
        return
    end
    SaveStorage(ds, LOCATION_BANK, items, time(), true)
end

--- Replace the shared Warband bank snapshot only when its contents are available.
function Wild.SnapshotWarbandBank()
    local ds = GetDatastore()
    if not ds or not C_Bank.CanViewBank(Enum.BankType.Account) then return end
    local items = ReadBankContainers(ACCOUNT_BANK_TABS)
    if not items then return end
    ds.warband.bank = items
    ds.warband.updated = time()
end

--- Replace the selected guild tab without rewriting tabs the client has not loaded.
function Wild.SnapshotGuildBank()
    local ds = GetDatastore()
    if not ds or not isGuildBankOpen then return end
    local guildKey = GetGuildKey()
    if not guildKey then return end
    local tab = GetCurrentGuildBankTab()
    local tabCount = GetNumGuildBankTabs()
    if not tab or not tabCount or tab < 1 or tab > tabCount then return end
    local _, _, canView = GetGuildBankTabInfo(tab)
    if not canView then return end

    local items = {}
    for slot = 1, GUILD_BANK_SLOTS_PER_TAB do
        local icon, count = GetGuildBankItemInfo(tab, slot)
        if count and count > 0 then
            local link = GetGuildBankItemLink(tab, slot)
            if not link then return end
            local itemID = tonumber(link:match("item:(%d+)"))
            if itemID then
                items[#items + 1] = PopulateItemDetails({
                    itemID = itemID, link = link, count = count, isBound = false,
                    icon = icon, tab = tab, slot = slot,
                })
            end
        end
    end

    local guild = ds.guilds[guildKey] or {}
    for _, item in ipairs(guild.bank or {}) do
        if item.tab ~= tab then items[#items + 1] = item end
    end
    guild.bank = items
    guild.updated = time()
    ds.guilds[guildKey] = guild
end

local function NormalizeMailAddress(address)
    if type(address) ~= "string" then return end
    address = address:match("^%s*(.-)%s*$")
    if address == "" then return end
    local name, realm = address:match("^([^-]+)%-(.+)$")
    if not name then
        if address:find("-", 1, true) then return end
        name, realm = address, GetRealmName()
    end
    return Lower(name .. "-" .. realm:gsub("[%s'%-]", "")), name .. "-" .. realm
end

local function IsUnexpired(item, now)
    return not item.expiresAt or item.expiresAt > now
end

local function AppendInboxItems(items, mailIndex, attachmentCount, expiresAt)
    local seenAttachments = 0
    for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
        local name, itemID, icon, count, quality, _, isCurrency = GetInboxItem(mailIndex, slot)
        if isCurrency then
            seenAttachments = seenAttachments + 1
        elseif itemID and itemID > 0 and count and count > 0 then
            items[#items + 1] = {
                itemID = itemID, link = GetInboxItemLink(mailIndex, slot), count = count,
                name = name, quality = quality, icon = icon, expiresAt = expiresAt,
            }
            seenAttachments = seenAttachments + 1
        end
        if seenAttachments == attachmentCount then return true end
    end
    return false
end

local function ReadInbox()
    local loaded, total = GetInboxNumItems()
    if not loaded or (loaded == 0 and total ~= 0) then return end
    local items, observedAt = {}, time()
    for mailIndex = 1, loaded do
        local _, _, _, _, _, _, daysLeft, attachmentCount = GetInboxHeaderInfo(mailIndex)
        if not daysLeft then return end
        if attachmentCount and attachmentCount > 0
            and not AppendInboxItems(items, mailIndex, attachmentCount, observedAt + daysLeft * SECONDS_PER_DAY) then
            return
        end
    end
    return items, observedAt, loaded == total
end

local function SnapshotInbox()
    local ds = GetDatastore()
    if not ds then return end
    local items, observedAt, isComplete = ReadInbox()
    local charKey = GetCharKey()
    local store = ds.characters[charKey]
    if not items or (not isComplete and store and store.mailComplete
        and store.mailScope == Wild.GetLedgerScope()) then
        SetCurrentRead(LOCATION_MAIL, nil)
        return
    end
    -- Unloaded messages may still contain items from a recorded send.
    if isComplete then
        ds.sentMail[NormalizeMailAddress(charKey)] = nil
    end
    SaveStorage(ds, LOCATION_MAIL, items, observedAt, isComplete)
end

local function IsPublic(value)
    return not issecretvalue or not issecretvalue(value)
end

local function IsCopperOrCount(value)
    return IsPublic(value) and type(value) == "number" and value >= 0 and value % 1 == 0
end

local readMailPending = C_Mail and C_Mail.IsCommandPending
local canCaptureSend = hooksecurefunc and SendMail and GetSendMailItem
local canCaptureHistory = canCaptureSend and readMailPending and HasSendMailItem
local canCaptureGold = canCaptureHistory and SetSendMailMoney and SetSendMailCOD

local function ReadMailPending()
    if not readMailPending then return end
    local pending = readMailPending()
    if IsPublic(pending) and type(pending) == "boolean" then return pending end
end

function Wild.CanObserveOutgoingMail()
    return not not (canCaptureHistory and Wild.GetLedgerScope()), not not canCaptureGold
end

local function CaptureOutgoingMail(address, copper, started)
    if not IsPublic(address) then return end
    local key, recipient = NormalizeMailAddress(address)
    if not key then return end
    local items, complete = {}, not not canCaptureHistory
    for slot = 1, ATTACHMENTS_MAX_SEND or 12 do
        local occupied
        if HasSendMailItem then occupied = HasSendMailItem(slot) end
        if not IsPublic(occupied) then
            complete = false
        elseif occupied ~= false then
            local name, itemID, icon, count, quality = GetSendMailItem(slot)
            local observed = IsCopperOrCount(itemID) and itemID > 0 and IsCopperOrCount(count) and count > 0
            if observed then
                local link = GetSendMailItemLink and GetSendMailItemLink(slot)
                items[#items + 1] = {
                    itemID = itemID, count = count, name = IsPublic(name) and name or nil,
                    link = IsPublic(link) and link or nil, quality = IsPublic(quality) and quality or nil,
                    icon = IsPublic(icon) and icon or nil,
                }
            end
            if occupied ~= true or not observed then complete = false end
        end
    end
    return {
        key = key, recipient = recipient, address = address:match("^%s*(.-)%s*$"),
        sender = GetCharKey(), scope = Wild.GetLedgerScope(), items = items, copper = copper,
        observedSend = started and complete and (#items > 0 or copper ~= nil),
    }
end

local function RecordSentMail(ds, batch, confirmedAt)
    if #batch.items == 0 then return end
    local sent = ds.sentMail[batch.key] or { recipient = batch.recipient, items = {} }
    for _, item in ipairs(batch.items) do
        item.expiresAt = confirmedAt + SENT_MAIL_RETENTION
        sent.items[#sent.items + 1] = item
    end
    ds.sentMail[batch.key] = sent
end

local function RecordOutgoingMail(ds, batch, confirmedAt)
    local items = {}
    for _, item in ipairs(batch.items) do
        items[#items + 1] = { itemID = item.itemID, count = item.count }
    end
    local history = ds.outgoingMail
    history[#history + 1] = {
        scope = batch.scope, sender = batch.sender, recipient = batch.address, recipientKey = batch.key,
        sentAt = confirmedAt, items = items, copper = batch.copper,
    }
    if Wild.RefreshCharacterLedger then Wild.RefreshCharacterLedger("outgoing") end
end

local function PruneSentMail()
    local ds = GetDatastore()
    local now = time()
    for key, sent in pairs(ds and ds.sentMail or {}) do
        local unexpiredItems = {}
        for _, item in ipairs(sent.items) do
            if IsUnexpired(item, now) then unexpiredItems[#unexpiredItems + 1] = item end
        end
        sent.items = unexpiredItems
        if #unexpiredItems == 0 then ds.sentMail[key] = nil end
    end
end

local function GetItemLocation(item, location)
    if location == LOCATION_BAGS then
        if REAGENT_BAG and item.bag == REAGENT_BAG then return LOCATION_REAGENT_BAG end
        if KEYRING and item.bag == KEYRING then return LOCATION_KEYRING end
    elseif location == LOCATION_BANK and REAGENT_BANK_BAG and item.bag == REAGENT_BANK_BAG then
        return LOCATION_REAGENT_BANK
    end
    return location
end

local LEDGER_STORAGE = {
    [LOCATION_BAGS] = true, [LOCATION_EQUIPPED] = true, [LOCATION_BANK] = true, [LOCATION_MAIL] = true,
}

local function GetLedgerItems(store, scope, location)
    if scope ~= "retail" and store[location .. "Scope"] ~= scope then return end
    local updated = store[location .. "Updated"]
    if updated and updated > 0 then return store[location], updated end
end

local function HasLedgerData(store, scope)
    if store.profile and store.profile.scope == scope then return true end
    for location in pairs(LEDGER_STORAGE) do
        if GetLedgerItems(store, scope, location) then return true end
    end
    return false
end

--- Return the current character and characters with observations in the active scope.
function Wild.GetLedgerCharacters()
    local ds, scope = GetDatastore(), Wild.GetLedgerScope()
    if not ds or not scope then return {} end
    local current, characters = GetCharKey(), {}
    for key, store in pairs(ds.characters) do
        if key ~= current and HasLedgerData(store, scope) then
            characters[#characters + 1] = { key = key, isCurrent = false }
        end
    end
    table.sort(characters, function(a, b) return a.key < b.key end)
    table.insert(characters, 1, { key = current, isCurrent = true })
    return characters
end

local function GetLedgerStore(charKey)
    local ds, scope = GetDatastore(), Wild.GetLedgerScope()
    if ds and scope then return ds.characters[charKey or GetCharKey()], scope end
end

--- Return a copy of the character's observed profile, or nil if unknown.
function Wild.GetLedgerProfile(charKey)
    local store, scope = GetLedgerStore(charKey)
    local profile = store and store.profile
    if not profile or profile.scope ~= scope then return end
    local copy = CopyRecord(profile)
    copy.isFresh = (not charKey or charKey == GetCharKey()) and currentReads.profile == profile
    return copy
end

--- Return a single observed location, separate from estimates and other locations.
function Wild.GetLedgerStorage(charKey, location)
    assert(LEDGER_STORAGE[location], "Unknown character storage location.")
    local store, scope = GetLedgerStore(charKey)
    if not store then return end
    local items, observedAt = GetLedgerItems(store, scope, location)
    if not items then return end
    local result = {
        items = {}, observedAt = observedAt, isComplete = store[location .. "Complete"],
        isFresh = (not charKey or charKey == GetCharKey()) and currentReads[location] == items
            and (location ~= LOCATION_BANK or isBankOpen == true) and (location ~= LOCATION_MAIL or isMailboxOpen == true),
    }
    local now = time()
    for _, item in ipairs(items) do
        if IsUnexpired(item, now) then
            local copy = CopyRecord(item)
            copy.location = GetItemLocation(item, location)
            result.items[#result.items + 1] = copy
        end
    end
    return result
end

--- Return copies of retained confirmed sends, newest first. Recipient filters use owned matches only.
function Wild.GetOutgoingMail(role, charKey)
    assert(not role or role == "all" or role == "sender" or role == "recipient", "Unknown outgoing mail filter.")
    local ds, scope = GetDatastore(), Wild.GetLedgerScope()
    if not ds or not scope then return {} end
    charKey = charKey or GetCharKey()
    local owners, bareNames = {}, {}
    for _, character in ipairs(Wild.GetLedgerCharacters()) do
        local key = NormalizeMailAddress(character.key)
        if key then
            local name = key:match("^([^-]+)")
            owners[key] = owners[key] == nil and character.key or false
            bareNames[name] = bareNames[name] == nil and character.key or false
        end
    end
    local rows = {}
    for index = #ds.outgoingMail, 1, -1 do
        local record = ds.outgoingMail[index]
        if record.scope == scope then
            local owner = owners[record.recipientKey] or nil
            if owner and not record.recipient:find("-", 1, true) and bareNames[Lower(record.recipient)] ~= owner then
                owner = nil
            end
            if not role or role == "all" or (role == "sender" and record.sender == charKey)
                or (role == "recipient" and owner == charKey) then
                local row = CopyRecord(record)
                row.recipientCharacter = owner
                rows[#rows + 1] = row
            end
        end
    end
    return rows
end

local function VisitInventory(ds, visit)
    for charKey, store in pairs(ds.characters or {}) do
        visit(store.bags, LOCATION_BAGS, charKey)
        visit(store.bank, LOCATION_BANK, charKey)
        visit(store.equipped, LOCATION_EQUIPPED, charKey)
        visit(store.mail, LOCATION_MAIL, charKey)
    end
    if ds.warband then visit(ds.warband.bank, LOCATION_WARBAND) end
    for guildKey, guild in pairs(ds.guilds or {}) do
        visit(guild.bank, LOCATION_GUILD, nil, guildKey)
    end
    for _, sent in pairs(ds.sentMail or {}) do
        visit(sent.items, LOCATION_MAIL, nil, nil, sent.recipient)
    end
end

local function CollectItemResults(ds, now, matches)
    local results, byID, rowsByID = {}, {}, {}

    local function Collect(items, location, character, guild, recipient)
        for _, item in ipairs(items or {}) do
            if IsUnexpired(item, now) and (not matches or matches(item)) then
                local result = byID[item.itemID]
                if not result then
                    result = { itemID = item.itemID, total = 0, breakdown = {}, sentMail = {} }
                    results[#results + 1] = result
                    byID[item.itemID], rowsByID[item.itemID] = result, {}
                end
                result.name = result.name or GetRecordedItemName(item)
                result.link = result.link or item.link
                result.icon = result.icon or item.icon

                local itemLocation = GetItemLocation(item, location)
                local key = itemLocation .. ":" .. (character or guild or "") .. ":" .. (recipient or "")
                local rows = rowsByID[item.itemID]
                local row = rows[key]
                if not row then
                    row = { location = itemLocation, character = character, guild = guild, recipient = recipient, count = 0 }
                    rows[key] = row
                    local breakdown = recipient and result.sentMail or result.breakdown
                    breakdown[#breakdown + 1] = row
                end
                row.count = row.count + item.count
                if not recipient then result.total = result.total + item.count end
            end
        end
    end

    VisitInventory(ds, Collect)
    return results
end

--- Return the observed total and grouped locations for an item ID, and a separate list of sent mail.
function Wild.GetItemTotal(itemID)
    local ds = GetDatastore()
    local result = ds and CollectItemResults(ds, time(), function(item) return item.itemID == itemID end)[1]
    if not result then return 0, {}, {} end
    return result.total, result.breakdown, result.sentMail
end

--- Find recorded items by partial name or exact ID. A blank query lists all recorded items.
--- For a name query, includeUnnamed also returns the set of IDs without an available name.
function Wild.FindItems(query, includeUnnamed)
    if query == nil then query = "" end
    local itemID
    if type(query) == "number" then
        itemID = query
    else
        assert(type(query) == "string", "Item search requires an item name or ID.")
        query = query:match("^%s*(.-)%s*$")
        if query:match("^%d+$") then itemID = tonumber(query) end
    end

    local ds = GetDatastore()
    if not ds then return {} end
    local now = time()
    local results, unnamed
    if itemID then
        results = CollectItemResults(ds, now, function(item) return item.itemID == itemID end)
    elseif query == "" then
        results = CollectItemResults(ds, now)
    else
        -- Match names first so the result includes copies from snapshots without a name.
        local lowerQuery, matchedNames = Lower(query), {}
        if includeUnnamed then unnamed = {} end
        VisitInventory(ds, function(items)
            for _, item in ipairs(items or {}) do
                local id = item.itemID
                if not matchedNames[id] and IsUnexpired(item, now) then
                    local name = Wild.GetRecordedItemName(item)
                    if unnamed and (name or unnamed[id] == nil) then unnamed[id] = not name end
                    if name and Lower(name):find(lowerQuery, 1, true) then matchedNames[id] = name end
                end
            end
        end)
        if unnamed then
            for id, missing in pairs(unnamed) do
                if not missing then unnamed[id] = nil end
            end
        end
        if not next(matchedNames) then return {}, unnamed end
        results = CollectItemResults(ds, now, function(item) return matchedNames[item.itemID] ~= nil end)
        for _, result in ipairs(results) do result.name = matchedNames[result.itemID] end
    end

    for _, result in ipairs(results) do
        result.name = result.name or C_Item.GetItemNameByID(result.itemID)
    end
    table.sort(results, function(a, b)
        local first, second = Lower(a.name or ""), Lower(b.name or "")
        return first < second or (first == second and a.itemID < b.itemID)
    end)
    return results, unnamed
end

--- Get entries for a specific item in a specific character+location.
--- Useful for the intent engine to inspect remote item details.
function Wild.GetItemEntries(itemID, location, key)
    local ds = GetDatastore()
    if not ds then return {} end

    local entries = {}
    local source

    local storage = location
    if location == LOCATION_REAGENT_BAG or location == LOCATION_KEYRING then
        storage = LOCATION_BAGS
    elseif location == LOCATION_REAGENT_BANK then
        storage = LOCATION_BANK
    end
    if storage == LOCATION_BAGS or storage == LOCATION_BANK or storage == LOCATION_EQUIPPED or storage == LOCATION_MAIL then
        local store = ds.characters and ds.characters[key]
        if store then source = store[storage] end
    elseif location == LOCATION_WARBAND then
        source = ds.warband and ds.warband.bank
    elseif location == LOCATION_GUILD then
        local gStore = ds.guilds and ds.guilds[key]
        if gStore then source = gStore.bank end
    end

    if source then
        local now = time()
        for _, item in ipairs(source) do
            if item.itemID == itemID and IsUnexpired(item, now)
                and (storage == location or GetItemLocation(item, storage) == location) then
                entries[#entries + 1] = item
            end
        end
    end
    return entries
end

-- ============================================================
-- Query: Formatted breakdown for chat output
-- ============================================================

function Wild.FormatItemBreakdown(breakdown, sentMail)
    local parts = {}
    for _, entry in ipairs(breakdown) do
        local owner = entry.character or entry.guild or (entry.location == LOCATION_WARBAND and "Warband" or "Guild")
        local label = Wild.GetInventoryLocationLabel(entry.location)
        if label then parts[#parts + 1] = entry.count .. "x " .. owner .. " " .. label:lower() end
    end
    for _, entry in ipairs(sentMail or {}) do
        parts[#parts + 1] = entry.count .. "x sent to " .. entry.recipient
    end
    return table.concat(parts, ", ")
end

-- ============================================================
-- Query: Datastore summary (for /wild datastore status)
-- ============================================================

local function FormatSnapshotTime(updated)
    if updated and updated > 0 then return date("%Y-%m-%d %H:%M", updated) end
    return "never"
end

function Wild.GetDatastoreSummary()
    local ds = GetDatastore()
    if not ds then return "Datastore not initialized." end

    local lines = {}
    lines[#lines + 1] = "|cff00ccff--- Wild Datastore ---|r"
    lines[#lines + 1] = "Client: " .. Wild.GetClientMode()

    -- Characters
    if ds.characters then
        local count = 0
        local now = time()
        for _ in pairs(ds.characters) do count = count + 1 end
        lines[#lines + 1] = "Characters tracked: " .. count
        for charKey, store in pairs(ds.characters) do
            local bagCount = store.bags and #store.bags or 0
            local bankCount = store.bank and #store.bank or 0
            local equipmentCount = store.equipped and #store.equipped or 0
            local mailCount = 0
            for _, item in ipairs(store.mail or {}) do
                if IsUnexpired(item, now) then mailCount = mailCount + 1 end
            end
            lines[#lines + 1] = string.format("  %s: %d bag stacks (%s), %d bank stacks (%s), %d equipped, %d mail stacks (%s)",
                charKey, bagCount, FormatSnapshotTime(store.bagsUpdated), bankCount, FormatSnapshotTime(store.bankUpdated),
                equipmentCount, mailCount, FormatSnapshotTime(store.mailUpdated))
        end
    end

    -- Warband
    if ds.warband and ds.warband.bank then
        lines[#lines + 1] = string.format("Warband bank: %d items (%s)",
            #ds.warband.bank, FormatSnapshotTime(ds.warband.updated))
    else
        lines[#lines + 1] = "Warband bank: no data"
    end

    -- Guilds
    if ds.guilds then
        local count = 0
        for _ in pairs(ds.guilds) do count = count + 1 end
        lines[#lines + 1] = "Guild banks tracked: " .. count
        for guildKey, store in pairs(ds.guilds) do
            local itemCount = store.bank and #store.bank or 0
            lines[#lines + 1] = string.format("  %s: %d items (%s)",
                guildKey, itemCount, FormatSnapshotTime(store.updated))
        end
    end

    return lines
end

-- ============================================================
-- Event-driven snapshots
-- ============================================================

do
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")

    frame:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_ENTERING_WORLD" then
            Wild.SnapshotBags()
            Wild.SnapshotEquipment()
            PruneSentMail()
            self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
            Wild.SnapshotEquipment()
        else
            Wild.SnapshotBags()
        end
    end)
end

do
    local frame = CreateFrame("Frame")
    for _, event in ipairs({
        "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
        "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED",
        "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED", "BAG_UPDATE_DELAYED",
    }) do
        frame:RegisterEvent(event)
    end
    if REAGENT_BANK_BAG then
        frame:RegisterEvent("PLAYERREAGENTBANKSLOTS_CHANGED")
        frame:RegisterEvent("REAGENTBANK_PURCHASED")
    end

    local function IsBankInteraction(interactionType)
        local types = Enum.PlayerInteractionType
        return interactionType and (interactionType == types.Banker
            or interactionType == types.CharacterBanker or interactionType == types.AccountBanker)
    end

    frame:SetScript("OnEvent", function(_, event, interactionType)
        if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
            if not IsBankInteraction(interactionType) then return end
            isBankOpen = event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW"
        elseif event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" then
            isBankOpen = event == "BANKFRAME_OPENED"
        end
        if not isBankOpen then
            SetCurrentRead(LOCATION_BANK, nil)
            return
        end
        if event ~= "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED" then Wild.SnapshotBank() end
        if event ~= "PLAYERBANKSLOTS_CHANGED" and event ~= "PLAYERREAGENTBANKSLOTS_CHANGED"
            and event ~= "REAGENTBANK_PURCHASED" then Wild.SnapshotWarbandBank() end
    end)
end

do
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("GUILDBANKFRAME_OPENED")
    frame:RegisterEvent("GUILDBANKFRAME_CLOSED")
    frame:RegisterEvent("GUILDBANKBAGSLOTS_CHANGED")
    frame:SetScript("OnEvent", function(_, event)
        if event == "GUILDBANKBAGSLOTS_CHANGED" then
            Wild.SnapshotGuildBank()
        else
            isGuildBankOpen = event == "GUILDBANKFRAME_OPENED"
        end
    end)
end

do
    local frame = CreateFrame("Frame")
    local pendingSend, stagedCopper, stagedCOD
    for _, event in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED" }) do
        frame:RegisterEvent(event)
    end

    if canCaptureGold then
        -- Blizzard stages both amounts before SendMail. COD is not outgoing gold.
        hooksecurefunc("SetSendMailMoney", function(copper)
            stagedCopper = isMailboxOpen and IsCopperOrCount(copper) and copper or nil
        end)
        hooksecurefunc("SetSendMailCOD", function(copper)
            stagedCOD = isMailboxOpen and IsCopperOrCount(copper) and copper or nil
        end)
    end

    if canCaptureSend then
        hooksecurefunc("SendMail", function(address)
            local copper
            if stagedCopper ~= nil and stagedCOD ~= nil and (stagedCOD == 0 or stagedCopper == 0) then
                copper = stagedCopper
            end
            stagedCopper, stagedCOD = nil, nil
            if not isMailboxOpen then return end
            if pendingSend then
                -- MAIL_SEND_SUCCESS has no message ID. Do not guess between overlapping attempts.
                pendingSend.ambiguous = true
                return
            end
            pendingSend = CaptureOutgoingMail(address, copper, ReadMailPending() == true)
        end)
    end

    frame:SetScript("OnEvent", function(_, event)
        if event == "MAIL_SHOW" then
            isMailboxOpen = true
        elseif event == "MAIL_CLOSED" then
            isMailboxOpen = false
            stagedCopper, stagedCOD = nil, nil
            SetCurrentRead(LOCATION_MAIL, nil)
        elseif event == "MAIL_INBOX_UPDATE" then
            if isMailboxOpen then SnapshotInbox() end
        elseif event == "MAIL_SEND_SUCCESS" then
            local pending = ReadMailPending()
            if pending == true then return end
            local batch = pendingSend
            pendingSend = nil
            local ds = batch and not batch.ambiguous and GetDatastore()
            if ds and batch.sender == GetCharKey() then
                local confirmedAt = time()
                if pending == false and batch.observedSend and batch.scope and batch.scope == Wild.GetLedgerScope() then
                    RecordOutgoingMail(ds, batch, confirmedAt)
                end
                if #batch.items > 0 then
                    RecordSentMail(ds, batch, confirmedAt)
                    Wild.SnapshotBags()
                end
            end
        elseif event == "MAIL_FAILED" then
            pendingSend, stagedCopper, stagedCOD = nil, nil, nil
        end
    end)
end
