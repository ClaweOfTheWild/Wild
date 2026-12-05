-- Wild: Standalone settings window
local ADDON_NAME, Wild = ...

local SOURCE = "settings"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
local MAX_WIDTH, MAX_HEIGHT = 1080, 680
local MIN_WIDTH, MIN_HEIGHT = 824, 480
local MARGIN, GAP, NAV_WIDTH, HELP_WIDTH = 12, 12, 168, 186

local function RGB(hex)
    return { math.floor(hex / 0x10000) / 255, math.floor(hex / 0x100) % 0x100 / 255, hex % 0x100 / 255, 1 }
end

local GROUND, PANEL, RAISED, LINE = RGB(0x101914), RGB(0x192720), RGB(0x23342a), RGB(0x3c5747)
local INK, QUIET, ACCENT = RGB(0xf2f3eb), RGB(0xbbcbbf), RGB(0xdac4fa)
local MOON, MOON_EDGE = RGB(0x2e263c), RGB(0x78628c)

local pages, pendingFilters = {}, {}
local window, activePage
local captureFrame
local captureButton
local tooltipOwner
local LayoutWorkspace

local function Warn(message)
    Wild.Print("|cffff6600Wild:|r " .. message)
end

local function MatchesKey(key, prefix)
    if type(prefix) == "table" then
        for _, child in ipairs(prefix) do
            if MatchesKey(key, child) then return true end
        end
        return false
    end
    return not key or key == prefix or key:sub(1, #prefix + 1) == prefix .. "." or
        prefix:sub(1, #key + 1) == key .. "."
end

local function Paint(frame, fill, outline)
    frame:SetBackdropColor(unpack(fill))
    frame:SetBackdropBorderColor(unpack(outline))
end

local function Surface(kind, parent, fill, outline)
    local frame = CreateFrame(kind, nil, parent, "BackdropTemplate")
    frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    Paint(frame, fill, outline)
    return frame
end

local function Text(parent, font, color, value)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetJustifyH("LEFT")
    text:SetTextColor(unpack(color))
    text:SetText(value)
    return text
end

local function Title(parent, size, value)
    local title = Text(parent, "GameFontNormalLarge", INK, value)
    local ok, loaded = pcall(title.SetFont, title, MEDIA .. "NationalPark-Bold.ttf", size)
    if not (ok and loaded) then
        title:SetFontObject("GameFontNormalLarge")
        title:SetTextColor(unpack(INK))
    end
    return title
end

local function AddHighlight(button)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.15)
end

local function Button(parent, value, onClick)
    local button = Surface("Button", parent, RAISED, LINE)
    local label = Text(button, "GameFontHighlightSmall", INK, value)
    label:SetPoint("LEFT", 8, 0)
    label:SetPoint("RIGHT", -8, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    button:SetFontString(label)
    button:SetText(value)
    AddHighlight(button)
    button:SetScript("OnClick", onClick)
    return button, label
end

local function HideTooltip()
    if tooltipOwner and GameTooltip:IsOwned(tooltipOwner) then GameTooltip:Hide() end
    tooltipOwner = nil
end

local function AddTooltip(widget, label, help)
    if not help then return end
    widget:HookScript("OnEnter", function(self)
        tooltipOwner = self
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(label)
        GameTooltip:AddLine(help, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function(self)
        if tooltipOwner == self then HideTooltip() end
    end)
end

local function ClearOwnedFocus()
    local focus = GetCurrentKeyBoardFocus()
    local owner = focus
    while owner do
        if owner == window then
            focus:ClearFocus()
            return
        end
        owner = owner:GetParent()
    end
end

local function HidePrompt()
    local prompt = window.prompt
    if not prompt or not prompt:IsShown() then return end
    prompt.input:ClearFocus()
    prompt:Hide()
    prompt.apply, prompt.copy = nil, nil
    LayoutWorkspace()
end

local function ShowPrompt(help, value, apply)
    local prompt = window.prompt
    if not prompt then
        prompt = Surface("Frame", window.workspace, MOON, MOON_EDGE)
        window.prompt = prompt
        prompt:SetPoint("BOTTOMLEFT", 10, 10)
        prompt:SetPoint("BOTTOMRIGHT", -10, 10)
        prompt:SetHeight(68)
        prompt.help = Text(prompt, "GameFontHighlightSmall", INK, "")
        prompt.help:SetPoint("TOPLEFT", 10, -8)
        prompt.help:SetPoint("RIGHT", -10, 0)

        local close = Button(prompt, CANCEL or "Cancel", HidePrompt)
        close:SetSize(72, 24)
        close:SetPoint("BOTTOMRIGHT", -10, 8)
        prompt.close = close
        local function Apply()
            if prompt.apply and prompt.apply(prompt.input:GetText()) then HidePrompt() end
        end
        prompt.accept = Button(prompt, ADD or "Add", Apply)
        prompt.accept:SetSize(72, 24)
        prompt.accept:SetPoint("RIGHT", close, "LEFT", -6, 0)
        local input = CreateFrame("EditBox", nil, prompt, "InputBoxTemplate")
        prompt.input = input
        input:SetHeight(24)
        input:SetPoint("BOTTOMLEFT", 14, 8)
        input:SetAutoFocus(false)
        input:SetFontObject("GameFontHighlight")
        input:SetScript("OnEnterPressed", Apply)
        input:SetScript("OnEscapePressed", HidePrompt)
        input:SetScript("OnTextChanged", function(self, userInput)
            if userInput and prompt.copy then self:SetText(prompt.copy) end
        end)
    end
    prompt.help:SetText(help)
    prompt.apply, prompt.copy = apply, not apply and value or nil
    prompt.accept:SetShown(apply ~= nil)
    prompt.close:SetText(apply and (CANCEL or "Cancel") or (DONE or "Done"))
    prompt.input:SetPoint("RIGHT", apply and prompt.accept or prompt.close, "LEFT", -6, 0)
    prompt.input:SetNumeric(apply ~= nil)
    prompt.input:SetMaxLetters(apply and 10 or 0)
    prompt.input:SetText(value)
    prompt:Show()
    LayoutWorkspace()
    prompt.input:SetFocus()
    prompt.input:HighlightText()
end

function Wild.PromptForContainerID()
    if not window or not window:IsShown() then
        if not Wild.OpenSettings("Containers") then return false end
    end
    ShowPrompt("Enter an item ID. Auto-open starts disabled for this ID.", "", function(value)
        return Wild.SetContainerAutoOpen(value, false)
    end)
    return true
end

local function AddPage(name, help, child)
    local page = { name = name, help = help, child = child, rows = {}, bindings = {} }
    pages[name:lower()] = page
    return page
end

local function AddCanvas(name, prefix, defaultKeys, update, help, child)
    local page = AddPage(name, help, child)
    page.canvasPrefix, page.defaultKeys, page.onReset = prefix, defaultKeys, update
    return page
end

local function AddRow(page, build, parent)
    local entry = { build = build, indent = parent and 16 or 0 }
    page.rows[#page.rows + 1] = entry
    return entry
end

local function Bind(page, key, refresh, reset)
    page.bindings[#page.bindings + 1] = { key = key, refresh = refresh, reset = reset }
end

local function AddHeader(page, name, help)
    return AddRow(page, function(parent)
        local row = CreateFrame("Frame", nil, parent)
        local title = Text(row, "GameFontHighlight", ACCENT, name)
        title:SetPoint("TOPLEFT", 0, -6)
        if not help then return row, 24 end
        local hint = Text(row, "GameFontHighlightSmall", QUIET, help)
        hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        return row, function(width)
            hint:SetWidth(width)
            return math.ceil(hint:GetStringHeight()) + 26
        end
    end)
end

local function LabeledRow(parent, name)
    local row = CreateFrame("Frame", nil, parent)
    local label = Text(row, "GameFontHighlight", INK, name)
    label:SetPoint("LEFT", 0, 0)
    return row, label
end

local function AddButton(page, name, text, callback, help, enabled)
    return AddRow(page, function(parent)
        local row, label = LabeledRow(parent, name)
        local button, buttonLabel = Button(row, text, callback)
        button:SetPoint("RIGHT")
        local width = math.max(112, math.ceil(buttonLabel:GetStringWidth()) + 24)
        button:SetSize(width, 26)
        AddTooltip(button, name, help)
        if enabled then
            Bind(page, nil, function()
                local available = enabled()
                button:SetEnabled(available)
                buttonLabel:SetTextColor(unpack(available and INK or QUIET))
            end)
        end
        return row, function(rowWidth)
            label:SetWidth(rowWidth - width - 12)
            return math.max(math.ceil(label:GetStringHeight()) + 6, 30)
        end
    end)
end

local function AddCheckbox(page, key, name, help, feature, update, parent, getter, setter, default)
    return AddRow(page, function(body)
        local row = CreateFrame("Frame", nil, body)
        local check = CreateFrame("CheckButton", nil, row, "InterfaceOptionsCheckButtonTemplate")
        check:SetSize(26, 26)
        check:SetPoint("LEFT")
        check.Text:SetText(name)
        check.Text:SetTextColor(unpack(INK))
        check.Text:SetWordWrap(true)
        AddTooltip(check, name, help)
        local function GetValue()
            if getter then return getter() end
            return Wild.GetSetting(key)
        end
        local function SetValue(value)
            if GetValue() == value then return end
            if setter then
                setter(value)
            elseif feature then
                Wild.SetFeatureEnabled(feature, value, SOURCE)
            elseif Wild.SetSetting(key, value, SOURCE) and update then
                update()
            end
        end
        local function Refresh()
            check:SetChecked(GetValue())
        end
        check:SetScript("OnClick", function(self)
            SetValue(self:GetChecked() == true)
            Refresh()
            PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or
                SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        end)
        Bind(page, key, Refresh, function()
            local value = default
            if value == nil then value = Wild.GetDefaultSetting(key) end
            SetValue(value)
        end)
        return row, function(width)
            check.Text:SetWidth(width - 32)
            check:SetHitRectInsets(0, 26 - width, 0, 0)
            return math.max(math.ceil(check.Text:GetStringHeight()) + 8, 28)
        end
    end, parent)
end

local function AddDropdown(page, key, name, entries, help, setter, parent)
    return AddRow(page, function(body)
        local row, label = LabeledRow(body, name)
        local dropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
        dropdown:SetSize(218, 24)
        dropdown:SetPoint("RIGHT")
        local function Options()
            return type(entries) == "function" and entries() or entries
        end
        local function Refresh()
            local value = Wild.GetSetting(key)
            for _, choice in ipairs(Options()) do
                if value == choice[1] then
                    dropdown:OverrideText(choice[2])
                    return
                end
            end
            dropdown:OverrideText(tostring(value))
        end
        local function SetValue(value)
            if value ~= Wild.GetSetting(key) then
                if setter then setter(value) else Wild.SetSetting(key, value, SOURCE) end
            end
            Refresh()
        end
        local function IsSelected(value) return Wild.GetSetting(key) == value end
        dropdown:SetupMenu(function(_, menu)
            for _, choice in ipairs(Options()) do
                menu:CreateRadio(choice[2], IsSelected, SetValue, choice[1])
            end
        end)
        dropdown:HookScript("OnHide", function(self)
            if self:IsMenuOpen() then self:CloseMenu() end
        end)
        AddTooltip(dropdown, name, help)
        Bind(page, key, Refresh, function() SetValue(Wild.GetDefaultSetting(key)) end)
        return row, function(width)
            label:SetWidth(width - 230)
            return math.max(math.ceil(label:GetStringHeight()) + 6, 30)
        end
    end, parent)
end

local function AddNumber(page, key, name, minimum, maximum, step, help, setter, update, parent, config)
    config = config or {}
    return AddRow(page, function(body)
        local row, label = LabeledRow(body, name)
        local slider = CreateFrame("Slider", nil, row, "OptionsSliderTemplate")
        slider:SetSize(136, 18)
        slider:SetMinMaxValues(minimum, maximum)
        slider:SetValueStep(step)
        slider:SetObeyStepOnDrag(true)
        slider.Low:Hide()
        slider.High:Hide()
        slider.Text:Hide()
        local input = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
        input:SetSize(80, 22)
        input:SetPoint("RIGHT", -4, 0)
        input:SetAutoFocus(false)
        input:SetFontObject("GameFontHighlight")
        local getter = config.getter or function() return Wild.GetSetting(key) end
        local settingSlider
        local function RefreshInput()
            if not input:HasFocus() then
                local value = getter()
                input:SetText(config.format and config.format(value) or tostring(value))
            end
        end
        local function Refresh()
            settingSlider = true
            slider:SetValue(getter())
            settingSlider = false
            RefreshInput()
        end
        local function SetValue(value)
            if step == 1 then value = math.floor(value + 0.5) end
            if config.roundTenths then value = math.floor(value * 10 + 0.5) / 10 end
            if value ~= getter() then
                if setter then
                    setter(value)
                elseif Wild.SetSetting(key, value, SOURCE) and update then
                    update()
                end
            end
        end
        slider:SetScript("OnValueChanged", function(_, value)
            if not settingSlider then
                SetValue(value)
                Refresh()
            end
        end)
        local function Step(delta)
            slider:SetValue(math.max(minimum, math.min(maximum, slider:GetValue() + delta)))
        end
        local plus = Button(row, "+", function() Step(step) end)
        plus:SetSize(24, 22)
        plus:SetPoint("RIGHT", input, "LEFT", -8, 0)
        slider:SetPoint("RIGHT", plus, "LEFT", -4, 0)
        local minus = Button(row, "-", function() Step(-step) end)
        minus:SetSize(24, 22)
        minus:SetPoint("RIGHT", slider, "LEFT", -4, 0)
        input:SetScript("OnEditFocusGained", function(self)
            self:SetText(tostring(getter()))
            self:HighlightText()
        end)
        input:SetScript("OnEnterPressed", function(self)
            local value = tonumber(self:GetText())
            if not value or value ~= value or value == math.huge or value == -math.huge then
                Warn("Enter a finite number.")
                return
            end
            if value < minimum or (not config.allowAboveMaximum and value > maximum) then
                local range = config.allowAboveMaximum and (minimum .. " or greater") or (minimum .. " to " .. maximum)
                Warn("Enter a number in the range " .. range .. ".")
                return
            end
            SetValue(value)
            self:ClearFocus()
            Refresh()
        end)
        input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        input:SetScript("OnEditFocusLost", RefreshInput)
        input:SetScript("OnHide", function(self) self:ClearFocus() end)
        AddTooltip(slider, name, help)
        AddTooltip(input, name, help .. "\nPress Enter to save. Press Escape to cancel.")
        Bind(page, key, Refresh, function()
            SetValue(config.default and config.default() or Wild.GetDefaultSetting(key))
        end)
        return row, function(width)
            label:SetWidth(width - 296)
            return math.max(math.ceil(label:GetStringHeight()) + 6, 32)
        end
    end, parent)
end

local function AddCommandRows(page)
    AddHeader(page, "Copy a command", "Select a command to copy its syntax. [ ] marks optional arguments. " ..
        "< > marks a value to enter. || separates choices.")
    for _, entry in ipairs(Wild.GetCommandCatalog()) do
        local syntax, description = entry.syntax, entry.description
        AddRow(page, function(parent)
            local button = CreateFrame("Button", nil, parent)
            local background = button:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            background:SetColorTexture(unpack(RAISED))
            AddHighlight(button)
            button:SetScript("OnClick", function()
                ShowPrompt("Press Ctrl+C to copy. Replace the placeholders before you run the command.", syntax)
            end)
            local label = Text(button, "GameFontHighlight", INK, ("|cffdac4fa%s|r\n%s"):format(
                syntax:gsub("|", "||"), description:gsub("|", "||")))
            label:SetPoint("TOPLEFT", 8, -5)
            label:SetNonSpaceWrap(true)
            return button, function(width)
                label:SetWidth(width - 16)
                return math.ceil(label:GetStringHeight()) + 10
            end
        end)
    end
end

local function RefreshCircle()
    Wild.UpdateScreenCenterCircle()
end

local function RefreshKeystone()
    if Wild.__keystonePanelRefresh then Wild.__keystonePanelRefresh() end
end

local function CreateLFGPage()
    local page = AddPage("LFG")
    if Wild.isForever then
        AddHeader(page, "Native group finder",
            "Group finding stays manual in WoW Forever. Retail Quick Apply, queue role checks, " ..
            "and Mythic+ keystones are not available. Wild never turns group selection into player invitations.")
        return
    end
    AddHeader(page, "Premade Groups", "Configure quick applications and role confirmation.")
    AddCheckbox(page, "lfg.quickApply", "Enable Quick Apply",
        "Apply to a group with a single click and confirm the application dialog.", "lfg")
    AddCheckbox(page, "lfg.autoConfirmRole", "Auto-confirm role check",
        "Automatically confirm your role when invited to a group.", "autoconfirmrole")
    AddCheckbox(page, "lfg.autoAcceptRoleCheck", "Auto-accept role checks",
        "Automatically accept role checks when your group queues.", "autorolecheck")
    AddHeader(page, "Keystone Panel")
    local enabled = AddCheckbox(page, "lfg.keystoneButtons", "Show keystone panel",
        "Display party member keystones beside the Premade Groups frame.", nil, RefreshKeystone)
    AddDropdown(page, "lfg.keystoneAnchor", "Panel position", {
        { "RIGHT", "Right" }, { "LEFT", "Left" }, { "TOPLEFT", "Top Left" },
        { "TOPRIGHT", "Top Right" }, { "BOTTOMLEFT", "Bottom Left" }, { "BOTTOMRIGHT", "Bottom Right" },
    }, "Choose which side of the group finder holds the keystone panel.", function(value)
        Wild.SetSetting("lfg.keystoneAnchor", value, SOURCE)
        if Wild.__keystonePanelApplyAnchor then Wild.__keystonePanelApplyAnchor() end
    end, enabled)
end

local function CreateCirclePage()
    local page = AddPage("Center Circle",
        "Change the center marker without turning it on. Click a number to enter an exact value.")
    local enabled = AddCheckbox(page, "screenCenterCircle", "Enable Center Circle",
        "Draw a circle at the center of the screen.", "circle")
    AddNumber(page, "screenCenterCircleSize", "Size", 1, 200, 1,
        "Circle diameter in pixels. The number field also accepts sizes above the slider's 200-pixel range.",
        nil, RefreshCircle, enabled, { allowAboveMaximum = true })
    AddNumber(page, "screenCenterCircleThickness", "Thickness", 1, 50, 1,
        "Circle line thickness in pixels.", nil, RefreshCircle, enabled)
    AddNumber(page, "screenCenterCircleColor.a", "Opacity", 0, 100, 1,
        "Circle opacity as a percentage.", function(value)
            Wild.SetSetting("screenCenterCircleColor.a", value / 100, SOURCE)
            RefreshCircle()
        end, nil, enabled, {
            getter = function() return Wild.GetSetting("screenCenterCircleColor.a") * 100 end,
            default = function() return Wild.GetDefaultSetting("screenCenterCircleColor.a") * 100 end,
            format = function(value) return value .. "%" end,
        })
    AddRow(page, function(body)
        local key = "screenCenterCircleColor"
        local row = LabeledRow(body, "Circle Color")
        local function SetColor(r, g, b)
            local color = Wild.GetSetting(key)
            if color.r == r and color.g == g and color.b == b then return end
            Wild.SetSetting(key, { r = r, g = g, b = b, a = color.a }, SOURCE)
            RefreshCircle()
        end
        local button = Button(row, "Choose Color", function()
            local color = Wild.GetSetting(key)
            local r, g, b = color.r, color.g, color.b
            ColorPickerFrame:SetupColorPickerAndShow({
                r = r, g = g, b = b, hasOpacity = false,
                swatchFunc = function() SetColor(ColorPickerFrame:GetColorRGB()) end,
                cancelFunc = function() SetColor(r, g, b) end,
            })
        end)
        button:SetSize(112, 26)
        button:SetPoint("RIGHT")
        AddTooltip(button, "Circle Color",
            "Choose a color with WoW's color picker. Cancel restores the previous color without changing opacity.")
        local sample = button:CreateTexture(nil, "ARTWORK")
        sample:SetSize(18, 18)
        sample:SetPoint("RIGHT", button, "LEFT", -8, 0)
        Bind(page, key, function()
            local color = Wild.GetSetting(key)
            sample:SetColorTexture(color.r, color.g, color.b)
        end, function()
            local color = Wild.GetDefaultSetting(key)
            SetColor(color.r, color.g, color.b)
        end)
        return row, 30
    end, enabled)
    AddNumber(page, "screenCenterCircleOffsetX", "X Offset", -500, 500, 1,
        "Horizontal offset from screen center in pixels.", nil, RefreshCircle, enabled)
    AddNumber(page, "screenCenterCircleOffsetY", "Y Offset", -500, 500, 1,
        "Vertical offset from screen center in pixels.", nil, RefreshCircle, enabled)
end

local function CreateSpeedPage()
    local page = AddPage("Speed", "Normal running speed is 100%. Drag the indicator to move it.")
    AddCheckbox(page, "speed.enabled", "Show speed indicator",
        "Display a draggable movement speed indicator. Normal running is 100%; standing still is 0%. " ..
        "Includes swimming, flying, and Skyriding. Drag it to reposition it.", "speed")
end

local function CreateCastHistoryPage()
    local page = AddPage("Cast History", "Global cooldown casts appear on the main track. Other casts use parallel tracks.")
    local enabled = AddCheckbox(page, "castHistory.enabled", "Enable Cast History",
        "Show GCD casts on the main track and non-GCD casts on parallel tracks.", "casthistory")
    AddNumber(page, "castHistory.iconSize", "Icon Size", 20, 100, 1, "Icon size in pixels.",
        Wild.SetCastHistorySize, nil, enabled)
    local text = AddCheckbox(page, "castHistory.showText", "Show Spell Names",
        "Display spell and item names below their icons.", nil, Wild.UpdateCastHistory, enabled)
    AddNumber(page, "castHistory.textSize", "Text Size", 8, 32, 1, "Spell-name text size in pixels.",
        Wild.SetCastHistoryTextSize, nil, text)
    AddNumber(page, "castHistory.historyLength", "History Length", 1, 20, 1,
        "Maximum entries retained separately for GCD and non-GCD tracks.", Wild.SetCastHistoryLength, nil, enabled)
    AddNumber(page, "castHistory.fadeAfter", "Fade After", 1, 30, 0.5,
        "Seconds before a cast fades. The number field accepts precise fractional seconds.",
        Wild.SetCastHistoryFadeAfter, nil, enabled)
    AddDropdown(page, "castHistory.direction", "Slide Direction", {
        { "LEFT", "Left" }, { "RIGHT", "Right" }, { "UP", "Up" }, { "DOWN", "Down" },
    }, "Direction in which cast history slides.", Wild.SetCastHistoryDirection, enabled)
    AddNumber(page, "castHistory.trackSpacing", "Track Spacing", 0, 100, 1,
        "Gap between parallel tracks in pixels.", Wild.SetCastHistoryTrackSpacing, nil, enabled)
    AddHeader(page, "Start Point")
    AddCheckbox(page, "castHistory.locked", "Lock Start Point",
        "Uncheck to show and drag the cyan start-point marker.", nil, Wild.UpdateCastHistory)
    AddButton(page, "Start Point", "Reset Position", function() Wild.ResetCastHistoryPosition() end,
        "Restore the default cast-history position.")
    AddButton(page, "Recorded Casts", "Clear History", function() Wild.ClearCastHistory() end,
        "Clear displayed casts without changing your configuration.")
    AddButton(page, "Preview", "Test Tracks", function()
        Wild.AddCastHistorySpell(6603, true)
        Wild.AddCastHistorySpell(6603, false)
    end, "Add a test entry to each track.", function() return Wild.GetSetting("castHistory.enabled") end)
end

local function CreateAdvancedPage()
    local page = AddPage("Advanced")
    AddCanvas("Error Text", "errorText", { "errorText.shown" }, nil,
        "Hide individual error messages without changing their sounds.", true)
    AddHeader(page, "Intent Processing", "Timing values are in seconds. Lower values process items faster.")
    local delays = {
        { "ruleDelay", "Rule delay", "Seconds before advancing to the next intent rule." },
        { "passDelay", "Pass delay", "Seconds before retrying a rule after bags settle." },
        { "bankStartDelay", "Bank start delay", "Seconds before processing after the bank opens." },
        { "guildBankStartDelay", "Guild bank start delay", "Seconds before guild bank processing." },
        { "sellInterval", "Sell interval", "Seconds between individual vendor sales." },
        { "sellStartDelay", "Sell start delay", "Seconds before processing after a merchant opens." },
        { "mailStartDelay", "Mail start delay", "Seconds before sending after the mailbox opens." },
        { "mailBatchDelay", "Mail batch delay", "Seconds between mail attachment batches." },
        { "destroyStartDelay", "Destroy start delay", "Seconds before inventory destruction processing." },
        { "preloadTimeout", "Preload timeout", "Safety timeout for item-data loading." },
    }
    for _, delay in ipairs(delays) do
        AddNumber(page, "advanced." .. delay[1], delay[2], 0.1, 1, 0.1,
            delay[3], nil, nil, nil, { roundTenths = true })
    end
    AddCheckbox(page, "advanced.debug", "Enable debug mode",
        "Save extra diagnostic messages without printing scans or planned actions to chat. " ..
        "Confirmed intent actions and failures are always saved.")
end

local FILTERS = {
    { "UncollectedOnly", "Uncollected Only" }, { "UsableOnly", "Usable Only" },
    { "CurrentExpansionOnly", "Current Expansion Only" }, { "UpgradesOnly", "Upgrades Only" },
    { "PoorQuality", "Poor Quality", true }, { "CommonQuality", "Common Quality", true },
    { "UncommonQuality", "Uncommon Quality", true }, { "RareQuality", "Rare Quality", true },
    { "EpicQuality", "Epic Quality", true }, { "LegendaryQuality", "Legendary Quality", true },
    { "ArtifactQuality", "Artifact Quality", true },
}

local function AddFilters(page, filters)
    page.filterNotice.hidden = true
    AddHeader(page, "Default Filters")
    for _, definition in ipairs(FILTERS) do
        local enumValue = filters[definition[1]]
        if enumValue ~= nil then
            local default = page.filterKey == "craftingOrders" and definition[3] == true
            local key = page.filterKey .. ".filters." .. enumValue
            local function GetFilter()
                local value = Wild.db[page.filterKey].filters[enumValue]
                if value == nil then return default end
                return value
            end
            local function SetFilter(value)
                Wild.db[page.filterKey].filters[enumValue] = value
                Wild.NotifySettingsChanged(key, SOURCE)
            end
            AddCheckbox(page, key, definition[2], "Apply this filter when you open " .. page.name .. ".",
                nil, nil, page.filtersEnabled, GetFilter, SetFilter, default)
        end
    end
end

local function CreateFiltersPage(name, key, feature)
    local page = AddPage(name, "Set the filters to apply when you open the " .. name .. ". An item level of 0 is unlimited.")
    local enabled = AddCheckbox(page, key .. ".enabled", "Enable default " .. name .. " filters",
        "Apply your selected standard filters whenever this window opens.", feature)
    AddHeader(page, "Level Range", "Leave a value at 0 to ignore that level limit.")
    AddNumber(page, key .. ".minLevel", "Min Level", 0, 9999, 1,
        "Minimum item level; 0 disables this limit.", nil, nil, enabled)
    AddNumber(page, key .. ".maxLevel", "Max Level", 0, 9999, 1,
        "Maximum item level; 0 disables this limit.", nil, nil, enabled)
    page.filterKey, page.filtersEnabled = key, enabled
    page.filterNotice = AddHeader(page, "Filters become available when the game loads their UI.")
    pendingFilters[#pendingFilters + 1] = page
end

local function CreateMailPage()
    local page = AddPage("Mail", "Set separate rules for incoming mail, gold collection, and outgoing items.")
    AddCheckbox(page, "mail.autoOpen", "Collect incoming mail automatically",
        "Take items and gold from incoming mail automatically when the mailbox opens. " ..
        "Hold the intent rule bypass key until the mailbox opens to skip collection for that visit. " ..
        "Wild Mail or gold-only collection stops this option for the visit.", "mail")
    AddCheckbox(page, "mail.autoCollectGold", "Collect only gold on open",
        "Take gold, not items, when you open either mailbox view. This overrides collection of items and gold. " ..
        "Hold the intent rule bypass key on open to skip automatic collection for the visit.", "mailgold")
    AddCheckbox(page, "mail.deleteAfterGold", "Delete mail after collecting gold",
        "Delete letters that Wild empties with gold-only collection. This also deletes letter text. " ..
        "This applies to the Collect gold button and automatic gold collection. The unread mail setting still applies.",
        "maildeletegold")
    AddCheckbox(page, "mail.autoSend", "Run Mail rules on open",
        "Send bag items that match enabled Mail rules when you open a mailbox. " ..
        "Hold the rule bypass key on open to skip automatic sending for that visit. " ..
        "You can still use Process rules on the Send tab.", "mailautosend")
    AddCheckbox(page, "mail.showInboxBrowser", "Use Wild mailbox",
        "Replace the native mailbox window with List, Items, and Send tabs. " ..
        "This skips automatic collection of items and gold, but not gold-only collection.", "inbox")
    AddDropdown(page, "mail.inboxSort", "Attachment sort order",
        Wild.INBOX_SORT_OPTIONS, "Sort the mail attachment grid without changing the order of letters in the Inbox.")
    AddCheckbox(page, "mail.keepUnread", "Keep unread mail when deleting empty mail",
        "Delete empty mail always skips letters with items or gold. Turn this on to also keep unread letters.",
        "inboxkeepunread")
end

local function CreateLootPage()
    local page = AddPage("Loot")
    AddCheckbox(page, "lootAutoLoot", "Enable Auto-Loot",
        "Use WoW's built-in auto-loot setting.", "autoloot")
    AddDropdown(page, "lootAutoLootModifier", "Auto-loot modifier key", {
        { "SHIFT", SHIFT_KEY }, { "CTRL", CTRL_KEY }, { "ALT", ALT_KEY }, { "NONE", NONE_KEY },
    }, "Hold this modifier to invert WoW's normal auto-loot behavior.", Wild.SetAutoLootModifier)
    AddCheckbox(page, "lootQuickLoot", "Enable Quick Loot",
        "Take loot immediately and hide the window during Auto-Loot. " ..
        "The window still opens for manual loot or if loot remains.", "loot")
    AddCheckbox(page, "lootConfirmRolls", "Auto-confirm loot roll binding prompts",
        "Accept the bind-on-pickup prompt for Need or Greed rolls, including rolls you choose yourself. " ..
        "If you win, the item binds to you. This does not choose a roll or confirm other popups.", "lootconfirm")
    if Wild.IsFeatureAvailable("scourgeroll") then
        local roll = AddCheckbox(page, "lootRollScourgestone", "Auto-roll on Corruptor's Scourgestones",
            "Roll Need below Exalted with Argent Dawn and Greed at Exalted. " ..
            "If that choice is not available, roll manually.", "scourgeroll")
        AddCheckbox(page, "lootConfirmScourgestoneNeed", "Auto-confirm Scourgestone Need rolls",
            "Accept the binding prompt only when Wild rolls Need on a Corruptor's Scourgestone. " ..
            "If you win, the item binds to you. This option does not cover manual rolls or Greed rolls.",
            "scourgeconfirm", nil, roll)
    end
end

local function CreateContainersPage()
    local page = AddPage("Containers",
        "Choose a default for newly discovered containers. Use Container List to change choices for known item IDs.")
    AddCheckbox(page, "containers.autoOpenNew", "Auto-open newly discovered containers",
        "Save newly discovered bag containers with auto-open enabled and open them when safe. " ..
        "Off by default: containers are still added to the list, but remain unopened. " ..
        "Changing this default never changes saved per-item choices or enables an archived ID.")
    AddButton(page, "Configure a container in advance", "Add by Item ID", Wild.PromptForContainerID,
        "Add a container ID with auto-open disabled, even before you receive the item.")
    AddButton(page, "Known containers", "Edit Container List", function()
        Wild.OpenSettings("Container List")
    end, "Enable or disable auto-open for each discovered or manually added container ID on this client.")
    AddCanvas("Container List", "containers.items", nil, nil, nil, true)
end

local PAUSE_KEYS = { { 1, NONE_KEY }, { 2, ALT_KEY }, { 3, CTRL_KEY }, { 4, SHIFT_KEY } }

local function CreateQuestsPage()
    local page = AddPage("Quests")
    AddHeader(page, "Auto-Accept")
    local accept = AddCheckbox(page, "quests.autoAccept", "Enable auto-accept",
        "Accept quests immediately when their detail window opens.", "autoaccept")
    for _, option in ipairs({
        { "acceptNormal", "Normal quests", "Accept regular one-time quests." },
        { "acceptDaily", "Daily quests", "Accept daily quests." },
        { "acceptWeekly", "Weekly quests", "Accept weekly quests." },
        { "acceptRepeatable", "Repeatable quests", "Accept repeatable quests." },
        { "acceptTrivial", "Trivial (grey) quests", "Accept low-level grey quests." },
    }) do
        AddCheckbox(page, "quests." .. option[1], option[2], option[3], nil, nil, accept)
    end
    AddDropdown(page, "quests.toggleKey", "Pause key", PAUSE_KEYS,
        "Hold this modifier while interacting with an NPC to invert quest automation.")
    AddHeader(page, "Auto-Hand-In")
    local handIn = AddCheckbox(page, "quests.autoHandIn", "Enable auto-hand-in",
        "Continue and complete finished quests automatically. In Forever, hand in Scourgestones from your bags in batches of 20 Minion's, 10 Invader's, or 1 Corruptor's.", "autohandin")
    AddCheckbox(page, "quests.autoSelectReward", "Auto-select best reward",
        "Select the reward with the highest vendor price. Disable to choose rewards manually.", nil, nil, handIn)
end

local function StopCapture()
    if captureFrame then captureFrame:Hide() end
    if captureButton then captureButton:SetText("Capture Key") end
    captureButton = nil
    if Wild.dialogKeyCaptureStop == StopCapture then Wild.dialogKeyCaptureStop = nil end
end

local function CaptureKey(button)
    if InCombatLockdown() then Warn("Configure the dialog key outside combat."); return end
    if captureFrame and captureFrame:IsShown() then StopCapture(); return end
    ClearOwnedFocus()
    if GetCurrentKeyBoardFocus() then
        Warn("Close the current text field before capturing a key.")
        return
    end
    if Wild.dialogKeyCaptureStop then Wild.dialogKeyCaptureStop() end
    if not captureFrame then
        captureFrame = CreateFrame("Frame", nil, window)
        captureFrame:SetFrameStrata("TOOLTIP")
        captureFrame:EnableKeyboard(true)
        captureFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
        captureFrame:SetScript("OnEvent", StopCapture)
        captureFrame:SetScript("OnKeyDown", function(self, key)
            if InCombatLockdown() then StopCapture(); return end
            if GetCurrentKeyBoardFocus() then
                self:SetPropagateKeyboardInput(true)
                StopCapture()
                return
            end
            self:SetPropagateKeyboardInput(false)
            if key == "ESCAPE" then StopCapture(); return end
            if key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" or
                key == "LSHIFT" or key == "RSHIFT" then return end
            local binding = (IsControlKeyDown() and "CTRL-" or "") ..
                (IsAltKeyDown() and "ALT-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
            if Wild.SetDialogKey(binding, SOURCE) then StopCapture() end
        end)
    end
    Wild.dialogKeyCaptureStop = StopCapture
    captureButton = button
    captureFrame:SetPropagateKeyboardInput(true)
    captureFrame:Show()
    button:SetText("Press a key")
end

local function CreateDialogKeyPage()
    local page = AddPage("Dialog Key",
        "Only a physical key press can confirm an eligible dialog. Wild does not prepare confirmations in combat or while this window is open.")
    AddCheckbox(page, "dialogKey.enabled", "Enable dialog key",
        "Manually confirm standard popups, queue and role checks, and delve entry with a physical key press. " ..
        "Nothing is accepted automatically, in combat, or while Wild settings are open.", "dialog")
    local function KeyOptions()
        local current = Wild.GetSetting("dialogKey.key")
        local choices = { { current, GetBindingText(current) } }
        for _, key in ipairs({ "SPACE", "ENTER", "F2", "CTRL-F2" }) do
            if key ~= current then choices[#choices + 1] = { key, GetBindingText(key) } end
        end
        return choices
    end
    AddDropdown(page, "dialogKey.key", "Confirmation key", KeyOptions,
        "Choose a common key or use Capture Key to enter any supported keyboard key or modifier chord.",
        function(value) Wild.SetDialogKey(value, SOURCE) end)
    AddButton(page, "Custom confirmation key", "Capture Key", CaptureKey,
        "Press a key or modifier chord. Escape cancels. Normal key bindings are unchanged.")
    AddCheckbox(page, "dialogKey.destroy", "Allow item destruction with the dialog key",
        "Warning: the key can permanently destroy the item on your cursor, including valuable and quest items, " ..
        "without typing DELETE. Other typed confirmations and confirmation delays are never bypassed.")
    AddHeader(page, "Warning: item destruction is permanent",
        "Item destruction is a separate opt-in and is disabled by default.")
end

local function CreateGossipPage()
    local page = AddPage("Gossip")
    for _, option in ipairs({
        { "autoSelectSingle", "Auto-select single gossip option", "Select an NPC's only gossip option automatically." },
        { "autoSelectQuest", "Auto-select quest gossip options", "Select quest-related gossip options automatically." },
        { "autoSelectDelve", "Auto-select delve gossip options", "Select delve-related gossip options automatically." },
        { "autoSkip", "Auto-select skip options", "Select gossip options that offer to skip content." },
        { "skipIfQuest", "Skip when quests are available", "Do not auto-select a lone option when the NPC also offers quests." },
        { "darkmoonTeleport", "Auto-accept Darkmoon Faire teleport", "Accept the Darkmoon Faire teleport dialog automatically." },
    }) do
        if Wild.IsSettingAvailable("gossip." .. option[1]) then
            AddCheckbox(page, "gossip." .. option[1], option[2], option[3])
        end
    end
    AddDropdown(page, "gossip.toggleKey", "Pause key", PAUSE_KEYS,
        "Hold this modifier while interacting with an NPC to bypass gossip automation.")
end

local function CreateDarkmoonPage()
    local page = AddPage("Darkmoon Faire", "Open the shopping list at any time. Automatic display is optional.", true)
    AddCheckbox(page, "darkmoonFaire.showProfessionHelper", "Show profession helper",
        "Show a profession shopping list when entering a Darkmoon Faire staging area.")
    AddButton(page, "Profession shopping list", "Show Shopping List Now", function()
        Wild.ShowDarkmoonHelper()
    end, "Open the profession shopping list regardless of your location or the automatic helper setting.")
    return page
end

local function CreateSoireePage()
    local page = AddPage("Saltheril's Soiree",
        "Compare the four offers while Saltheril's invitation selector is open.", true)
    AddCheckbox(page, "soiree.enabled", "Show Soiree reputation advisor",
        "Open advisory help with Saltheril's weekly invitation selector. Enter all four current previews " ..
        "to compare gains, losses, Fortify, and Favor allocation toward Luminary.", "soiree")
    AddHeader(page, "Advice only",
        "The advisor reads live reputation but requires manual invitation effects. It never selects an " ..
        "invitation or spends Favors. Projections use base quest rewards, not future offers or reputation bonuses.")
    AddButton(page, "Current invitation selector", "Show Advisor Now", function()
        Wild.ShowSoireeAdvisor()
    end, "Open the advisor while Saltheril's four-invitation selector is open, even if automatic display is off.")
    return page
end

local function CreateEventsPage()
    local page = AddPage("Events", "Choose a recurring world event to configure its helpers.")
    local eventPages = { CreateDarkmoonPage() }
    if Wild.IsFeatureAvailable("soiree") then eventPages[#eventPages + 1] = CreateSoireePage() end
    for _, event in ipairs(eventPages) do
        local name = event.name
        AddButton(page, name, "Configure " .. name, function()
            Wild.OpenSettings(name)
        end, "Configure helpers for " .. name .. ".")
    end
end

local function CreateTooltipPage()
    local page = AddPage("Tooltips", "Use Wild Settings Open to show selected tooltip lines while this window is open.")
    local enabled = AddCheckbox(page, "tooltip.enabled", "Enable tooltip enhancements",
        "Add item information to tooltips using the visibility modes below.", "tooltip")
    AddHeader(page, "Tooltip Lines")
    local modes = {}
    for _, mode in ipairs(Wild.TOOLTIP_VISIBILITY_MODES) do
        modes[#modes + 1] = { mode.key, mode.label }
    end
    for _, line in ipairs(Wild.TOOLTIP_LINES) do
        AddDropdown(page, "tooltip.lines." .. line.key, line.label, modes,
            "Choose when " .. line.label .. " appears on item tooltips.", nil, enabled)
    end
end

local function CreateDelvePage()
    local page = AddPage("Delve")
    AddCheckbox(page, "delveAutoSelectPower", "Auto-select delve power",
        "Select the first available power when the choice window appears inside a delve.", "delve")
end

local function CreateVolumePage()
    local page = AddPage("Volume", "Set the timeout to 0 to keep the volume panel open.")
    local enabled = AddCheckbox(page, "volumeControl.enabled", "Enable Volume Button",
        "Show a draggable Wild icon. Left-click for volume controls; right-click for Wild settings.", "volume")
    AddNumber(page, "volumeControl.autoHideDelay", "Auto-hide timeout (seconds)", 0, 30, 0.5,
        "Hide the volume panel after this many seconds. Opening it starts the timer; each click or adjustment " ..
        "restarts it. The timer waits while you hold a control. Set 0 to keep the panel open. The number " ..
        "field also accepts delays above 30 seconds.",
        nil, nil, enabled, { allowAboveMaximum = true })
end

local function CreateItemSearchPage()
    local page = AddPage("Item Search", "Search the recorded locations of items across your characters and banks.")
    AddButton(page, "Recorded inventory", "Open Item Search", function() Wild.OpenItemSearch() end,
        "Open a list of all recorded items. Filter the list by name or item ID.")
    AddCheckbox(page, "itemSearch.showButton", "Show Item Search button",
        "Show a magnifying glass on screen. Left-click it to open Item Search.")
    AddCheckbox(page, "itemSearch.locked", "Lock button position",
        "Prevent the Item Search button from moving when you drag it. You can still click it.")
end

local function CreateDurabilityPage()
    local page = AddPage("Durability")
    AddCheckbox(page, "durability.showEquipped", "Show on equipped items",
        "Show durability on each equipment slot in the character panel.", "durabilityequipped")
    AddCheckbox(page, "durability.showEquippedTotal", "Show total durability overlay",
        "Show a draggable total equipped-durability overlay.", "durabilitytotal")
    AddCheckbox(page, "durability.showBags", "Show on bag items",
        "Show durability on equipment in your bags.", "durabilitybags")
end

local function DefinePages()
    local page = AddPage("Wild", "Changes apply immediately. Open Commands to find and copy command syntax.")
    AddHeader(page, "Shared Options")
    AddCheckbox(page, "includeReagentBag", "Include reagent bag",
        "Include your reagent bag when scanning player bags for automation rules.")
    AddDropdown(page, "intentBypassModifier", "Intent rule bypass key", {
        { "NONE", NONE_KEY }, { "SHIFT", SHIFT_KEY }, { "CTRL", CTRL_KEY }, { "ALT", ALT_KEY },
    }, "Hold this key until a bank, guild bank, vendor, or mailbox opens. Wild does not start intent rules for that visit. " ..
        "At a vendor, this includes Restock. At the mailbox, this key also skips automatic collection of incoming mail. " ..
        "Auto-repair and Warband auto-deposits still use their own settings.")
    AddPage("Commands").buildRows = AddCommandRows
    CreateLFGPage()
    CreateCirclePage()
    CreateSpeedPage()
    CreateCastHistoryPage()
    AddCanvas("Intent Rules", { "intents", "actors" }, nil, nil,
        "Rules run in list order. Include groups are alternatives. Conditions within a group must all match.")
    AddCanvas("Actors", "actors", nil, nil, "Use characters and labels to choose who runs an intent rule.")
    CreateAdvancedPage()
    AddCanvas("Character", {
        "vendorAutoRepair", "vendorRepairUseGuild", "reputationCollapseMode",
        "reputationCollapsedHeaders", "currencyCollapseMode", "currencyCollapsedHeaders",
    }, {
        "vendorAutoRepair", "vendorRepairUseGuild", "reputationCollapseMode", "currencyCollapseMode",
    }, nil, "Browse the Character Ledger. Set repair preferences and choose how the game groups reputation and currency lists.")
    CreateItemSearchPage()
    CreateFiltersPage("Auction House", "auctionHouse", "auctionhouse")
    CreateFiltersPage("Crafting Orders", "craftingOrders", "craftingorders")
    CreateMailPage()
    CreateLootPage()
    CreateContainersPage()
    CreateQuestsPage()
    CreateDialogKeyPage()
    CreateGossipPage()
    CreateEventsPage()
    CreateTooltipPage()
    AddCanvas("Dungeon Bar", "dungeonBar", {
        "dungeonBar.enabled", "dungeonBar.autoShowInInstance", "dungeonBar.showReadyCheck",
        "dungeonBar.showCancelPull", "dungeonBar.showCustomPull", "dungeonBar.customPullSeconds",
        "dungeonBar.showDisband", "dungeonBar.showTooltips", "dungeonBar.pullPresets",
    }, function()
        Wild.RebuildDungeonBar()
        if Wild.GetSetting("dungeonBar.enabled") then Wild.ShowDungeonBar() else Wild.HideDungeonBar() end
    end, "Choose which group actions appear and when the bar opens.")
    if Wild.IsFeatureAvailable("autoreply") then
        AddCanvas("Auto-Reply", "autoReply", {
            "autoReply.enabled", "autoReply.message", "autoReply.replyWhispers",
            "autoReply.replyBNetWhispers", "autoReply.onlyInProgress",
        })
    end
    if Wild.IsFeatureAvailable("delve") then CreateDelvePage() end
    CreateVolumePage()
    CreateDurabilityPage()
end

local NAV_GROUPS = {
    { "Overview", "Wild", "Commands" },
    { "Interface", "Center Circle", "Speed", "Cast History", "Tooltips", "Volume", "Durability" },
    { "Automation", "Intent Rules", "Actors", "Containers", "Container List", "Loot", "Mail",
        "Auction House", "Crafting Orders", "Quests", "Gossip", "Dialog Key" },
    { "Groups", "LFG", "Dungeon Bar", "Auto-Reply", "Delve" },
    { "World Events", "Events", "Darkmoon Faire", "Saltheril's Soiree" },
    { "Tools", "Character", "Item Search", "Advanced", "Error Text" },
}

local function CreateScroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(1, 1)
    scroll:SetScrollChild(body)
    scroll:HookScript("OnSizeChanged", function(_, width)
        if width > 0 then body:SetWidth(width) end
    end)
    return scroll, body
end

local function LayoutRows(page, width)
    if width < 400 then return end
    if page.layoutWidth == width and page.layoutCount == #page.rows then return end
    page.body:SetWidth(width)
    local offset = 4
    for _, entry in ipairs(page.rows) do
        if not entry.hidden then
            if not entry.frame then entry.frame, entry.height = entry.build(page.body) end
            local row = entry.frame
            local rowWidth = width - 10 - entry.indent
            row:SetPoint("TOPLEFT", page.body, "TOPLEFT", 4 + entry.indent, -offset)
            row:SetWidth(rowWidth)
            local height = type(entry.height) == "function" and entry.height(rowWidth) or entry.height
            row:SetHeight(height)
            offset = offset + height + 4
        elseif entry.frame then
            entry.frame:Hide()
        end
    end
    page.body:SetHeight(offset)
    page.layoutWidth, page.layoutCount = width, #page.rows
end

local function RefreshBindings(page, key)
    for _, binding in ipairs(page.bindings) do
        if not binding.key or MatchesKey(key, binding.key) then binding.refresh() end
    end
end

local function LoadFilters()
    local filters = Enum and Enum.AuctionHouseFilter
    if not filters then return false end
    for _, page in ipairs(pendingFilters) do
        AddFilters(page, filters)
        if page.body then
            LayoutRows(page, page.scroll:GetWidth())
            RefreshBindings(page)
        end
    end
    wipe(pendingFilters)
    return true
end

local function CanReset(page)
    if page.defaultKeys then return true end
    for _, binding in ipairs(page.bindings) do
        if binding.reset then return true end
    end
    return false
end

local function BuildPage(page)
    local frame = CreateFrame("Frame", nil, window.content)
    frame:Hide()
    frame:SetAllPoints()
    page.frame = frame
    if page.canvasPrefix then
        local editor = Wild.CreateSettingsCanvas(page.name, "Window")
        page.editor = editor
        editor:SetParent(frame)
        editor:SetAllPoints()
        editor:Show()
    else
        if page.buildRows then page.buildRows(page) end
        page.scroll, page.body = CreateScroll(frame)
        page.scroll:SetPoint("TOPLEFT")
        page.scroll:SetPoint("BOTTOMRIGHT", -20, 0)
        page.scroll:HookScript("OnSizeChanged", function(_, width)
            LayoutRows(page, width)
            RefreshBindings(page)
            if page == activePage then window.defaults:SetShown(CanReset(page)) end
        end)
        LayoutRows(page, page.scroll:GetWidth())
    end
end

function Wild.RefreshSettingsWindow(key, source)
    if not activePage or not window:IsVisible() then return end
    RefreshBindings(activePage, key)
    if activePage.editor and source ~= SOURCE and MatchesKey(key, activePage.canvasPrefix) then
        activePage.editor:OnRefresh()
    end
end

function Wild.RefreshCharacterLedger(source)
    if activePage and activePage.name == "Character" and window:IsVisible() and activePage.editor then
        activePage.editor:RefreshLedger(source)
    end
end

local function ResetPage()
    ClearOwnedFocus()
    HidePrompt()
    StopCapture()
    local page = activePage
    for _, binding in ipairs(page.bindings) do
        if binding.reset then binding.reset() end
    end
    if page.defaultKeys then
        for _, key in ipairs(page.defaultKeys) do
            Wild.SetSetting(key, Wild.GetDefaultSetting(key), SOURCE)
        end
        if page.onReset then page.onReset() end
        page.editor:OnRefresh()
    end
    RefreshBindings(page)
end

local function RevealPage(page)
    local scroll = window.navScroll
    local height = scroll:GetHeight()
    if height <= 0 then return end
    scroll:UpdateScrollChildRect()
    local top = scroll:GetVerticalScroll()
    local bottom = page.navOffset + page.navButton:GetHeight()
    if page.navOffset < top then
        scroll:SetVerticalScroll(page.navOffset)
    elseif bottom > top + height then
        scroll:SetVerticalScroll(math.min(bottom - height, scroll:GetVerticalScrollRange()))
    end
end

local function BuildNavigation()
    local scroll, body = CreateScroll(window.nav)
    window.navScroll = scroll
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -22, 8)
    local y = 4
    for _, group in ipairs(NAV_GROUPS) do
        local title = Text(body, "GameFontHighlightSmall", QUIET, group[1])
        title:SetPoint("TOPLEFT", 6, -y)
        y = y + 20
        for index = 2, #group do
            local name = group[index]
            local page = pages[name:lower()]
            if page then
                local button, label = Button(body, name, function() Wild.OpenSettings(name) end)
                button:SetPoint("TOPLEFT", page.child and 10 or 0, -y)
                button:SetPoint("RIGHT")
                button:SetHeight(26)
                label:SetJustifyH("LEFT")
                page.navButton, page.navLabel, page.navOffset = button, label, y
                y = y + 29
            end
        end
        y = y + 9
    end
    body:SetHeight(y)
    body:SetWidth(NAV_WIDTH - 30)
    scroll:HookScript("OnSizeChanged", function()
        if activePage and scroll:IsVisible() then RevealPage(activePage) end
    end)
end

LayoutWorkspace = function()
    local help = activePage and activePage.help
    local sideHelp = help and window:GetWidth() >= 1040
    local width = window:GetWidth() - 2 * MARGIN - GAP - NAV_WIDTH
    if sideHelp then width = width - HELP_WIDTH - GAP end
    window.workspace:SetWidth(width)
    window.detail:SetShown(not not sideHelp)
    window.inlineHelp:SetShown(help ~= nil and not sideHelp)
    local top = 52
    if sideHelp then
        window.detailText:SetText(help)
        window.detail:SetHeight(45 + math.ceil(window.detailText:GetStringHeight()))
    elseif help then
        window.inlineHelp:SetWidth(width - 24)
        window.inlineHelp:SetText(help)
        top = top + math.ceil(window.inlineHelp:GetStringHeight()) + 8
    end
    local bottom = window.prompt and window.prompt:IsShown() and 86 or 10
    window.content:SetPoint("TOPLEFT", window.workspace, "TOPLEFT", 10, -top)
    window.content:SetPoint("BOTTOMRIGHT", window.workspace, "BOTTOMRIGHT", -10, bottom)
end

local function FitWindow()
    local width = math.max(1, UIParent:GetWidth() - 4 * MARGIN)
    local height = math.max(1, UIParent:GetHeight() - 4 * MARGIN)
    -- Scale down only after the editors have their minimum usable width and height.
    local scale = math.min(1, width / MIN_WIDTH, height / MIN_HEIGHT)
    window:SetScale(scale)
    window:SetSize(math.min(MAX_WIDTH, math.floor(width / scale)), math.min(MAX_HEIGHT, math.floor(height / scale)))
    LayoutWorkspace()
    if activePage then RevealPage(activePage) end
end

local function StopDrag()
    if not window.dragging then return end
    window:StopMovingOrSizing()
    window.dragging = nil
end

local function CreateWindow()
    window = Surface("Frame", UIParent, GROUND, LINE)
    window:Hide()
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:SetDontSavePosition(true)
    window:EnableMouse(true)

    local header = Surface("Frame", window, PANEL, LINE)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(52)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        window.dragging = true
        window:StartMoving()
    end)
    header:SetScript("OnDragStop", StopDrag)
    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("LEFT", 12, 0)
    icon:SetTexture(MEDIA .. "Wild.tga")
    local brand = Title(header, 26, "Wild")
    brand:SetPoint("LEFT", icon, "RIGHT", 10, 0)
    local close = Button(header, CLOSE or "Close", function() window:Hide() end)
    close:SetSize(62, 26)
    close:SetPoint("RIGHT", -12, 0)

    window.nav = Surface("Frame", window, PANEL, LINE)
    window.nav:SetWidth(NAV_WIDTH)
    window.nav:SetPoint("TOPLEFT", header, "BOTTOMLEFT", MARGIN, -GAP)
    window.nav:SetPoint("BOTTOMLEFT", MARGIN, MARGIN)
    BuildNavigation()

    local workspace = Surface("Frame", window, PANEL, LINE)
    window.workspace = workspace
    workspace:SetPoint("TOPLEFT", window.nav, "TOPRIGHT", GAP, 0)
    workspace:SetPoint("BOTTOMLEFT", window.nav, "BOTTOMRIGHT", GAP, 0)
    window.pageTitle = Title(workspace, 22, "")
    window.pageTitle:SetPoint("TOPLEFT", 12, -13)
    window.defaults = Button(workspace, DEFAULTS or "Defaults", ResetPage)
    window.defaults:SetSize(94, 26)
    window.defaults:SetPoint("TOPRIGHT", -12, -10)
    AddTooltip(window.defaults, "Page Defaults", "Restore this page's settings without clearing rules, actors, or collected data.")
    window.inlineHelp = Text(workspace, "GameFontHighlightSmall", QUIET, "")
    window.inlineHelp:SetPoint("TOPLEFT", 12, -46)
    window.content = CreateFrame("Frame", nil, workspace)

    local detail = Surface("Frame", window, PANEL, LINE)
    window.detail = detail
    detail:SetPoint("TOPLEFT", workspace, "TOPRIGHT", GAP, 0)
    detail:SetWidth(HELP_WIDTH)
    local detailTitle = Text(detail, "GameFontHighlight", ACCENT, "About this page")
    detailTitle:SetPoint("TOPLEFT", 12, -12)
    window.detailText = Text(detail, "GameFontHighlightSmall", QUIET, "")
    window.detailText:SetPoint("TOPLEFT", detailTitle, "BOTTOMLEFT", 0, -8)
    window.detailText:SetWidth(HELP_WIDTH - 24)

    window:RegisterEvent("DISPLAY_SIZE_CHANGED")
    window:RegisterEvent("UI_SCALE_CHANGED")
    if not LoadFilters() then window:RegisterEvent("ADDON_LOADED") end
    window:SetScript("OnEvent", function(self, event)
        if event == "ADDON_LOADED" then
            if LoadFilters() then self:UnregisterEvent(event) end
        else
            StopDrag()
            self:ClearAllPoints()
            self:SetPoint("CENTER")
            FitWindow()
        end
    end)
    window:SetScript("OnShow", function() Wild.UpdateSettingsVisibility(true) end)
    window:SetScript("OnHide", function()
        StopDrag()
        StopCapture()
        HidePrompt()
        HideTooltip()
        ClearOwnedFocus()
        Wild.UpdateSettingsVisibility(false)
    end)
    FitWindow()
end

local PAGE_ALIASES = { ["auto reply"] = "auto-reply", soiree = "saltheril's soiree" }
local PAGE_FEATURES = { ["auto-reply"] = "autoreply", ["saltheril's soiree"] = "soiree", delve = "delve" }

function Wild.OpenSettings(name)
    if not Wild.db then Warn("Wild settings have not loaded yet."); return false end
    if name ~= nil and type(name) ~= "string" then
        Warn("Wild settings page must be a name.")
        return false
    end
    local key = name and strtrim(name):lower() or "wild"
    key = PAGE_ALIASES[key] or key
    local feature = PAGE_FEATURES[key]
    if feature then
        local available, reason = Wild.IsFeatureAvailable(feature)
        if not available then Warn(reason); return false end
    end
    if not next(pages) then DefinePages() end
    local page = pages[key]
    if not page then Warn("Unknown Wild settings page: " .. name); return false end
    if not window then CreateWindow() end
    if page ~= activePage then
        if activePage then
            StopCapture()
            HidePrompt()
            HideTooltip()
            ClearOwnedFocus()
            activePage.frame:Hide()
            Paint(activePage.navButton, RAISED, LINE)
            activePage.navLabel:SetTextColor(unpack(INK))
        end
        activePage = page
        if not page.frame then BuildPage(page) end
        Paint(page.navButton, MOON, MOON_EDGE)
        page.navLabel:SetTextColor(unpack(ACCENT))
        window.pageTitle:SetText(page.name)
        LayoutWorkspace()
        page.frame:Show()
    end
    window:Show()
    window:Raise()
    RefreshBindings(page)
    window.defaults:SetShown(CanReset(page))
    RevealPage(page)
    return true
end

Wild.OpenNativeSettings = Wild.OpenSettings
Wild.ToggleSettings = Wild.OpenSettings

function Wild.OpenCharacterLedger(view, characterKey, mailFilter)
    if not Wild.OpenSettings("Character") then return false end
    local ok, reason = activePage.editor:SelectLedger(view, characterKey, mailFilter)
    if not ok then Warn(reason) end
    return ok
end
