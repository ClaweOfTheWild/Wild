-- Run from the repository root with Lua 5.1: lua tests\SettingsWindowTest.lua
local MenuTestHelpers = dofile("tests\\MenuTestHelpers.lua")

local function Equal(actual, expected, message)
    assert(actual == expected, (message or "Unexpected value") ..
        ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function Copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, child in pairs(value) do result[key] = Copy(child) end
    return result
end

local function Same(actual, expected)
    Equal(type(actual), type(expected))
    if type(actual) ~= "table" then return Equal(actual, expected) end
    for key, value in pairs(expected) do Same(actual[key], value) end
    for key in pairs(actual) do assert(expected[key] ~= nil, "Unexpected key " .. tostring(key)) end
end

local function NewEnvironment(saved, noFilterEnum, mode)
    local state = {
        frames = {}, messages = {}, creates = {},
        speedUpdates = 0, circleUpdates = 0, castUpdates = 0, soireeUpdates = 0, volumeUpdates = 0, combat = false,
    }
    local env = setmetatable({
        WOW_PROJECT_ID = mode == "forever" and 18 or 1,
        WOW_PROJECT_MAINLINE = 1, WOW_PROJECT_CAMELOT = 18,
        WildDB = saved,
        SlashCmdList = {},
        UISpecialFrames = {},
        tinsert = table.insert,
        tremove = table.remove,
        strtrim = function(text) return text:match("^%s*(.-)%s*$") end,
        wipe = function(tbl) for key in pairs(tbl) do tbl[key] = nil end end,
        print = function(message) state.messages[#state.messages + 1] = message end,
        SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 1, IG_MAINMENU_OPTION_CHECKBOX_OFF = 2 },
        PlaySound = function() end,
        InCombatLockdown = function() return state.combat end,
        C_AddOns = { GetAddOnMetadata = function() return "1.0.0" end },
        C_Item = {
            GetItemInfo = function(id) return "Item " .. tostring(id) end,
            GetItemNameByID = function(id) return "Item " .. id end,
            GetItemClassInfo = function(id) return "Class " .. id end,
            GetItemSubClassInfo = function() end,
            IsItemDataCachedByID = function() return true end,
            RequestLoadItemDataByID = function() end,
        },
        C_Timer = { After = function() end },
        BACKPACK_CONTAINER = 0, NUM_BAG_SLOTS = 0,
        C_Container = {
            GetContainerNumSlots = function() return 16 end,
            GetContainerItemInfo = function() end,
        },
        C_Mail = { IsCommandPending = function() return state.mailPending == true end },
        HasSendMailItem = function(slot) return slot == 1 and state.sendItem ~= nil end,
        GetSendMailItem = function(slot)
            if slot == 1 and state.sendItem then return "Test armor", 100, 134400, 4, 3 end
        end,
        GetSendMailItemLink = function() end,
        SetSendMailMoney = function() end,
        SetSendMailCOD = function() end,
        SendMail = function()
            state.mailPending = true
            state.sends = (state.sends or 0) + 1
        end,
        Enum = { BagIndex = {}, AuctionHouseFilter = {
            UncollectedOnly = 0, UsableOnly = 1, CurrentExpansionOnly = 2, UpgradesOnly = 3,
            PoorQuality = 4, CommonQuality = 5, UncommonQuality = 6, RareQuality = 7,
            EpicQuality = 8, LegendaryQuality = 9, ArtifactQuality = 10,
        } },
        NONE_KEY = "None", ALT_KEY = "Alt", CTRL_KEY = "Ctrl", SHIFT_KEY = "Shift",
        ACCEPT = "Accept", CANCEL = "Cancel", DEFAULTS = "Defaults",
        GetBindingText = function(key) return key end,
        GetTime = function() return 1 end,
        time = function() return 100 end,
        date = function() return "2026-12-05 10:00" end,
        UnitName = function() return "Test" end,
        GetUnitName = function() return "Test Family" end,
        GetRealmName = function() return "Realm" end,
        GetMoneyString = function(value) return tostring(value) end,
    }, { __index = _G })
    env._G = env
    if noFilterEnum then env.Enum.AuctionHouseFilter = nil end
    local methods = {}
    function methods:RegisterEvent(event) self.events[event] = true end
    function methods:UnregisterEvent(event) self.events[event] = nil end
    function methods:SetScript(event, callback) self.scripts[event] = callback end
    function methods:GetScript(event) return self.scripts[event] end
    function methods:HookScript(event, callback)
        local previous = self.scripts[event]
        self.scripts[event] = function(...)
            if previous then previous(...) end
            callback(...)
        end
    end
    function methods:GetChildren() return unpack(self.children) end
    function methods:GetRegions() return unpack(self.regions) end
    function methods:GetObjectType() return self.kind end
    function methods:SetParent(parent)
        if self.parent then
            for index, child in ipairs(self.parent.children) do
                if child == self then table.remove(self.parent.children, index); break end
            end
        end
        self.parent = parent
        if parent then parent.children[#parent.children + 1] = self end
    end
    function methods:GetParent() return self.parent end
    function methods:GetName() return self.name end
    function methods:GetFrameLevel() return 100 end
    function methods:SetFont(path)
        if state.fontUnavailable then error("Font asset is unavailable") end
        self.fontPath = path
        return true
    end
    function methods:SetFontString(label) self.fontString = label end
    function methods:SetScale(value) self.scale = value end
    function methods:GetScale() return self.scale or 1 end
    function methods:SetMovable(value) self.movable = value end
    function methods:SetClampedToScreen(value) self.clamped = value end
    function methods:EnableMouse(value) self.mouse = value end
    function methods:EnableKeyboard(value) self.keyboard = value end
    function methods:SetSize(width, height) self.width, self.height = width, height end
    function methods:SetWidth(width) self.width = width end
    function methods:SetHeight(height) self.height = height end
    function methods:SetAlpha(alpha) self.alpha = alpha end
    function methods:GetAlpha() return self.alpha or 1 end
    function methods:GetWidth() return self.width or 520 end
    function methods:GetHeight() return self.height or 400 end
    function methods:GetTop() return 400 end
    function methods:GetBottom() return 0 end
    function methods:SetPoint(...) self.point = { ... } end
    function methods:GetPoint() return unpack(self.point) end
    function methods:ClearAllPoints() self.point = nil end
    function methods:SetAllPoints(parent) self.allPoints = parent end
    function methods:SetScrollChild(child) self.scrollChild = child; child:SetParent(self) end
    function methods:GetVerticalScroll() return self.scrollY or 0 end
    function methods:SetVerticalScroll(value) self.scrollY = value end
    function methods:GetVerticalScrollRange()
        return math.max(0, self.scrollChild:GetHeight() - self:GetHeight())
    end
    function methods:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
    function methods:SetValue(value)
        if self.minimum then value = math.max(self.minimum, math.min(self.maximum, value)) end
        if value ~= self.value then
            self.value = value
            if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
        end
    end
    function methods:GetValue() return self.value end
    function methods:SetText(text)
        self.text = text
        if self.fontString then self.fontString:SetText(text) end
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
    end
    function methods:GetText() return self.text or "" end
    function methods:GetStringHeight()
        local _, lineBreaks = self:GetText():gsub("\n", "\n")
        return (lineBreaks + 1) * 12
    end
    function methods:GetStringWidth() return #self:GetText() * 6 end
    function methods:HasText() return self:GetText() ~= "" end
    function methods:SetChecked(value) self.checked = value end
    function methods:GetChecked() return self.checked end
    local function SignalVisibility(frame, event)
        if frame.scripts[event] then frame.scripts[event](frame) end
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsShown() then SignalVisibility(child, event) end
        end
    end
    function methods:Show()
        local visible = self:IsVisible()
        self.shown = true
        if not visible and self:IsVisible() then SignalVisibility(self, "OnShow") end
    end
    function methods:Hide()
        local visible = self:IsVisible()
        self.shown = false
        if visible then SignalVisibility(self, "OnHide") end
        local owner = state.contextOwner
        while owner do
            if owner == self then state.contextMenu.open = false; break end
            owner = owner:GetParent()
        end
    end
    function methods:IsShown() return self.shown end
    function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function methods:SetShown(shown) if shown then self:Show() else self:Hide() end end
    function methods:Enable() self.enabled = true end
    function methods:Disable() self.enabled = false end
    function methods:SetEnabled(enabled) self.enabled = enabled end
    function methods:IsEnabled() return self.enabled ~= false end
    function methods:Click(button)
        if self:IsEnabled() and self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end
    end
    function methods:SetFocus()
        if state.focus == self then return end
        if state.focus then state.focus:ClearFocus() end
        state.focus = self
        if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
    end
    function methods:HasFocus() return state.focus == self end
    function methods:ClearFocus()
        if state.focus == self then
            state.focus = nil
            if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
        end
    end
    function methods:SetPropagateKeyboardInput(value) self.propagate = value end
    function methods:SetTexture(texture) self.texture = texture end
    function methods:SetAtlas(atlas) self.atlas = atlas end
    function methods:RegisterForDrag(button) self.dragButton = button end
    function methods:StartMoving() self.moving = true end
    function methods:StopMovingOrSizing() self.moving = false end
    for _, name in ipairs({
        "SetAutoFocus", "SetNumeric", "SetMaxLetters", "SetFontObject", "SetJustifyH",
        "SetJustifyV", "SetTextColor", "SetFrameStrata", "SetFrameLevel",
        "SetResizable", "SetResizeBounds", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetWordWrap",
        "SetDontSavePosition", "RegisterForClicks", "SetHitRectInsets", "SetToplevel", "Raise", "UpdateScrollChildRect",
        "SetValueStep", "SetObeyStepOnDrag", "SetColorTexture", "SetTextInsets",
        "SetMultiLine", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
        "SetClipsChildren", "HighlightText", "SetNonSpaceWrap",
    }) do
        methods[name] = function() end
    end
    local function Region(kind)
        return setmetatable({ kind = kind, children = {}, regions = {}, scripts = {}, shown = true }, { __index = methods })
    end
    function methods:CreateFontString()
        local text = Region("FontString")
        self.regions[#self.regions + 1] = text
        return text
    end
    function methods:CreateTexture()
        local texture = Region("Texture")
        self.regions[#self.regions + 1] = texture
        return texture
    end
    env.CreateFrame = function(kind, name, parent, template)
        if name then assert(env[name] == nil, "Duplicate frame name " .. name) end
        local frame = Region(kind)
        frame.name, frame.template, frame.events = name, template, {}
        frame:SetParent(parent)
        if name then env[name] = frame end
        if kind == "CheckButton" then frame.Text = frame:CreateFontString() end
        if kind == "Slider" then
            frame.Low, frame.High, frame.Text = frame:CreateFontString(), frame:CreateFontString(), frame:CreateFontString()
        end
        if template == "InputScrollFrameTemplate" then
            frame.CharCount = frame:CreateFontString()
            frame.EditBox = env.CreateFrame("EditBox", nil, frame)
            frame.EditBox.Instructions = frame.EditBox:CreateFontString()
        end
        state.frames[#state.frames + 1] = frame
        return frame
    end
    env.UIParent = env.CreateFrame("Frame")
    env.UIParent:SetSize(1400, 800)
    state.uiParent = env.UIParent
    env.GetCurrentKeyBoardFocus = function() return state.focus end
    env.IsControlKeyDown = function() return false end
    env.IsAltKeyDown = function() return false end
    env.IsShiftKeyDown = function() return false end
    MenuTestHelpers.Install(env, methods, state)
    function methods:IsMenuOpen() return self.menuDescription and self.menuDescription.open end
    function methods:CloseMenu() self.menuDescription.open = false end
    env.hooksecurefunc = function(object, name, callback)
        if type(object) == "string" then
            callback = name
            name = object
            object = env
            if not object[name] then object[name] = function() end end
        end
        local original = object[name]
        object[name] = function(...)
            local values = { original(...) }
            callback(...)
            return unpack(values)
        end
    end

    env.Settings = setmetatable({}, { __index = function(_, key)
        error("Wild must not use Blizzard Settings." .. key)
    end })
    env.SettingsPanel = env.CreateFrame("Frame")
    env.SettingsPanel:Hide()
    env.SettingsPanel.PendingInput = env.CreateFrame("EditBox", nil, env.SettingsPanel)
    env.StaticPopup_Show = function(which) error("Unexpected static popup: " .. which) end
    env.GameTooltip = {
        IsOwned = function(self, owner) return self.owner == owner end,
        SetOwner = function(self, owner) self.owner = owner end,
        SetText = function(self, text) self.text = text end,
        AddLine = function(self, line) self.line = line end,
        Show = function() end,
        Hide = function(self) self.owner = nil end,
    }
    local Wild = {}
    local function Load(path) setfenv(assert(loadfile(path)), env)("Wild", Wild) end
    local function Fire(event, ...)
        if event == "MAIL_SEND_SUCCESS" then state.mailPending = false end
        local frames = { unpack(state.frames) }
        for _, frame in ipairs(frames) do
            if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
        end
    end
    Load("Core.lua")
    Fire("ADDON_LOADED", "Wild")
    Load("CharacterData.lua")
    Wild.UpdateSpeedIndicator = function() state.speedUpdates = state.speedUpdates + 1 end
    Wild.UpdateScreenCenterCircle = function() state.circleUpdates = state.circleUpdates + 1 end
    Wild.UpdateCastHistory = function() state.castUpdates = state.castUpdates + 1 end
    Wild.UpdateSoireeAdvisor = function() state.soireeUpdates = state.soireeUpdates + 1 end
    Wild.UpdateInboxBrowser = function() state.inboxUpdates = (state.inboxUpdates or 0) + 1 end
    Wild.UpdateVolumeControl = function() state.volumeUpdates = state.volumeUpdates + 1 end
    Wild.ShowSoireeAdvisor = function() state.soireeShows = (state.soireeShows or 0) + 1 end
    Wild.UpdateDialogKey = function() end
    Load("Settings.lua")
    local CreateCanvas = Wild.CreateSettingsCanvas
    Wild.CreateSettingsCanvas = function(name, ...)
        state.creates[name] = (state.creates[name] or 0) + 1
        return CreateCanvas(name, ...)
    end
    Wild.TOOLTIP_LINES = { { key = "itemID", label = "Item ID" }, { key = "itemType", label = "Item Type" } }
    Wild.TOOLTIP_VISIBILITY_MODES = {
        { key = "always", label = "Always" }, { key = "settings", label = "Wild Settings Open" },
        { key = "shift", label = "Shift Held" }, { key = "ctrl", label = "Ctrl Held" },
        { key = "alt", label = "Alt Held" }, { key = "never", label = "Never" },
    }
    Load("Containers.lua")
    Load("SlashCommands.lua")
    Load("SettingsWindow.lua")
    state.wild = Wild
    return Wild, state, env, Fire, Load
end

local function FindChild(state, panel, predicate)
    for _, frame in ipairs(state.frames) do
        local parent = frame:GetParent()
        while parent do
            if parent == panel then
                if predicate(frame) then return frame end
                break
            end
            parent = parent:GetParent()
        end
    end
end

local function FindMenuEntry(menu, value)
    for _, entry in ipairs(menu.children) do
        if entry.data == value then return entry end
        local child = FindMenuEntry(entry, value)
        if child then return child end
    end
end

local function FindItemSearchLauncher(env, state)
    return FindChild(state, env.UIParent, function(frame)
        if frame.kind ~= "Button" or frame:GetParent() ~= env.UIParent or not frame:IsVisible() then return end
        for _, region in ipairs({ frame:GetRegions() }) do
            if region.atlas == "common-search-magnifyingglass" then return true end
        end
    end)
end

local function InstallItemSearchList(env, pageSize)
    env.CreateScrollBoxListLinearView = function()
        return {
            SetElementExtent = function() end,
            SetElementInitializer = function(self, _, initializer) self.initialize = initializer end,
        }
    end
    env.CreateDataProvider = function(items) return items end
    local scroll
    env.ScrollUtil = { InitScrollBoxListWithScrollBar = function(frame, _, view)
        scroll = frame
        local rows, items, first = {}, {}, 1
        local function ShowPage()
            for index = 1, math.max(#rows, pageSize or #items) do
                local row = rows[index]
                local item = items[first + index - 1]
                if item then
                    if not row then
                        row = env.CreateFrame("Frame", nil, scroll)
                        function row:GetElementData() return self.item end
                        rows[index] = row
                    end
                    row.item = item
                    row:Show()
                    view.initialize(row, item)
                elseif row then
                    row:Hide()
                    row.item = nil
                end
            end
        end
        function scroll:SetDataProvider(provider, retainPosition)
            items = provider
            if not retainPosition then first = 1 end
            ShowPage()
        end
        function scroll:ScrollToEnd()
            first = math.max(1, #items - (pageSize or #items) + 1)
            ShowPage()
        end
        function scroll:ForEachFrame(callback)
            for _, row in ipairs(rows) do
                if row:IsVisible() then callback(row, row.item) end
            end
        end
    end }
    return function() return assert(scroll) end
end

local function HasRegionText(frame, text)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:IsShown() and region:GetText() == text then return true end
    end
    return false
end

local function Window(state)
    return FindChild(state, state.uiParent, function(frame)
        return frame.movable and frame.clamped and FindChild(state, frame, function(child)
            return child.dragButton == "LeftButton" and HasRegionText(child, "Wild")
        end)
    end)
end

local function Open(state, page)
    assert(state.wild.OpenSettings(page), "Could not open settings: " .. tostring(page))
    return assert(Window(state))
end

local function VisibleText(state, text)
    return FindChild(state, assert(Window(state)), function(frame)
        return frame:IsVisible() and frame.kind == "Frame" and HasRegionText(frame, text)
    end)
end

local function FindButton(state, text)
    return FindChild(state, assert(Window(state)), function(frame)
        return frame:IsVisible() and frame.kind == "Button" and frame:GetText() == text
    end)
end

local function Button(state, text)
    return assert(FindButton(state, text), "Missing button " .. text)
end

local function Checkbox(state, label)
    return FindChild(state, assert(Window(state)), function(frame)
        return frame:IsVisible() and frame.kind == "CheckButton" and frame.Text:GetText() == label
    end)
end

local function SetChecked(checkbox, checked)
    assert(checkbox, "Missing checkbox")
    checkbox:SetChecked(checked)
    checkbox:Click()
    Equal(checkbox:GetChecked(), checked)
end

local function RowControl(state, label, kind)
    return assert(FindChild(state, assert(Window(state)), function(frame)
        return frame:IsVisible() and frame.kind == kind and HasRegionText(frame:GetParent(), label)
    end), "Missing " .. kind .. " for " .. label)
end

local function Number(state, label)
    return RowControl(state, label, "Slider"), RowControl(state, label, "EditBox")
end

local function Enter(input, text)
    input:SetFocus()
    input:SetText(tostring(text))
    input:GetScript("OnEnterPressed")(input)
end

local function NewColdItemSearch(mode, count, recordedNames)
    local Wild, state, env, Fire, Load = NewEnvironment(nil, nil, mode)
    env.Enum.BagIndex = {}
    env.GameTooltip = { IsOwned = function() return false end }
    env.time = function() return 100 end
    local cache, requests, timers = {}, {}, {}
    env.C_Item.IsItemDataCachedByID = function(id) return cache[id] ~= nil end
    env.C_Item.GetItemNameByID = function(id) return cache[id] and cache[id].name end
    env.C_Item.GetItemIconByID = function(id) return cache[id] and cache[id].icon end
    env.C_Item.RequestLoadItemDataByID = function(id) requests[#requests + 1] = id end
    env.C_Timer.NewTimer = function(_, callback)
        local timer = { callback = callback, Cancel = function(self) self.cancelled = true end }
        timers[#timers + 1] = timer
        return timer
    end
    local GetList = InstallItemSearchList(env, 1)
    Load("ItemSearch.lua")
    local bank = {}
    for index = 1, count do
        local id = index * 100
        bank[index] = { itemID = id, count = 1, name = recordedNames and recordedNames[id] or "?" }
    end
    Wild.GetClientData().datastore.characters["Alt-Realm"] = { bank = bank }
    Wild.OpenItemSearch()
    local panel = env.WildItemSearchWindow
    local search = assert(FindChild(state, panel, function(frame) return frame.kind == "EditBox" end))
    local list = GetList()
    return {
        panel = panel, search = search, list = list, requests = requests, timers = timers,
        Update = function()
            for _, frame in ipairs(state.frames) do
                local update = frame:GetScript("OnUpdate")
                if frame:IsVisible() and update then update(frame, 1 / 60) end
            end
        end,
        Complete = function(id, name, icon)
            if name then cache[id] = { name = name, icon = icon } end
            Fire("ITEM_DATA_LOAD_RESULT", id, name ~= nil)
        end,
        Row = function()
            return FindChild(state, list, function(frame)
                return frame:IsVisible() and frame.GetElementData
            end)
        end,
    }
end

local tests = {
    { "Wild settings open, move, and close without touching the game settings panel", function()
        local Wild, state, env = NewEnvironment({ speed = { enabled = true } })
        local saved = Copy(Wild.db)
        env.SettingsPanel:Show()
        local otherInput = env.SettingsPanel.PendingInput
        otherInput:SetText("unapplied game setting")
        otherInput:SetFocus()
        env.SlashCmdList.WILD("native speed")
        local window = assert(FindChild(state, env.UIParent, function(frame)
            return frame.movable and frame:IsVisible()
        end), "The legacy shortcut must open Wild's own window")
        Equal(window:GetParent(), env.UIParent)
        Equal(window.clamped, true)
        Equal(Wild.settingsVisible, true)
        Equal(otherInput:HasFocus(), true, "Opening Wild does not clear focus outside its window")
        Equal(window.allPoints, nil, "The window does not cover UIParent")
        Equal(window.keyboard, nil, "The window does not intercept key presses")
        local speed = assert(Checkbox(state, "Show speed indicator"))
        Equal(speed:GetChecked(), true)
        local header = assert(FindChild(state, window, function(frame)
            return frame.dragButton == "LeftButton" and frame:IsVisible()
        end))
        header.scripts.OnDragStart(header)
        Equal(window.moving, true)
        window:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 30, -60)
        header.scripts.OnDragStop(header)
        Equal(window.moving, false)
        local close = assert(FindChild(state, window, function(frame)
            return frame.kind == "Button" and frame:GetText() == "Close" and frame:IsVisible()
        end))
        header.scripts.OnDragStart(header)
        close:Click()
        Equal(window.moving, false, "Closing during a drag releases the window")
        Equal(window:IsShown(), false)
        Equal(Wild.settingsVisible, false)
        Equal(env.SettingsPanel:IsShown(), true)
        Equal(otherInput:GetText(), "unapplied game setting")
        Equal(otherInput:HasFocus(), true)
        Equal(Open(state, "Speed"), window)
        Equal(select(4, window:GetPoint()), 30)
        Same(Wild.db, saved)
    end },
    { "navigation retains the active page on a failed deep link and fits a small game view", function()
        local Wild, state, env, Fire = NewEnvironment(nil, nil, "forever")
        state.fontUnavailable = true
        env.UIParent:SetSize(1280, 650)
        env.SlashCmdList.WILD("")
        local window = assert(FindChild(state, env.UIParent, function(frame)
            return frame.movable and frame:IsVisible()
        end), "The main slash command must open Wild's own window")
        local events = assert(FindChild(state, window, function(frame)
            return frame.kind == "Button" and frame:GetText() == "Events" and frame:IsVisible()
        end))
        events:Click()
        local darkmoon = assert(FindChild(state, window, function(frame)
            return frame.kind == "Button" and frame:GetText() == "Configure Darkmoon Faire" and frame:IsVisible()
        end))
        darkmoon:Click()
        local function ShoppingList()
            return FindChild(state, window, function(frame)
                return frame.kind == "Button" and frame:GetText() == "Show Shopping List Now" and frame:IsVisible()
            end)
        end
        assert(ShoppingList())
        assert(VisibleText(state, "About this page"), "Wide layouts show the help card")
        assert(events:GetParent():GetParent():GetVerticalScroll() > 0, "A deep page is brought into the navigation view")
        Equal(Wild.OpenNativeSettings("Soiree"), false)
        assert(ShoppingList(), "An unavailable page must not replace the current page")
        env.UIParent:SetSize(620, 390)
        Fire("DISPLAY_SIZE_CHANGED")
        assert(window:GetWidth() * window:GetScale() < env.UIParent:GetWidth())
        assert(window:GetHeight() * window:GetScale() < env.UIParent:GetHeight())
        assert(ShoppingList(), "The page remains available after changing display size")
        Equal(VisibleText(state, "About this page"), nil)
        assert(VisibleText(state, "Open the shopping list at any time. Automatic display is optional."))
    end },
    { "help opens the same alphabetical command catalog in both clients without changing settings", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local Wild, state, env = NewEnvironment({ speed = { enabled = true } }, nil, mode)
            env.SlashCmdList.WILD("")
            assert(Checkbox(state, "Include reagent bag"))
            local window = assert(Window(state))
            local saved = Copy(Wild.db)
            env.SlashCmdList.WILD("help")
            assert(VisibleText(state, "Commands"))
            Equal(env.SettingsPanel:IsShown(), false)
            local rows, commandNames, previous = {}, {}
            local first = assert(FindChild(state, window, function(frame)
                for _, region in ipairs({ frame:GetRegions() }) do
                    if frame:IsVisible() and frame.kind == "Button" and region.kind == "FontString" and
                       region:GetText():match("^|c%x%x%x%x%x%x%x%x/") then return true end
                end
            end), "The catalog contains no command rows")
            for _, row in ipairs({ first:GetParent():GetChildren() }) do
                for _, label in ipairs({ row:GetRegions() }) do
                    local syntax, description = label:GetText():match("^|c%x%x%x%x%x%x%x%x(/.-)|r\n(.+)$")
                    if syntax then
                        syntax = syntax:gsub("||", "|")
                        assert(description ~= "", syntax .. " needs a description")
                        assert(not previous or previous < syntax, syntax .. " is duplicated or out of order")
                        rows[syntax] = row
                        local name = syntax:match("^/wild (%l+)")
                        if name then commandNames[name] = true end
                        previous = syntax
                    end
                end
            end
            for _, syntax in ipairs({
                "/wbar", "/wild", "/wild help", "/wild bank warband on|off", "/wild casts unlock",
                "/wild containers default [on|off]", "/wild speed [on|off]",
                "/wild delay mailbatch [<seconds>]", "/wild inbox delete [all|selected]", "/wild log",
                "/wild find [<name|itemID>]", "/wild search [<name|itemID>]", "/wild itemsearch [on|off|lock|unlock]",
                "/wild trace filter [<text>]",
            }) do
                assert(rows[syntax], "Missing catalog row: " .. syntax)
            end
            for feature in pairs(Wild.FEATURES) do
                assert(commandNames[feature], "Missing feature command: " .. feature)
            end
            env.SlashCmdList.WILD("native commands")
            Equal(Window(state), window)
            local toggles = 0
            Wild.ToggleDungeonBar = function() toggles = toggles + 1 end
            env.SlashCmdList.WILDDUNGEONBAR("")
            Equal(toggles, 1, "The listed /wbar shortcut still toggles the bar")
            Wild.OpenNativeSettings("Commands")
            local messageCount = #state.messages
            rows["/wild inbox delete [all|selected]"]:Click()
            local input = assert(env.GetCurrentKeyBoardFocus())
            Equal(input:GetText(), "/wild inbox delete [all|selected]")
            assert(FindChild(state, window, function(frame) return frame == input end))
            rows["/wild reset"]:Click()
            Equal(input:GetText(), "/wild reset")
            Equal(#state.messages, messageCount, "Selecting syntax does not report a clipboard copy")
            Button(state, "Speed"):Click()
            Equal(input:HasFocus(), false)
            Equal(input:IsVisible(), false)
            Same(Wild.db, saved)
        end
    end },
    { "command icons and command hints are absent from configuration controls", function()
        local Wild, state, env = NewEnvironment()
        Open(state, "Volume")
        Equal(FindButton(state, "/"), nil)
        local _, input = Number(state, "Auto-hide timeout (seconds)")
        input:GetScript("OnEnter")(input)
        assert(env.GameTooltip.line:find("seconds", 1, true))
        assert(not env.GameTooltip.line:find("/wild", 1, true), "Keep command syntax in the Commands page")
        local volume = Wild.CreateSettingsCanvas("Volume")
        Equal(FindChild(state, volume, function(frame) return frame.kind == "Button" and frame:GetText() == "/" end), nil)
    end },
    { "Retail navigation lists every page without creating the editors or changing saved choices", function()
        local Wild, state = NewEnvironment({ speed = { enabled = false } })
        local saved = Copy(Wild.db)
        Open(state)
        for _, page in ipairs({
            "Wild", "Commands", "LFG", "Center Circle", "Speed", "Cast History", "Advanced", "Loot", "Dialog Key",
            "Events", "Darkmoon Faire", "Saltheril's Soiree", "Containers", "Item Search", "Auction House",
            "Crafting Orders", "Mail", "Quests", "Gossip", "Tooltips", "Delve", "Volume", "Durability",
            "Intent Rules", "Actors", "Character", "Dungeon Bar", "Auto-Reply", "Container List", "Error Text",
        }) do
            assert(Button(state, page))
        end
        Equal(next(state.creates), nil)
        Same(Wild.db, saved)
        Equal(state.speedUpdates, 0)
        Equal(state.circleUpdates, 0)
    end },
    { "opening settings is deferred until saved variables are available", function()
        local Wild, state = NewEnvironment()
        local saved = Wild.db
        Wild.db = nil
        Equal(Wild.OpenSettings(), false)
        Equal(Window(state), nil)
        Wild.db = saved
        Open(state)
        assert(Checkbox(state, "Include reagent bag"))
    end },
    { "item search opens in a separate window, lists all items, and retains hover details when filtered", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local enabled = mode == "retail"
            local Wild, state, env, Fire, Load = NewEnvironment({ tooltip = { enabled = enabled } }, nil, mode)
            env.Enum.BagIndex = {}
            env.Enum.TooltipDataType = { Item = 0 }
            env.time = function() return 100 end
            env.C_Item.GetItemNameByID = function(itemID) if itemID == 100 then return "Test armor" end end
            env.C_Item.GetItemIconByID = function(itemID) if itemID == 100 then return 134400 end end
            env.C_Item.GetItemInfoInstant = function() end
            InstallItemSearchList(env)
            local tooltip = env.CreateFrame("GameTooltip")
            tooltip:Hide()
            env.GameTooltip = tooltip
            local postItem
            env.TooltipDataProcessor = { AddTooltipPostCall = function(_, callback) postItem = callback end }
            function tooltip:SetOwner(owner) self.owner = owner end
            function tooltip:GetOwner() return self.owner end
            function tooltip:IsOwned(owner) return self.owner == owner end
            function tooltip:SetHyperlink(link)
                self.link = link
                postItem(self, { hyperlink = link })
            end
            function tooltip:SetItemByID(itemID)
                self.itemID = itemID
                postItem(self, { id = itemID })
            end

            Load("Tooltip.lua")
            Fire("ADDON_LOADED", "Wild")
            local link = "|cff0070dd|Hitem:100::::::::90:::::1:1001|h[Test armor]|h|r"
            Wild.GetClientData().datastore.characters["Alt-Realm"] = { bank = {
                { itemID = 100, link = mode == "retail" and link or nil, count = 3 },
                { itemID = 200, name = "Test reagent", icon = 134401, count = 7 },
            } }
            if not enabled then
                tooltip:SetOwner(env.CreateFrame("Button"))
                tooltip:SetItemByID(100)
                Equal(env.WildTooltipFrame, nil, "Normal tooltips still respect the disabled setting")
                tooltip.itemID = nil
            end

            Load("ItemSearch.lua")
            Load("Settings.lua")
            env.SlashCmdList.WILD("find")
            Equal(env.SettingsPanel:IsShown(), false, "Item search does not open Settings")
            local search = assert(FindChild(state, env.UIParent, function(frame)
                return frame.kind == "EditBox" and frame:IsVisible()
            end), "Expected a search box in the item window")
            local window = search
            while window:GetParent() ~= env.UIParent do window = window:GetParent() end
            local function FindVisibleResult(itemID, match)
                return FindChild(state, window, function(frame)
                    if not frame:IsVisible() or not frame:GetScript("OnEnter") then return end
                    local matchesID
                    for _, region in ipairs({ frame:GetRegions() }) do
                        matchesID = matchesID or region:GetText() == "ID: " .. itemID
                    end
                    return matchesID and (not match or match(frame))
                end)
            end
            assert(FindVisibleResult(100), "Show armor before any search text is entered")
            assert(FindVisibleResult(200), "Show reagents before any search text is entered")

            search:SetText("ARMOR")
            Equal(FindVisibleResult(200), nil, "A filter hides unrelated items")
            assert(FindVisibleResult(100), "A name displayed in the list can be found by name")
            search:SetText("100")
            Equal(FindVisibleResult(200), nil, "An ID filter hides unrelated items")
            local row = assert(FindVisibleResult(100, function(frame)
                local icon, name
                for _, region in ipairs({ frame:GetRegions() }) do
                    icon = icon or region.texture == 134400
                    name = name or region:GetText() == "Test armor"
                end
                return icon and name
            end), "Expected a visible search result with the item icon, name, and ID")
            row:GetScript("OnEnter")(row)
            Equal(tooltip:IsShown(), true)
            Equal(tooltip.link, mode == "retail" and link or nil)
            Equal(tooltip.itemID, mode == "forever" and 100 or nil)

            local locationTip = assert(env.WildTooltipFrame)
            Equal(locationTip:IsShown(), true)
            local text = {}
            for _, region in ipairs({ locationTip:GetRegions() }) do text[region:GetText()] = true end
            assert(text.Alt and text.Bank and text["3"], "Expected the character, storage location, and quantity")
            Equal(Wild.GetSetting("tooltip.enabled"), enabled)
            Equal(Wild.GetSetting("tooltip.lines.crossCharCount"), "never")

            search:SetText("no matching item")
            Equal(row:IsVisible(), false)
            Equal(tooltip:IsShown(), false, "Do not leave a tooltip for a result that is no longer shown")
            Equal(locationTip:IsShown(), false)
            search:SetText("")
            assert(FindVisibleResult(100) and FindVisibleResult(200), "Clearing the filter restores all recorded items")

            local close = assert(FindChild(state, window, function(frame) return frame.template == "UIPanelCloseButton" end))
            close:Click()
            Equal(window:IsShown(), false)

            env.SlashCmdList.WILD("itemsearch on")
            env.SlashCmdList.WILD("itemsearch lock")
            local launcher = assert(FindItemSearchLauncher(env, state), "Expected a magnifying-glass launcher")
            launcher:Click("LeftButton")
            Equal(window:IsShown(), true, "A locked launcher still opens Item Search")
            Equal(env.SettingsPanel:IsShown(), false)
        end
    end },
    { "item browsing loads details on scroll without applying old results to a reused row", function()
        local browser = NewColdItemSearch("retail", 3)
        browser.Update()
        Same(browser.requests, { 100 })
        assert(HasRegionText(assert(browser.Row()), "ID: 100"))

        browser.list:ScrollToEnd()
        browser.Update()
        Same(browser.requests, { 100, 300 })
        browser.Complete(100, "Warm armor", 134400)
        browser.Update()
        local row = assert(browser.Row())
        assert(HasRegionText(row, "ID: 300"))
        assert(not HasRegionText(row, "Warm armor"), "A late result must not change a reused row")
        browser.Complete(300, "Cold reagent", 134401)
        browser.Update()
        assert(HasRegionText(row, "Cold reagent"), "Update the name without waiting for another scroll")
        local hasIcon
        for _, region in ipairs({ row:GetRegions() }) do hasIcon = hasIcon or region.texture == 134401 end
        assert(hasIcon, "Update the icon when WoW loads it")
        Same(browser.requests, { 100, 300 })
    end },
    { "item name search includes previously uncached items outside the visible rows", function()
        local browser = NewColdItemSearch("forever", 3)
        browser.search:SetText("armor")
        browser.Update()
        assert(HasRegionText(browser.panel, "Loading item names..."))
        Equal(browser.Row(), nil)
        Equal(#browser.requests, 3)

        browser.search:SetText("REAGENT")
        browser.Complete(100, "Warm armor")
        browser.Update()
        Equal(browser.Row(), nil, "Ignore names that match only the previous filter")
        browser.Complete(300, "Cold reagent", 134401)
        browser.Update()
        assert(HasRegionText(assert(browser.Row()), "Cold reagent"))
        assert(HasRegionText(browser.Row(), "ID: 300"))
        Equal(#browser.requests, 3, "Do not request the same item again when the filter changes")
    end },
    { "search loads item details for every match, not just the current page", function()
        local names, remaining = { [1700] = "Potion" }, {}
        for index = 1, 16 do
            local id = index * 100
            names[id] = string.format("Armor %02d", index)
            remaining[id] = true
        end
        local browser = NewColdItemSearch("retail", 17, names)
        browser.search:SetText("armor")
        browser.Update()
        assert(HasRegionText(assert(browser.Row()), "Armor 01"))
        for index = 1, 16 do
            local id = assert(browser.requests[index], "Load all matches without requiring a scroll")
            assert(remaining[id], "Do not request nonmatches or duplicate requests")
            remaining[id] = nil
            browser.Complete(id, names[id])
            browser.Update()
        end
        Equal(#browser.requests, 16)
        assert(HasRegionText(assert(browser.Row()), "Armor 01"), "Loading other pages does not move the visible list")
    end },
    { "item name search bounds outstanding requests and continues after a timeout", function()
        local browser = NewColdItemSearch("retail", 20)
        browser.search:SetText("reagent")
        browser.Update()
        local count = #browser.requests
        assert(count > 0 and count <= 12, "Start a bounded number of requests")
        assert(browser.timers[1], "An unanswered request needs a safety timeout")
        browser.timers[1].callback()
        browser.Update()
        Equal(#browser.requests, count + 1, "A timeout frees room for the next request")

        browser.panel:Hide()
        local afterClose = #browser.requests
        for index = 2, afterClose do browser.Complete(browser.requests[index]) end
        browser.Update()
        Equal(#browser.requests, afterClose, "Do not load more items after the window closes")
    end },
    { "the item search launcher is optional and keeps its drag position and lock after reload", function()
        local function LogInWithItemSearch(state, Load)
            local first = #state.frames + 1
            Load("ItemSearch.lua")
            for index = first, #state.frames do
                local frame = state.frames[index]
                if frame.events.PLAYER_ENTERING_WORLD then
                    frame:GetScript("OnEvent")(frame, "PLAYER_ENTERING_WORLD")
                end
            end
        end
        for _, mode in ipairs({ "retail", "forever" }) do
            local Wild, state, env, _, Load = NewEnvironment(nil, nil, mode)
            env.GameTooltip = { IsOwned = function() return false end }
            LogInWithItemSearch(state, Load)
            Equal(FindItemSearchLauncher(env, state), nil)

            Open(state, "Item Search")
            SetChecked(Checkbox(state, "Show Item Search button"), true)
            Button(state, "Close"):Click()
            local launcher = assert(FindItemSearchLauncher(env, state))
            launcher:Click("RightButton")
            assert(VisibleText(state, "Item Search"))
            Equal(launcher.dragButton, "LeftButton")
            launcher:GetScript("OnMouseDown")(launcher, "LeftButton")
            launcher:GetScript("OnDragStart")(launcher)
            Equal(launcher.moving, true)
            launcher:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 120, -48)
            launcher:GetScript("OnDragStop")(launcher)
            Equal(launcher.moving, false)
            local opened = 0
            Wild.OpenItemSearch = function() opened = opened + 1 end
            launcher:Click("LeftButton")
            Equal(opened, 0, "The release that stopped the drag must not open the window")
            launcher:GetScript("OnMouseDown")(launcher, "LeftButton")
            launcher:Click("LeftButton")
            Equal(opened, 1, "The next click opens the window")

            SetChecked(Checkbox(state, "Lock button position"), true)
            Equal(launcher.dragButton, nil)
            local saved = Copy(Wild.db)
            env.SlashCmdList.WILD("itemsearch off")
            Equal(FindItemSearchLauncher(env, state), nil)

            local restoredWild, restored, client, _, Restore = NewEnvironment(saved, nil, mode)
            LogInWithItemSearch(restored, Restore)
            local restoredLauncher = assert(FindItemSearchLauncher(client, restored))
            local point, relativeTo, relativePoint, x, y = restoredLauncher:GetPoint()
            Equal(point, "TOPLEFT")
            Equal(relativeTo, client.UIParent)
            Equal(relativePoint, "TOPLEFT")
            Equal(x, 120)
            Equal(y, -48)
            Equal(restoredLauncher.dragButton, nil)
            client.SlashCmdList.WILD("itemsearch unlock")
            Equal(restoredWild.GetSetting("itemSearch.locked"), false)
            Equal(restoredLauncher.dragButton, "LeftButton")
        end
    end },
    { "feature controls and slash commands share saved settings and update functions", function()
        local Wild, state = NewEnvironment()
        Open(state, "Speed")
        local speed = Checkbox(state, "Show speed indicator")
        SetChecked(speed, true)
        Equal(Wild.IsFeatureEnabled("speed"), true)
        Equal(state.speedUpdates, 1)
        Wild.HandleSlashCommand("speed off")
        Equal(speed:GetChecked(), false)
        Equal(state.speedUpdates, 2)
    end },
    { "the intent bypass key defaults to Shift and shares its value with the slash command", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local Wild, state = NewEnvironment(nil, nil, mode)
            Open(state)
            local key = RowControl(state, "Intent rule bypass key", "DropdownButton")
            Equal(key:GetText(), "Shift")
            FindMenuEntry(key:GenerateMenu(), "NONE"):Pick()
            Equal(Wild.GetSetting("intentBypassModifier"), "NONE")
            Wild.HandleSlashCommand("intents bypass alt")
            Equal(key:GetText(), "Alt")
            Wild.HandleSlashCommand("intents bypass shift extra")
            Equal(key:GetText(), "Alt")
            Wild.HandleSlashCommand("intents bypass bogus")
            Equal(key:GetText(), "Alt")
            assert(state.messages[#state.messages]:find("Shift, Ctrl, Alt, or None", 1, true))
            Wild.HandleSlashCommand("intents bypass")
            assert(state.messages[#state.messages]:find("ALT", 1, true))
            Button(state, "Defaults"):Click()
            Equal(key:GetText(), "Shift")
            local _, restored = NewEnvironment({ intentBypassModifier = "NONE" }, nil, mode)
            Open(restored)
            Equal(RowControl(restored, "Intent rule bypass key", "DropdownButton"):GetText(), "None")
        end
    end },
    { "volume timeout controls share precise saved values with slash commands and API changes", function()
        local Wild, state = NewEnvironment()
        Open(state, "Volume")
        local slider, input = Number(state, "Auto-hide timeout (seconds)")
        Equal(input:GetText(), "5")
        slider:SetValue(2.5)
        Equal(Wild.GetSetting("volumeControl.autoHideDelay"), 2.5)
        Equal(state.volumeUpdates, 1)
        Wild.HandleSlashCommand("volume timeout 90.25")
        Equal(input:GetText(), "90.25", "Refresh must preserve values above the slider range")
        Wild.SetSetting("volumeControl.autoHideDelay", 0)
        Equal(input:GetText(), "0")
        Button(state, "Defaults"):Click()
        Equal(Wild.GetSetting("volumeControl.autoHideDelay"), 5)
        Equal(input:GetText(), "5")
        Equal(Wild.IsFeatureEnabled("volume"), false, "The timeout is editable before enabling volume")
        SetChecked(Checkbox(state, "Enable Volume Button"), true)
        Equal(Wild.IsFeatureEnabled("volume"), true)
    end },
    { "the volume timeout saves inline fractions and rejects negative input", function()
        local Wild, state = NewEnvironment()
        Open(state, "Volume")
        local slider, input = Number(state, "Auto-hide timeout (seconds)")
        Enter(input, "90.25")
        Equal(Wild.GetSetting("volumeControl.autoHideDelay"), 90.25)
        Equal(slider:GetValue(), 30)
        Equal(input:GetText(), "90.25")
        Equal(input:HasFocus(), false)
        Enter(input, "-1")
        Equal(Wild.GetSetting("volumeControl.autoHideDelay"), 90.25)
        Equal(input:HasFocus(), true)
        assert(state.messages[#state.messages]:find("0 or greater", 1, true))
    end },
    { "the volume canvas edits the same timeout without overwriting focused text on refresh", function()
        local Wild, state = NewEnvironment()
        local panel = Wild.CreateSettingsCanvas("Volume")
        panel:OnRefresh()
        local input = assert(FindChild(state, panel, function(frame) return frame.kind == "EditBox" end))
        input:SetText("2.75")
        input:SetFocus()
        panel:OnRefresh()
        Equal(input:GetText(), "2.75")
        input.scripts.OnEnterPressed(input)
        Equal(Wild.GetSetting("volumeControl.autoHideDelay"), 2.75)
        Wild.SetSetting("volumeControl.autoHideDelay", 0)
        panel:OnRefresh()
        Equal(input:GetText(), "0")
    end },
    { "container controls share persistent defaults and independent per-ID choices", function()
        local Wild, state = NewEnvironment()
        assert(Wild.SetContainerAutoOpen(100, false))
        assert(Wild.SetContainerAutoOpen(200, true))
        local window = Open(state, "Containers")
        local discovery = Checkbox(state, "Auto-open newly discovered containers")
        Equal(discovery:GetChecked(), false)
        SetChecked(discovery, true)
        Equal(Wild.db.containers.autoOpenNew, true)
        Button(state, "Edit Container List"):Click()
        local function Container(itemID)
            return assert(FindChild(state, window, function(frame)
                return frame:IsVisible() and frame.kind == "CheckButton" and frame.itemID == itemID
            end))
        end
        assert(VisibleText(state, "Container List"))
        Equal(Container(100):GetChecked(), false)
        Equal(Container(200):GetChecked(), true)
        SetChecked(Container(100), true)
        Equal(Wild.GetSetting("containers.items.100"), true)
        Wild.HandleSlashCommand("containers 200 off")
        Equal(Container(200):GetChecked(), false)
        Wild.HandleSlashCommand("containers add 300")
        Equal(Container(300):GetChecked(), false, "A visible container list includes manually added IDs")
        local saved = Copy(Wild.db)
        Wild.NotifySettingsChanged("containers.items")
        Same(Wild.db, saved)
    end },
    { "manual container ID entry adds disabled exceptions even when the default opens", function()
        local Wild, state, env = NewEnvironment({ containers = { autoOpenNew = true } })
        for index, page in ipairs({ "Containers", "Container List" }) do
            Open(state, page)
            Button(state, "Add by Item ID"):Click()
            local input = assert(env.GetCurrentKeyBoardFocus())
            local id = 100 * index
            input:SetText(tostring(id))
            Button(state, "Add"):Click()
            Equal(Wild.GetSetting("containers.items." .. id), false)
            Equal(input:IsVisible(), false)
        end
        Button(state, "Add by Item ID"):Click()
        local input = assert(env.GetCurrentKeyBoardFocus())
        Enter(input, "invalid")
        Equal(input:HasFocus(), true)
        Equal(#Wild.GetContainers(), 2)
        assert(state.messages[#state.messages]:find("ID", 1, true))
    end },
    { "adding a cached container ID refreshes the visible list immediately", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local Wild, state, env = NewEnvironment({ containers = { autoOpenNew = true } }, nil, mode)
            assert(Wild.SetContainerAutoOpen(100, true))
            Open(state, "Container List")
            local existing = assert(Checkbox(state, "Item 100 (ID 100)"))
            Equal(existing:GetChecked(), true)
            for _, itemID in ipairs({ 200, 100 }) do
                Button(state, "Add by Item ID"):Click()
                Enter(assert(env.GetCurrentKeyBoardFocus()), itemID)
                local label = ("Item %d (ID %d)"):format(itemID, itemID)
                local row = assert(Checkbox(state, label), "Missing row for " .. itemID)
                Equal(row:GetChecked(), false)
                Equal(Wild.GetSetting("containers.items." .. itemID), false)
            end
        end
    end },
    { "container labels refresh loaded names without changing saved choices or focused ID input", function()
        local Wild, state, env = NewEnvironment()
        env.C_Item.GetItemInfo = function() end
        Wild.SetContainerAutoOpen(100, false)
        local window = Open(state, "Container List")
        Button(state, "Add by Item ID"):Click()
        local input = assert(env.GetCurrentKeyBoardFocus())
        input:SetText("234")
        local checkbox = assert(FindChild(state, window, function(frame) return frame.itemID == 100 end))
        env.C_Item.GetItemInfo = function() return "Loaded container" end
        local saved = Copy(Wild.db)
        Wild.NotifySettingsChanged("containers.items")
        assert(checkbox.Text:GetText():find("Loaded container", 1, true))
        Equal(input:GetText(), "234")
        Equal(input:HasFocus(), true)
        Button(state, "Containers"):Click()
        Equal(input:HasFocus(), false)
        Equal(input:IsVisible(), false)
        Same(Wild.db, saved)
    end },
    { "container page defaults preserve discovered IDs and do not change opening choices", function()
        local Wild, state = NewEnvironment({ containers = { autoOpenNew = true } })
        assert(Wild.SetContainerAutoOpen(100, true))
        assert(Wild.SetContainerAutoOpen(200, false))
        Open(state, "Containers")
        Button(state, "Defaults"):Click()
        Equal(Wild.db.containers.autoOpenNew, false)
        Equal(Wild.GetSetting("containers.items.100"), true)
        Equal(Wild.GetSetting("containers.items.200"), false)
        Equal(#Wild.GetContainers(), 2)
        Wild.ResetSettings()
        Equal(#Wild.GetContainers(), 0)
        Wild.SetContainerAutoOpen(100, false)
        Equal(Wild.GetSetting("containers.items.100"), false)
    end },
    { "mail browser settings and slash commands share the saved choice", function()
        local Wild, state = NewEnvironment()
        Open(state, "Mail")
        local setting = assert(Checkbox(state, "Use Wild mailbox"))
        Equal(setting:GetChecked(), false)
        SetChecked(setting, true)
        Equal(Wild.IsFeatureEnabled("inbox"), true)
        Equal(state.inboxUpdates, 1)
        Wild.HandleSlashCommand("inbox off")
        Equal(setting:GetChecked(), false)
    end },
    { "the mail sort dropdown and its command change the same saved order", function()
        local Wild, state = NewEnvironment()
        Open(state, "Mail")
        local sort = RowControl(state, "Attachment sort order", "DropdownButton")
        local menu = sort:GenerateMenu()
        Equal(FindMenuEntry(menu, "inbox"):IsSelected(), true)
        FindMenuEntry(menu, "sender"):Pick()
        Equal(Wild.GetSetting("mail.inboxSort"), "sender")
        Equal(Wild.IsFeatureEnabled("inbox"), false, "Sorting does not enable the browser")

        Wild.HandleSlashCommand("inbox sort size")
        Equal(FindMenuEntry(sort:GenerateMenu(), "size"):IsSelected(), true)
        Wild.HandleSlashCommand("inbox sort invalid")
        Equal(Wild.GetSetting("mail.inboxSort"), "size")
        assert(state.messages[#state.messages]:find("inbox, name, sender, or size", 1, true))
        Button(state, "Defaults"):Click()
        Equal(FindMenuEntry(sort:GenerateMenu(), "inbox"):IsSelected(), true)
    end },
    { "outgoing mail automation is a separate opt-in setting", function()
        local Wild, state = NewEnvironment()
        Open(state, "Mail")
        local autoSend = assert(Checkbox(state, "Run Mail rules on open"))
        Equal(autoSend:GetChecked(), false)
        SetChecked(autoSend, true)
        Equal(Wild.GetSetting("mail.autoSend"), true)
        Equal(Wild.GetSetting("mail.autoOpen"), false)
        Wild.HandleSlashCommand("mail autosend off")
        Equal(autoSend:GetChecked(), false)
    end },
    { "gold-only collection and cleanup are independent opt-in mail settings", function()
        local Wild, state = NewEnvironment()
        Open(state, "Mail")
        local autoGold = Checkbox(state, "Collect only gold on open")
        local deleteAfterGold = Checkbox(state, "Delete mail after collecting gold")
        Equal(autoGold:GetChecked(), false)
        Equal(deleteAfterGold:GetChecked(), false)
        SetChecked(autoGold, true)
        Equal(Wild.IsFeatureEnabled("mailgold"), true)
        Equal(Wild.IsFeatureEnabled("mail"), false)
        Equal(deleteAfterGold:GetChecked(), false)
        Wild.HandleSlashCommand("mail deletegoldmail on")
        Equal(deleteAfterGold:GetChecked(), true)
        Wild.HandleSlashCommand("mail gold off")
        Equal(autoGold:GetChecked(), false)
        Equal(deleteAfterGold:GetChecked(), true)
    end },
    { "keeping unread empty mail is configurable from settings and chat", function()
        local Wild, state = NewEnvironment()
        Open(state, "Mail")
        local keepUnread = Checkbox(state, "Keep unread mail when deleting empty mail")
        Equal(keepUnread:GetChecked(), false)
        SetChecked(keepUnread, true)
        Equal(Wild.GetSetting("mail.keepUnread"), true)
        Wild.HandleSlashCommand("inbox keepunread off")
        Equal(keepUnread:GetChecked(), false)
    end },
    { "the Error Text list and slash commands edit the same saved rules", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local Wild, state, env, _, Load = NewEnvironment({
                errorText = {
                    custom = { ["A new error."] = { hidden = false, id = 9000, discovered = true } },
                    recent = { { text = "A new error.", id = 9000 } },
                },
            }, nil, mode)
            env._G = env
            env.LE_GAME_ERR_INV_FULL, env.ERR_INV_FULL = 3, "Inventory is full."
            env.LE_GAME_ERR_QUEST_COMPLETE_S, env.ERR_QUEST_COMPLETE_S = 4, "%s completed."
            local keys = { [3] = "ERR_INV_FULL", [4] = "ERR_QUEST_COMPLETE_S" }
            env.GetGameMessageInfo = function(id) return keys[id] end
            local GetList = InstallItemSearchList(env, 1)
            Load("ErrorText.lua")
            Wild.InitializeErrorText()
            Load("Settings.lua")
            Wild.HandleSlashCommand("errors")
            local panel = assert(Window(state))
            local search = FindChild(state, panel, function(frame) return frame.template == "SearchBoxTemplate" end)
            local function CheckEntry(filter, checked)
                search:SetText(filter)
                local checkbox
                GetList():ForEachFrame(function(row)
                    checkbox = FindChild(state, row, function(frame) return frame.kind == "CheckButton" end)
                end)
                assert(checkbox, "No row for " .. filter)
                Equal(checkbox:GetChecked(), checked, filter)
                return checkbox
            end

            local known = CheckEntry("Inventory is full", true)
            known:SetChecked(false)
            known:Click()
            Equal(Wild.GetErrorMessages("ERR_INV_FULL")[1].hidden, false)
            Wild.HandleSlashCommand("errors hide 3")
            CheckEntry("ERR_INV_FULL", true)
            CheckEntry("ERR_QUEST_COMPLETE_S", false)
            Wild.HandleSlashCommand("errors hide 4")
            CheckEntry("ERR_QUEST_COMPLETE_S", true)

            CheckEntry("9000", false)
            local log = FindChild(state, panel, function(frame) return frame.template == "InputScrollFrameTemplate" end).EditBox
            Equal(log:GetText(), "A new error.  (ID 9000)")
            local input = FindChild(state, panel, function(frame) return frame.template == "InputBoxInstructionsTemplate" end)
            input:SetText("Custom text with  two spaces")
            input:GetScript("OnEnterPressed")(input)
            CheckEntry("Custom text", true)
            Wild.HandleSlashCommand("errors show Custom text with  two spaces")
            CheckEntry("Custom text", false)
            Wild.HandleSlashCommand("errors show ERR_INV_FULL")
            Button(state, "Defaults"):Click()
            CheckEntry("Inventory is full", true)
            CheckEntry("ERR_QUEST_COMPLETE_S", false)
            CheckEntry("Custom text", false)
            Equal(log:GetText(), "A new error.  (ID 9000)", "Keep history when resetting built-in choices")
        end
    end },
    { "general loot roll confirmation is a separate opt-in in both clients", function()
        for _, mode in ipairs({ "retail", "forever" }) do
            local Wild, state = NewEnvironment(nil, nil, mode)
            Open(state, "Loot")
            local confirm = Checkbox(state, "Auto-confirm loot roll binding prompts")
            Equal(confirm:GetChecked(), false)
            SetChecked(confirm, true)
            Equal(Wild.IsFeatureEnabled("lootconfirm"), true)
            Equal(Wild.IsFeatureEnabled("scourgeconfirm"), false)
            Wild.HandleSlashCommand("lootconfirm off")
            Equal(confirm:GetChecked(), false)
        end
    end },
    { "the Forever loot checkbox and command share the enabled Scourgestone roll setting", function()
        local Wild, state = NewEnvironment(nil, nil, "forever")
        Open(state, "Loot")
        local setting = Checkbox(state, "Auto-roll on Corruptor's Scourgestones")
        Equal(setting:GetChecked(), true)
        SetChecked(setting, false)
        Equal(Wild.IsFeatureEnabled("scourgeroll"), false)
        Wild.HandleSlashCommand("scourgeroll on")
        Equal(setting:GetChecked(), true)
        Wild.HandleSlashCommand("scourgeroll off")
        Equal(setting:GetChecked(), false)
        Button(state, "Defaults"):Click()
        Equal(setting:GetChecked(), true)

        local retail, retailState = NewEnvironment(nil, nil, "retail")
        Open(retailState, "Loot")
        Equal(Checkbox(retailState, "Auto-roll on Corruptor's Scourgestones"), nil)
        retail.HandleSlashCommand("scourgeroll on")
        Equal(retail.IsFeatureEnabled("scourgeroll"), false)
        assert(retailState.messages[#retailState.messages]:find("WoW Forever", 1, true))
    end },
    { "Scourgestone Need confirmation is a separate Forever opt-in", function()
        local Wild, state = NewEnvironment(nil, nil, "forever")
        Open(state, "Loot")
        local confirm = Checkbox(state, "Auto-confirm Scourgestone Need rolls")
        Equal(confirm:GetChecked(), false)
        Wild.HandleSlashCommand("scourgeconfirm on")
        Equal(confirm:GetChecked(), true)
        SetChecked(confirm, false)
        Equal(Wild.IsFeatureEnabled("scourgeconfirm"), false)
        Equal(Wild.IsFeatureEnabled("scourgeroll"), true)

        local retail, retailState = NewEnvironment(nil, nil, "retail")
        Open(retailState, "Loot")
        Equal(Checkbox(retailState, "Auto-confirm Scourgestone Need rolls"), nil)
        retail.HandleSlashCommand("scourgeconfirm on")
        Equal(retail.IsFeatureEnabled("scourgeconfirm"), false)
        assert(retailState.messages[#retailState.messages]:find("WoW Forever", 1, true))
    end },
    { "Soiree controls, slash commands, and generic setters share the opt-in setting", function()
        local Wild, state = NewEnvironment()
        Open(state, "Soiree")
        local advisor = Checkbox(state, "Show Soiree reputation advisor")
        Equal(advisor:GetChecked(), false)
        SetChecked(advisor, true)
        Equal(Wild.IsFeatureEnabled("soiree"), true)
        Equal(state.soireeUpdates, 1)
        Wild.HandleSlashCommand("soiree off")
        Equal(advisor:GetChecked(), false)
        Equal(state.soireeUpdates, 2)
        Wild.SetSetting("soiree.enabled", true)
        Equal(advisor:GetChecked(), true)
        Equal(state.soireeUpdates, 3)
        Button(state, "Defaults"):Click()
        Equal(Wild.IsFeatureEnabled("soiree"), false)
        Equal(state.soireeUpdates, 4)
        Button(state, "Show Advisor Now"):Click()
        Equal(state.soireeShows, 1)
    end },
    { "the Events page links to both helpers without changing their saved choices", function()
        local Wild, state = NewEnvironment({
            darkmoonFaire = { showProfessionHelper = true }, soiree = { enabled = true },
        })
        Open(state, "Events")
        Button(state, "Configure Darkmoon Faire"):Click()
        Equal(Checkbox(state, "Show profession helper"):GetChecked(), true)
        Button(state, "Events"):Click()
        Button(state, "Configure Saltheril's Soiree"):Click()
        Equal(Checkbox(state, "Show Soiree reputation advisor"):GetChecked(), true)
        Equal(Wild.db.darkmoonFaire.showProfessionHelper, true)
        Equal(Wild.db.soiree.enabled, true)
        Equal(state.soireeUpdates, 0, "Opening the page must not toggle a helper")
    end },
    { "event page names and legacy short navigation work through slash commands and public APIs", function()
        local Wild, state = NewEnvironment()
        Wild.HandleSlashCommand("native events")
        assert(VisibleText(state, "Events"))
        Wild.HandleSlashCommand("native darkmoon faire")
        assert(VisibleText(state, "Darkmoon Faire"))
        Wild.HandleSlashCommand("native soiree")
        assert(VisibleText(state, "Saltheril's Soiree"))
        local advisor = Checkbox(state, "Show Soiree reputation advisor")
        Equal(Wild.OpenNativeSettings("Soiree"), true)
        Equal(Checkbox(state, "Show Soiree reputation advisor"), advisor)
        Equal(Wild.OpenSettings("sAlThErIl'S sOiReE"), true)
        Equal(Checkbox(state, "Show Soiree reputation advisor"), advisor)
        Equal(Wild.ToggleSettings("Darkmoon Faire"), true)
        assert(VisibleText(state, "Darkmoon Faire"))
    end },
    { "page defaults keep rules actors and collected data", function()
        local Wild, state = NewEnvironment({ speed = { enabled = true } })
        local intent, actor, character = {}, {}, {}
        Wild.db.intents[1] = intent
        Wild.db.actors.characters.Test = actor
        Wild.GetClientData().datastore.characters.Test = character
        Open(state, "Speed")
        Button(state, "Defaults"):Click()
        Equal(Wild.db.intents[1], intent)
        Equal(Wild.db.actors.characters.Test, actor)
        Equal(Wild.GetClientData().datastore.characters.Test, character)
        Equal(Wild.db.speed.enabled, false)
        Equal(Checkbox(state, "Show speed indicator"):GetChecked(), false)
    end },
    { "setting accessors survive reset replacing nested saved tables", function()
        local Wild, state = NewEnvironment()
        Open(state, "Speed")
        local speed = Checkbox(state, "Show speed indicator")
        local original = Wild.db.speed
        Wild.ResetSettings()
        assert(Wild.db.speed ~= original)
        SetChecked(speed, true)
        Equal(Wild.db.speed.enabled, true)
        Equal(original.enabled, false)
    end },
    { "visible sliders do not overwrite external values with their clamped display values", function()
        local cases = {
            { "Center Circle", "Size", "screenCenterCircleSize", 450, 200 },
            { "Center Circle", "Thickness", "screenCenterCircleThickness", 80, 50 },
            { "Center Circle", "X Offset", "screenCenterCircleOffsetX", 750, 500 },
            { "Center Circle", "Y Offset", "screenCenterCircleOffsetY", -800, -500 },
            { "Advanced", "Rule delay", "advanced.ruleDelay", 1.5, 1 },
        }
        for _, case in ipairs(cases) do
            local Wild, state = NewEnvironment()
            local page, label, key, saved, clamped = unpack(case)
            Open(state, page)
            local slider, input = Number(state, label)
            Wild.SetSetting(key, saved)
            Equal(Wild.GetSetting(key), saved, "Refreshing must not save the slider's visual clamp")
            Equal(slider:GetValue(), clamped)
            Equal(input:GetText(), tostring(saved), "The field keeps the actual saved value")
        end
    end },
    { "slash commands preserve large circle size and offsets while sliders are visible", function()
        local Wild, state = NewEnvironment()
        Open(state, "Center Circle")
        local slider, size = Number(state, "Size")
        local _, x = Number(state, "X Offset")
        local _, y = Number(state, "Y Offset")
        Wild.HandleSlashCommand("circle size 450")
        Wild.HandleSlashCommand("circle offset 750 -800")
        Equal(Wild.db.screenCenterCircleSize, 450)
        Equal(size:GetText(), "450")
        Equal(Wild.db.screenCenterCircleOffsetX, 750)
        Equal(Wild.db.screenCenterCircleOffsetY, -800)
        Equal(x:GetText(), "750")
        Equal(y:GetText(), "-800")
        slider:SetValue(125)
        Equal(Wild.db.screenCenterCircleSize, 125, "Physical slider changes still save normally")
    end },
    { "canvas exact-value input preserves large sizes with a visible slider", function()
        local Wild, state = NewEnvironment()
        Open(state, "Center Circle")
        local displayed, exact = Number(state, "Size")
        local panel = Wild.CreateSettingsCanvas("Center Circle")
        panel:OnRefresh()
        local slider = FindChild(state, panel, function(frame)
            return frame.kind == "Slider" and frame.minimum == 1 and frame.maximum == 200
        end)
        local input = FindChild(state, panel, function(frame)
            return frame.kind == "EditBox" and frame.point and frame.point[2] == slider
        end)
        assert(input)
        input:SetText("450")
        input:SetFocus()
        input.scripts.OnEnterPressed(input)
        Equal(Wild.db.screenCenterCircleSize, 450)
        Equal(displayed:GetValue(), 200)
        Equal(exact:GetText(), "450")
        Equal(input:GetText(), "450")
    end },
    { "controls stay editable while their features are disabled", function()
        local Wild, state = NewEnvironment({ quests = { autoAccept = false, acceptDaily = true } })
        Open(state, "Center Circle")
        local slider, input = Number(state, "Size")
        Equal(slider:IsEnabled(), true)
        Equal(input:IsEnabled(), true)
        Enter(input, 75)
        Equal(Wild.db.screenCenterCircleSize, 75)
        Equal(Wild.db.screenCenterCircle, false)
        Open(state, "Quests")
        SetChecked(Checkbox(state, "Daily quests"), false)
        Equal(Wild.db.quests.autoAccept, false)
        Equal(Wild.db.quests.acceptDaily, false)
    end },
    { "canvas and window opacity controls cover zero through one hundred percent", function()
        local Wild, state = NewEnvironment()
        Open(state, "Center Circle")
        local slider, exact = Number(state, "Opacity")
        Equal(slider.minimum, 0)
        Equal(slider.maximum, 100)
        local panel = Wild.CreateSettingsCanvas("Center Circle")
        panel:OnRefresh()
        local opacity = FindChild(state, panel, function(frame)
            return frame.kind == "Slider" and frame.Low:GetText():find("%%")
        end)
        assert(opacity)
        Equal(opacity.minimum, 0)
        Equal(opacity.maximum, 100)
        Equal(opacity.Low:GetText(), "0%")
        Enter(exact, 0)
        panel:OnRefresh()
        Equal(opacity:GetValue(), 0)
        local input = FindChild(state, panel, function(frame)
            return frame.kind == "EditBox" and frame.point and frame.point[2] == opacity
        end)
        assert(input)
        input:SetText("5")
        input:SetFocus()
        input.scripts.OnEnterPressed(input)
        Equal(Wild.db.screenCenterCircleColor.a, 0.05)
        Equal(exact:GetText(), "5%")
        slider:SetValue(100)
        panel:OnRefresh()
        Equal(Wild.db.screenCenterCircleColor.a, 1)
        Equal(opacity:GetValue(), 100)
    end },
    { "Darkmoon settings retain the manual shopping-list action without enabling automation", function()
        local Wild, state = NewEnvironment()
        local shows = 0
        Wild.ShowDarkmoonHelper = function() shows = shows + 1 end
        Open(state, "Darkmoon Faire")
        Button(state, "Show Shopping List Now"):Click()
        Equal(shows, 1)
        Equal(Wild.db.darkmoonFaire.showProfessionHelper, false)
    end },
    { "the color picker restores RGB on cancel without dropping a new opacity", function()
        local Wild, state, env = NewEnvironment()
        local picker, r, g, b
        env.ColorPickerFrame = {
            SetupColorPickerAndShow = function(_, options) picker = options end,
            GetColorRGB = function() return r, g, b end,
        }
        Open(state, "Center Circle")
        local original = Copy(Wild.GetSetting("screenCenterCircleColor"))
        Button(state, "Choose Color"):Click()
        assert(picker)
        Equal(picker.hasOpacity, false)
        r, g, b = 0.25, 0.5, 0.75
        picker.swatchFunc()
        Same(Wild.GetSetting("screenCenterCircleColor"), { r = r, g = g, b = b, a = original.a })
        Wild.SetSetting("screenCenterCircleColor.a", 0.36)
        picker.cancelFunc()
        original.a = 0.36
        Same(Wild.GetSetting("screenCenterCircleColor"), original)
    end },
    { "inline values preserve large sizes and report invalid input without saving", function()
        local Wild, state = NewEnvironment()
        Open(state, "Center Circle")
        local slider, input = Number(state, "Size")
        Enter(input, 450)
        Equal(Wild.db.screenCenterCircleSize, 450)
        Equal(slider:GetValue(), 200)
        Equal(input:GetText(), "450")
        for _, text in ipairs({ "invalid", "", "1e309", "-1e309", "0" }) do
            local saved, messages = Copy(Wild.db), #state.messages
            Enter(input, text)
            Same(Wild.db, saved)
            Equal(input:HasFocus(), true)
            Equal(input:GetText(), text)
            Equal(#state.messages, messages + 1)
            assert(state.messages[#state.messages]:find("number", 1, true))
        end
    end },
    { "inline input keeps percent units rounding and slider updates consistent", function()
        local Wild, state = NewEnvironment()
        Open(state, "Center Circle")
        local opacity, input = Number(state, "Opacity")
        Equal(input:GetText(), "70%")
        input:SetFocus()
        Equal(input:GetText(), "70", "Focus selects the numeric part without its unit")
        input:SetText("37")
        input.scripts.OnEnterPressed(input)
        Equal(Wild.db.screenCenterCircleColor.a, 0.37)
        Equal(opacity:GetValue(), 37)
        Equal(input:GetText(), "37%")
        Enter(input, 28)
        Equal(Wild.db.screenCenterCircleColor.a, 0.28)
        Equal(input:GetText(), "28%")
        opacity:SetValue(100)
        Equal(input:GetText(), "100%")
        input:SetFocus()
        input:SetText("101")
        input.scripts.OnEnterPressed(input)
        Equal(Wild.db.screenCenterCircleColor.a, 1)
        assert(state.messages[#state.messages]:find("0 to 100", 1, true))
        input.scripts.OnEscapePressed(input)
        Open(state, "Advanced")
        local _, delay = Number(state, "Rule delay")
        Enter(delay, 0.34)
        Equal(Wild.db.advanced.ruleDelay, 0.3)
        Equal(delay:GetText(), "0.3")
        Open(state, "Center Circle")
        local _, offset = Number(state, "X Offset")
        Enter(offset, -123.6)
        Equal(Wild.db.screenCenterCircleOffsetX, -124)
        Equal(offset:GetText(), "-124")
    end },
    { "refresh preserves drafts and cancelling shows the current saved value", function()
        local Wild, state = NewEnvironment()
        Open(state, "Center Circle")
        local _, input = Number(state, "Size")
        input:SetFocus()
        input:SetText("120")
        Wild.SetSetting("screenCenterCircleSize", 450)
        Equal(input:GetText(), "120")
        Equal(input:HasFocus(), true)
        Equal(Wild.db.screenCenterCircleSize, 450)
        input.scripts.OnEscapePressed(input)
        Equal(input:GetText(), "450")
        Equal(input:HasFocus(), false)
        Equal(Wild.db.screenCenterCircleSize, 450)
        input:SetFocus()
        input:SetText("150")
        input:ClearFocus()
        Equal(input:GetText(), "450", "Focus loss cancels a draft instead of saving it")
        Equal(Wild.db.screenCenterCircleSize, 450)
        input:SetFocus()
        input:SetText("175")
        Button(state, "Speed"):Click()
        Equal(input:HasFocus(), false)
        Equal(input:GetText(), "450")
        Equal(Wild.db.screenCenterCircleSize, 450)
        Button(state, "Close"):Click()
        Wild.SetSetting("screenCenterCircleSize", 600)
        Open(state, "Center Circle")
        Equal(input:GetText(), "600", "Reopening a page displays the current value")
        input:SetFocus()
        input:SetText("200")
        Button(state, "Close"):Click()
        Equal(input:HasFocus(), false)
        Equal(Wild.db.screenCenterCircleSize, 600)
    end },
    { "unconfigured auction and crafting filters preserve their different defaults", function()
        local Wild, state, env = NewEnvironment()
        local rarity = env.Enum.AuctionHouseFilter.RareQuality
        Open(state, "Auction House")
        Equal(Checkbox(state, "Rare Quality"):GetChecked(), false)
        Open(state, "Crafting Orders")
        Equal(Checkbox(state, "Rare Quality"):GetChecked(), true)
        Equal(Wild.db.auctionHouse.filters[rarity], nil)
        Equal(Wild.db.craftingOrders.filters[rarity], nil)
        SetChecked(Checkbox(state, "Rare Quality"), false)
        Equal(Wild.db.craftingOrders.filters[rarity], false)
        Button(state, "Defaults"):Click()
        Equal(Checkbox(state, "Rare Quality"):GetChecked(), true)
        Wild.SetSetting("auctionHouse.filters." .. rarity, true)
        Open(state, "Auction House")
        Equal(Checkbox(state, "Rare Quality"):GetChecked(), true)
        Equal(Wild.GetSetting("auctionHouse.filters." .. rarity), true)
    end },
    { "the main command and native alias open the requested page without toggling the window closed", function()
        local Wild, state = NewEnvironment()
        Wild.HandleSlashCommand("")
        local window = assert(Window(state))
        assert(Checkbox(state, "Include reagent bag"))
        Wild.HandleSlashCommand("   ")
        assert(Checkbox(state, "Include reagent bag"))
        Wild.HandleSlashCommand("native speed")
        assert(Checkbox(state, "Show speed indicator"))
        Wild.HandleSlashCommand("native")
        assert(Checkbox(state, "Include reagent bag"))
        Wild.HandleSlashCommand("native cEnTeR cIrClE")
        assert(Checkbox(state, "Enable Center Circle"))
        Wild.HandleSlashCommand("containers")
        assert(Checkbox(state, "Auto-open newly discovered containers"))
        Equal(Window(state), window)
    end },
    { "existing settings APIs forward to one Wild window", function()
        local Wild, state, env = NewEnvironment()
        local window = Open(state, "Speed")
        assert(VisibleText(state, "Speed"))
        Equal(Wild.ToggleSettings("Loot"), true)
        assert(VisibleText(state, "Loot"))
        Equal(env.SettingsPanel:IsShown(), false)
        Equal(Wild.ToggleSettings(), true)
        assert(Checkbox(state, "Include reagent bag"))
        Wild.OpenNativeSettings("Center Circle")
        Equal(Wild.OpenSettings("missing"), false)
        Equal(Wild.ToggleSettings({}), false)
        assert(VisibleText(state, "Center Circle"))
        Equal(Window(state), window)
    end },
    { "only the Wild window controls settings-open visibility", function()
        local Wild, state, env = NewEnvironment()
        env.SettingsPanel:Show()
        Equal(Wild.settingsVisible == true, false)
        Open(state, "Tooltips")
        Equal(Wild.settingsVisible, true)
        env.SettingsPanel:Hide()
        Equal(Wild.settingsVisible, true)
        Button(state, "Close"):Click()
        Equal(Wild.settingsVisible, false)
    end },
    { "key capture stops on cancellation, navigation, close, and combat", function()
        local Wild, state, env, Fire, Load = NewEnvironment()
        Load("DialogKey.lua")
        local window = Open(state, "Dialog Key")
        local function Capture()
            return FindChild(state, window, function(frame)
                return frame.keyboard and frame:IsVisible()
            end)
        end
        local function StartCapture()
            Button(state, "Capture Key"):Click()
            return assert(Capture())
        end
        Equal(Capture(), nil)
        local receiver = StartCapture()
        receiver:GetScript("OnKeyDown")(receiver, "ESCAPE")
        Equal(Capture(), nil)
        Equal(Wild.GetSetting("dialogKey.key"), "SPACE")
        receiver = StartCapture()
        env.IsControlKeyDown = function() return true end
        receiver:GetScript("OnKeyDown")(receiver, "F3")
        Equal(Capture(), nil)
        Equal(Wild.GetSetting("dialogKey.key"), "CTRL-F3")
        local dropdown = RowControl(state, "Confirmation key", "DropdownButton")
        Equal(dropdown:GetText(), "CTRL-F3")
        local menu = dropdown:GenerateMenu()
        menu.open = true
        StartCapture()
        Button(state, "Speed"):Click()
        Equal(Capture(), nil)
        Equal(menu.open, false)
        Button(state, "Dialog Key"):Click()
        StartCapture()
        Button(state, "Close"):Click()
        Equal(Capture(), nil)
        Equal(Wild.dialogKeyCaptureStop, nil)
        Open(state, "Dialog Key")
        StartCapture()
        state.combat = true
        Fire("PLAYER_REGEN_DISABLED")
        Equal(Capture(), nil)
        Button(state, "Capture Key"):Click()
        Equal(Capture(), nil)
        Equal(Wild.GetSetting("dialogKey.key"), "CTRL-F3")
    end },
    { "global canvas refresh does not eagerly construct editors and revisiting reuses the same instance", function()
        local Wild, state, _, _, Load = NewEnvironment()
        Load("Conditions.lua")
        Open(state)
        Wild.NotifySettingsChanged()
        Equal(next(state.creates), nil)
        Wild.HandleSlashCommand("restock")
        Equal(state.creates["Intent Rules"], 1)
        assert(Button(state, "Add Intent"))
        Equal(FindButton(state, "Defaults"), nil)
        Wild.OpenNativeSettings("Speed")
        Wild.OpenNativeSettings("Intent Rules")
        Equal(state.creates["Intent Rules"], 1)
        Open(state, "Actors")
        Equal(FindButton(state, "Defaults"), nil)
    end },
    { "load-on-demand filters appear without forcing Blizzard UI addons to load", function()
        local _, state, env, Fire = NewEnvironment(nil, true)
        Open(state, "Auction House")
        Equal(Checkbox(state, "Uncollected Only"), nil)
        env.Enum.AuctionHouseFilter = { UncollectedOnly = 0, RareQuality = 7 }
        Fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
        local uncollected = assert(Checkbox(state, "Uncollected Only"))
        Equal(uncollected:GetChecked(), false)
        local count = #state.frames
        Fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
        Equal(#state.frames, count)
        Open(state, "Crafting Orders")
        Equal(Checkbox(state, "Rare Quality"):GetChecked(), true)
    end },
    { "refreshing a real canvas is read-only even when slider display values are clamped", function()
        local Wild, state, _, _, Load = NewEnvironment()
        Load("Settings.lua")
        Wild.db.screenCenterCircleSize = 450
        Wild.db.screenCenterCircleColor.a = 0.373
        local panel = Wild.CreateSettingsCanvas("Center Circle", "Native")
        local saved = Copy(Wild.db)
        panel:OnRefresh()
        Same(Wild.db, saved)
        local slider
        for _, frame in ipairs(state.frames) do
            if frame.kind == "Slider" and frame.minimum == 1 and frame.maximum == 200 then slider = frame end
        end
        assert(slider)
        slider:SetValue(50)
        Equal(Wild.db.screenCenterCircleSize, 50)
    end },
    { "a canvas refresh preserves focused unsaved text", function()
        local Wild, state, _, _, Load = NewEnvironment()
        Load("Settings.lua")
        local panel = Wild.CreateSettingsCanvas("Auto-Reply", "Native")
        panel:OnRefresh()
        local box
        for _, frame in ipairs(state.frames) do
            if frame.kind == "EditBox" and frame.parent and frame.text == Wild.db.autoReply.message then box = frame end
        end
        assert(box)
        box:SetText("Unsaved message")
        box:SetFocus()
        panel:OnRefresh()
        Equal(box:GetText(), "Unsaved message")
        box:ClearFocus()
        Equal(Wild.db.autoReply.message, "Unsaved message")
    end },
    { "explicit canvas defaults replace focused drafts rather than letting them undo the reset", function()
        local Wild, state, _, _, Load = NewEnvironment()
        Load("Settings.lua")
        Wild.OpenNativeSettings("Auto-Reply")
        local box
        for _, frame in ipairs(state.frames) do
            if frame.kind == "EditBox" and frame.text == Wild.db.autoReply.message then box = frame end
        end
        assert(box)
        box:SetText("Unsaved message")
        box:SetFocus()
        Button(state, "Defaults"):Click()
        Equal(Wild.db.autoReply.message, Wild.GetDefaultSetting("autoReply.message"))
        box:ClearFocus()
        Equal(Wild.db.autoReply.message, Wild.GetDefaultSetting("autoReply.message"))
    end },
    { "independent rule editor canvases reject stale saves", function()
        local Wild, state, _, _, Load = NewEnvironment()
        Load("Conditions.lua")
        Load("Settings.lua")
        local intent = { enabled = true, action = "sell", groups = {
            { mode = "include", kind = "items", conditions = { { attr = "item.id", op = "=", value = 123 } } },
        } }
        Wild.db.intents = { intent }
        local first = Wild.CreateSettingsCanvas("Intent Rules")
        local native = Wild.CreateSettingsCanvas("Intent Rules", "Native")
        assert(first ~= native)
        first:OnRefresh()
        native:OnRefresh()
        local add, save
        for _, frame in ipairs(state.frames) do
            if frame.text == "Add Intent" then add = frame end
        end
        assert(add)
        local showEditor
        for index = 1, 20 do
            local name, value = debug.getupvalue(add.scripts.OnClick, index)
            if not name then break end
            if name == "ShowEditor" then showEditor = value end
        end
        assert(showEditor)
        showEditor(1)
        for _, frame in ipairs(state.frames) do
            if frame.text == "Save" then save = frame end
        end
        assert(save)
        local replacement = Copy(intent)
        Wild.db.intents[1] = replacement
        save:Click()
        Equal(Wild.db.intents[1], replacement)
        assert(state.messages[#state.messages]:find("another settings window", 1, true))
    end },
    { "loading settings creates no window until it is requested", function()
        local Wild, state, env, Fire, Load = NewEnvironment()
        Load("Conditions.lua")
        local saved = Copy(Wild.db)
        local frames = #state.frames
        Load("Settings.lua")
        Fire("ADDON_LOADED", "Wild")
        Same(Wild.db, saved)
        Equal(#state.frames, frames)
        Equal(Window(state), nil)
        Equal(#env.UISpecialFrames, 0)
        Equal(next(state.creates), nil)
        Wild.OpenSettings()
        assert(Checkbox(state, "Include reagent bag"))
        Equal(next(state.creates), nil)
    end },
    { "settings controls and editors avoid shared legacy dropdown state", function()
        local Wild, state, env, Fire, Load = NewEnvironment()
        local shared = {}
        env.UIDROPDOWNMENU_MENU_LEVEL = shared
        env.UIDROPDOWNMENU_INIT_MENU = shared
        env.UIDROPDOWNMENU_OPEN_MENU = shared
        env.DropDownList1 = shared
        Load("Conditions.lua")
        Load("Settings.lua")
        Wild.GetGroupedCurrencies = function() return {} end
        local saved = Copy(Wild.db)
        Fire("ADDON_LOADED", "Wild")
        local editors = 0
        for _, page in ipairs({ "Intent Rules", "Actors", "Character", "Dungeon Bar", "Auto-Reply", "Container List" }) do
            Open(state, page)
            assert(VisibleText(state, page))
            Wild.NotifySettingsChanged()
            editors = editors + 1
        end
        Equal(editors, 6)
        for _, page in ipairs({ "LFG", "Mail", "Loot", "Quests", "Dialog Key", "Gossip", "Tooltips" }) do
            Open(state, page)
        end
        local dropdowns = 0
        for _, frame in ipairs(state.frames) do
            if frame.menuGenerator then
                Equal(frame.kind, "DropdownButton")
                Equal(frame.template, "WowStyle1DropdownTemplate")
                frame:GenerateMenu()
                dropdowns = dropdowns + 1
            end
        end
        assert(dropdowns > 0, "Exercise real settings dropdowns")
        Equal(env.UIDROPDOWNMENU_MENU_LEVEL, shared)
        Equal(env.UIDROPDOWNMENU_INIT_MENU, shared)
        Equal(env.UIDROPDOWNMENU_OPEN_MENU, shared)
        Equal(env.DropDownList1, shared)
        Same(Wild.db, saved)
    end },
    { "settings canvas menus preserve every choice and reflect saved values", function()
        for _, namespace in ipairs({ "", "Native" }) do
            local Wild, _, env, _, Load = NewEnvironment()
            Load("Settings.lua")
            Wild.GetGroupedCurrencies = function() return {} end
            local pages = {
                Character = Wild.CreateSettingsCanvas("Character", namespace),
                Quests = Wild.CreateSettingsCanvas("Quests", namespace),
                Gossip = Wild.CreateSettingsCanvas("Gossip", namespace),
                Tooltips = Wild.CreateSettingsCanvas("Tooltips", namespace),
            }
            for _, case in ipairs({
                { "Character", "WildRepCollapseModeDD", "reputationCollapseMode", { "off", "all", "current", "remember" } },
                { "Character", "WildCurrCollapseModeDD", "currencyCollapseMode", { "off", "all", "current", "remember" } },
                { "Quests", "WildQuestToggleDD", "quests.toggleKey", { 1, 2, 3, 4 } },
                { "Gossip", "WildGossipToggleDD", "gossip.toggleKey", { 1, 2, 3, 4 } },
                { "Tooltips", "WildTooltipLineDD_", "tooltip.lines.itemID", { "always", "settings", "shift", "ctrl", "alt", "never" } },
            }) do
                local name = case[2] .. namespace
                if case[1] == "Tooltips" then name = name .. "itemID" end
                local dropdown = assert(env[name])
                local saved = Copy(Wild.db)
                Equal(#dropdown:GenerateMenu().children, #case[4])
                Same(Wild.db, saved)
                for _, value in ipairs(case[4]) do
                    local entry = assert(FindMenuEntry(dropdown:GenerateMenu(), value))
                    Equal(entry:Pick(), env.MenuResponse.CloseAll)
                    Equal(Wild.GetSetting(case[3]), value)
                    Equal(dropdown:GetText(), entry.text)
                    pages[case[1]]:OnRefresh()
                    Equal(dropdown:GetText(), entry.text)
                    for _, candidate in ipairs(dropdown:GenerateMenu().children) do
                        Equal(candidate:IsSelected(), candidate.data == value)
                    end
                end
            end
        end
    end },
    { "Character browses an alt and its confirmed mail without changing settings or the active actor", function()
        local wild, state, env, fire, load = NewEnvironment({ vendorAutoRepair = true })
        local character = "Alt"
        env.UnitName = function() return character end
        env.UnitClass = function() return "Mage", "MAGE" end
        env.UnitLevel = function() return character == "Alt" and 40 or 90 end
        env.UnitRace = function() return "Human", "Human" end
        env.UnitFactionGroup = function() return "Alliance" end
        env.GetAverageItemLevel = function() return 27 end
        env.GetProfessions = function() end
        load("Conditions.lua")
        wild.GetGroupedCurrencies = function() return {} end
        wild.CollectCurrentCharacter()
        character = "Test"
        wild.CollectCurrentCharacter()
        fire("MAIL_SHOW")
        state.sendItem = true
        env.SetSendMailCOD(0)
        env.SetSendMailMoney(0)
        env.SendMail("Alt-Realm", "Not saved", "Not saved")
        fire("MAIL_SEND_SUCCESS")
        fire("MAIL_CLOSED")

        local window = Open(state, "Character")
        assert(VisibleText(state, "Character Ledger"))
        assert(Checkbox(state, "Auto-Repair"):GetChecked())
        assert(env.WildRepCollapseModeDDWindow:IsVisible())
        assert(env.WildCurrCollapseModeDDWindow:IsVisible())
        local function Pick(value)
            local entry
            FindChild(state, window, function(frame)
                if frame:IsVisible() and frame.menuGenerator then
                    entry = FindMenuEntry(frame:GenerateMenu(), value)
                    return entry ~= nil
                end
            end)
            assert(entry, "Missing Ledger menu choice " .. value):Pick()
        end
        local saved = Copy(wild.db)
        Pick("Alt-Realm")
        assert(VisibleText(state, "Level: 40"))
        Equal(wild.GetCharKey(), "Test-Realm")
        Equal(wild.IntentMatchesActor({ actors = { { value = "Alt-Realm" } } }), false)
        Equal(wild.IntentMatchesActor({ actors = { { value = "Test-Realm" } } }), true)
        Same(wild.db, saved)

        env.SlashCmdList.WILD("ledger bank Alt-Realm")
        assert(VisibleText(state, "Personal bank: not observed"))
        env.SlashCmdList.WILD("ledger outgoing recipient Alt-Realm")
        assert(VisibleText(state, "Sent: Test-Realm to Alt-Realm (owned)"))
        Pick("all")
        assert(VisibleText(state, "Sent: Test-Realm to Alt-Realm (owned)"))
        Equal(state.sends, 1)
        Same(wild.db, saved)
        Button(state, "Defaults"):Click()
        Equal(wild.GetSetting("vendorAutoRepair"), false)
        Equal(wild.GetLedgerProfile("Alt-Realm").level, 40)
    end },
    { "condition menus preserve false zero and packed subtype values without saving the draft", function()
        local Wild, state, env, _, Load = NewEnvironment()
        env.C_Item.GetItemSubClassInfo = function(classID, subclassID)
            if subclassID < 2 then return "Subtype " .. classID .. ":" .. subclassID end
        end
        Load("Conditions.lua")
        Load("Settings.lua")
        local panel = Wild.CreateSettingsCanvas("Intent Rules", "Native")
        local saved = Copy(Wild.db)
        local add = assert(FindChild(state, panel, function(frame) return frame.text == "Add Intent" end))
        add:Click()
        local attributes = assert(env.WildIntentCondAttrDDNative)
        local function SelectAttribute(key)
            assert(FindMenuEntry(attributes:GenerateMenu(), Wild.ATTR_BY_KEY[key])):Pick()
        end
        local booleans = assert(env.WildIntentCondBoolDDNative)
        SelectAttribute("item.isRecipeKnown")
        for _, value in ipairs({ true, false }) do
            local entry = assert(FindMenuEntry(booleans:GenerateMenu(), value))
            entry:Pick()
            Equal(entry:IsSelected(), true)
            Equal(booleans:GetText(), value and "Already known" or "Not yet known")
        end
        SelectAttribute("item.upgradeTrack")
        local tracks = assert(env.WildIntentCondTrackDDNative)
        local none = assert(FindMenuEntry(tracks:GenerateMenu(), 0))
        none:Pick()
        Equal(none:IsSelected(), true)
        Equal(tracks:GetText(), "None")
        SelectAttribute("item.quality")
        local qualities = assert(env.WildIntentCondQualDDNative)
        local poor = assert(FindMenuEntry(qualities:GenerateMenu(), 0))
        poor:Pick()
        Equal(poor:IsSelected(), true)
        Equal(qualities:GetText(), poor.text)
        SelectAttribute("item.subtype")
        local classes = assert(env.WildIntentCondSubParDDNative)
        local subtypes = assert(env.WildIntentCondSubDDNative)
        assert(FindMenuEntry(classes:GenerateMenu(), 4)):Pick()
        local armor = assert(FindMenuEntry(subtypes:GenerateMenu(), 1))
        armor:Pick()
        Equal(armor:IsSelected(), true)
        Equal(subtypes:GetText(), "Subtype 4:1")
        assert(FindMenuEntry(classes:GenerateMenu(), 9)):Pick()
        Equal(subtypes:GetText(), "Select...")
        local recipe = assert(FindMenuEntry(subtypes:GenerateMenu(), 0))
        Equal(recipe:IsSelected(), false)
        recipe:Pick()
        Equal(recipe:IsSelected(), true)
        Equal(subtypes:GetText(), "Subtype 9:0")
        Same(Wild.db, saved)
    end },
    { "intent editor leaves space between consecutive dropdowns", function()
        local Wild, state, env, _, Load = NewEnvironment()
        Load("Conditions.lua")
        Load("Settings.lua")
        local panel = Wild.CreateSettingsCanvas("Intent Rules", "Native")
        local actor = assert(env.WildIntentAddActorDDNative)
        local action = assert(env.WildIntentActionDDNative)
        local source = assert(env.WildIntentTransferSourceDDNative)
        local target = assert(env.WildIntentSourceDDNative)
        for _, dropdown in ipairs({ actor, action, source, target }) do
            dropdown:SetHeight(25) -- WowStyle1DropdownTemplate height
        end

        local anchorOffsets = { TOP = 0, TOPLEFT = 0, LEFT = 0.5, BOTTOMLEFT = 1 }
        local function VerticalBounds(frame)
            local height = frame.kind == "FontString" and frame:GetStringHeight() or frame:GetHeight()
            if frame == actor then return height, 0 end
            local point, relativeTo, relativePoint, _, y = frame:GetPoint()
            local relativeTop, relativeBottom = VerticalBounds(relativeTo)
            local top = relativeTop - anchorOffsets[relativePoint] * (relativeTop - relativeBottom)
                + y + anchorOffsets[point] * height
            return top, top - height
        end

        local function AssertGap(upper, lower, rows)
            local _, bottom = VerticalBounds(upper)
            local gap = bottom - VerticalBounds(lower)
            assert(gap >= 4, rows .. ": expected at least 4 units of space, got " .. gap)
        end

        assert(FindChild(state, panel, function(frame) return frame.text == "Add Intent" end)):Click()
        assert(FindMenuEntry(action:GenerateMenu(), "hold")):Pick()
        AssertGap(action, target, "Action to Target")
        assert(FindMenuEntry(action:GenerateMenu(), "transfer")):Pick()
        AssertGap(action, source, "Action to From")
        AssertGap(source, target, "From to To")
    end },
    { "intent summaries reflow without overlap when the settings workspace width changes", function()
        local intents = {}
        for index = 1, 5 do
            intents[index] = {
                action = "hold", target = "character", enabled = true,
                actors = {
                    { value = "Gathering Characters " .. index },
                    { value = "Crafting and Auction Characters" },
                    { value = "Personal Bank Collectors", exclude = true },
                },
                groups = {
                    { kind = "gold", gold = 5000 },
                    { kind = "item", itemID = 101, count = 200 },
                    { kind = "item", itemID = 102, count = 350 },
                },
            }
        end
        intents[6] = { action = "restock", itemID = 42, count = 1 }
        local Wild, state, _, _, Load = NewEnvironment({ intents = intents })
        Load("Conditions.lua")
        local window = Open(state, "Intent Rules")
        local rows = {}
        for index, intent in ipairs(Wild.db.intents) do
            local summary = Wild.GetIntentSummary(intent)
            local row = assert(FindChild(state, window, function(frame)
                return frame:IsVisible() and HasRegionText(frame, summary)
            end), "Missing visible intent summary " .. index)
            rows[index] = row
            for _, label in ipairs({ row:GetRegions() }) do
                if label:GetText() == summary and intent.action == "hold" then
                    label.GetStringHeight = function(self)
                        -- Model a long summary that needs more lines in a narrower viewport.
                        return self:GetWidth() >= 450 and 36 or 78
                    end
                end
            end
        end
        Equal(#rows, 6)
        local body = rows[1]:GetParent()
        local viewport = body:GetParent()
        local original = Copy(Wild.db)
        local function Resize(width, summaryHeight)
            viewport:SetWidth(width)
            viewport:GetScript("OnSizeChanged")(viewport, width, viewport:GetHeight())
            local bottom = 0
            for index, row in ipairs(rows) do
                local height = row:GetHeight()
                assert(height >= (index < #rows and summaryHeight or 12),
                    "Intent row must contain its complete wrapped summary")
                local _, _, _, _, y = row:GetPoint()
                assert(-y >= bottom, "Intent rows must not overlap")
                bottom = -y + height
            end
            assert(body:GetHeight() >= bottom, "The scroll child must include the last row")
            return rows[1]:GetHeight(), body:GetHeight()
        end
        local wideRow, wideBody = Resize(570, 36)
        local narrowRow, narrowBody = Resize(490, 78)
        assert(narrowRow > wideRow and narrowBody > wideBody, "The list must grow to fit a narrower viewport")
        assert(viewport:GetParent():GetHeight() < narrowBody, "Long lists remain scrollable")
        local restoredRow, restoredBody = Resize(570, 36)
        Equal(restoredRow, wideRow)
        Equal(restoredBody, wideBody)
        Same(Wild.db, original)
    end },
    { "transfer menus rebuild exclusions from the current draft without changing saved rules", function()
        local Wild, state, env, _, Load = NewEnvironment()
        Load("Conditions.lua")
        Load("Settings.lua")
        local panel = Wild.CreateSettingsCanvas("Intent Rules", "Native")
        local saved = Copy(Wild.db)
        assert(FindChild(state, panel, function(frame) return frame.text == "Add Intent" end)):Click()
        local actions = assert(env.WildIntentActionDDNative)
        local transfer = assert(FindMenuEntry(actions:GenerateMenu(), "transfer"))
        transfer:Pick()
        Equal(actions:GetText(), "Transfer")
        local source = assert(env.WildIntentTransferSourceDDNative)
        local target = assert(env.WildIntentSourceDDNative)
        Equal(FindMenuEntry(source:GenerateMenu(), "warband"), nil)
        Equal(FindMenuEntry(target:GenerateMenu(), "character"), nil)
        assert(FindMenuEntry(source:GenerateMenu(), "guild")):Pick()
        Equal(source:GetText(), "Guild Bank")
        Equal(FindMenuEntry(target:GenerateMenu(), "guild"), nil)
        assert(FindMenuEntry(target:GenerateMenu(), "character")):Pick()
        Equal(target:GetText(), "Personal Bank")
        Equal(FindMenuEntry(source:GenerateMenu(), "character"), nil)
        assert(FindMenuEntry(source:GenerateMenu(), "guild")):Pick()
        Equal(source:GetText(), "Guild Bank")
        Same(Wild.db, saved)
    end },
    { "the intent editor and slash commands save and validate the same restock target", function()
        local Wild, state, env, _, Load = NewEnvironment()
        env.date = function() return "2026-10-11 12:00:00" end
        Load("Log.lua")
        Load("Conditions.lua")
        Open(state, "Intent Rules")
        Button(state, "Add Intent"):Click()
        local actions = assert(env.WildIntentActionDDWindow)
        assert(FindMenuEntry(actions:GenerateMenu(), "restock"), "Missing Restock action"):Pick()
        local function Input(label)
            for _, region in ipairs({ actions:GetParent():GetRegions() }) do
                if region:GetText() == label then
                    local _, input = region:GetPoint()
                    return input
                end
            end
            error("Missing field " .. label)
        end
        local save = Button(state, "Add")
        Input("Item ID:"):SetText("42")
        Input("Bag target:"):SetText("0")
        save:Click()
        Equal(#Wild.db.intents, 0)
        local target = Input("Bag target:")
        target:SetFocus()
        target:SetText("20")
        Wild.HandleSlashCommand("help")
        assert(VisibleText(state, "Commands"))
        Equal(target:HasFocus(), false)
        Equal(#Wild.db.intents, 0, "Opening help must not save the draft")
        Open(state, "Intent Rules")
        Equal(target:GetText(), "20", "Opening help does not discard a rule draft")
        Equal(Button(state, "Add"), save)
        save:Click()
        Equal(Wild.db.intents[1].action, "restock")
        Equal(Wild.db.intents[1].itemID, 42)
        Equal(Wild.db.intents[1].count, 20)

        Wild.HandleSlashCommand("restock set 1 43 2.5")
        Equal(Wild.db.intents[1].itemID, 42)
        Equal(Wild.db.intents[1].count, 20)
        Wild.HandleSlashCommand("restock set 1 43 25")
        Equal(Wild.db.intents[1].itemID, 43)
        Equal(Wild.db.intents[1].count, 25)
        Wild.db.actors.labels = { { name = "Test  Trader" } }
        Wild.HandleSlashCommand("restock actor 1 exclude Test  Trader")
        Equal(Wild.db.intents[1].actors[1].value, "Test  Trader")
        Equal(Wild.db.intents[1].actors[1].exclude, true)
        Wild.HandleSlashCommand("restock unactor 1 1")
        Equal(#Wild.db.intents[1].actors, 0)
        Wild.HandleSlashCommand("restock disable 1")
        Equal(Wild.db.intents[1].enabled, false)
        Wild.HandleSlashCommand("restock add 117 20")
        Equal(Wild.db.intents[2].itemID, 117)
        Equal(Wild.db.intents[2].count, 20)
        Equal(Wild.db.intents[2].enabled, true)
        Wild.HandleSlashCommand("restock move 2 up")
        Equal(Wild.db.intents[1].itemID, 117)
        Wild.HandleSlashCommand("restock remove 1")
        Equal(#Wild.db.intents, 1)
        Equal(Wild.db.intents[1].itemID, 43)
    end },
    { "Forever settings explain manual group finding and omit Retail-only controls", function()
        local Wild, state = NewEnvironment(nil, nil, "forever")
        Open(state, "LFG")
        assert(VisibleText(state, "Native group finder"))
        Equal(Checkbox(state, "Enable Quick Apply"), nil)
        Equal(Checkbox(state, "Show keystone panel"), nil)
        Open(state, "Gossip")
        Equal(Checkbox(state, "Auto-select delve gossip options"), nil)
        Open(state, "Containers")
        assert(Checkbox(state, "Auto-open newly discovered containers"))
        for _, page in ipairs({ "Delve", "Auto-Reply", "Saltheril's Soiree" }) do
            Equal(FindButton(state, page), nil)
        end
        Equal(Wild.db.lfg.quickApply, true)
        Equal(Wild.db.lfg.keystoneButtons, true)
        Equal(Wild.OpenNativeSettings("Soiree"), false)
        Equal(Wild.OpenNativeSettings("Auto Reply"), false)
        assert(state.messages[#state.messages]:find("not available", 1, true))
    end },
    { "Forever slash commands do not claim unavailable options were enabled", function()
        local Wild, state, env = NewEnvironment(nil, nil, "forever")
        for _, command in ipairs({ "lfg on", "lfg autoconfirm on", "lfg autoaccept on",
            "lfg keys on", "lfg anchor left", "gossip delve on", "autoreply on", "soiree on" }) do
            env.SlashCmdList.WILD(command)
            assert(state.messages[#state.messages]:find("not available", 1, true), command)
        end
        Equal(Wild.db.lfg.keystoneAnchor, "RIGHT")
        Equal(Wild.db.autoReply.enabled, false)
        Equal(Wild.db.soiree.enabled, false)
        env.SlashCmdList.WILD("client")
        assert(state.messages[#state.messages]:find("forever", 1, true))
    end },
    { "actor context menus stay open for label toggles and close on stale data", function()
        for _, namespace in ipairs({ "", "Native" }) do
            local Wild, state, env, _, Load = NewEnvironment()
            Load("Settings.lua")
            Wild.db.actors.characters["Test-Realm"] = { name = "Test", realm = "Realm" }
            Wild.db.actors.labels = { { name = "First" }, { name = "Second" } }
            local panel = Wild.CreateSettingsCanvas("Actors", namespace)
            panel:Show()
            local edit = assert(FindChild(state, panel, function(frame)
                return frame.kind == "Button" and frame.parent.customLabels ~= nil and
                    frame == frame.parent.editBtn
            end))
            local saved = Copy(Wild.db)
            edit:Click()
            Same(Wild.db, saved)
            local menu = assert(state.contextMenu)
            Equal(state.contextOwner, edit)
            Equal(#menu.children, 2)
            Equal(menu.children[1]:IsSelected(), false)
            Equal(menu.children[1]:Pick(), env.MenuResponse.Refresh)
            Equal(menu.open, true)
            Equal(menu.children[1]:IsSelected(), true)
            Equal(edit.parent.customLabels:GetText(), "First")
            Equal(menu.children[2]:Pick(), env.MenuResponse.Refresh)
            Equal(menu.open, true)
            Equal(edit.parent.customLabels:GetText(), "First, Second")
            Equal(menu.children[1]:Pick(), env.MenuResponse.Refresh)
            Equal(menu.open, true)
            Equal(menu.children[1]:IsSelected(), false)
            Equal(edit.parent.customLabels:GetText(), "Second")
            table.remove(Wild.db.actors.labels, 2)
            saved = Copy(Wild.db)
            Equal(menu.children[2]:Pick(), env.MenuResponse.CloseAll)
            Equal(menu.open, false)
            Same(Wild.db, saved)
            assert(state.messages[#state.messages]:find("another settings window", 1, true))
        end
    end },
}

local failed = 0
for _, test in ipairs(tests) do
    local ok, message = pcall(test[2])
    if ok then
        print("PASS " .. test[1])
    else
        failed = failed + 1
        print("FAIL " .. test[1] .. ": " .. tostring(message))
    end
end
assert(failed == 0, failed .. " settings window tests failed")
