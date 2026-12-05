-- Wild: On-screen error text
local ADDON_NAME, Wild = ...

local MAX_RECENT = 50
local byID, byKey, byText = {}, {}, {}

local function IsQuestUpdate(key)
    return key == "ERR_QUEST_COMPLETE_S" or key == "ERR_QUEST_OBJECTIVE_COMPLETE_S"
        or key:match("^ERR_QUEST_ADD_") ~= nil
end

local function BuildCatalog()
    for constant, id in pairs(_G) do
        if type(constant) == "string" and constant:match("^LE_GAME_ERR_") and type(id) == "number" and not byID[id] then
            local key = GetGameMessageInfo(id)
            -- The system ID is also used for arbitrary text from Blizzard and addons.
            if key and key ~= "ERR_SYSTEM" then
                local entry = byKey[key]
                if not entry then
                    local text = _G[key]
                    entry = {
                        key = key, id = id, text = type(text) == "string" and text ~= "" and text or key,
                        defaultShown = IsQuestUpdate(key),
                    }
                    byKey[key] = entry
                    if entry.text ~= key then
                        local keys = byText[entry.text] or {}
                        byText[entry.text] = keys
                        keys[#keys + 1] = key
                    end
                end
                entry.id = math.min(entry.id, id)
                byID[id] = entry
            end
        end
    end
end

local function GetSettings()
    return Wild.db and Wild.db.errorText
end

local function IsBuiltInShown(settings, entry)
    local shown = settings.shown[entry.key]
    if shown == nil then return entry.defaultShown end
    return shown == true
end

local function ValidText(text)
    return not (issecretvalue and issecretvalue(text)) and type(text) == "string" and text:find("%S") ~= nil
end

local function Warn(message)
    Wild.Print("|cffff6600Wild:|r " .. message)
    return false
end

function Wild.GetErrorMessages(filter)
    local settings = GetSettings()
    if not settings then return {} end
    filter = type(filter) == "string" and filter:lower() or ""
    local rows = {}
    local function Add(row)
        if filter == "" or row.text:lower():find(filter, 1, true)
            or (row.key and row.key:lower():find(filter, 1, true))
            or (row.id and tostring(row.id):find(filter, 1, true)) then
            rows[#rows + 1] = row
        end
    end
    for key, entry in pairs(byKey) do
        Add({ key = key, id = entry.id, text = entry.text, hidden = not IsBuiltInShown(settings, entry) })
    end
    for text, entry in pairs(settings.custom) do
        Add({ text = text, id = entry.id, hidden = entry.hidden == true, custom = true, discovered = entry.discovered })
    end
    table.sort(rows, function(a, b)
        local left, right = a.text:lower(), b.text:lower()
        if left ~= right then return left < right end
        if a.text ~= b.text then return a.text < b.text end
        return (a.key or "") < (b.key or "")
    end)
    return rows
end

function Wild.GetRecentErrorMessages()
    local settings = GetSettings()
    local rows = {}
    for i, entry in ipairs(settings and settings.recent or {}) do
        rows[i] = { text = entry.text, id = entry.id }
    end
    return rows
end

function Wild.SetErrorMessageHidden(keyOrText, hidden, custom)
    local settings = GetSettings()
    if not settings then return Warn("Error text settings are not loaded.") end
    if type(hidden) ~= "boolean" then return Warn("Set the error text to hidden or shown.") end
    local known
    if not custom then
        if ValidText(keyOrText) then
            known = byKey[keyOrText:upper()] or byID[tonumber(keyOrText)]
        elseif type(keyOrText) == "number" and not (issecretvalue and issecretvalue(keyOrText)) then
            known = byID[keyOrText]
        end
    end
    if known then
        local shown = not hidden
        if shown == known.defaultShown then shown = nil end
        settings.shown[known.key] = shown
    elseif ValidText(keyOrText) and settings.custom[keyOrText] then
        settings.custom[keyOrText].hidden = hidden
    else
        return Warn("No matching error text. Find its key or ID in Error Text, or add its exact text.")
    end
    Wild.NotifySettingsChanged("errorText")
    return true
end

function Wild.AddCustomErrorText(text)
    local settings = GetSettings()
    if not settings then return Warn("Error text settings are not loaded.") end
    if not ValidText(text) then return Warn("Enter the exact error text to hide.") end
    local entry = settings.custom[text] or {}
    entry.hidden = true
    settings.custom[text] = entry
    Wild.NotifySettingsChanged("errorText")
    return true
end

function Wild.RemoveCustomErrorText(text)
    local settings = GetSettings()
    if not settings or not ValidText(text) or not settings.custom[text] then
        return Warn("No custom entry matches that text.")
    end
    settings.custom[text] = nil
    Wild.NotifySettingsChanged("errorText")
    return true
end

local function RecordUnsupported(settings, text, id)
    local entry = settings.custom[text]
    if not entry then
        entry = { hidden = false, discovered = true }
        settings.custom[text] = entry
    end
    local changed = not entry.discovered or entry.id ~= id
    entry.discovered, entry.id = true, id
    for _, recent in ipairs(settings.recent) do
        if recent.text == text and recent.id == id then
            if changed then Wild.NotifySettingsChanged("errorText") end
            return
        end
    end
    settings.recent[#settings.recent + 1] = { text = text, id = id }
    if #settings.recent > MAX_RECENT then table.remove(settings.recent, 1) end
    Wild.NotifySettingsChanged("errorText")
end

local function ShouldShow(settings, text, id)
    local custom = settings.custom[text]
    if custom and custom.hidden then return false end
    local known = byID[id]
    if known then return IsBuiltInShown(settings, known) end
    local keys = (id == nil or id == LE_GAME_ERR_SYSTEM) and byText[text]
    if keys then
        for _, key in ipairs(keys) do
            if IsBuiltInShown(settings, byKey[key]) then return true end
        end
        return false
    end
    return true, true
end

local function InstallDisplay(frame)
    local display = CreateFrame("MessageFrame", nil, frame)
    display:SetAllPoints(frame)
    display:SetFrameStrata(frame:GetFrameStrata())
    display:SetFontObject(frame:GetFontObject())
    display:SetJustifyH(frame:GetJustifyH())
    display:SetJustifyV(frame:GetJustifyV())
    display:SetInsertMode(frame:GetInsertMode())
    display:SetTimeVisible(frame:GetTimeVisible())
    display:SetFadeDuration(frame:GetFadeDuration())
    display:SetFadePower(frame:GetFadePower())
    display:SetFading(frame:GetFading())
    display:SetIgnoreParentAlpha(true)
    display:SetAlpha(frame:GetAlpha())
    frame:SetAlpha(0)

    -- Observe Blizzard's display calls so event delivery and sound playback stay native.
    hooksecurefunc(frame, "AddMessage", function(_, text, r, g, b, alpha, id)
        if not ValidText(text) or (issecretvalue and
            (issecretvalue(id) or issecretvalue(r) or issecretvalue(g) or issecretvalue(b) or issecretvalue(alpha))) then return end
        local settings = GetSettings()
        local show, unsupported = ShouldShow(settings, text, id)
        if not show then return end
        display:AddMessage(text, r or 1, g or 1, b or 1, alpha, id)
        if unsupported and display:IsVisible() then RecordUnsupported(settings, text, id) end
    end)
end

function Wild.InitializeErrorText()
    BuildCatalog()
    local settings = GetSettings()
    local old = Wild.db.hideErrorText
    if old == nil then old = Wild.db.lootHideErrors end
    if old == false then
        for key in pairs(byKey) do settings.shown[key] = true end
    end
    Wild.db.hideErrorText, Wild.db.lootHideErrors = nil, nil
    if UIErrorsFrame then InstallDisplay(UIErrorsFrame) end
end
