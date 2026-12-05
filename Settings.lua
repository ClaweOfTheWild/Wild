-- Wild: Settings canvas editors
local ADDON_NAME, Wild = ...

local refreshingPanels = false
local MENU_MAX_HEIGHT = 360

local function SetSetting(key, value, source)
    if not refreshingPanels then Wild.SetSetting(key, value, source or "settings") end
end

local function RefreshPanel(panel, callback)
    local focus = GetCurrentKeyBoardFocus()
    while focus do
        if focus == panel then return end
        focus = focus:GetParent()
    end
    local previous = refreshingPanels
    refreshingPanels = true
    local ok, message = pcall(callback, panel)
    refreshingPanels = previous
    if not ok then error(message, 0) end
end

local function PrepareSettingsPanel(panel)
    if panel.OnRefresh then return end
    local onShow = panel:GetScript("OnShow")
    if onShow then
        panel.OnRefresh = function(self) RefreshPanel(self, onShow) end
        panel:SetScript("OnShow", panel.OnRefresh)
    else
        panel.OnRefresh = function() end
    end
    local function GuardSliders(parent)
        for _, child in ipairs({ parent:GetChildren() }) do
            if child:GetObjectType() == "Slider" then
                local onValueChanged = child:GetScript("OnValueChanged")
                if onValueChanged then
                    child:SetScript("OnValueChanged", function(...)
                        if not refreshingPanels then onValueChanged(...) end
                    end)
                end
            end
            GuardSliders(child)
        end
    end
    GuardSliders(panel)
end

-- ============================================================
-- Helper: create an EditBox linked to a slider
-- ============================================================
local function CreateSliderEditBox(parent, slider, minVal, maxVal, isInt)
    local editBox = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    editBox:SetSize(50, 20)
    editBox:SetPoint("LEFT", slider, "RIGHT", 16, 0)
    editBox:SetAutoFocus(false)
    editBox:SetNumeric(false)
    editBox:SetMaxLetters(6)
    editBox:SetFontObject("GameFontHighlightSmall")

    local function ApplyValue()
        local text = editBox:GetText()
        local num = tonumber(text)
        if num then
            num = math.max(minVal, math.min(maxVal, num))
            if isInt then num = math.floor(num + 0.5) end
            slider:SetValue(num)
        end
        editBox:ClearFocus()
    end

    editBox:SetScript("OnEnterPressed", ApplyValue)
    editBox:SetScript("OnEditFocusLost", ApplyValue)

    slider:HookScript("OnValueChanged", function(_, value)
        if isInt then value = math.floor(value + 0.5) end
        editBox:SetText(isInt and tostring(value) or string.format("%.1f", value))
    end)

    return editBox
end

-- ============================================================
-- Helper: hook scroll child width to scroll frame
-- ============================================================
local function HookScrollChildWidth(scrollFrame, sc)
    scrollFrame:HookScript("OnSizeChanged", function(self, w)
        sc:SetWidth(w)
    end)
end

local function InitializeConditionAttributeDropdown(dropdown, onSelect)
    dropdown:SetupMenu(function(_, rootDescription)
        rootDescription:SetScrollMode(MENU_MAX_HEIGHT)
        local function AddAttribute(menu, attr)
            menu:CreateButton(attr.label, onSelect, attr):SetResponse(MenuResponse.CloseAll)
        end

        local lastCat, itemTypes, recipes
        for _, attr in ipairs(Wild.ATTRIBUTES) do
            if attr.category == "Item types and subtypes" then
                if not itemTypes then
                    itemTypes = rootDescription:CreateButton("Item types and subtypes")
                end
                if attr.subcategory == "Recipes" then
                    if not recipes then recipes = itemTypes:CreateButton("Recipes") end
                    AddAttribute(recipes, attr)
                else
                    AddAttribute(itemTypes, attr)
                end
            else
                if attr.category ~= lastCat then
                    if lastCat then rootDescription:CreateDivider() end
                    rootDescription:CreateTitle("|cff888888-- " .. attr.category .. " --|r")
                    lastCat = attr.category
                end
                AddAttribute(rootDescription, attr)
            end
        end
    end)
end

-- ============================================================
-- Tab: LFG Quick Apply
-- ============================================================
local function CreateLFGTab(namespace)
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("LFG")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Enhancements for the Premade Groups finder.|r")

    -- ===== Quick Apply Section =====
    local quickApplyCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    quickApplyCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    quickApplyCB.Text:SetText("Enable Quick Apply")
    quickApplyCB.tooltipText = "Single-click a group in the LFG tool to instantly apply instead of the normal multi-step process."

    quickApplyCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("lfg.quickApply", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local quickApplyHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    quickApplyHint:SetPoint("TOPLEFT", quickApplyCB, "BOTTOMLEFT", 22, -4)
    quickApplyHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    quickApplyHint:SetJustifyH("LEFT")
    quickApplyHint:SetText("|cff888888Click a group to auto-apply. Also auto-confirms the application dialog.|r")

    -- ===== Auto Confirm Role =====
    local autoRoleCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoRoleCB:SetPoint("TOPLEFT", quickApplyHint, "BOTTOMLEFT", -22, -12)
    autoRoleCB.Text:SetText("Auto-confirm role check")
    autoRoleCB.tooltipText = "Automatically accept the role confirmation popup when invited to a group."

    autoRoleCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("lfg.autoConfirmRole", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- ===== Auto Accept Role Check =====
    local autoRoleCheckCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoRoleCheckCB:SetPoint("TOPLEFT", autoRoleCB, "BOTTOMLEFT", 0, -12)
    autoRoleCheckCB.Text:SetText("Auto-accept role checks")
    autoRoleCheckCB.tooltipText = "Automatically accept the role check popup when someone in your group queues for a dungeon, raid, or battleground."

    autoRoleCheckCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("lfg.autoAcceptRoleCheck", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- ===== Keystone Panel Section =====
    local keySectionLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    keySectionLabel:SetPoint("TOPLEFT", autoRoleCheckCB, "BOTTOMLEFT", 2, -20)
    keySectionLabel:SetText("Keystone Panel")

    local keystoneCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    keystoneCB:SetPoint("TOPLEFT", keySectionLabel, "BOTTOMLEFT", -2, -8)
    keystoneCB.Text:SetText("Show keystone panel on LFG frame")
    keystoneCB.tooltipText = "Displays an overview of party member keystones beside the Premade Groups frame."

    keystoneCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("lfg.keystoneButtons", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        if Wild.__keystonePanelRefresh then Wild.__keystonePanelRefresh() end
    end)

    local anchorLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    anchorLabel:SetPoint("TOPLEFT", keystoneCB, "BOTTOMLEFT", 22, -8)
    anchorLabel:SetText("Panel position:")

    local ANCHOR_OPTIONS = { "RIGHT", "LEFT", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
    local anchorButtons = {}
    local anchorPrev = anchorLabel
    for i, key in ipairs(ANCHOR_OPTIONS) do
        local rb = CreateFrame("CheckButton", "WildKeystoneAnchor" .. (namespace or "") .. key, sc, "UIRadioButtonTemplate")
        if i == 1 then
            rb:SetPoint("TOPLEFT", anchorLabel, "BOTTOMLEFT", -2, -4)
        else
            rb:SetPoint("TOPLEFT", anchorButtons[i - 1], "BOTTOMLEFT", 0, -2)
        end
        rb.text = rb:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        rb.text:SetPoint("LEFT", rb, "RIGHT", 4, 0)
        rb.text:SetText(key:sub(1,1) .. key:sub(2):lower())
        rb.anchorKey = key
        rb:SetScript("OnClick", function(self)
            SetSetting("lfg.keystoneAnchor", self.anchorKey)
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            for _, ab in ipairs(anchorButtons) do
                ab:SetChecked(ab.anchorKey == self.anchorKey)
            end
            if Wild.__keystonePanelApplyAnchor then Wild.__keystonePanelApplyAnchor() end
        end)
        anchorButtons[i] = rb
    end

    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.lfg then
            local cfg = Wild.db.lfg
            quickApplyCB:SetChecked(cfg.quickApply)
            autoRoleCB:SetChecked(cfg.autoConfirmRole)
            autoRoleCheckCB:SetChecked(cfg.autoAcceptRoleCheck)
            keystoneCB:SetChecked(cfg.keystoneButtons ~= false)
            local curAnchor = cfg.keystoneAnchor or "RIGHT"
            for _, ab in ipairs(anchorButtons) do
                ab:SetChecked(ab.anchorKey == curAnchor)
            end
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Screen Center Circle
-- ============================================================
local function CreateCircleTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Screen Center Circle")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetText("|cff888888Draws a circle at the center of the screen to show your character position.|r")

    local circleCheckbox = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    circleCheckbox:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    circleCheckbox.Text:SetText("Enable Center Circle")
    circleCheckbox.tooltipText = "Show a circle at the center of the screen."

    circleCheckbox:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("screenCenterCircle", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
    end)

    -- Size slider
    local sizeLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    sizeLabel:SetPoint("TOPLEFT", circleCheckbox, "BOTTOMLEFT", 2, -12)
    sizeLabel:SetText("Size")

    local sizeSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    sizeSlider:SetPoint("TOPLEFT", sizeLabel, "BOTTOMLEFT", 0, -4)
    sizeSlider:SetMinMaxValues(1, 200)
    sizeSlider:SetValueStep(1)
    sizeSlider:SetObeyStepOnDrag(true)
    sizeSlider:SetWidth(200)
    sizeSlider.Low:SetText("1")
    sizeSlider.High:SetText("200")

    local syncingSize = false
    sizeSlider:SetScript("OnValueChanged", function(self, value)
        if syncingSize then return end
        value = math.floor(value + 0.5)
        SetSetting("screenCenterCircleSize", value)
        if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
    end)

    -- Custom editbox: allows values beyond the slider range
    local sizeEditBox = CreateFrame("EditBox", nil, sc, "InputBoxTemplate")
    sizeEditBox:SetSize(50, 20)
    sizeEditBox:SetPoint("LEFT", sizeSlider, "RIGHT", 16, 0)
    sizeEditBox:SetAutoFocus(false)
    sizeEditBox:SetNumeric(false)
    sizeEditBox:SetMaxLetters(6)
    sizeEditBox:SetFontObject("GameFontHighlightSmall")

    local function ApplySizeValue()
        local num = tonumber(sizeEditBox:GetText())
        if num and num >= 1 then
            num = math.floor(num + 0.5)
            SetSetting("screenCenterCircleSize", num)
            -- Clamp slider visual to its range without overwriting the db value
            syncingSize = true
            sizeSlider:SetValue(math.min(num, 200))
            syncingSize = false
            if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
        end
        sizeEditBox:ClearFocus()
    end

    sizeEditBox:SetScript("OnEnterPressed", ApplySizeValue)
    sizeEditBox:SetScript("OnEditFocusLost", ApplySizeValue)

    sizeSlider:HookScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        -- Only update text if slider matches db (avoid overwriting custom large values)
        if Wild.db.screenCenterCircleSize and value == math.min(Wild.db.screenCenterCircleSize, 200) then
            sizeEditBox:SetText(tostring(Wild.db.screenCenterCircleSize))
        else
            sizeEditBox:SetText(tostring(value))
        end
    end)

    -- Thickness slider
    local thicknessLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    thicknessLabel:SetPoint("TOPLEFT", sizeSlider, "BOTTOMLEFT", 0, -20)
    thicknessLabel:SetText("Thickness")

    local thicknessSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    thicknessSlider:SetPoint("TOPLEFT", thicknessLabel, "BOTTOMLEFT", 0, -4)
    thicknessSlider:SetMinMaxValues(1, 50)
    thicknessSlider:SetValueStep(1)
    thicknessSlider:SetObeyStepOnDrag(true)
    thicknessSlider:SetWidth(200)
    thicknessSlider.Low:SetText("1")
    thicknessSlider.High:SetText("50")

    thicknessSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        SetSetting("screenCenterCircleThickness", value)
        if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
    end)

    local thicknessEditBox = CreateSliderEditBox(sc, thicknessSlider, 1, 50, true)

    -- Opacity slider
    local opacityLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    opacityLabel:SetPoint("TOPLEFT", thicknessSlider, "BOTTOMLEFT", 0, -20)
    opacityLabel:SetText("Opacity")

    local opacitySlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    opacitySlider:SetPoint("TOPLEFT", opacityLabel, "BOTTOMLEFT", 0, -4)
    opacitySlider:SetMinMaxValues(0, 100)
    opacitySlider:SetValueStep(1)
    opacitySlider:SetObeyStepOnDrag(true)
    opacitySlider:SetWidth(200)
    opacitySlider.Low:SetText("0%")
    opacitySlider.High:SetText("100%")

    opacitySlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        SetSetting("screenCenterCircleColor.a", value / 100)
        if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
    end)

    local opacityEditBox = CreateSliderEditBox(sc, opacitySlider, 0, 100, true)

    -- Color picker
    local colorBtn = CreateFrame("Button", nil, sc)
    colorBtn:SetSize(24, 24)
    colorBtn:SetPoint("TOPLEFT", opacitySlider, "BOTTOMLEFT", 0, -20)

    local colorSwatch = colorBtn:CreateTexture(nil, "ARTWORK")
    colorSwatch:SetAllPoints()
    colorSwatch:SetColorTexture(1, 1, 1)

    local colorBorder = colorBtn:CreateTexture(nil, "BORDER")
    colorBorder:SetPoint("TOPLEFT", -1, 1)
    colorBorder:SetPoint("BOTTOMRIGHT", 1, -1)
    colorBorder:SetColorTexture(0.3, 0.3, 0.3)

    local colorLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    colorLabel:SetPoint("LEFT", colorBtn, "RIGHT", 8, 0)
    colorLabel:SetText("Circle Color")

    local function UpdateColorSwatch()
        local c = Wild.db.screenCenterCircleColor
        colorSwatch:SetColorTexture(c.r, c.g, c.b)
    end

    colorBtn:SetScript("OnClick", function()
        local c = Wild.db.screenCenterCircleColor
        local info = {}
        info.r, info.g, info.b = c.r, c.g, c.b
        info.hasOpacity = false
        info.swatchFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            SetSetting("screenCenterCircleColor.r", r)
            SetSetting("screenCenterCircleColor.g", g)
            SetSetting("screenCenterCircleColor.b", b)
            UpdateColorSwatch()
            if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
        end
        info.cancelFunc = function(prev)
            SetSetting("screenCenterCircleColor.r", prev.r)
            SetSetting("screenCenterCircleColor.g", prev.g)
            SetSetting("screenCenterCircleColor.b", prev.b)
            UpdateColorSwatch()
            if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    -- X Offset slider
    local offsetXLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    offsetXLabel:SetPoint("TOPLEFT", colorBtn, "BOTTOMLEFT", 0, -20)
    offsetXLabel:SetText("X Offset")

    local offsetXSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    offsetXSlider:SetPoint("TOPLEFT", offsetXLabel, "BOTTOMLEFT", 0, -4)
    offsetXSlider:SetMinMaxValues(-500, 500)
    offsetXSlider:SetValueStep(1)
    offsetXSlider:SetObeyStepOnDrag(true)
    offsetXSlider:SetWidth(200)
    offsetXSlider.Low:SetText("-500")
    offsetXSlider.High:SetText("500")

    offsetXSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        SetSetting("screenCenterCircleOffsetX", value)
        if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
    end)

    local offsetXEditBox = CreateSliderEditBox(sc, offsetXSlider, -500, 500, true)

    -- Y Offset slider
    local offsetYLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    offsetYLabel:SetPoint("TOPLEFT", offsetXSlider, "BOTTOMLEFT", 0, -20)
    offsetYLabel:SetText("Y Offset")

    local offsetYSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    offsetYSlider:SetPoint("TOPLEFT", offsetYLabel, "BOTTOMLEFT", 0, -4)
    offsetYSlider:SetMinMaxValues(-500, 500)
    offsetYSlider:SetValueStep(1)
    offsetYSlider:SetObeyStepOnDrag(true)
    offsetYSlider:SetWidth(200)
    offsetYSlider.Low:SetText("-500")
    offsetYSlider.High:SetText("500")

    offsetYSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        SetSetting("screenCenterCircleOffsetY", value)
        if Wild.UpdateScreenCenterCircle then Wild.UpdateScreenCenterCircle() end
    end)

    local offsetYEditBox = CreateSliderEditBox(sc, offsetYSlider, -500, 500, true)

    panel:SetScript("OnShow", function()
        if Wild.db then
            circleCheckbox:SetChecked(Wild.db.screenCenterCircle)
            local size = Wild.db.screenCenterCircleSize or 40
            sizeSlider:SetValue(math.min(size, 200))
            sizeEditBox:SetText(tostring(size))
            thicknessSlider:SetValue(Wild.db.screenCenterCircleThickness or 2)
            local opacityVal = math.floor((Wild.db.screenCenterCircleColor.a or 0.7) * 100 + 0.5)
            opacitySlider:SetValue(opacityVal)
            UpdateColorSwatch()
            offsetXSlider:SetValue(Wild.db.screenCenterCircleOffsetX or 0)
            offsetYSlider:SetValue(Wild.db.screenCenterCircleOffsetY or 0)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Cast History
-- ============================================================
local function CreateCastHistoryTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(720)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Cast History")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Shows GCD casts on the main track and non-GCD casts on available parallel tracks.|r")

    local enableCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    enableCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enableCB.Text:SetText("Enable Cast History")
    enableCB.tooltipText = "Record successful player spell casts and item uses."

    local sizeLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    sizeLabel:SetPoint("TOPLEFT", enableCB, "BOTTOMLEFT", 2, -16)
    sizeLabel:SetText("Icon Size")

    local sizeSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    sizeSlider:SetPoint("TOPLEFT", sizeLabel, "BOTTOMLEFT", 0, -4)
    sizeSlider:SetMinMaxValues(20, 100)
    sizeSlider:SetValueStep(1)
    sizeSlider:SetObeyStepOnDrag(true)
    sizeSlider:SetWidth(200)
    sizeSlider.Low:SetText("20")
    sizeSlider.High:SetText("100")
    sizeSlider:SetScript("OnValueChanged", function(_, value)
        if Wild.SetCastHistorySize then Wild.SetCastHistorySize(value) end
    end)
    local sizeEditBox = CreateSliderEditBox(sc, sizeSlider, 20, 100, true)

    local showTextCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    showTextCB:SetPoint("TOPLEFT", sizeSlider, "BOTTOMLEFT", -2, -16)
    showTextCB.Text:SetText("Show Spell Names")
    showTextCB.tooltipText = "Show the spell or item name below each icon."
    showTextCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        Wild.SetCastHistoryTextVisible(checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local textSizeLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    textSizeLabel:SetPoint("TOPLEFT", showTextCB, "BOTTOMLEFT", 2, -12)
    textSizeLabel:SetText("Text Size")

    local textSizeSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    textSizeSlider:SetPoint("TOPLEFT", textSizeLabel, "BOTTOMLEFT", 0, -4)
    textSizeSlider:SetMinMaxValues(8, 32)
    textSizeSlider:SetValueStep(1)
    textSizeSlider:SetObeyStepOnDrag(true)
    textSizeSlider:SetWidth(200)
    textSizeSlider.Low:SetText("8")
    textSizeSlider.High:SetText("32")
    textSizeSlider:SetScript("OnValueChanged", function(_, value)
        if Wild.SetCastHistoryTextSize then Wild.SetCastHistoryTextSize(value) end
    end)
    local textSizeEditBox = CreateSliderEditBox(sc, textSizeSlider, 8, 32, true)

    local lengthLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    lengthLabel:SetPoint("TOPLEFT", textSizeSlider, "BOTTOMLEFT", 0, -24)
    lengthLabel:SetText("History Length (GCD / non-GCD)")

    local lengthSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    lengthSlider:SetPoint("TOPLEFT", lengthLabel, "BOTTOMLEFT", 0, -4)
    lengthSlider:SetMinMaxValues(1, 20)
    lengthSlider:SetValueStep(1)
    lengthSlider:SetObeyStepOnDrag(true)
    lengthSlider:SetWidth(200)
    lengthSlider.Low:SetText("1")
    lengthSlider.High:SetText("20")
    lengthSlider:SetScript("OnValueChanged", function(_, value)
        if Wild.SetCastHistoryLength then Wild.SetCastHistoryLength(value) end
    end)
    local lengthEditBox = CreateSliderEditBox(sc, lengthSlider, 1, 20, true)

    local fadeLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fadeLabel:SetPoint("TOPLEFT", lengthSlider, "BOTTOMLEFT", 0, -24)
    fadeLabel:SetText("Fade After (seconds)")

    local fadeSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    fadeSlider:SetPoint("TOPLEFT", fadeLabel, "BOTTOMLEFT", 0, -4)
    fadeSlider:SetMinMaxValues(1, 30)
    fadeSlider:SetValueStep(0.5)
    fadeSlider:SetObeyStepOnDrag(true)
    fadeSlider:SetWidth(200)
    fadeSlider.Low:SetText("1")
    fadeSlider.High:SetText("30")
    fadeSlider:SetScript("OnValueChanged", function(_, value)
        if Wild.SetCastHistoryFadeAfter then Wild.SetCastHistoryFadeAfter(value) end
    end)
    local fadeEditBox = CreateSliderEditBox(sc, fadeSlider, 1, 30, false)

    local directionLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    directionLabel:SetPoint("TOPLEFT", fadeSlider, "BOTTOMLEFT", 0, -24)
    directionLabel:SetText("Slide Direction")

    local directionDropdown = CreateFrame("DropdownButton", nil, sc, "WowStyle1DropdownTemplate")
    directionDropdown:SetPoint("TOPLEFT", directionLabel, "BOTTOMLEFT", 0, -4)
    directionDropdown:SetWidth(140)

    local directionOptions = {
        { text = "Left", value = "LEFT" },
        { text = "Right", value = "RIGHT" },
        { text = "Up", value = "UP" },
        { text = "Down", value = "DOWN" },
    }
    local directionLabels = { LEFT = "Left", RIGHT = "Right", UP = "Up", DOWN = "Down" }

    directionDropdown:SetupMenu(function(_, rootDescription)
        for _, option in ipairs(directionOptions) do
            rootDescription:CreateRadio(option.text, function(value)
                return Wild.GetSetting("castHistory.direction") == value
            end, function(value)
                Wild.SetCastHistoryDirection(value)
                directionDropdown:OverrideText(directionLabels[value])
            end, option.value)
        end
    end)

    local spacingLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    spacingLabel:SetPoint("TOPLEFT", directionDropdown, "BOTTOMLEFT", 0, -16)
    spacingLabel:SetText("Track Spacing")

    local spacingSlider = CreateFrame("Slider", nil, sc, "OptionsSliderTemplate")
    spacingSlider:SetPoint("TOPLEFT", spacingLabel, "BOTTOMLEFT", 0, -4)
    spacingSlider:SetMinMaxValues(0, 100)
    spacingSlider:SetValueStep(1)
    spacingSlider:SetObeyStepOnDrag(true)
    spacingSlider:SetWidth(200)
    spacingSlider.Low:SetText("0")
    spacingSlider.High:SetText("100")
    spacingSlider:SetScript("OnValueChanged", function(_, value)
        if Wild.SetCastHistoryTrackSpacing then Wild.SetCastHistoryTrackSpacing(value) end
    end)
    local spacingEditBox = CreateSliderEditBox(sc, spacingSlider, 0, 100, true)

    local separator = sc:CreateTexture(nil, "ARTWORK")
    separator:SetHeight(1)
    separator:SetPoint("TOPLEFT", spacingSlider, "BOTTOMLEFT", 0, -24)
    separator:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    separator:SetColorTexture(0.4, 0.4, 0.4, 0.6)

    local positionHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    positionHeader:SetPoint("TOPLEFT", separator, "BOTTOMLEFT", 0, -12)
    positionHeader:SetText("Start Point")

    local positionHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    positionHint:SetPoint("TOPLEFT", positionHeader, "BOTTOMLEFT", 0, -4)
    positionHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    positionHint:SetJustifyH("LEFT")
    positionHint:SetText("|cff888888Unlock the cyan marker, then drag it to the point where new casts should appear.|r")

    local moveButton = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    moveButton:SetSize(130, 24)
    moveButton:SetPoint("TOPLEFT", positionHint, "BOTTOMLEFT", 0, -12)

    local resetButton = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    resetButton:SetSize(110, 24)
    resetButton:SetPoint("LEFT", moveButton, "RIGHT", 8, 0)
    resetButton:SetText("Reset Position")
    resetButton:SetScript("OnClick", function()
        Wild.ResetCastHistoryPosition()
    end)

    local clearButton = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    clearButton:SetSize(100, 24)
    clearButton:SetPoint("TOPLEFT", moveButton, "BOTTOMLEFT", 0, -10)
    clearButton:SetText("Clear History")
    clearButton:SetScript("OnClick", function()
        Wild.ClearCastHistory()
    end)

    local testButton = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    testButton:SetSize(100, 24)
    testButton:SetPoint("LEFT", clearButton, "RIGHT", 8, 0)
    testButton:SetText("Test Tracks")
    testButton:SetScript("OnClick", function()
        Wild.AddCastHistorySpell(6603, true)
        Wild.AddCastHistorySpell(6603, false)
    end)

    local function UpdateButtons()
        local config = Wild.db and Wild.db.castHistory
        local moving = config and config.locked == false
        moveButton:SetText(moving and "Lock Start Point" or "Unlock Start Point")
        if config and config.enabled then
            testButton:Enable()
        else
            testButton:Disable()
        end
    end

    moveButton:SetScript("OnClick", function()
        local config = Wild.db and Wild.db.castHistory
        if not config then return end
        Wild.SetCastHistoryMoveMode(config.locked ~= false)
        UpdateButtons()
    end)

    enableCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        Wild.SetCastHistoryEnabled(checked)
        UpdateButtons()
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    panel:SetScript("OnShow", function()
        local config = Wild.db and Wild.db.castHistory
        if not config then return end
        enableCB:SetChecked(config.enabled)
        sizeSlider:SetValue(config.iconSize or 48)
        sizeEditBox:SetText(tostring(config.iconSize or 48))
        showTextCB:SetChecked(config.showText ~= false)
        textSizeSlider:SetValue(config.textSize or 12)
        textSizeEditBox:SetText(tostring(config.textSize or 12))
        lengthSlider:SetValue(config.historyLength or 8)
        lengthEditBox:SetText(tostring(config.historyLength or 8))
        fadeSlider:SetValue(config.fadeAfter or 5)
        fadeEditBox:SetText(string.format("%.1f", config.fadeAfter or 5))
        directionDropdown:OverrideText(directionLabels[config.direction] or "Right")
        spacingSlider:SetValue(config.trackSpacing or 8)
        spacingEditBox:SetText(tostring(config.trackSpacing or 8))
        UpdateButtons()
    end)

    return panel
end

-- ============================================================
-- Bank Tabs (Character, Warband, Guild) - shared rule editor
-- ============================================================

local QUALITY_COLORS = {
    [0] = "|cff9d9d9d", [1] = "|cffffffff", [2] = "|cff1eff00",
    [3] = "|cff0070dd", [4] = "|cffa335ee", [5] = "|cffff8000",
}
local QUALITY_NAMES = {
    [0] = "Poor", [1] = "Common", [2] = "Uncommon",
    [3] = "Rare", [4] = "Epic", [5] = "Legendary",
}

local function GetItemClassList()
    local classes = {}
    for classID = 0, 20 do
        local name = C_Item.GetItemClassInfo(classID)
        if name and name ~= "" then
            table.insert(classes, { classID = classID, name = name })
        end
    end
    return classes
end

local function GetItemSubClassList(classID)
    local subs = {}
    if not classID or classID < 0 then return subs end
    for subID = 0, 30 do
        local name = C_Item.GetItemSubClassInfo(classID, subID)
        if name and name ~= "" then
            table.insert(subs, { subclassID = subID, name = name })
        end
    end
    return subs
end

-- ============================================================
-- Tab: Character
-- ============================================================
local LEDGER_VIEWS = {
    { "profile", "Profile" }, { "bags", "Bags" }, { "equipped", "Equipment" },
    { "bank", "Personal bank" }, { "inbox", "Inbox attachments" }, { "outgoing", "Outgoing Mail" },
}
local LEDGER_MAIL_FILTERS = {
    { "all", "All recorded sends" }, { "sender", "Selected sender" }, { "recipient", "Selected recipient" },
}
local LEDGER_LOCATION = { bags = "bags", equipped = "equipped", bank = "bank", inbox = "mail" }

local function LedgerLabel(choices, key)
    for _, choice in ipairs(choices) do
        if choice[1] == key then return choice[2] end
    end
end

local function CreateLedgerSection(parent, onResize)
    local section = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    section:SetPoint("TOPLEFT", 16, -16)
    section:SetPoint("TOPRIGHT", -16, -16)
    section:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    section:SetBackdropColor(0.07, 0.11, 0.09, 0.8)
    section:SetBackdropBorderColor(0.24, 0.34, 0.28, 1)

    local function Text(owner, font)
        local text = owner:CreateFontString(nil, "ARTWORK", font)
        text:SetJustifyH("LEFT")
        return text
    end

    local title = section:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 12, -12)
    title:SetText("Character Ledger")
    local hint = Text(section, "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    hint:SetText("Browse recorded data without changing characters or rules. Open each character's bank and mailbox to record their contents.")

    local function Dropdown(width)
        local frame = CreateFrame("DropdownButton", nil, section, "WowStyle1DropdownTemplate")
        frame:SetSize(width, 24)
        return frame
    end
    local characterMenu, viewMenu, roleMenu = Dropdown(224), Dropdown(154), Dropdown(174)
    characterMenu:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -8)
    viewMenu:SetPoint("LEFT", characterMenu, "RIGHT", 8, 0)
    roleMenu:SetPoint("TOPLEFT", characterMenu, "BOTTOMLEFT", 0, -8)

    local status = Text(section, "GameFontHighlightSmall")
    local pager = CreateFrame("Frame", nil, section)
    pager:SetSize(300, 22)
    pager:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -6)
    local function PageButton(text)
        local button = CreateFrame("Button", nil, pager, "UIPanelButtonTemplate")
        button:SetSize(74, 22)
        button:SetText(text)
        return button
    end
    local previous, nextPage = PageButton("Previous"), PageButton("Next")
    previous:SetPoint("LEFT")
    nextPage:SetPoint("LEFT", previous, "RIGHT", 4, 0)
    local pageText = pager:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    pageText:SetPoint("LEFT", nextPage, "RIGHT", 8, 0)

    local body = CreateFrame("Frame", nil, section)
    local rows, used = {}, 0
    local selectedKey, view, role, page = nil, "profile", "all", 1

    local function HideItemTooltip(row)
        if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
    end
    local function AddRow(text, detail, item)
        used = used + 1
        local row = rows[used]
        if not row then
            row = CreateFrame("Frame", nil, body)
            row.label = Text(row, "GameFontHighlight")
            row.label:SetPoint("TOPLEFT", 0, -3)
            row.detail = Text(row, "GameFontHighlightSmall")
            row.detail:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
            row.wildLedgerItem = true
            row:SetScript("OnEnter", function(self)
                if self.item then Wild.ShowRecordedItemTooltip(self, self.item) end
            end)
            row:SetScript("OnLeave", HideItemTooltip)
            row:SetScript("OnHide", HideItemTooltip)
            rows[used] = row
        end
        if row.item ~= item then HideItemTooltip(row) end
        row.item = item
        row:EnableMouse(item ~= nil)
        row.label:SetText(text)
        row.detail:SetText(detail or "")
        row.detail:SetShown(detail ~= nil)
        row:Show()
    end

    local function Layout()
        local width = math.max(1, section:GetWidth() - 24)
        hint:SetWidth(width)
        status:SetWidth(width)
        status:ClearAllPoints()
        status:SetPoint("TOPLEFT", view == "outgoing" and roleMenu or characterMenu, "BOTTOMLEFT", 0, -8)
        body:ClearAllPoints()
        body:SetPoint("TOPLEFT", pager:IsShown() and pager or status, "BOTTOMLEFT", 0, -6)
        body:SetWidth(width)
        local height = 0
        for index, row in ipairs(rows) do
            if index > used then
                row:Hide()
                row.item = nil
            else
                row:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -height)
                row:SetWidth(width)
                row.label:SetWidth(width)
                row.detail:SetWidth(width)
                local rowHeight = math.max(14, math.ceil(row.label:GetStringHeight())) + 6
                if row.detail:IsShown() then rowHeight = rowHeight + math.ceil(row.detail:GetStringHeight()) + 3 end
                row:SetHeight(rowHeight)
                height = height + rowHeight
            end
        end
        body:SetHeight(math.max(1, height))
        local controls = 24 + (view == "outgoing" and 32 or 0) + (pager:IsShown() and 28 or 0)
        section:SetHeight(52 + controls + height + math.ceil(title:GetStringHeight())
            + math.ceil(hint:GetStringHeight()) + math.ceil(status:GetStringHeight()))
        onResize(section:GetHeight())
    end
    local lastWidth
    section:HookScript("OnSizeChanged", function(_, width)
        if width == lastWidth or width <= 0 then return end
        lastWidth = width
        Layout()
    end)

    local function ObservationText(label, record)
        if not record then return label .. ": not observed" end
        return label .. (record.isFresh and ": observed this session" or ": last known")
            .. " - " .. date("%Y-%m-%d %H:%M:%S", record.observedAt)
    end
    local function ItemText(item)
        return string.format("%dx %s (ID %d)", item.count, Wild.GetRecordedItemName(item) or "Unknown item", item.itemID)
    end
    local function RenderPage(records, pageSize, render)
        local pages = math.max(1, math.ceil(#records / pageSize))
        page = math.max(1, math.min(page, pages))
        pager:SetShown(pages > 1)
        previous:SetEnabled(page > 1)
        nextPage:SetEnabled(page < pages)
        pageText:SetText(string.format("Page %d of %d", page, pages))
        for index = (page - 1) * pageSize + 1, math.min(#records, page * pageSize) do render(records[index]) end
    end
    local function CharacterLabel(character)
        return character.key .. (character.isCurrent and " (current)" or " (last known)")
    end
    local function Refresh()
        local current, selected
        for index, character in ipairs(Wild.GetLedgerCharacters()) do
            if index == 1 then current = character end
            if character.key == selectedKey then selected = character end
        end
        selected = selected or current
        selectedKey = selected and selected.key
        characterMenu:OverrideText(selected and CharacterLabel(selected) or "No character available")
        viewMenu:OverrideText(LedgerLabel(LEDGER_VIEWS, view))
        roleMenu:OverrideText(LedgerLabel(LEDGER_MAIL_FILTERS, role))
        characterMenu:SetEnabled(selected ~= nil)
        viewMenu:SetEnabled(selected ~= nil)
        roleMenu:SetEnabled(selected ~= nil)
        roleMenu:SetShown(view == "outgoing")
        used = 0
        pager:Hide()
        if not selected then
            status:SetText("The Ledger is not available because Wild cannot identify this client or ruleset.")
        elseif view == "profile" then
            local profile = Wild.GetLedgerProfile(selectedKey)
            status:SetText(ObservationText("Character profile", profile))
            if profile then
                local class = Wild.CLASS_LABELS and Wild.CLASS_LABELS[profile.class] or profile.class
                local professions = {}
                for id, name in pairs(profile.professions or {}) do
                    professions[#professions + 1] = type(name) == "string" and name or ("Skill " .. id)
                end
                table.sort(professions)
                AddRow("Level: " .. profile.level)
                AddRow("Item level: " .. (profile.ilvl or "Unknown"))
                AddRow("Class: " .. (class or "Unknown") .. "   Race: " .. (profile.race or "Unknown")
                    .. "   Faction: " .. (profile.faction or "Unknown"))
                AddRow("Primary professions: " .. (not profile.professions and "Unknown"
                    or #professions == 0 and "None" or table.concat(professions, ", ")))
            end
        elseif view == "outgoing" then
            local available, gold = Wild.CanObserveOutgoingMail()
            local limit = not available and " New sends cannot be recorded on this client."
                or not gold and " Outgoing gold is not available." or ""
            status:SetText("Retained, observed sends only. Sent does not mean delivered." .. limit)
            local records = Wild.GetOutgoingMail(role, selectedKey)
            if #records == 0 then AddRow("No confirmed sends recorded for this filter.") end
            RenderPage(records, 6, function(send)
                local items = {}
                for _, item in ipairs(send.items) do items[#items + 1] = ItemText(item) end
                local copper = send.copper == nil and "Gold not observed"
                    or send.copper == 0 and "No gold sent" or "Gold sent: " .. Wild.FormatGold(send.copper)
                local detail = "Confirmed: " .. date("%Y-%m-%d %H:%M:%S", send.sentAt) .. "   " .. copper
                detail = detail .. "\n" .. (#items == 0 and "No attachments" or table.concat(items, ", "))
                AddRow("Sent: " .. send.sender .. " to " .. send.recipient .. (send.recipientCharacter and " (owned)" or ""), detail)
            end)
        else
            local location = LEDGER_LOCATION[view]
            local snapshot = Wild.GetLedgerStorage(selectedKey, location)
            local text = ObservationText(LedgerLabel(LEDGER_VIEWS, view), snapshot)
            if snapshot and not snapshot.isComplete then
                text = text .. (snapshot.isComplete == false and " (partial read)" or " (coverage not recorded)")
            end
            status:SetText(text)
            if snapshot then
                if #snapshot.items == 0 then AddRow("No items in this observation.") end
                RenderPage(snapshot.items, 12, function(item)
                    local extra = item.location ~= location and (" - " .. Wild.GetInventoryLocationLabel(item.location)) or ""
                    AddRow(ItemText(item) .. extra, nil, item)
                end)
            end
        end
        Layout()
    end

    characterMenu:SetupMenu(function(_, menu)
        menu:SetScrollMode(MENU_MAX_HEIGHT)
        for _, character in ipairs(Wild.GetLedgerCharacters()) do
            menu:CreateRadio(CharacterLabel(character), function(key) return key == selectedKey end,
                function(key) selectedKey, page = key, 1; Refresh() end, character.key)
        end
    end)
    viewMenu:SetupMenu(function(_, menu)
        for _, choice in ipairs(LEDGER_VIEWS) do
            menu:CreateRadio(choice[2], function(value) return view == value end,
                function(value) view, page = value, 1; Refresh() end, choice[1])
        end
    end)
    roleMenu:SetupMenu(function(_, menu)
        for _, choice in ipairs(LEDGER_MAIL_FILTERS) do
            menu:CreateRadio(choice[2], function(value) return role == value end,
                function(value) role, page = value, 1; Refresh() end, choice[1])
        end
    end)
    previous:SetScript("OnClick", function() page = page - 1; Refresh() end)
    nextPage:SetScript("OnClick", function() page = page + 1; Refresh() end)

    local function Select(wantedView, characterKey, wantedRole)
        wantedView, wantedRole = wantedView or "profile", wantedRole or "all"
        if not LedgerLabel(LEDGER_VIEWS, wantedView) or not LedgerLabel(LEDGER_MAIL_FILTERS, wantedRole) then
            return false, "Unknown Character Ledger view or mail filter."
        end
        local key
        if characterKey then
            if type(characterKey) ~= "string" then return false, "Use a character name and realm." end
            local lower = strlower or string.lower
            for _, character in ipairs(Wild.GetLedgerCharacters()) do
                if lower(character.key) == lower(characterKey) then key = character.key; break end
            end
            if not key then return false, "No Ledger character matches that name and realm." end
        end
        selectedKey, view, role, page = key, wantedView, wantedRole, 1
        Refresh()
        return true
    end
    local function RefreshObservation(source)
        if not source or source == "profile" or source == view or source == LEDGER_LOCATION[view] then Refresh() end
    end
    return section, RefreshObservation, Select
end

local function CreateCharacterTab(namespace)
    local panel = CreateFrame("Frame")
    local source = "settings"

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(1600)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)
    local settingsHeight = 1600
    local ledger, RefreshLedger, SelectLedger = CreateLedgerSection(sc, function(height)
        sc:SetHeight(settingsHeight + height)
    end)
    function panel:RefreshLedger(source) RefreshLedger(source) end
    function panel:SelectLedger(...)
        local ok, reason = SelectLedger(...)
        if ok then scrollFrame:SetVerticalScroll(0) end
        return ok, reason
    end

    -- =========================================
    -- Section: Vendor
    -- =========================================
    local vendorTitle = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    vendorTitle:SetPoint("TOPLEFT", ledger, "BOTTOMLEFT", 0, -24)
    vendorTitle:SetText("Vendor")

    local vendorDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    vendorDesc:SetPoint("TOPLEFT", vendorTitle, "BOTTOMLEFT", 0, -8)
    vendorDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    vendorDesc:SetJustifyH("LEFT")
    vendorDesc:SetText("|cff888888Automate interactions when visiting a vendor.|r")

    local repairCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    repairCB:SetPoint("TOPLEFT", vendorDesc, "BOTTOMLEFT", -2, -16)
    repairCB.Text:SetText("Auto-Repair")
    repairCB.tooltipText = "Automatically repair all equipment when you open a vendor that can repair."

    repairCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("vendorAutoRepair", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local guildRepairCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    guildRepairCB:SetPoint("TOPLEFT", repairCB, "BOTTOMLEFT", 20, -4)
    guildRepairCB.Text:SetText("Use guild funds first")
    guildRepairCB.tooltipText = "Attempt to repair using guild bank funds before using your own gold."

    guildRepairCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("vendorRepairUseGuild", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- Separator before Reputation
    local vendorSep = sc:CreateTexture(nil, "ARTWORK")
    vendorSep:SetHeight(1)
    vendorSep:SetPoint("TOPLEFT", guildRepairCB, "BOTTOMLEFT", -18, -24)
    vendorSep:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    vendorSep:SetColorTexture(0.3, 0.3, 0.35, 0.6)

    -- =========================================
    -- Section: Reputation
    -- =========================================
    local repTitle = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    repTitle:SetPoint("TOPLEFT", vendorSep, "BOTTOMLEFT", 0, -16)
    repTitle:SetText("Reputation")

    local repDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    repDesc:SetPoint("TOPLEFT", repTitle, "BOTTOMLEFT", 0, -8)
    repDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    repDesc:SetJustifyH("LEFT")
    repDesc:SetText("|cff888888Manage how the reputation panel displays when opened.|r")

    local repModeLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    repModeLabel:SetPoint("TOPLEFT", repDesc, "BOTTOMLEFT", 0, -16)
    repModeLabel:SetText("Collapse mode:")

    local REP_MODES = {
        { text = "Off", value = "off", desc = "Do nothing — leave headers as they are." },
        { text = "Collapse All", value = "all", desc = "Collapse every expansion header." },
        { text = "Current Expansion Only", value = "current", desc = "Keep only the current expansion expanded, collapse the rest." },
        { text = "Remember My Settings", value = "remember", desc = "Save which headers you collapsed and restore them next time." },
    }

    local REP_MODE_DISPLAY = {}
    for _, m in ipairs(REP_MODES) do REP_MODE_DISPLAY[m.value] = m.text end

    local repModeDropdown = CreateFrame("DropdownButton", "WildRepCollapseModeDD" .. (namespace or ""), sc, "WowStyle1DropdownTemplate")
    repModeDropdown:SetPoint("LEFT", repModeLabel, "RIGHT", 8, -2)
    repModeDropdown:SetWidth(200)

    repModeDropdown:SetupMenu(function(_, rootDescription)
        for _, opt in ipairs(REP_MODES) do
            rootDescription:CreateRadio(opt.text, function(value)
                return Wild.GetSetting("reputationCollapseMode") == value
            end, function(value)
                SetSetting("reputationCollapseMode", value, source)
                repModeDropdown:OverrideText(REP_MODE_DISPLAY[value])
            end, opt.value)
        end
    end)

    local repModeHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    repModeHint:SetPoint("TOPLEFT", repModeLabel, "BOTTOMLEFT", 0, -28)
    repModeHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    repModeHint:SetJustifyH("LEFT")
    repModeHint:SetText("|cff888888Controls how expansion headers collapse when you open the reputation panel.|r")

    -- =========================================
    -- Section: Currency
    -- =========================================
    local currSep = sc:CreateTexture(nil, "ARTWORK")
    currSep:SetHeight(1)
    currSep:SetPoint("TOPLEFT", repModeHint, "BOTTOMLEFT", 0, -24)
    currSep:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    currSep:SetColorTexture(0.3, 0.3, 0.35, 0.6)

    local currTitle = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    currTitle:SetPoint("TOPLEFT", currSep, "BOTTOMLEFT", 0, -16)
    currTitle:SetText("Currency")

    local currDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    currDesc:SetPoint("TOPLEFT", currTitle, "BOTTOMLEFT", 0, -8)
    currDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    currDesc:SetJustifyH("LEFT")
    currDesc:SetText("|cff888888This list shows the signed-in character's currencies. Choose how expansion groups are displayed.|r")

    local currModeLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    currModeLabel:SetPoint("TOPLEFT", currDesc, "BOTTOMLEFT", 0, -16)
    currModeLabel:SetText("Collapse mode:")

    local CURR_MODES = {
        { text = "Off", value = "off", desc = "Show all groups expanded." },
        { text = "Collapse All", value = "all", desc = "Collapse every expansion group." },
        { text = "Current Expansion Only", value = "current", desc = "Keep only the current expansion expanded." },
        { text = "Remember My Settings", value = "remember", desc = "Restore headers exactly as you left them." },
    }

    local CURR_MODE_DISPLAY = {}
    for _, m in ipairs(CURR_MODES) do CURR_MODE_DISPLAY[m.value] = m.text end

    local currModeDropdown = CreateFrame("DropdownButton", "WildCurrCollapseModeDD" .. (namespace or ""), sc, "WowStyle1DropdownTemplate")
    currModeDropdown:SetPoint("LEFT", currModeLabel, "RIGHT", 8, -2)
    currModeDropdown:SetWidth(200)

    -- Container for currency rows
    local listFrame = CreateFrame("Frame", nil, sc)
    listFrame:SetPoint("TOPLEFT", currModeLabel, "BOTTOMLEFT", 0, -36)
    listFrame:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    listFrame:SetHeight(1)

    local elements = {}

    local function ClearElements()
        for _, el in ipairs(elements) do
            el:Hide()
        end
    end

    local function GetOrCreateHeader(parent, index)
        local key = "h" .. index
        if elements[key] then return elements[key] end

        local row = CreateFrame("Button", nil, parent)
        row:SetHeight(24)
        row:SetPoint("LEFT", 0, 0)
        row:SetPoint("RIGHT", 0, 0)

        row.arrow = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.arrow:SetPoint("LEFT", 4, 0)
        row.arrow:SetWidth(16)

        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        row.label:SetPoint("LEFT", row.arrow, "RIGHT", 4, 0)
        row.label:SetJustifyH("LEFT")

        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints()
        row.bg:SetColorTexture(0.15, 0.15, 0.18, 0.6)

        elements[key] = row
        return row
    end

    local function GetOrCreateRow(parent, index)
        if elements[index] then return elements[index] end

        local row = CreateFrame("Frame", nil, parent)
        row:SetHeight(22)
        row:SetPoint("LEFT", 0, 0)
        row:SetPoint("RIGHT", 0, 0)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT", 20, 0)

        row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWidth(240)

        row.amount = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.amount:SetPoint("RIGHT", -8, 0)
        row.amount:SetJustifyH("RIGHT")

        elements[index] = row
        return row
    end

    local currentGroups

    local function RefreshList()
        ClearElements()

        local mode = (Wild.db and Wild.db.currencyCollapseMode) or "off"
        local groups = Wild.GetGroupedCurrencies(mode)
        currentGroups = groups

        local yOffset = 0
        local elemIdx = 0
        local headerIdx = 0

        for gi, group in ipairs(groups) do
            headerIdx = headerIdx + 1
            local header = GetOrCreateHeader(listFrame, headerIdx)
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 0, yOffset)
            header.arrow:SetText(group.collapsed and "+" or "\226\128\147")
            header.label:SetText(group.headerName)
            header:SetScript("OnClick", function()
                group.collapsed = not group.collapsed
                if mode == "remember" then Wild.SaveCurrencyCollapseState(currentGroups, source) end
                RefreshList()
            end)
            header:Show()
            yOffset = yOffset - 24

            if not group.collapsed then
                for _, cur in ipairs(group.currencies) do
                    elemIdx = elemIdx + 1
                    local row = GetOrCreateRow(listFrame, elemIdx)
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 0, yOffset)

                    if cur.iconFileID then
                        row.icon:SetTexture(cur.iconFileID)
                        row.icon:Show()
                    else
                        row.icon:Hide()
                    end

                    row.name:SetText(cur.name or "???")

                    local qtyText = tostring(cur.quantity or 0)
                    if cur.maxQuantity and cur.maxQuantity > 0 then
                        qtyText = qtyText .. " / " .. cur.maxQuantity
                    end
                    row.amount:SetText(qtyText)

                    row:Show()
                    yOffset = yOffset - 22
                end
            end
        end

        listFrame:SetHeight(math.max(1, -yOffset))
        settingsHeight = math.max(1600, 500 + (-yOffset))
        sc:SetHeight(settingsHeight + ledger:GetHeight())
    end

    currModeDropdown:SetupMenu(function(_, rootDescription)
        for _, opt in ipairs(CURR_MODES) do
            rootDescription:CreateRadio(opt.text, function(value)
                return Wild.GetSetting("currencyCollapseMode") == value
            end, function(value)
                SetSetting("currencyCollapseMode", value, source)
                currModeDropdown:OverrideText(CURR_MODE_DISPLAY[value])
                RefreshList()
            end, opt.value)
        end
    end)

    panel:SetScript("OnShow", function()
        RefreshLedger()
        if Wild.db then
            repairCB:SetChecked(Wild.db.vendorAutoRepair)
            guildRepairCB:SetChecked(Wild.db.vendorRepairUseGuild)
            repModeDropdown:OverrideText(REP_MODE_DISPLAY[Wild.db.reputationCollapseMode] or "Off")
            currModeDropdown:OverrideText(CURR_MODE_DISPLAY[Wild.db.currencyCollapseMode] or "Off")
        end
        RefreshList()
    end)

    panel:SetScript("OnHide", function()
        if Wild.db and Wild.db.currencyCollapseMode == "remember" and currentGroups then
            Wild.SaveCurrencyCollapseState(currentGroups, source)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Auction House
-- ============================================================

local function CreateAuctionHouseTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Auction House")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Configure default filters applied every time the Auction House opens.|r")

    -- Enable checkbox
    local enableCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    enableCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enableCB.Text:SetText("Enable default Auction House filters")
    enableCB.tooltipText = "Automatically apply the selected filters whenever you open the Auction House."

    enableCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("auctionHouse.enabled", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- Filter list: enum key, display label (enum resolved lazily since AH UI loads on demand)
    local filterDefs = {
        { key = "UncollectedOnly",     label = "Uncollected Only" },
        { key = "UsableOnly",          label = "Usable Only" },
        { key = "CurrentExpansionOnly", label = "Current Expansion Only" },
        { section = "Equipment" },
        { key = "UpgradesOnly",        label = "Upgrades Only" },
        { section = "Rarity" },
        { key = "PoorQuality",         label = "|cff9d9d9dPoor|r Quality" },
        { key = "CommonQuality",       label = "|cffffffffCommon|r Quality" },
        { key = "UncommonQuality",     label = "|cff1eff00Uncommon|r Quality" },
        { key = "RareQuality",         label = "|cff0070ddRare|r Quality" },
        { key = "EpicQuality",         label = "|cffa335eeEpic|r Quality" },
        { key = "LegendaryQuality",    label = "|cffff8000Legendary|r Quality" },
        { key = "ArtifactQuality",     label = "|cffe6cc80Artifact|r Quality" },
    }

    local filterHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    filterHeader:SetPoint("TOPLEFT", enableCB, "BOTTOMLEFT", 2, -16)
    filterHeader:SetText("Default Filters")

    -- Level range (positioned first, matching Blizzard AH layout)
    local levelHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    local levelDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    local minLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    local minBox = CreateFrame("EditBox", nil, sc, "InputBoxTemplate")
    local maxLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    local maxBox = CreateFrame("EditBox", nil, sc, "InputBoxTemplate")

    levelHeader:SetPoint("TOPLEFT", filterHeader, "BOTTOMLEFT", 0, -12)
    levelHeader:SetText("Level Range")
    levelDesc:SetPoint("TOPLEFT", levelHeader, "BOTTOMLEFT", 0, -4)
    levelDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    levelDesc:SetJustifyH("LEFT")
    levelDesc:SetText("|cff888888Set minimum and maximum item level. Leave at 0 to ignore.|r")
    minLabel:SetText("Min Level:")
    minLabel:SetPoint("TOPLEFT", levelDesc, "BOTTOMLEFT", 0, -10)
    minBox:SetSize(60, 20)
    minBox:SetPoint("LEFT", minLabel, "RIGHT", 8, 0)
    minBox:SetAutoFocus(false)
    minBox:SetNumeric(true)
    minBox:SetMaxLetters(4)
    minBox:SetScript("OnEnterPressed", function(self)
        SetSetting("auctionHouse.minLevel", tonumber(self:GetText()) or 0)
        self:ClearFocus()
    end)
    minBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    maxLabel:SetText("Max Level:")
    maxLabel:SetPoint("LEFT", minBox, "RIGHT", 20, 0)
    maxBox:SetSize(60, 20)
    maxBox:SetPoint("LEFT", maxLabel, "RIGHT", 8, 0)
    maxBox:SetAutoFocus(false)
    maxBox:SetNumeric(true)
    maxBox:SetMaxLetters(4)
    maxBox:SetScript("OnEnterPressed", function(self)
        SetSetting("auctionHouse.maxLevel", tonumber(self:GetText()) or 0)
        self:ClearFocus()
    end)
    maxBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    -- Checkboxes are created lazily on first show because Enum.AuctionHouseFilter
    -- may not exist until Blizzard_AuctionHouseUI is loaded.
    local filterCBs = {}
    local filtersBuilt = false

    local function BuildFilterCheckboxes()
        if filtersBuilt then return end
        filtersBuilt = true

        local ahEnum = Enum and Enum.AuctionHouseFilter
        local lastAnchor = minLabel
        local lastType = "levelrange"
        for _, def in ipairs(filterDefs) do
            if def.section then
                local sectionHdr = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
                sectionHdr:SetPoint("TOPLEFT", lastAnchor, "BOTTOMLEFT", lastType == "cb" and 2 or 0, -16)
                sectionHdr:SetText(def.section)
                lastAnchor = sectionHdr
                lastType = "header"
            else
                local enumVal = ahEnum and ahEnum[def.key]
                if enumVal then
                    local cb = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
                    local xOff = (lastType == "header" or lastType == "levelrange") and -2 or 0
                    local yOff = lastType == "levelrange" and -16 or -4
                    cb:SetPoint("TOPLEFT", lastAnchor, "BOTTOMLEFT", xOff, yOff)
                    cb.Text:SetText(def.label)
                    cb.enumVal = enumVal
                    cb:SetScript("OnClick", function(self)
                        local checked = self:GetChecked()
                        Wild.db.auctionHouse.filters[self.enumVal] = checked
                        Wild.NotifySettingsChanged("auctionHouse.filters", "settings")
                        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
                    end)
                    filterCBs[#filterCBs + 1] = cb
                    lastAnchor = cb
                    lastType = "cb"
                end
            end
        end

        if #filterCBs == 0 then
            local noEnum = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            noEnum:SetPoint("TOPLEFT", minLabel, "BOTTOMLEFT", 0, -8)
            noEnum:SetText("|cffff8888Auction House filters are not yet available. Open the AH once first.|r")
        end
    end

    -- OnShow: build checkboxes lazily, then sync UI with saved data
    panel:SetScript("OnShow", function()
        BuildFilterCheckboxes()
        if not Wild.db then return end
        local cfg = Wild.db.auctionHouse
        enableCB:SetChecked(cfg.enabled)
        for _, cb in ipairs(filterCBs) do
            cb:SetChecked(cfg.filters[cb.enumVal] and true or false)
        end
        minBox:SetText(tostring(cfg.minLevel or 0))
        maxBox:SetText(tostring(cfg.maxLevel or 0))
    end)

    return panel
end

-- ============================================================
-- Tab: Crafting Orders
-- ============================================================
local function CreateCraftingOrdersTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Crafting Orders")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Configure default filters applied every time the Crafting Orders UI opens.|r")

    -- Enable checkbox
    local enableCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    enableCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enableCB.Text:SetText("Enable default Crafting Orders filters")
    enableCB.tooltipText = "Automatically apply the selected filters whenever you open the Crafting Orders UI."

    enableCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("craftingOrders.enabled", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- Filter list: enum key, display label (enum resolved lazily since the UI loads on demand)
    local filterDefs = {
        { key = "UncollectedOnly",      label = "Uncollected Only" },
        { key = "UsableOnly",           label = "Usable Only" },
        { key = "CurrentExpansionOnly", label = "Current Expansion Only" },
        { section = "Equipment" },
        { key = "UpgradesOnly",         label = "Upgrades Only" },
        { section = "Rarity" },
        { key = "PoorQuality",          label = "|cff9d9d9dPoor|r Quality", rarity = true },
        { key = "CommonQuality",        label = "|cffffffffCommon|r Quality", rarity = true },
        { key = "UncommonQuality",      label = "|cff1eff00Uncommon|r Quality", rarity = true },
        { key = "RareQuality",          label = "|cff0070ddRare|r Quality", rarity = true },
        { key = "EpicQuality",          label = "|cffa335eeEpic|r Quality", rarity = true },
        { key = "LegendaryQuality",     label = "|cffff8000Legendary|r Quality", rarity = true },
        { key = "ArtifactQuality",      label = "|cffe6cc80Artifact|r Quality", rarity = true },
    }

    local filterHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    filterHeader:SetPoint("TOPLEFT", enableCB, "BOTTOMLEFT", 2, -16)
    filterHeader:SetText("Default Filters")

    -- Level range
    local levelHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    local levelDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    local minLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    local minBox = CreateFrame("EditBox", nil, sc, "InputBoxTemplate")
    local maxLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    local maxBox = CreateFrame("EditBox", nil, sc, "InputBoxTemplate")

    levelHeader:SetPoint("TOPLEFT", filterHeader, "BOTTOMLEFT", 0, -12)
    levelHeader:SetText("Level Range")
    levelDesc:SetPoint("TOPLEFT", levelHeader, "BOTTOMLEFT", 0, -4)
    levelDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    levelDesc:SetJustifyH("LEFT")
    levelDesc:SetText("|cff888888Set minimum and maximum item level. Leave at 0 to ignore.|r")
    minLabel:SetText("Min Level:")
    minLabel:SetPoint("TOPLEFT", levelDesc, "BOTTOMLEFT", 0, -10)
    minBox:SetSize(60, 20)
    minBox:SetPoint("LEFT", minLabel, "RIGHT", 8, 0)
    minBox:SetAutoFocus(false)
    minBox:SetNumeric(true)
    minBox:SetMaxLetters(4)
    minBox:SetScript("OnEnterPressed", function(self)
        SetSetting("craftingOrders.minLevel", tonumber(self:GetText()) or 0)
        self:ClearFocus()
    end)
    minBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    maxLabel:SetText("Max Level:")
    maxLabel:SetPoint("LEFT", minBox, "RIGHT", 20, 0)
    maxBox:SetSize(60, 20)
    maxBox:SetPoint("LEFT", maxLabel, "RIGHT", 8, 0)
    maxBox:SetAutoFocus(false)
    maxBox:SetNumeric(true)
    maxBox:SetMaxLetters(4)
    maxBox:SetScript("OnEnterPressed", function(self)
        SetSetting("craftingOrders.maxLevel", tonumber(self:GetText()) or 0)
        self:ClearFocus()
    end)
    maxBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    -- Checkboxes are created lazily because Enum.AuctionHouseFilter
    -- may not exist until Blizzard_AuctionHouseUI is loaded.
    local filterCBs = {}
    local filtersBuilt = false

    local function BuildFilterCheckboxes()
        if filtersBuilt then return end
        filtersBuilt = true

        local ahEnum = Enum and Enum.AuctionHouseFilter
        local lastAnchor = minLabel
        local lastType = "levelrange"
        for _, def in ipairs(filterDefs) do
            if def.section then
                local sectionHdr = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
                sectionHdr:SetPoint("TOPLEFT", lastAnchor, "BOTTOMLEFT", lastType == "cb" and 2 or 0, -16)
                sectionHdr:SetText(def.section)
                lastAnchor = sectionHdr
                lastType = "header"
            else
                local enumVal = ahEnum and ahEnum[def.key]
                if enumVal then
                    local cb = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
                    local xOff = (lastType == "header" or lastType == "levelrange") and -2 or 0
                    local yOff = lastType == "levelrange" and -16 or -4
                    cb:SetPoint("TOPLEFT", lastAnchor, "BOTTOMLEFT", xOff, yOff)
                    cb.Text:SetText(def.label)
                    cb.enumVal = enumVal
                    cb.isRarity = def.rarity
                    cb:SetScript("OnClick", function(self)
                        local checked = self:GetChecked()
                        Wild.db.craftingOrders.filters[self.enumVal] = checked
                        Wild.NotifySettingsChanged("craftingOrders.filters", "settings")
                        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
                    end)
                    filterCBs[#filterCBs + 1] = cb
                    lastAnchor = cb
                    lastType = "cb"
                end
            end
        end

        if #filterCBs == 0 then
            local noEnum = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            noEnum:SetPoint("TOPLEFT", minLabel, "BOTTOMLEFT", 0, -8)
            noEnum:SetText("|cffff8888Crafting Orders filters are not yet available. Open the Crafting Orders or Auction House UI once first.|r")
        end
    end

    -- OnShow: build checkboxes lazily, then sync UI with saved data
    panel:SetScript("OnShow", function()
        BuildFilterCheckboxes()
        if not Wild.db then return end
        local cfg = Wild.db.craftingOrders
        enableCB:SetChecked(cfg.enabled)
        for _, cb in ipairs(filterCBs) do
            local value = cfg.filters[cb.enumVal]
            -- Rarity filters default to true in-game; show that when unconfigured
            if value == nil and cb.isRarity then value = true end
            cb:SetChecked(value and true or false)
        end
        minBox:SetText(tostring(cfg.minLevel or 0))
        maxBox:SetText(tostring(cfg.maxLevel or 0))
    end)

    return panel
end

-- ============================================================
-- Tab: Mail
-- ============================================================
local function CreateMailTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Mail")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Configure mail automation.|r")

    local autoOpenCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoOpenCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    autoOpenCB.Text:SetText("Auto-open all mail")
    autoOpenCB.tooltipText = "Automatically collect all mail items when you open the mailbox."

    autoOpenCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("mail.autoOpen", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local hint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", autoOpenCB, "BOTTOMLEFT", 22, -4)
    hint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("|cff888888When the mailbox is opened, all mail attachments and gold are automatically collected one by one.|r")

    panel:SetScript("OnShow", function()
        if Wild.db then
            autoOpenCB:SetChecked(Wild.db.mail.autoOpen)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Tooltips
-- ============================================================
local function CreateTooltipTab(namespace)
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Tooltips")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Add extra information lines to item tooltips. Choose when each line appears.|r")

    local enableCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    enableCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enableCB.Text:SetText("Enable tooltip enhancements")
    enableCB.tooltipText = "Show additional item information in tooltips based on the rules below."

    enableCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("tooltip.enabled", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- Line configuration
    local linesSep = sc:CreateTexture(nil, "ARTWORK")
    linesSep:SetHeight(1)
    linesSep:SetPoint("TOPLEFT", enableCB, "BOTTOMLEFT", 2, -16)
    linesSep:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    linesSep:SetColorTexture(0.4, 0.4, 0.4, 0.6)

    local linesHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    linesHeader:SetPoint("TOPLEFT", linesSep, "BOTTOMLEFT", 0, -12)
    linesHeader:SetText("Tooltip Lines")

    local linesDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    linesDesc:SetPoint("TOPLEFT", linesHeader, "BOTTOMLEFT", 0, -4)
    linesDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    linesDesc:SetJustifyH("LEFT")
    linesDesc:SetText("|cff888888For each line, choose when it should appear on item tooltips.|r")

    -- Build visibility mode labels lookup
    local modeLabels = {}
    for _, mode in ipairs(Wild.TOOLTIP_VISIBILITY_MODES) do
        modeLabels[mode.key] = mode.label
    end

    -- Create one row per tooltip line
    local lineRows = {}
    local anchor = linesDesc

    for idx, lineDef in ipairs(Wild.TOOLTIP_LINES) do
        local row = CreateFrame("Frame", nil, sc)
        row:SetHeight(30)
        row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", idx == 1 and 0 or 0, idx == 1 and -12 or -4)
        row:SetPoint("RIGHT", sc, "RIGHT", -16, 0)

        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.label:SetPoint("LEFT", 0, 0)
        row.label:SetWidth(160)
        row.label:SetJustifyH("LEFT")
        row.label:SetText(lineDef.label)

        local ddName = "WildTooltipLineDD_" .. (namespace or "") .. lineDef.key
        row.dropdown = CreateFrame("DropdownButton", ddName, row, "WowStyle1DropdownTemplate")
        row.dropdown:SetPoint("LEFT", row.label, "RIGHT", 8, -2)
        row.dropdown:SetWidth(160)

        local currentKey = lineDef.key
        row.dropdown:SetupMenu(function(_, rootDescription)
            for _, mode in ipairs(Wild.TOOLTIP_VISIBILITY_MODES) do
                rootDescription:CreateRadio(mode.label, function(value)
                    return Wild.GetSetting("tooltip.lines." .. currentKey) == value
                end, function(value)
                    if Wild.db and Wild.db.tooltip and Wild.db.tooltip.lines then
                        SetSetting("tooltip.lines." .. currentKey, value)
                    end
                    row.dropdown:OverrideText(modeLabels[value] or value)
                end, mode.key)
            end
        end)

        lineRows[idx] = row
        anchor = row
    end

    -- Preview hint
    local previewHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    previewHint:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -16)
    previewHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    previewHint:SetJustifyH("LEFT")
    previewHint:SetText(
        "|cff888888Visibility modes:|r\n" ..
        "|cffffffffAlways|r |cff888888\226\128\148 show on every item tooltip|r\n" ..
        "|cffffffffWild Settings Open|r |cff888888\226\128\148 while the Wild window is open|r\n" ..
        "|cffffffffShift/Ctrl/Alt Held|r |cff888888\226\128\148 only while holding that modifier key|r\n" ..
        "|cffffffffNever|r |cff888888\226\128\148 line is disabled|r"
    )

    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.tooltip then
            enableCB:SetChecked(Wild.db.tooltip.enabled)
            local lines = Wild.db.tooltip.lines or {}
            for idx, lineDef in ipairs(Wild.TOOLTIP_LINES) do
                local row = lineRows[idx]
                if row then
                    local mode = lines[lineDef.key] or "never"
                    row.dropdown:OverrideText(modeLabels[mode] or mode)
                end
            end
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Auto-Reply
-- ============================================================
local function CreateAutoReplyTab(namespace)
    local panel = CreateFrame("Frame")
    local source = "settings"

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Auto-Reply")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Automatically reply to whispers while running Mythic+ keystones.|r")

    -- Enable checkbox
    local enableCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    enableCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enableCB.Text:SetText("Enable auto-reply in Mythic+")
    enableCB.tooltipText = "Automatically send a reply to incoming whispers while you are in a Mythic+ keystone."
    enableCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("autoReply.enabled", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local enableHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    enableHint:SetPoint("TOPLEFT", enableCB, "BOTTOMLEFT", 22, -4)
    enableHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    enableHint:SetJustifyH("LEFT")
    enableHint:SetText("|cff888888Sends your custom message once per person (60s cooldown) so they know you're busy.|r")

    -- Reply to whispers
    local whisperCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    whisperCB:SetPoint("TOPLEFT", enableHint, "BOTTOMLEFT", -22, -10)
    whisperCB.Text:SetText("Reply to in-game whispers")
    whisperCB.tooltipText = "Auto-reply to standard /whisper messages."
    whisperCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("autoReply.replyWhispers", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- Reply to BNet whispers
    local bnetCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    bnetCB:SetPoint("TOPLEFT", whisperCB, "BOTTOMLEFT", 0, -4)
    bnetCB.Text:SetText("Reply to Battle.net whispers")
    bnetCB.tooltipText = "Auto-reply to Battle.net (Real ID / BattleTag) whisper messages."
    bnetCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("autoReply.replyBNetWhispers", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- Only while key timer is running
    local inProgressCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    inProgressCB:SetPoint("TOPLEFT", bnetCB, "BOTTOMLEFT", 0, -4)
    inProgressCB.Text:SetText("Only while key timer is running")
    inProgressCB.tooltipText = "Only auto-reply when the Mythic+ timer is actively running. Disabling this will also reply during downtime inside the instance (e.g. before starting or after completion)."
    inProgressCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("autoReply.onlyInProgress", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local inProgressHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    inProgressHint:SetPoint("TOPLEFT", inProgressCB, "BOTTOMLEFT", 22, -4)
    inProgressHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    inProgressHint:SetJustifyH("LEFT")
    inProgressHint:SetText("|cff888888When enabled, auto-reply only fires while the keystone timer is actively counting down. Turn off to also reply during pre-key and post-key time inside the instance.|r")

    -- Message text
    local sep = sc:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", inProgressHint, "BOTTOMLEFT", -22, -16)
    sep:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    sep:SetColorTexture(0.4, 0.4, 0.4, 0.6)

    local msgHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    msgHeader:SetPoint("TOPLEFT", sep, "BOTTOMLEFT", 0, -12)
    msgHeader:SetText("Reply Message")

    local msgDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    msgDesc:SetPoint("TOPLEFT", msgHeader, "BOTTOMLEFT", 0, -4)
    msgDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    msgDesc:SetJustifyH("LEFT")
    msgDesc:SetText("|cff888888The message sent to people who whisper you during a key.|r")

    local msgBox = CreateFrame("EditBox", nil, sc, "BackdropTemplate")
    msgBox:SetPoint("TOPLEFT", msgDesc, "BOTTOMLEFT", 0, -8)
    msgBox:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    msgBox:SetHeight(50)
    msgBox:SetMultiLine(true)
    msgBox:SetAutoFocus(false)
    msgBox:SetMaxLetters(255)
    msgBox:SetFontObject("GameFontHighlightSmall")
    msgBox:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    msgBox:SetBackdropColor(0.12, 0.12, 0.14, 1)
    msgBox:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
    msgBox:SetTextInsets(8, 8, 6, 6)

    msgBox:SetScript("OnEditFocusLost", function(self)
        local text = self:GetText()
        if text and #text > 0 then
            SetSetting("autoReply.message", text, source)
        end
    end)
    msgBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local charCount = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    charCount:SetPoint("TOPRIGHT", msgBox, "BOTTOMRIGHT", 0, -2)
    charCount:SetJustifyH("RIGHT")
    msgBox:SetScript("OnTextChanged", function(self, userInput)
        local len = #self:GetText()
        charCount:SetText("|cff888888" .. len .. "/255|r")
    end)

    -- OnShow
    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.autoReply then
            local ar = Wild.db.autoReply
            enableCB:SetChecked(ar.enabled)
            whisperCB:SetChecked(ar.replyWhispers)
            bnetCB:SetChecked(ar.replyBNetWhispers)
            inProgressCB:SetChecked(ar.onlyInProgress)
            msgBox:SetText(ar.message or "")
            charCount:SetText("|cff888888" .. #(ar.message or "") .. "/255|r")
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Dungeon Bar
-- ============================================================
local function CreateDungeonBarTab(namespace)
    local panel = CreateFrame("Frame")
    local source = "settings"

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Dungeon Bar")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888A draggable bar with ready check, pull timers, and other dungeon utilities.|r")

    local enableCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    enableCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enableCB.Text:SetText("Enable Dungeon Bar")
    enableCB.tooltipText = "Show the dungeon bar."

    enableCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("dungeonBar.enabled", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        if checked then
            Wild.ShowDungeonBar()
        else
            Wild.HideDungeonBar()
        end
    end)

    local autoShowCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoShowCB:SetPoint("TOPLEFT", enableCB, "BOTTOMLEFT", 20, -8)
    autoShowCB.Text:SetText("Auto-show in dungeons and raids")
    autoShowCB.tooltipText = "Automatically show the bar when entering a dungeon or raid instance, and hide it when leaving."

    autoShowCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("dungeonBar.autoShowInInstance", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local autoShowHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    autoShowHint:SetPoint("TOPLEFT", autoShowCB, "BOTTOMLEFT", 22, -4)
    autoShowHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    autoShowHint:SetJustifyH("LEFT")
    autoShowHint:SetText("|cff888888When enabled, the bar appears automatically inside party/raid instances and hides outside.|r")

    -- ===== Bar Element Visibility =====
    local visSep = sc:CreateTexture(nil, "ARTWORK")
    visSep:SetHeight(1)
    visSep:SetPoint("TOPLEFT", autoShowHint, "BOTTOMLEFT", -42, -16)
    visSep:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    visSep:SetColorTexture(0.4, 0.4, 0.4, 0.6)

    local visHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    visHeader:SetPoint("TOPLEFT", visSep, "BOTTOMLEFT", 0, -12)
    visHeader:SetText("Bar Elements")

    local visDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    visDesc:SetPoint("TOPLEFT", visHeader, "BOTTOMLEFT", 0, -4)
    visDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    visDesc:SetJustifyH("LEFT")
    visDesc:SetText("|cff888888Choose which buttons appear on the dungeon bar.|r")

    local function BarToggle(key, default)
        return function(self)
            local checked = self:GetChecked()
            SetSetting("dungeonBar." .. key, checked, source)
            PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
            Wild.RebuildDungeonBar()
        end
    end

    local showReadyCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    showReadyCB:SetPoint("TOPLEFT", visDesc, "BOTTOMLEFT", -2, -8)
    showReadyCB.Text:SetText("Show Ready Check button")
    showReadyCB.tooltipText = "Show the ready check button on the bar."
    showReadyCB:SetScript("OnClick", BarToggle("showReadyCheck"))

    local showCancelCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    showCancelCB:SetPoint("TOPLEFT", showReadyCB, "BOTTOMLEFT", 0, -4)
    showCancelCB.Text:SetText("Show Stop (cancel pull) button")
    showCancelCB.tooltipText = "Show the Stop button that cancels pull timers."
    showCancelCB:SetScript("OnClick", BarToggle("showCancelPull"))

    local showCustomCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    showCustomCB:SetPoint("TOPLEFT", showCancelCB, "BOTTOMLEFT", 0, -4)
    showCustomCB.Text:SetText("Show custom pull timer input")
    showCustomCB.tooltipText = "Show the free-form seconds input and go button on the bar."
    showCustomCB:SetScript("OnClick", BarToggle("showCustomPull"))

    local showDisbandCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    showDisbandCB:SetPoint("TOPLEFT", showCustomCB, "BOTTOMLEFT", 0, -4)
    showDisbandCB.Text:SetText("Show Disband button")
    showDisbandCB.tooltipText = "Show a button to disband the group or raid (requires leader or assistant)."
    showDisbandCB:SetScript("OnClick", BarToggle("showDisband"))

    local sep = sc:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", showDisbandCB, "BOTTOMLEFT", 0, -16)
    sep:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    sep:SetColorTexture(0.4, 0.4, 0.4, 0.6)

    -- ===== Pull Timer Presets =====
    local presetsHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    presetsHeader:SetPoint("TOPLEFT", sep, "BOTTOMLEFT", 0, -12)
    presetsHeader:SetText("Pull Timer Presets")

    local presetsDesc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    presetsDesc:SetPoint("TOPLEFT", presetsHeader, "BOTTOMLEFT", 0, -4)
    presetsDesc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    presetsDesc:SetJustifyH("LEFT")
    presetsDesc:SetText("|cff888888Each box becomes a quick-pull button on the bar (e.g. P3, P5). Set a value to 0 or clear it to remove that slot.|r")

    local presetBoxes = {}
    local presetRow = CreateFrame("Frame", nil, sc)
    presetRow:SetSize(500, 30)
    presetRow:SetPoint("TOPLEFT", presetsDesc, "BOTTOMLEFT", 0, -8)

    local function RebuildPresetBoxes()
        local presets = Wild.db.dungeonBar.pullPresets
        -- Clear old boxes
        for _, box in ipairs(presetBoxes) do
            box:Hide()
            box:SetParent(nil)
        end
        wipe(presetBoxes)

        for i, val in ipairs(presets) do
            local box = CreateFrame("EditBox", nil, presetRow, "InputBoxTemplate")
            box:SetSize(40, 22)
            box:SetAutoFocus(false)
            box:SetNumeric(true)
            box:SetMaxLetters(3)
            box:SetFontObject("GameFontHighlightSmall")
            box:SetJustifyH("CENTER")
            box:SetText(tostring(val))
            if i == 1 then
                box:SetPoint("LEFT", 0, 0)
            else
                box:SetPoint("LEFT", presetBoxes[i - 1], "RIGHT", 8, 0)
            end
            box.index = i
            box:SetScript("OnEnterPressed", function(self)
                self:ClearFocus()
            end)
            box:SetScript("OnEditFocusLost", function(self)
                local num = tonumber(self:GetText())
                if num and num > 0 and num <= 999 then
                    Wild.db.dungeonBar.pullPresets[self.index] = num
                    Wild.NotifySettingsChanged("dungeonBar.pullPresets", source)
                    self:SetText(tostring(num))
                else
                    -- Remove this preset
                    table.remove(Wild.db.dungeonBar.pullPresets, self.index)
                    Wild.NotifySettingsChanged("dungeonBar.pullPresets", source)
                    Wild.RebuildDungeonBar()
                    RebuildPresetBoxes()
                    return
                end
                Wild.RebuildDungeonBar()
            end)
            presetBoxes[i] = box
        end

        -- "+" button to add a new preset
        local addBtn = CreateFrame("Button", nil, presetRow, "BackdropTemplate")
        addBtn:SetSize(24, 22)
        addBtn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        addBtn:SetBackdropColor(0.15, 0.4, 0.25, 0.9)
        addBtn:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        addBtn.label = addBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        addBtn.label:SetPoint("CENTER")
        addBtn.label:SetText("|cffffffff+|r")
        if #presetBoxes > 0 then
            addBtn:SetPoint("LEFT", presetBoxes[#presetBoxes], "RIGHT", 8, 0)
        else
            addBtn:SetPoint("LEFT", 0, 0)
        end
        addBtn:SetScript("OnClick", function()
            table.insert(Wild.db.dungeonBar.pullPresets, 10)
            Wild.NotifySettingsChanged("dungeonBar.pullPresets", source)
            Wild.RebuildDungeonBar()
            RebuildPresetBoxes()
        end)
        addBtn:SetScript("OnEnter", function(self) self:SetBackdropColor(0.2, 0.6, 0.35, 1) end)
        addBtn:SetScript("OnLeave", function(self) self:SetBackdropColor(0.15, 0.4, 0.25, 0.9) end)
        -- Track it so we can clean it up
        table.insert(presetBoxes, addBtn)
    end

    local sep2 = sc:CreateTexture(nil, "ARTWORK")
    sep2:SetHeight(1)
    sep2:SetPoint("TOPLEFT", presetRow, "BOTTOMLEFT", 0, -16)
    sep2:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    sep2:SetColorTexture(0.4, 0.4, 0.4, 0.6)

    local tooltipHeader = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    tooltipHeader:SetPoint("TOPLEFT", sep2, "BOTTOMLEFT", 0, -12)
    tooltipHeader:SetText("Misc")

    local showTooltipsCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    showTooltipsCB:SetPoint("TOPLEFT", tooltipHeader, "BOTTOMLEFT", -2, -8)
    showTooltipsCB.Text:SetText("Show tooltips on bar buttons")
    showTooltipsCB.tooltipText = "Display tooltip hints when hovering over dungeon bar buttons."
    showTooltipsCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("dungeonBar.showTooltips", checked, source)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.dungeonBar then
            enableCB:SetChecked(Wild.db.dungeonBar.enabled)
            autoShowCB:SetChecked(Wild.db.dungeonBar.autoShowInInstance)
            showReadyCB:SetChecked(Wild.db.dungeonBar.showReadyCheck ~= false)
            showCancelCB:SetChecked(Wild.db.dungeonBar.showCancelPull ~= false)
            showCustomCB:SetChecked(Wild.db.dungeonBar.showCustomPull and true or false)
            showDisbandCB:SetChecked(Wild.db.dungeonBar.showDisband and true or false)
            showTooltipsCB:SetChecked(Wild.db.dungeonBar.showTooltips and true or false)
            RebuildPresetBoxes()
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Quests
-- ============================================================
local function CreateQuestsTab(namespace)
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(1000)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Quests")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Automate quest accept, hand-in, and reward selection.|r")

    -- helper: checkbox factory
    local function MakeCB(parent, anchor, anchorPt, xOff, yOff, label, tooltip, dbKey)
        local cb = CreateFrame("CheckButton", nil, parent, "InterfaceOptionsCheckButtonTemplate")
        cb:SetPoint("TOPLEFT", anchor, anchorPt, xOff, yOff)
        cb.Text:SetText(label)
        cb.tooltipText = tooltip
        cb:SetScript("OnClick", function(self)
            local checked = self:GetChecked()
            SetSetting("quests." .. dbKey, checked)
            PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        end)
        return cb
    end

    -- helper: hint text factory
    local function MakeHint(parent, anchor, text)
        local hint = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 22, -4)
        hint:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
        hint:SetJustifyH("LEFT")
        hint:SetText("|cff888888" .. text .. "|r")
        return hint
    end

    -- helper: section header with line
    local function MakeHeader(parent, anchor, text)
        local hdr = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        hdr:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -20)
        hdr:SetText(text)
        local line = parent:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        line:SetColorTexture(0.4, 0.4, 0.4, 0.6)
        line:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -4)
        line:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
        return hdr, line
    end

    -- ================================================================
    -- SECTION 1: Auto-Accept
    -- ================================================================
    local secAcceptHdr, secAcceptLine = MakeHeader(sc, desc, "Auto-Accept")

    local autoAcceptCB = MakeCB(sc, secAcceptLine, "BOTTOMLEFT", -2, -10,
        "Enable auto-accept", "Automatically accept quests when talking to an NPC.", "autoAccept")
    local autoAcceptHint = MakeHint(sc, autoAcceptCB, "Quests are accepted immediately when the quest detail window opens. Use the checkboxes below to control which quest types are accepted.")

    -- Quest type checkboxes (indented under auto-accept)
    local acceptNormalCB = MakeCB(sc, autoAcceptHint, "BOTTOMLEFT", -2, -10,
        "Normal quests", "Accept regular one-time story and side quests.", "acceptNormal")
    local acceptDailyCB = MakeCB(sc, acceptNormalCB, "BOTTOMLEFT", 0, -4,
        "Daily quests", "Accept daily quests (blue ! markers).", "acceptDaily")
    local acceptWeeklyCB = MakeCB(sc, acceptDailyCB, "BOTTOMLEFT", 0, -4,
        "Weekly quests", "Accept weekly quests.", "acceptWeekly")
    local acceptRepeatableCB = MakeCB(sc, acceptWeeklyCB, "BOTTOMLEFT", 0, -4,
        "Repeatable quests", "Accept infinitely repeatable quests.", "acceptRepeatable")
    local acceptTrivialCB = MakeCB(sc, acceptRepeatableCB, "BOTTOMLEFT", 0, -4,
        "Trivial (grey) quests", "Accept low-level quests that appear grey. Usually gives negligible XP.", "acceptTrivial")

    -- Toggle key dropdown
    local TOGGLE_OPTIONS = { NONE_KEY, ALT_KEY, CTRL_KEY, SHIFT_KEY }
    local toggleLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    toggleLabel:SetPoint("TOPLEFT", acceptTrivialCB, "BOTTOMLEFT", 2, -14)
    toggleLabel:SetText("Pause key:")

    local toggleDropdown = CreateFrame("DropdownButton", "WildQuestToggleDD" .. (namespace or ""), sc, "WowStyle1DropdownTemplate")
    toggleDropdown:SetPoint("LEFT", toggleLabel, "RIGHT", 8, -2)
    toggleDropdown:SetWidth(140)

    toggleDropdown:SetupMenu(function(_, rootDescription)
        for i, text in ipairs(TOGGLE_OPTIONS) do
            rootDescription:CreateRadio(text, function(value)
                return Wild.GetSetting("quests.toggleKey") == value
            end, function(value)
                SetSetting("quests.toggleKey", value)
                toggleDropdown:OverrideText(TOGGLE_OPTIONS[value])
            end, i)
        end
    end)

    local toggleHint = MakeHint(sc, toggleLabel, "Hold this key while interacting with an NPC to temporarily pause all quest automation.")
    toggleHint:ClearAllPoints()
    toggleHint:SetPoint("TOPLEFT", toggleLabel, "BOTTOMLEFT", 0, -26)
    toggleHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)

    -- ================================================================
    -- SECTION 2: Auto-Hand-In
    -- ================================================================
    local secHandInHdr, secHandInLine = MakeHeader(sc, toggleHint, "Auto-Hand-In")

    local autoHandInCB = MakeCB(sc, secHandInLine, "BOTTOMLEFT", -2, -10,
        "Enable auto-hand-in", "Automatically complete and hand in quests when objectives are done.", "autoHandIn")
    local autoHandInHint = MakeHint(sc, autoHandInCB, "Clicks Continue and Complete automatically when talking to an NPC with a finished quest.")

    local autoRewardCB = MakeCB(sc, autoHandInHint, "BOTTOMLEFT", -2, -10,
        "Auto-select best reward", "When a quest offers multiple reward choices, automatically pick the one with the highest vendor sell price.", "autoSelectReward")
    local autoRewardHint = MakeHint(sc, autoRewardCB, "Selects the reward with the highest vendor value. If disabled, the quest completion window stays open for manual choice.")

    -- ================================================================
    -- OnShow: sync checkboxes to saved state
    -- ================================================================
    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.quests then
            local q = Wild.db.quests
            autoAcceptCB:SetChecked(q.autoAccept)
            acceptNormalCB:SetChecked(q.acceptNormal)
            acceptDailyCB:SetChecked(q.acceptDaily)
            acceptWeeklyCB:SetChecked(q.acceptWeekly)
            acceptRepeatableCB:SetChecked(q.acceptRepeatable)
            acceptTrivialCB:SetChecked(q.acceptTrivial)
            toggleDropdown:OverrideText(TOGGLE_OPTIONS[q.toggleKey or 1])
            autoHandInCB:SetChecked(q.autoHandIn)
            autoRewardCB:SetChecked(q.autoSelectReward)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Dialog Key
-- ============================================================
local function CreateDialogKeyTab()
    local panel = CreateFrame("Frame")
    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)
    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(450)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Dialog Key")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Press a key to confirm standard popups, queue and role checks, or delve entry. Nothing is accepted automatically. NPC gossip and quest windows are not changed.|r")

    local enabledCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    enabledCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enabledCB.Text:SetText("Enable dialog key")
    enabledCB.tooltipText = "Use your configured key to confirm standard popups, queue and role checks, and delve entry outside combat."
    enabledCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        Wild.SetFeatureEnabled("dialog", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local keyLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    keyLabel:SetPoint("TOPLEFT", enabledCB, "BOTTOMLEFT", 2, -20)
    keyLabel:SetText("Confirmation key:")

    local keyButton = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    keyButton:SetSize(180, 24)
    keyButton:SetPoint("LEFT", keyLabel, "RIGHT", 12, 0)

    local keyHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    keyHint:SetPoint("TOPLEFT", keyLabel, "BOTTOMLEFT", 0, -14)
    keyHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    keyHint:SetJustifyH("LEFT")
    keyHint:SetText("|cff888888Click the key button, then press a keyboard key or modifier combination. Escape cancels. Your normal key binding is unchanged when there is no eligible popup or you are typing.|r")

    local destroyCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    destroyCB:SetPoint("TOPLEFT", keyHint, "BOTTOMLEFT", -2, -20)
    destroyCB.Text:SetText("Allow item destruction with the dialog key")
    destroyCB.tooltipText = "Permanently destroy the item on your cursor by pressing the confirmation key, without typing DELETE."
    destroyCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        Wild.SetSetting("dialogKey.destroy", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local warning = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    warning:SetPoint("TOPLEFT", destroyCB, "BOTTOMLEFT", 22, -4)
    warning:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    warning:SetJustifyH("LEFT")
    warning:SetText("|cffff6600Warning: With this option enabled, the key permanently destroys the item shown in the destroy popup, including valuable and quest items. The popup stays open until you press the key or cancel it. Other typed confirmations are never bypassed.|r")

    local capture = CreateFrame("Frame", nil, panel)
    capture:SetFrameStrata("TOOLTIP")
    capture:SetFrameLevel(1000)
    capture:EnableKeyboard(true)
    capture:SetPropagateKeyboardInput(true)
    capture:Hide()

    local function StopCapture()
        capture:Hide()
        if Wild.dialogKeyCaptureStop == StopCapture then Wild.dialogKeyCaptureStop = nil end
        keyButton:SetText(Wild.GetSetting("dialogKey.key") or "SPACE")
    end
    keyButton:SetScript("OnClick", function()
        if InCombatLockdown() then
            print("|cffff6600Wild:|r Configure the dialog key outside combat.")
            return
        end
        if capture:IsShown() then
            StopCapture()
            return
        end
        if Wild.dialogKeyCaptureStop then Wild.dialogKeyCaptureStop() end
        Wild.dialogKeyCaptureStop = StopCapture
        capture:SetPropagateKeyboardInput(true)
        capture:Show()
        keyButton:SetText("Press a key (Esc cancels)")
    end)
    capture:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then StopCapture(); return end
        self:SetPropagateKeyboardInput(false)
        if key == "ESCAPE" then StopCapture(); return end
        if key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" or
            key == "LSHIFT" or key == "RSHIFT" then return end
        local binding = (IsControlKeyDown() and "CTRL-" or "") ..
            (IsAltKeyDown() and "ALT-" or "") ..
            (IsShiftKeyDown() and "SHIFT-" or "") .. key
        Wild.SetDialogKey(binding, "settings")
        StopCapture()
    end)
    capture:RegisterEvent("PLAYER_REGEN_DISABLED")
    capture:SetScript("OnEvent", StopCapture)
    panel:SetScript("OnHide", StopCapture)
    panel:SetScript("OnShow", function()
        enabledCB:SetChecked(Wild.IsFeatureEnabled("dialog"))
        destroyCB:SetChecked(Wild.GetSetting("dialogKey.destroy"))
        StopCapture()
    end)
    return panel
end

-- ============================================================
-- Tab: Gossip
-- ============================================================
local function CreateGossipTab(namespace)
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Gossip")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Automate NPC gossip dialog interactions.|r")

    -- Auto-select single gossip option
    local autoSelectCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoSelectCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    autoSelectCB.Text:SetText("Auto-select single gossip option")
    autoSelectCB.tooltipText = "Automatically select the gossip option when an NPC only has one."
    autoSelectCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("gossip.autoSelectSingle", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local autoSelectHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    autoSelectHint:SetPoint("TOPLEFT", autoSelectCB, "BOTTOMLEFT", 22, -4)
    autoSelectHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    autoSelectHint:SetJustifyH("LEFT")
    autoSelectHint:SetText("|cff888888When an NPC gossip dialog has only a single option, it is selected automatically so you skip the dialog.|r")

    -- Auto-select quest gossip option
    local autoSelectQuestCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoSelectQuestCB:SetPoint("TOPLEFT", autoSelectHint, "BOTTOMLEFT", -22, -10)
    autoSelectQuestCB.Text:SetText("Auto-select quest gossip options")
    autoSelectQuestCB.tooltipText = "Automatically select gossip options that are related to quests."
    autoSelectQuestCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("gossip.autoSelectQuest", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local autoSelectQuestHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    autoSelectQuestHint:SetPoint("TOPLEFT", autoSelectQuestCB, "BOTTOMLEFT", 22, -4)
    autoSelectQuestHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    autoSelectQuestHint:SetJustifyH("LEFT")
    autoSelectQuestHint:SetText("|cff888888When multiple gossip options are presented and one is quest-related, it is selected automatically.|r")

    -- Auto-select delve gossip option
    local autoSelectDelveCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoSelectDelveCB:SetPoint("TOPLEFT", autoSelectQuestHint, "BOTTOMLEFT", -22, -10)
    autoSelectDelveCB.Text:SetText("Auto-select delve gossip options")
    autoSelectDelveCB.tooltipText = "Automatically select gossip options that are related to delves."
    autoSelectDelveCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("gossip.autoSelectDelve", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local autoSelectDelveHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    autoSelectDelveHint:SetPoint("TOPLEFT", autoSelectDelveCB, "BOTTOMLEFT", 22, -4)
    autoSelectDelveHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    autoSelectDelveHint:SetJustifyH("LEFT")
    autoSelectDelveHint:SetText("|cff888888When multiple gossip options are presented and one is delve-related, it is selected automatically.|r")

    -- Auto-skip dialog
    local autoSkipCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoSkipCB:SetPoint("TOPLEFT", autoSelectDelveHint, "BOTTOMLEFT", -22, -10)
    autoSkipCB.Text:SetText("Auto-select skip options")
    autoSkipCB.tooltipText = "Automatically select gossip options that offer to skip dialog or content."
    autoSkipCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("gossip.autoSkip", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local autoSkipHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    autoSkipHint:SetPoint("TOPLEFT", autoSkipCB, "BOTTOMLEFT", 22, -4)
    autoSkipHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    autoSkipHint:SetJustifyH("LEFT")
    autoSkipHint:SetText("|cff888888When a gossip option contains the word \"skip\", it is selected automatically.|r")

    -- Skip if quest/delve dialog
    local skipIfQuestCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    skipIfQuestCB:SetPoint("TOPLEFT", autoSkipHint, "BOTTOMLEFT", -22, -10)
    skipIfQuestCB.Text:SetText("Skip when quests are available")
    skipIfQuestCB.tooltipText = "Don't auto-select the gossip option if the NPC also offers or accepts quests."
    skipIfQuestCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("gossip.skipIfQuest", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local skipIfQuestHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    skipIfQuestHint:SetPoint("TOPLEFT", skipIfQuestCB, "BOTTOMLEFT", 22, -4)
    skipIfQuestHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    skipIfQuestHint:SetJustifyH("LEFT")
    skipIfQuestHint:SetText("|cff888888Prevents auto-selecting gossip when the NPC also has quest or delve dialogs, so you don't accidentally skip them.|r")

    -- Darkmoon Faire teleport
    local darkmoonCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    darkmoonCB:SetPoint("TOPLEFT", skipIfQuestHint, "BOTTOMLEFT", -22, -20)
    darkmoonCB.Text:SetText("Auto-accept Darkmoon Faire teleport")
    darkmoonCB.tooltipText = "Automatically accept the Darkmoon Faire teleport dialog when talking to the NPC."
    darkmoonCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("gossip.darkmoonTeleport", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local darkmoonHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    darkmoonHint:SetPoint("TOPLEFT", darkmoonCB, "BOTTOMLEFT", 22, -4)
    darkmoonHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    darkmoonHint:SetJustifyH("LEFT")
    darkmoonHint:SetText("|cff888888Selects the Darkmoon Faire teleport option and confirms the popup automatically. Works with any NPC that offers a Darkmoon Faire teleport.|r")

    -- Pause key dropdown
    local TOGGLE_OPTIONS = { NONE_KEY, ALT_KEY, CTRL_KEY, SHIFT_KEY }
    local toggleLabel = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    toggleLabel:SetPoint("TOPLEFT", darkmoonHint, "BOTTOMLEFT", -22, -20)
    toggleLabel:SetText("Pause key:")

    local toggleDropdown = CreateFrame("DropdownButton", "WildGossipToggleDD" .. (namespace or ""), sc, "WowStyle1DropdownTemplate")
    toggleDropdown:SetPoint("LEFT", toggleLabel, "RIGHT", 8, -2)
    toggleDropdown:SetWidth(140)

    toggleDropdown:SetupMenu(function(_, rootDescription)
        for i, text in ipairs(TOGGLE_OPTIONS) do
            rootDescription:CreateRadio(text, function(value)
                return Wild.GetSetting("gossip.toggleKey") == value
            end, function(value)
                SetSetting("gossip.toggleKey", value)
                toggleDropdown:OverrideText(TOGGLE_OPTIONS[value])
            end, i)
        end
    end)

    local toggleHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    toggleHint:SetPoint("TOPLEFT", toggleLabel, "BOTTOMLEFT", 0, -26)
    toggleHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    toggleHint:SetJustifyH("LEFT")
    toggleHint:SetText("|cff888888Hold this key while interacting with an NPC to temporarily bypass all gossip automation.|r")

    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.gossip then
            local g = Wild.db.gossip
            autoSelectCB:SetChecked(g.autoSelectSingle)
            autoSelectQuestCB:SetChecked(g.autoSelectQuest)
            autoSelectDelveCB:SetChecked(g.autoSelectDelve)
            autoSkipCB:SetChecked(g.autoSkip)
            skipIfQuestCB:SetChecked(g.skipIfQuest)
            darkmoonCB:SetChecked(g.darkmoonTeleport)
            toggleDropdown:OverrideText(TOGGLE_OPTIONS[g.toggleKey or 1])
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Darkmoon Faire
-- ============================================================
local function CreateDarkmoonFaireTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Darkmoon Faire")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Helpers for the Darkmoon Faire monthly event.|r")

    -- Show profession helper
    local helperCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    helperCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    helperCB.Text:SetText("Show profession shopping list")
    helperCB.tooltipText = "When you enter a Darkmoon Faire staging area during the event, show a popup listing items to buy before entering."
    helperCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("darkmoonFaire.showProfessionHelper", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local helperHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    helperHint:SetPoint("TOPLEFT", helperCB, "BOTTOMLEFT", 22, -4)
    helperHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    helperHint:SetJustifyH("LEFT")
    helperHint:SetText("|cff888888Detects your professions and shows which items you need to buy from the trade goods vendor or innkeeper in the staging area before taking the portal to Darkmoon Island. Quests already completed this month are excluded.|r")

    -- Manual show button
    local showBtn = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    showBtn:SetSize(180, 24)
    showBtn:SetPoint("TOPLEFT", helperHint, "BOTTOMLEFT", -22, -16)
    showBtn:SetText("Show Shopping List Now")
    showBtn:SetScript("OnClick", function()
        if Wild.ShowDarkmoonHelper then
            Wild.ShowDarkmoonHelper()
        end
    end)

    local showBtnHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    showBtnHint:SetPoint("TOPLEFT", showBtn, "BOTTOMLEFT", 0, -4)
    showBtnHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    showBtnHint:SetJustifyH("LEFT")
    showBtnHint:SetText("|cff888888Manually open the shopping list popup regardless of your current location.|r")

    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.darkmoonFaire then
            helperCB:SetChecked(Wild.db.darkmoonFaire.showProfessionHelper)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Delve
-- ============================================================
local function CreateDelveTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Delve")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Automate interactions inside Delve instances.|r")

    local autoPowerCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoPowerCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    autoPowerCB.Text:SetText("Auto-select power")
    autoPowerCB.tooltipText = "Automatically pick the first available power when interacting with a power item after killing a rare in a Delve."

    autoPowerCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("delveAutoSelectPower", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local hint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", autoPowerCB, "BOTTOMLEFT", 22, -4)
    hint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("|cff888888When a power choice appears inside a Delve, the first option is selected instantly and the choice window is dismissed. Only active inside Delve instances (difficulty 208).|r")

    panel:SetScript("OnShow", function()
        if Wild.db then
            autoPowerCB:SetChecked(Wild.db.delveAutoSelectPower)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Loot
-- ============================================================
local function CreateLootTab(namespace)
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Loot")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetText("|cff888888Configure loot behaviour.|r")

    -- Auto-loot checkbox
    local autoLootCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    autoLootCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    autoLootCB.Text:SetText("Enable Auto-Loot")
    autoLootCB.tooltipText = "Automatically loot all items when you interact with a loot window."

    autoLootCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        Wild.SetAutoLoot(checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    -- Modifier key dropdown
    local modRow = CreateFrame("Frame", nil, sc)
    modRow:SetSize(400, 30)
    modRow:SetPoint("TOPLEFT", autoLootCB, "BOTTOMLEFT", 22, -8)

    local modLabel = modRow:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    modLabel:SetPoint("LEFT", 0, 0)
    modLabel:SetText("Skip modifier:")

    local modDropdown = CreateFrame("DropdownButton", "WildLootModifierDD" .. (namespace or ""), modRow, "WowStyle1DropdownTemplate")
    modDropdown:SetPoint("LEFT", modLabel, "RIGHT", 8, -2)
    modDropdown:SetWidth(100)

    local MODIFIER_OPTIONS = {
        { text = "Shift", value = "SHIFT" },
        { text = "Ctrl",  value = "CTRL" },
        { text = "Alt",   value = "ALT" },
        { text = "None",  value = "NONE" },
    }
    local MODIFIER_LABELS = { SHIFT = "Shift", CTRL = "Ctrl", ALT = "Alt", NONE = "None" }

    modDropdown:SetupMenu(function(_, rootDescription)
        for _, opt in ipairs(MODIFIER_OPTIONS) do
            rootDescription:CreateRadio(opt.text, function(value)
                return Wild.GetSetting("lootAutoLootModifier") == value
            end, function(value)
                Wild.SetAutoLootModifier(value)
                modDropdown:OverrideText(MODIFIER_LABELS[value])
            end, opt.value)
        end
    end)

    -- Quick loot checkbox
    local quickLootCheckbox = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    quickLootCheckbox:SetPoint("TOPLEFT", modRow, "BOTTOMLEFT", -22, -12)
    quickLootCheckbox.Text:SetText("Enable Quick Loot")
    quickLootCheckbox.tooltipText = "Take loot immediately and hide the window during Auto-Loot. " ..
        "The window still opens for manual loot or if loot remains."

    quickLootCheckbox:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        if Wild.SetQuickLoot then Wild.SetQuickLoot(checked) end
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    panel:SetScript("OnShow", function()
        if Wild.db then
            autoLootCB:SetChecked(Wild.db.lootAutoLoot)
            quickLootCheckbox:SetChecked(Wild.db.lootQuickLoot)
            local mod = Wild.db.lootAutoLootModifier or "SHIFT"
            modDropdown:OverrideText(MODIFIER_LABELS[mod] or "Shift")
        end
    end)

    return panel
end

-- ============================================================
-- Advanced
-- ============================================================

-- ============================================================
-- Tab: Advanced (Intent timing settings)
-- ============================================================
local function CreateIntentsTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Advanced")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Configure timing and developer options for intent processing. Lower values = faster.|r")

    -- Helper to create a labeled slider row (0.1–1.0, step 0.1)
    local function MakeDelaySlider(parent, anchorTo, label, hint, key)
        local lbl = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        lbl:SetPoint("TOPLEFT", anchorTo, "BOTTOMLEFT", 0, -12)
        lbl:SetText(label)

        local slider = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
        slider:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -4)
        slider:SetMinMaxValues(0.1, 1.0)
        slider:SetValueStep(0.1)
        slider:SetObeyStepOnDrag(true)
        slider:SetWidth(200)
        slider.Low:SetText("0.1")
        slider.High:SetText("1.0")

        slider:SetScript("OnValueChanged", function(self, value)
            value = math.floor(value * 10 + 0.5) / 10
            SetSetting("advanced." .. key, value)
        end)

        local editBox = CreateSliderEditBox(parent, slider, 0.1, 1.0, false)

        local hintText = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        hintText:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -4)
        hintText:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
        hintText:SetJustifyH("LEFT")
        hintText:SetText("|cff888888" .. hint .. "|r")

        return slider, hintText
    end

    local ruleDelaySlider, ruleDelayHint = MakeDelaySlider(sc, desc,
        "Rule delay", "Seconds before advancing to the next intent rule.",
        "ruleDelay")

    local passDelaySlider, passDelayHint = MakeDelaySlider(sc, ruleDelayHint,
        "Pass delay", "Seconds before retrying the same rule after bags settle.",
        "passDelay")

    local bankStartSlider, bankStartHint = MakeDelaySlider(sc, passDelayHint,
        "Bank start delay", "Seconds before bank intent processing begins after the bank opens.",
        "bankStartDelay")

    local guildBankStartSlider, guildBankStartHint = MakeDelaySlider(sc, bankStartHint,
        "Guild bank start delay", "Seconds before guild bank intent processing begins.",
        "guildBankStartDelay")

    local sellIntervalSlider, sellIntervalHint = MakeDelaySlider(sc, guildBankStartHint,
        "Sell interval", "Seconds between selling individual items at a vendor.",
        "sellInterval")

    local sellStartSlider, sellStartHint = MakeDelaySlider(sc, sellIntervalHint,
        "Sell start delay", "Seconds before sell processing begins after merchant opens.",
        "sellStartDelay")

    local mailStartSlider, mailStartHint = MakeDelaySlider(sc, sellStartHint,
        "Mail start delay", "Seconds before mail send processing begins after mailbox opens.",
        "mailStartDelay")

    local mailBatchSlider, mailBatchHint = MakeDelaySlider(sc, mailStartHint,
        "Mail batch delay", "Seconds between mail batches (groups of 12 attachments).",
        "mailBatchDelay")

    local destroyStartSlider, destroyStartHint = MakeDelaySlider(sc, mailBatchHint,
        "Destroy start delay", "Seconds before destroy processing begins after trigger.",
        "destroyStartDelay")

    local preloadTimeoutSlider, preloadTimeoutHint = MakeDelaySlider(sc, destroyStartHint,
        "Preload timeout", "Safety timeout for item data preloading. Increase if bank processing starts before all items load.",
        "preloadTimeout")

    -- Debug mode
    local debugCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    debugCB:SetPoint("TOPLEFT", preloadTimeoutHint, "BOTTOMLEFT", -2, -20)
    debugCB.Text:SetText("Enable debug mode")
    debugCB.tooltipText = "Save extra diagnostic messages without printing scans or planned actions to chat."

    debugCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("advanced.debug", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local debugHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    debugHint:SetPoint("TOPLEFT", debugCB, "BOTTOMLEFT", 22, -4)
    debugHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    debugHint:SetJustifyH("LEFT")
    debugHint:SetText("|cff888888Confirmed actions and failures are always saved. Debug mode also saves scan details.|r")

    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.advanced then
            ruleDelaySlider:SetValue(Wild.db.advanced.ruleDelay or 0.3)
            passDelaySlider:SetValue(Wild.db.advanced.passDelay or 0.3)
            bankStartSlider:SetValue(Wild.db.advanced.bankStartDelay or 0.3)
            guildBankStartSlider:SetValue(Wild.db.advanced.guildBankStartDelay or 0.3)
            sellIntervalSlider:SetValue(Wild.db.advanced.sellInterval or 0.3)
            sellStartSlider:SetValue(Wild.db.advanced.sellStartDelay or 0.3)
            mailStartSlider:SetValue(Wild.db.advanced.mailStartDelay or 0.3)
            mailBatchSlider:SetValue(Wild.db.advanced.mailBatchDelay or 0.3)
            destroyStartSlider:SetValue(Wild.db.advanced.destroyStartDelay or 0.3)
            preloadTimeoutSlider:SetValue(Wild.db.advanced.preloadTimeout or 0.3)
            debugCB:SetChecked(Wild.db.advanced.debug)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Intent Rules (Unified automation rules)
-- ============================================================
local function CreateIntentRulesTab(namespace)
    local panel = CreateFrame("Frame")
    local source = "settings"

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(400)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local function UpdateIntentsScrollHeight()
        C_Timer.After(0, function()
            local scTop = sc:GetTop()
            if not scTop then return end
            local lowest
            local children = { sc:GetChildren() }
            for _, child in ipairs(children) do
                if child:IsShown() then
                    local bottom = child:GetBottom()
                    if bottom and (not lowest or bottom < lowest) then
                        lowest = bottom
                    end
                end
            end
            if lowest then
                sc:SetHeight(math.max(400, scTop - lowest + 20))
            end
        end)
    end

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Intents")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Define rules to bank, sell, restock, destroy, or mail items. Set conditions or specify an exact item ID, depending on the action.|r")

    -- Intent list
    local listFrame = CreateFrame("Frame", nil, sc, "BackdropTemplate")
    listFrame:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -4, -12)
    listFrame:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    listFrame:SetHeight(60)
    listFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    listFrame:SetBackdropColor(0, 0, 0, 0.2)
    listFrame:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.6)

    local intentScroll = CreateFrame("ScrollFrame", nil, listFrame, "UIPanelScrollFrameTemplate")
    intentScroll:SetPoint("TOPLEFT", 4, -4)
    intentScroll:SetPoint("BOTTOMRIGHT", -26, 4)

    local intentScrollChild = CreateFrame("Frame")
    intentScrollChild:SetSize(460, 1)
    intentScroll:SetScrollChild(intentScrollChild)

    local emptyText = intentScrollChild:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    emptyText:SetPoint("TOPLEFT", 4, -6)
    emptyText:SetText("|cff666666No intents configured. Click 'Add Intent' to create one.|r")

    local SUMMARY_LEFT, SUMMARY_RIGHT = 30, 82
    local intentRows = {}
    local RefreshIntentList

    local function LayoutIntentRows(width)
        if width <= 0 then return end
        intentScrollChild:SetWidth(width)
        local textWidth = math.max(1, width - SUMMARY_LEFT - SUMMARY_RIGHT)
        local yOffset = 0
        for _, row in ipairs(intentRows) do
            if not row:IsShown() then break end
            row:SetPoint("TOPLEFT", intentScrollChild, "TOPLEFT", 0, -yOffset)
            row:SetWidth(width)
            row.text:SetWidth(textWidth)
            local height = math.max(24, math.ceil(row.text:GetStringHeight()) + 8)
            row:SetHeight(height)
            yOffset = yOffset + height + 2
        end
        intentScrollChild:SetHeight(math.max(1, yOffset))
        listFrame:SetHeight(math.max(30, math.min(yOffset + 8, 300)))
        UpdateIntentsScrollHeight()
    end

    intentScroll:HookScript("OnSizeChanged", function(_, width)
        if width ~= intentScrollChild:GetWidth() then LayoutIntentRows(width) end
    end)

    -- Add Intent button
    local addBtn = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    addBtn:SetSize(100, 22)
    addBtn:SetPoint("TOPLEFT", listFrame, "BOTTOMLEFT", 4, -8)
    addBtn:SetText("Add Intent")

    -- ===== Intent Editor (condition-based, like vendor but with action/trigger/source) =====
    local editor = CreateFrame("Frame", nil, sc, "BackdropTemplate")
    editor:SetPoint("TOPLEFT", addBtn, "BOTTOMLEFT", -4, -8)
    editor:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    editor:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    editor:SetBackdropColor(0.1, 0.1, 0.15, 0.9)
    editor:SetBackdropBorderColor(0.4, 0.4, 0.5, 0.8)
    editor:Hide()

    local editorTitle = editor:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    editorTitle:SetPoint("TOPLEFT", 8, -8)

    -- Editor state
    local editorIntent = {}
    local editorGroups = {}         -- working copy: { {mode="include"|"exclude", conditions={...}}, ... }
    local editingIndex = nil
    local editingIntent
    local editingCondIdx = nil
    local editingGroupIdx = nil     -- which group is currently expanded for editing

    -- Actor filter list
    local actorSectionLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    actorSectionLabel:SetPoint("TOPLEFT", editorTitle, "BOTTOMLEFT", 0, -10)
    actorSectionLabel:SetText("Actors (who this applies to):")

    local actorListFrame = CreateFrame("Frame", nil, editor, "BackdropTemplate")
    actorListFrame:SetPoint("TOPLEFT", actorSectionLabel, "BOTTOMLEFT", 0, -6)
    actorListFrame:SetPoint("RIGHT", editor, "RIGHT", -8, 0)
    actorListFrame:SetHeight(24)
    actorListFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    actorListFrame:SetBackdropColor(0, 0, 0, 0.3)
    actorListFrame:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.4)

    local actorRows = {}
    local actorEmptyText = actorListFrame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    actorEmptyText:SetPoint("TOPLEFT", 6, -6)
    actorEmptyText:SetText("|cff888888Everyone (no filter)|r")

    local editorActors = {}  -- working copy: { {value=, exclude=}, ... }
    local RefreshActorList

    -- Add actor dropdown
    local addActorDD = CreateFrame("DropdownButton", "WildIntentAddActorDD" .. (namespace or ""), editor, "WowStyle1DropdownTemplate")
    addActorDD:SetPoint("TOPLEFT", actorListFrame, "BOTTOMLEFT", 0, -4)
    addActorDD:SetWidth(180)
    addActorDD:OverrideText("Add actor...")

    local addExcludeDD = CreateFrame("DropdownButton", "WildIntentAddExcludeDD" .. (namespace or ""), editor, "WowStyle1DropdownTemplate")
    addExcludeDD:SetPoint("LEFT", addActorDD, "RIGHT", 8, 0)
    addExcludeDD:SetWidth(180)
    addExcludeDD:OverrideText("Add exclusion...")

    local function BuildActorMenu(dropdown, isExclude)
        dropdown:SetupMenu(function(_, rootDescription)
            rootDescription:SetScrollMode(MENU_MAX_HEIGHT)
            local options = Wild.GetAllActorOptions and Wild.GetAllActorOptions() or {}
            local lastCat = nil
            for _, opt in ipairs(options) do
                if opt.category ~= lastCat then
                    if lastCat then rootDescription:CreateDivider() end
                    rootDescription:CreateTitle("|cff888888-- " .. opt.category .. " --|r")
                    lastCat = opt.category
                end
                -- Check if already in the list
                local alreadyAdded = false
                for _, existing in ipairs(editorActors) do
                    if existing.value == opt.value and (existing.exclude == true) == isExclude then
                        alreadyAdded = true; break
                    end
                end
                if not alreadyAdded then
                    rootDescription:CreateButton(opt.display or opt.value, function(value)
                        table.insert(editorActors, { value = value, exclude = isExclude or nil })
                        RefreshActorList()
                    end, opt.value)
                end
            end
        end)
    end

    BuildActorMenu(addActorDD, false)
    BuildActorMenu(addExcludeDD, true)

    RefreshActorList = function()
        for _, row in ipairs(actorRows) do row:Hide() end
        actorEmptyText:SetShown(#editorActors == 0)

        local yOff = 0
        for i, entry in ipairs(editorActors) do
            local row = actorRows[i]
            if not row then
                row = CreateFrame("Frame", nil, actorListFrame)
                row:SetHeight(20)
                row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", 4, 0)
                row.text:SetPoint("RIGHT", row, "RIGHT", -20, 0)
                row.text:SetJustifyH("LEFT")
                row.removeBtn = CreateFrame("Button", nil, row)
                row.removeBtn:SetSize(14, 14)
                row.removeBtn:SetPoint("RIGHT", -2, 0)
                row.removeBtn.label = row.removeBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                row.removeBtn.label:SetPoint("CENTER")
                row.removeBtn.label:SetText("|cffff4444X|r")
                row.removeBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffff0000X|r") end)
                row.removeBtn:SetScript("OnLeave", function(self) self.label:SetText("|cffff4444X|r") end)
                actorRows[i] = row
            end
            row:SetPoint("TOPLEFT", actorListFrame, "TOPLEFT", 0, -yOff)
            row:SetPoint("RIGHT", actorListFrame, "RIGHT", 0, 0)

            if entry.exclude then
                row.text:SetText("|cffff6666- Exclude:|r " .. entry.value)
            else
                row.text:SetText("|cff66ff66+ Include:|r " .. entry.value)
            end

            local idx = i
            row.removeBtn:SetScript("OnClick", function()
                table.remove(editorActors, idx)
                RefreshActorList()
            end)
            row:Show()
            yOff = yOff + 22
        end
        actorListFrame:SetHeight(math.max(24, yOff + 4))
        -- Rebuild menus to hide already-added options
        BuildActorMenu(addActorDD, false)
        BuildActorMenu(addExcludeDD, true)
        if UpdateSaveBtnAnchor then UpdateSaveBtnAnchor() end
    end

    local INPUT_OFFSET = 72
    local ROW_SPACING = -6

    local function PositionEditorRow(label, input, previous, xOffset)
        input:ClearAllPoints()
        input:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", xOffset, ROW_SPACING)
        label:ClearAllPoints()
        label:SetPoint("LEFT", input, "LEFT", -INPUT_OFFSET, 0)
    end

    -- Action dropdown
    local actionLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    actionLabel:SetText("Action:")

    local ACTION_OPTIONS = {
        { text = "Deposit", value = "deposit" },
        { text = "Withdraw", value = "withdraw" },
        { text = "Transfer", value = "transfer" },
        { text = "Sell", value = "sell" },
        { text = "Restock", value = "restock" },
        { text = "Destroy", value = "destroy" },
        { text = "Mail", value = "mail" },
        { text = "Hold", value = "hold" },
    }

    local actionDD = CreateFrame("DropdownButton", "WildIntentActionDD" .. (namespace or ""), editor, "WowStyle1DropdownTemplate")
    actionDD:SetWidth(180)
    PositionEditorRow(actionLabel, actionDD, addActorDD, INPUT_OFFSET)

    -- Source/Destination dropdown (shown for deposit/withdraw/gold)
    local sourceLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sourceLabel:SetText("Target:")

    local TARGET_OPTIONS = {
        { text = "Personal Bank", value = "character" },
        { text = "Warband Bank", value = "warband" },
        { text = "Guild Bank", value = "guild" },
    }

    local sourceDD = CreateFrame("DropdownButton", "WildIntentSourceDD" .. (namespace or ""), editor, "WowStyle1DropdownTemplate")
    sourceDD:SetWidth(160)

    -- Transfer source dropdown (where to pull FROM)
    local transferSourceLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    transferSourceLabel:SetText("From:")

    local TRANSFER_SOURCE_OPTIONS = {
        { text = "Personal Bank", value = "character" },
        { text = "Warband Bank", value = "warband" },
        { text = "Guild Bank", value = "guild" },
    }

    local transferSourceDD = CreateFrame("DropdownButton", "WildIntentTransferSourceDD" .. (namespace or ""), editor, "WowStyle1DropdownTemplate")
    transferSourceDD:SetWidth(160)

    -- Transfer target label (override for transfer action)
    local transferTargetLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    transferTargetLabel:SetText("To:")

    -- Recipient input (for mail)
    local recipientLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    recipientLabel:SetText("Recipient:")

    local recipientInput = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
    recipientInput:SetSize(180, 22)
    recipientInput:SetAutoFocus(false)
    recipientInput:SetMaxLetters(50)
    recipientInput:SetFontObject("GameFontHighlight")

    local function CreateRestockField(text, previous)
        local label = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        label:SetText(text)
        local input = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
        input:SetSize(100, 22)
        input:SetAutoFocus(false)
        input:SetFontObject("GameFontHighlight")
        PositionEditorRow(label, input, previous, 0)
        return label, input
    end
    local restockItemLabel, restockItemInput = CreateRestockField("Item ID:", actionDD)
    local restockCountLabel, restockCountInput = CreateRestockField("Bag target:", restockItemInput)
    local restockInfo = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    restockInfo:SetSize(22, 22)
    restockInfo:SetPoint("LEFT", restockCountInput, "RIGHT", 8, 0)
    restockInfo:SetText("i")
    restockInfo:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Restock from vendors")
        GameTooltip:AddLine("Enter an item ID and a whole bag target from 1 to 99999. This rule spends gold when you open a vendor " ..
            "that sells the item. For example, with 8 in your bags and a target of 20, Wild buys up to 12. " ..
            "Wild counts the reagent bag, does not buy packs that exceed the target, and skips offers that are not gold-only " ..
            "or need confirmation. Active Restock intents also keep these items out of automatic vendor sales.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    restockInfo:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Gold target input (for hold action)
    local goldLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    goldLabel:SetText("Gold:")

    local goldInput = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
    goldInput:SetSize(100, 22)
    goldInput:SetAutoFocus(false)
    goldInput:SetNumeric(true)
    goldInput:SetMaxLetters(9)
    goldInput:SetFontObject("GameFontHighlight")

    local goldSuffix = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    goldSuffix:SetPoint("LEFT", goldInput, "RIGHT", 6, 0)
    goldSuffix:SetText("|cffffd700gold to keep on character (0 = off)|r")

    local goldHint = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    goldHint:SetText("|cff888888Deposits excess / withdraws deficit to maintain this amount.|r")

    -- Keep row (for deposit/withdraw/mail/destroy/sell/hold)
    local qtyLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    qtyLabel:SetText("Keep:")

    local qtyAllCB = CreateFrame("CheckButton", nil, editor, "InterfaceOptionsCheckButtonTemplate")
    qtyAllCB.Text:SetText("None")
    qtyAllCB:SetScale(0.85)

    local qtyInput = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
    qtyInput:SetSize(60, 22)
    qtyInput:SetAutoFocus(false)
    qtyInput:SetNumeric(true)
    qtyInput:SetMaxLetters(5)
    qtyInput:SetFontObject("GameFontHighlight")

    local qtyHint = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    qtyHint:SetText("")

    qtyAllCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        qtyInput:SetEnabled(not checked)
        if checked then
            qtyInput:SetText("0")
            qtyInput:SetTextColor(0.5, 0.5, 0.5)
        else
            qtyInput:SetTextColor(1, 1, 1)
        end
    end)

    -- Destroy unsellable checkbox (for sell action only)
    local destroyUnsellableCB = CreateFrame("CheckButton", nil, editor, "InterfaceOptionsCheckButtonTemplate")
    destroyUnsellableCB.Text:SetFontObject("GameFontHighlightSmall")
    destroyUnsellableCB.Text:SetText("Destroy items with no sell price")
    destroyUnsellableCB:SetScale(0.85)
    destroyUnsellableCB:SetScript("OnClick", function(self)
        editorIntent.destroyUnsellable = self:GetChecked() and true or false
    end)

    -- Conditions section — group-based (include/exclude sets with OR between groups)
    local condLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    condLabel:SetText("Groups (item groups are OR'd, exclude groups filter out):")

    local condListFrame = CreateFrame("Frame", nil, editor, "BackdropTemplate")
    condListFrame:SetPoint("TOPLEFT", condLabel, "BOTTOMLEFT", 0, -6)
    condListFrame:SetPoint("RIGHT", editor, "RIGHT", -8, 0)
    condListFrame:SetHeight(80)
    condListFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    condListFrame:SetBackdropColor(0, 0, 0, 0.3)
    condListFrame:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.4)

    local condRows = {}
    local condEmptyText = condListFrame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    condEmptyText:SetPoint("TOPLEFT", 6, -6)
    condEmptyText:SetText("|cff666666No groups. Add at least one item or gold group.|r")

    local RefreshCondList

    local addCondBtn = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    addCondBtn:SetSize(130, 20)
    addCondBtn:SetPoint("TOPLEFT", condListFrame, "BOTTOMLEFT", 2, -4)
    addCondBtn:SetText("Add Item Group")

    local addGoldGroupBtn = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    addGoldGroupBtn:SetSize(130, 20)
    addGoldGroupBtn:SetPoint("LEFT", addCondBtn, "RIGHT", 6, 0)
    addGoldGroupBtn:SetText("Add Gold Group")

    local addExclGroupBtn = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    addExclGroupBtn:SetSize(130, 20)
    addExclGroupBtn:SetPoint("LEFT", addGoldGroupBtn, "RIGHT", 6, 0)
    addExclGroupBtn:SetText("Add Exclude Group")

    -- ===== Simplified Hold Table =====
    local holdLabel = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    holdLabel:SetText("Hold entries:")

    local holdListFrame = CreateFrame("Frame", nil, editor, "BackdropTemplate")
    holdListFrame:SetPoint("TOPLEFT", holdLabel, "BOTTOMLEFT", 0, -6)
    holdListFrame:SetPoint("RIGHT", editor, "RIGHT", -8, 0)
    holdListFrame:SetHeight(80)
    holdListFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    holdListFrame:SetBackdropColor(0, 0, 0, 0.3)
    holdListFrame:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.4)

    local holdRows = {}
    local holdEmptyText = holdListFrame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    holdEmptyText:SetPoint("TOPLEFT", 6, -6)
    holdEmptyText:SetText("|cff666666No entries. Add gold or item rows.|r")

    local RefreshHoldList

    local addHoldGoldBtn = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    addHoldGoldBtn:SetSize(100, 20)
    addHoldGoldBtn:SetPoint("TOPLEFT", holdListFrame, "BOTTOMLEFT", 2, -4)
    addHoldGoldBtn:SetText("Add Gold")

    local addHoldItemBtn = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    addHoldItemBtn:SetSize(100, 20)
    addHoldItemBtn:SetPoint("LEFT", addHoldGoldBtn, "RIGHT", 6, 0)
    addHoldItemBtn:SetText("Add Item")

    addHoldGoldBtn:SetScript("OnClick", function()
        table.insert(editorGroups, { kind = "gold", gold = 0 })
        RefreshHoldList()
    end)

    addHoldItemBtn:SetScript("OnClick", function()
        table.insert(editorGroups, { kind = "item", itemID = nil, count = 0 })
        RefreshHoldList()
    end)

    RefreshHoldList = function()
        for _, row in ipairs(holdRows) do row:Hide() end
        holdEmptyText:SetShown(#editorGroups == 0)
        local yOff = 0

        for gi, group in ipairs(editorGroups) do
            local row = holdRows[gi]
            if not row then
                row = CreateFrame("Frame", nil, holdListFrame)
                row:SetHeight(24)

                row.typeLabel = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.typeLabel:SetPoint("LEFT", 6, 0)
                row.typeLabel:SetWidth(40)
                row.typeLabel:SetJustifyH("LEFT")

                -- Gold amount input
                row.goldInput = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
                row.goldInput:SetSize(100, 20)
                row.goldInput:SetPoint("LEFT", 50, 0)
                row.goldInput:SetAutoFocus(false)
                row.goldInput:SetNumeric(true)
                row.goldInput:SetMaxLetters(9)
                row.goldInput:SetFontObject("GameFontHighlightSmall")

                row.goldSuffix = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.goldSuffix:SetPoint("LEFT", row.goldInput, "RIGHT", 4, 0)
                row.goldSuffix:SetText("|cffffd700gold to keep on character|r")

                -- Item input (accepts item links or IDs)
                row.itemInput = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
                row.itemInput:SetSize(220, 20)
                row.itemInput:SetPoint("LEFT", 50, 0)
                row.itemInput:SetAutoFocus(false)
                row.itemInput:SetMaxLetters(80)
                row.itemInput:SetFontObject("GameFontHighlightSmall")

                -- Count input
                row.countInput = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
                row.countInput:SetSize(50, 20)
                row.countInput:SetPoint("LEFT", row.itemInput, "RIGHT", 8, 0)
                row.countInput:SetAutoFocus(false)
                row.countInput:SetNumeric(true)
                row.countInput:SetMaxLetters(5)
                row.countInput:SetFontObject("GameFontHighlightSmall")

                row.countLabel = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.countLabel:SetPoint("LEFT", row.countInput, "RIGHT", 4, 0)
                row.countLabel:SetText("|cff888888count|r")

                -- Remove button
                row.removeBtn = CreateFrame("Button", nil, row)
                row.removeBtn:SetSize(14, 14)
                row.removeBtn:SetPoint("RIGHT", -2, 0)
                row.removeBtn.label = row.removeBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                row.removeBtn.label:SetPoint("CENTER")
                row.removeBtn.label:SetText("|cffff4444X|r")
                row.removeBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffff0000X|r") end)
                row.removeBtn:SetScript("OnLeave", function(self) self.label:SetText("|cffff4444X|r") end)

                holdRows[gi] = row
            end

            row:SetPoint("TOPLEFT", holdListFrame, "TOPLEFT", 0, -yOff)
            row:SetPoint("RIGHT", holdListFrame, "RIGHT", 0, 0)

            local capturedGi = gi
            row.removeBtn:SetScript("OnClick", function()
                table.remove(editorGroups, capturedGi)
                RefreshHoldList()
            end)

            if group.kind == "gold" then
                row.typeLabel:SetText("|cffffd700Gold|r")
                row.goldInput:SetText(tostring(group.gold or 0))
                row.goldInput:SetScript("OnTextChanged", function(self)
                    if editorGroups[capturedGi] then
                        editorGroups[capturedGi].gold = tonumber(self:GetText()) or 0
                    end
                end)
                row.goldInput:Show()
                row.goldSuffix:Show()
                row.itemInput:Hide()
                row.countInput:Hide()
                row.countLabel:Hide()
            else
                row.typeLabel:SetText("Item")
                -- Display item name if we have an ID
                if group.itemID then
                    local itemName = C_Item.GetItemInfo(group.itemID)
                    if itemName then
                        row.itemInput:SetText(itemName)
                    else
                        row.itemInput:SetText(tostring(group.itemID))
                    end
                else
                    row.itemInput:SetText("")
                end
                -- Parse item link or ID from input
                row.itemInput:SetScript("OnTextChanged", function(self, userInput)
                    if not userInput then return end
                    local text = self:GetText() or ""
                    local id = tonumber(text:match("item:(%d+)")) or tonumber(text)
                    if id and editorGroups[capturedGi] then
                        editorGroups[capturedGi].itemID = id
                    end
                end)
                -- Accept item link drops
                row.itemInput:SetScript("OnReceiveDrag", function(self)
                    local infoType, id = GetCursorInfo()
                    if infoType == "item" then
                        ClearCursor()
                        if editorGroups[capturedGi] then
                            editorGroups[capturedGi].itemID = id
                        end
                        local itemName = C_Item.GetItemInfo(id)
                        self:SetText(itemName or tostring(id))
                    end
                end)
                row.itemInput:SetScript("OnMouseDown", row.itemInput:GetScript("OnReceiveDrag"))
                row.countInput:SetText(tostring(group.count or 0))
                row.countInput:SetScript("OnTextChanged", function(self)
                    if editorGroups[capturedGi] then
                        editorGroups[capturedGi].count = tonumber(self:GetText()) or 0
                    end
                end)
                row.goldInput:Hide()
                row.goldSuffix:Hide()
                row.itemInput:Show()
                row.countInput:Show()
                row.countLabel:Show()
            end

            row:Show()
            yOff = yOff + 24
        end

        holdListFrame:SetHeight(math.max(24, yOff + 4))
        if UpdateSaveBtnAnchor then UpdateSaveBtnAnchor() end
    end

    -- ===== Condition Sub-Editor =====
    local condEditor = CreateFrame("Frame", nil, editor, "BackdropTemplate")
    condEditor:SetPoint("TOPLEFT", addCondBtn, "BOTTOMLEFT", -2, -8)
    condEditor:SetPoint("RIGHT", editor, "RIGHT", -8, 0)
    condEditor:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    condEditor:SetBackdropColor(0.08, 0.08, 0.12, 0.95)
    condEditor:SetBackdropBorderColor(0.35, 0.35, 0.45, 0.6)
    condEditor:Hide()

    local condEditorState = {}

    -- Layout constants for the condition sub-editor.
    local CE_PAD       = 8   -- inset from condEditor edges
    local CE_COL_INPUT = 90  -- X where inputs/dropdowns start (from condEditor LEFT)
    local CE_ROW_H     = 28  -- vertical distance between label baselines

    local ceAttrLabel = condEditor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ceAttrLabel:SetPoint("TOPLEFT", CE_PAD, -10)
    ceAttrLabel:SetText("Attribute:")

    local ceAttrDD = CreateFrame("DropdownButton", "WildIntentCondAttrDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceAttrDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceAttrDD:SetPoint("TOP", ceAttrLabel, "TOP", 0, 4)
    ceAttrDD:SetWidth(180)

    local ceOpLabel = condEditor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ceOpLabel:SetPoint("TOPLEFT", ceAttrLabel, "BOTTOMLEFT", 0, -CE_ROW_H)
    ceOpLabel:SetText("Operator:")

    local ceOpDD = CreateFrame("DropdownButton", "WildIntentCondOpDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceOpDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceOpDD:SetPoint("TOP", ceOpLabel, "TOP", 0, 4)
    ceOpDD:SetWidth(140)

    local ceValLabel = condEditor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ceValLabel:SetPoint("TOPLEFT", ceOpLabel, "BOTTOMLEFT", 0, -CE_ROW_H)
    ceValLabel:SetText("Value:")

    -- Value inputs — all anchored at the same column, vertically centered on ceValLabel
    local ceNumInput = CreateFrame("EditBox", nil, condEditor, "InputBoxTemplate")
    ceNumInput:SetSize(80, 22)
    ceNumInput:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceNumInput:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceNumInput:SetAutoFocus(false)
    ceNumInput:SetMaxLetters(10)
    ceNumInput:SetFontObject("GameFontHighlight")

    local ceStrInput = CreateFrame("EditBox", nil, condEditor, "InputBoxTemplate")
    ceStrInput:SetSize(180, 22)
    ceStrInput:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceStrInput:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceStrInput:SetAutoFocus(false)
    ceStrInput:SetMaxLetters(50)
    ceStrInput:SetFontObject("GameFontHighlight")

    hooksecurefunc("HandleModifiedItemClick", function(link)
        if not link then return end
        if ceStrInput:IsVisible() and ceStrInput:HasFocus() then
            local itemID = link:match("item:(%d+)")
            if itemID then ceStrInput:SetText(itemID) else ceStrInput:SetText(link) end
        elseif ceNumInput:IsVisible() and ceNumInput:HasFocus() then
            local itemID = link:match("item:(%d+)")
            if itemID then ceNumInput:SetText(itemID) end
        end
    end)

    local ceQualDD = CreateFrame("DropdownButton", "WildIntentCondQualDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceQualDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceQualDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceQualDD:SetWidth(120)

    ceQualDD:SetupMenu(function(_, rootDescription)
        for q = 0, 5 do
            rootDescription:CreateRadio((QUALITY_COLORS[q] or "") .. QUALITY_NAMES[q] .. "|r", function(value)
                return condEditorState.value == value
            end, function(value)
                condEditorState.value = value
                ceQualDD:OverrideText((QUALITY_COLORS[value] or "") .. QUALITY_NAMES[value] .. "|r")
            end, q)
        end
    end)

    local ceTypeDD = CreateFrame("DropdownButton", "WildIntentCondTypeDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceTypeDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceTypeDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceTypeDD:SetWidth(160)

    ceTypeDD:SetupMenu(function(_, rootDescription)
        for _, cls in ipairs(GetItemClassList()) do
            rootDescription:CreateRadio(cls.name, function(value)
                return condEditorState.value == value
            end, function(value)
                condEditorState.value = value
                ceTypeDD:OverrideText(cls.name)
            end, cls.classID)
        end
    end)

    local ceSubParentDD = CreateFrame("DropdownButton", "WildIntentCondSubParDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceSubParentDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceSubParentDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceSubParentDD:SetWidth(120)

    local ceSubTypeDD = CreateFrame("DropdownButton", "WildIntentCondSubDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceSubTypeDD:SetPoint("LEFT", ceSubParentDD, "RIGHT", 8, 0)
    ceSubTypeDD:SetWidth(120)

    ceSubParentDD:SetupMenu(function(_, rootDescription)
        for _, cls in ipairs(GetItemClassList()) do
            rootDescription:CreateRadio(cls.name, function(value)
                return condEditorState.subtypeParent == value
            end, function(value)
                condEditorState.subtypeParent = value
                condEditorState.value = nil
                ceSubParentDD:OverrideText(cls.name)
                ceSubTypeDD:OverrideText("Select...")
            end, cls.classID)
        end
    end)

    ceSubTypeDD:SetupMenu(function(_, rootDescription)
        local parentID = condEditorState.subtypeParent
        if not parentID or parentID < 0 then return end
        for _, sub in ipairs(GetItemSubClassList(parentID)) do
            rootDescription:CreateRadio(sub.name, function(value)
                return condEditorState.value == parentID * 1000 + value
            end, function(value)
                condEditorState.value = parentID * 1000 + value
                ceSubTypeDD:OverrideText(sub.name)
            end, sub.subclassID)
        end
    end)

    local ceEquipDD = CreateFrame("DropdownButton", "WildIntentCondEquipDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceEquipDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceEquipDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceEquipDD:SetWidth(140)

    ceEquipDD:SetupMenu(function(_, rootDescription)
        local seen = {}
        for loc, label in pairs(Wild.EQUIP_LOC_LABELS) do
            if not seen[label] then
                seen[label] = true
                rootDescription:CreateRadio(label, function(value)
                    return condEditorState.value == value
                end, function(value)
                    condEditorState.value = value
                    ceEquipDD:OverrideText(label)
                end, loc)
            end
        end
    end)

    local ceProfDD = CreateFrame("DropdownButton", "WildIntentCondProfDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceProfDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceProfDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceProfDD:SetWidth(140)

    ceProfDD:SetupMenu(function(_, rootDescription)
        local sorted = {}
        for skillLine, name in pairs(Wild.PROFESSION_SKILL_LINES) do
            table.insert(sorted, { skillLine = skillLine, name = name })
        end
        table.sort(sorted, function(a, b) return a.name < b.name end)
        for _, prof in ipairs(sorted) do
            rootDescription:CreateRadio(prof.name, function(value)
                return condEditorState.value == value
            end, function(value)
                condEditorState.value = value
                ceProfDD:OverrideText(prof.name)
            end, prof.skillLine)
        end
    end)

    local ceClassDD = CreateFrame("DropdownButton", "WildIntentCondClassDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceClassDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceClassDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceClassDD:SetWidth(140)

    ceClassDD:SetupMenu(function(_, rootDescription)
        for _, classFile in ipairs(Wild.CLASS_FILES) do
            rootDescription:CreateRadio(Wild.CLASS_LABELS[classFile] or classFile, function(value)
                return condEditorState.value == value
            end, function(value)
                condEditorState.value = value
                ceClassDD:OverrideText(Wild.CLASS_LABELS[value] or value)
            end, classFile)
        end
    end)

    local ceBindDD = CreateFrame("DropdownButton", "WildIntentCondBindDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceBindDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceBindDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceBindDD:SetWidth(140)

    ceBindDD:SetupMenu(function(_, rootDescription)
        for val, label in pairs(Wild.BIND_LABELS) do
            rootDescription:CreateRadio(label, function(value)
                return condEditorState.value == value
            end, function(value)
                condEditorState.value = value
                ceBindDD:OverrideText(Wild.BIND_LABELS[value] or value)
            end, val)
        end
    end)

    local ceBoolDD = CreateFrame("DropdownButton", "WildIntentCondBoolDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceBoolDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceBoolDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceBoolDD:SetWidth(100)

    ceBoolDD:SetupMenu(function(_, rootDescription)
        local attrDef = condEditorState.attr and Wild.ATTR_BY_KEY[condEditorState.attr]
        for _, value in ipairs({ true, false }) do
            rootDescription:CreateRadio(Wild.FormatConditionValue({ value = value }, attrDef), function(selected)
                return condEditorState.value == selected
            end, function(selected)
                condEditorState.value = selected
                ceBoolDD:OverrideText(Wild.FormatConditionValue({ value = selected }, attrDef))
            end, value)
        end
    end)

    local ceExpanDD = CreateFrame("DropdownButton", "WildIntentCondExpanDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceExpanDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceExpanDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceExpanDD:SetWidth(140)

    ceExpanDD:SetupMenu(function(_, rootDescription)
        -- Build sorted list by expansion ID (ascending)
        local sorted = {}
        for id, name in pairs(Wild.EXPANSION_NAMES) do
            table.insert(sorted, { id = id, name = name })
        end
        table.sort(sorted, function(a, b) return a.id < b.id end)
        for _, expac in ipairs(sorted) do
            rootDescription:CreateRadio(expac.name, function(value)
                return condEditorState.value == value
            end, function(value)
                condEditorState.value = value
                ceExpanDD:OverrideText(value)
            end, expac.name)
        end
    end)

    local ceTrackDD = CreateFrame("DropdownButton", "WildIntentCondTrackDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceTrackDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceTrackDD:SetPoint("TOP", ceValLabel, "TOP", 0, 4)
    ceTrackDD:SetWidth(140)

    ceTrackDD:SetupMenu(function(_, rootDescription)
        -- Build sorted list by track rank (ascending), including 0=None.
        for rank = 0, 6 do
            local name = Wild.UPGRADE_TRACK_NAMES[rank]
            if name then
                rootDescription:CreateRadio(name, function(value)
                    return condEditorState.value == value
                end, function(value)
                    condEditorState.value = value
                    ceTrackDD:OverrideText(Wild.UPGRADE_TRACK_NAMES[value])
                end, rank)
            end
        end
    end)

    -- Compare to label (dynamic numeric types only)
    local ceValModeLabel = condEditor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ceValModeLabel:SetPoint("TOPLEFT", ceValLabel, "BOTTOMLEFT", 0, -CE_ROW_H)
    ceValModeLabel:SetText("Compare to:")

    local ceValModeDD = CreateFrame("DropdownButton", "WildIntentCondValModeDD" .. (namespace or ""), condEditor, "WowStyle1DropdownTemplate")
    ceValModeDD:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceValModeDD:SetPoint("TOP", ceValModeLabel, "TOP", 0, 4)
    ceValModeDD:SetWidth(160)

    -- Offset label (dynamic reference mode)
    local ceOffsetLabel = condEditor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ceOffsetLabel:SetPoint("TOPLEFT", ceValModeLabel, "BOTTOMLEFT", 0, -CE_ROW_H)
    ceOffsetLabel:SetText("Offset (+/-):")

    local ceOffsetInput = CreateFrame("EditBox", nil, condEditor, "InputBoxTemplate")
    ceOffsetInput:SetSize(60, 22)
    ceOffsetInput:SetPoint("LEFT", condEditor, "LEFT", CE_COL_INPUT, 0)
    ceOffsetInput:SetPoint("TOP", ceOffsetLabel, "TOP", 0, 4)
    ceOffsetInput:SetAutoFocus(false)
    ceOffsetInput:SetMaxLetters(6)
    ceOffsetInput:SetFontObject("GameFontHighlight")

    local ceOffsetHint = condEditor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ceOffsetHint:SetPoint("LEFT", ceOffsetInput, "RIGHT", 6, 0)
    ceOffsetHint:SetText("|cff888888e.g. -50|r")

    -- OK / Cancel buttons
    local ceOkBtn = CreateFrame("Button", nil, condEditor, "UIPanelButtonTemplate")
    ceOkBtn:SetSize(60, 22)
    ceOkBtn:SetText("OK")

    local ceCancelBtn = CreateFrame("Button", nil, condEditor, "UIPanelButtonTemplate")
    ceCancelBtn:SetSize(60, 22)
    ceCancelBtn:SetPoint("LEFT", ceOkBtn, "RIGHT", 6, 0)
    ceCancelBtn:SetText("Cancel")

    local function UpdateCondEditorLayout()
        local attrKey = condEditorState.attr
        local attrDef = attrKey and Wild.ATTR_BY_KEY[attrKey]
        local vt = attrDef and attrDef.valueType or "string"
        local isDynamic = condEditorState.ref ~= nil

        -- Hide all optional widgets
        ceNumInput:Hide(); ceStrInput:Hide(); ceQualDD:Hide()
        ceTypeDD:Hide(); ceSubParentDD:Hide(); ceSubTypeDD:Hide()
        ceEquipDD:Hide(); ceProfDD:Hide(); ceClassDD:Hide()
        ceBindDD:Hide(); ceBoolDD:Hide(); ceExpanDD:Hide()
        ceTrackDD:Hide()
        ceValLabel:Hide()
        ceValModeLabel:Hide(); ceValModeDD:Hide()
        ceOffsetLabel:Hide(); ceOffsetInput:Hide(); ceOffsetHint:Hide()

        local canDynamic = (vt == "number" or vt == "quality" or vt == "upgradetrack")
        local bottomAnchor = ceOpLabel

        if canDynamic then
            ceValModeLabel:Show(); ceValModeDD:Show()
            ceValModeLabel:ClearAllPoints()
            ceValModeLabel:SetPoint("TOPLEFT", ceOpLabel, "BOTTOMLEFT", 0, -CE_ROW_H)
            bottomAnchor = ceValModeLabel

            if isDynamic then
                ceOffsetLabel:Show(); ceOffsetInput:Show(); ceOffsetHint:Show()
                ceOffsetLabel:ClearAllPoints()
                ceOffsetLabel:SetPoint("TOPLEFT", ceValModeLabel, "BOTTOMLEFT", 0, -CE_ROW_H)
                bottomAnchor = ceOffsetLabel
            else
                ceValLabel:Show()
                ceValLabel:ClearAllPoints()
                ceValLabel:SetPoint("TOPLEFT", ceValModeLabel, "BOTTOMLEFT", 0, -CE_ROW_H)
                bottomAnchor = ceValLabel
                if vt == "quality" then ceQualDD:Show()
                elseif vt == "upgradetrack" then ceTrackDD:Show()
                else ceNumInput:Show() end
            end
        else
            ceValLabel:Show()
            ceValLabel:ClearAllPoints()
            ceValLabel:SetPoint("TOPLEFT", ceOpLabel, "BOTTOMLEFT", 0, -CE_ROW_H)
            bottomAnchor = ceValLabel

            if vt == "string" then ceStrInput:Show()
            elseif vt == "id" then ceNumInput:Show()
            elseif vt == "itemtype" then ceTypeDD:Show()
            elseif vt == "itemsubtype" then ceSubParentDD:Show(); ceSubTypeDD:Show()
            elseif vt == "equiploc" then ceEquipDD:Show()
            elseif vt == "profession" then ceProfDD:Show()
            elseif vt == "class" then ceClassDD:Show()
            elseif vt == "bind" then ceBindDD:Show()
            elseif vt == "boolean" then
                ceBoolDD:SetWidth(attrDef.valueLabels and 170 or 100)
                ceBoolDD:Show()
            elseif vt == "expansion" then ceExpanDD:Show()
            end
        end

        ceOkBtn:ClearAllPoints()
        ceOkBtn:SetPoint("TOPLEFT", bottomAnchor, "BOTTOMLEFT", 0, -CE_ROW_H)
        -- Dynamically size condEditor to fit content
        C_Timer.After(0, function()
            local top = condEditor:GetTop()
            local bottom = ceOkBtn:GetBottom()
            if top and bottom then
                condEditor:SetHeight(top - bottom + 12)
            end
            if UpdateSaveBtnAnchor then UpdateSaveBtnAnchor() end
        end)
    end

    ceValModeDD:SetupMenu(function(_, rootDescription)
        rootDescription:CreateRadio("Fixed value", function()
            return condEditorState.ref == nil
        end, function()
            condEditorState.ref = nil
            condEditorState.offset = nil
            ceValModeDD:OverrideText("Fixed value")
            UpdateCondEditorLayout()
        end, "_static")
        for _, ref in ipairs(Wild.DYNAMIC_REFS) do
            rootDescription:CreateRadio(ref.label, function(value)
                return condEditorState.ref == value
            end, function(value)
                condEditorState.ref = value
                condEditorState.value = nil
                ceValModeDD:OverrideText(ref.label)
                UpdateCondEditorLayout()
            end, ref.key)
        end
    end)

    InitializeConditionAttributeDropdown(ceAttrDD, function(attr)
        condEditorState.attr = attr.key
        condEditorState.op = nil
        condEditorState.value = nil
        condEditorState.ref = nil
        condEditorState.offset = nil
        condEditorState.subtypeParent = nil
        ceAttrDD:OverrideText(attr.label)
        if attr.valueType == "boolean" then ceBoolDD:OverrideText("Select...") end
        for _, op in ipairs(Wild.OPERATORS) do
            if op.forTypes[attr.valueType] then
                condEditorState.op = op.key
                ceOpDD:OverrideText(op.label)
                break
            end
        end
        UpdateCondEditorLayout()
    end)

    ceOpDD:SetupMenu(function(_, rootDescription)
        local attrKey = condEditorState.attr
        local attrDef = attrKey and Wild.ATTR_BY_KEY[attrKey]
        local vt = attrDef and attrDef.valueType or "string"
        for _, op in ipairs(Wild.OPERATORS) do
            if op.forTypes[vt] then
                rootDescription:CreateRadio(op.label, function(value)
                    return condEditorState.op == value
                end, function(value)
                    condEditorState.op = value
                    ceOpDD:OverrideText(op.label)
                end, op.key)
            end
        end
    end)

    local function PopulateCondEditor(cond)
        condEditorState = {}
        if cond then
            condEditorState.attr = cond.attr
            condEditorState.op = cond.op
            condEditorState.value = cond.value
            condEditorState.ref = cond.ref
            condEditorState.offset = cond.offset
        end
        local attrDef = condEditorState.attr and Wild.ATTR_BY_KEY[condEditorState.attr]
        ceAttrDD:OverrideText(attrDef and attrDef.label or "Select...")
        local opLabel = "Select..."
        if condEditorState.op then
            for _, op in ipairs(Wild.OPERATORS) do
                if op.key == condEditorState.op then opLabel = op.label; break end
            end
        end
        ceOpDD:OverrideText(opLabel)

        local vt = attrDef and attrDef.valueType or "string"
        if condEditorState.ref then
            for _, ref in ipairs(Wild.DYNAMIC_REFS) do
                if ref.key == condEditorState.ref then
                    ceValModeDD:OverrideText(ref.label); break
                end
            end
            ceOffsetInput:SetText(tostring(condEditorState.offset or 0))
        else
            ceValModeDD:OverrideText("Fixed value")
            ceOffsetInput:SetText("0")
            if vt == "number" or vt == "id" then
                ceNumInput:SetText(tostring(condEditorState.value or ""))
            elseif vt == "string" then
                ceStrInput:SetText(tostring(condEditorState.value or ""))
            elseif vt == "quality" then
                local q = condEditorState.value
                if q and q >= 0 then
                    ceQualDD:OverrideText((QUALITY_COLORS[q] or "") .. QUALITY_NAMES[q] .. "|r")
                else ceQualDD:OverrideText("Select...") end
            elseif vt == "upgradetrack" then
                local t = condEditorState.value
                if t and Wild.UPGRADE_TRACK_NAMES[t] then
                    ceTrackDD:OverrideText(Wild.UPGRADE_TRACK_NAMES[t])
                else ceTrackDD:OverrideText("Select...") end
            elseif vt == "itemtype" then
                ceTypeDD:OverrideText(condEditorState.value and C_Item.GetItemClassInfo(condEditorState.value) or "Select...")
            elseif vt == "itemsubtype" then
                local packed = condEditorState.value
                if packed then
                    local cid = math.floor(packed / 1000)
                    local sid = packed % 1000
                    condEditorState.subtypeParent = cid
                    ceSubParentDD:OverrideText(C_Item.GetItemClassInfo(cid) or "?")
                    ceSubTypeDD:OverrideText(C_Item.GetItemSubClassInfo(cid, sid) or "?")
                else
                    ceSubParentDD:OverrideText("Select type...")
                    ceSubTypeDD:OverrideText("Select...")
                end
            elseif vt == "equiploc" then
                ceEquipDD:OverrideText(condEditorState.value and (Wild.EQUIP_LOC_LABELS[condEditorState.value] or condEditorState.value) or "Select...")
            elseif vt == "profession" then
                ceProfDD:OverrideText(condEditorState.value and (Wild.PROFESSION_SKILL_LINES[condEditorState.value] or tostring(condEditorState.value)) or "Select...")
            elseif vt == "class" then
                ceClassDD:OverrideText(condEditorState.value and (Wild.CLASS_LABELS[condEditorState.value] or condEditorState.value) or "Select...")
            elseif vt == "bind" then
                ceBindDD:OverrideText(condEditorState.value and (Wild.BIND_LABELS[condEditorState.value] or condEditorState.value) or "Select...")
            elseif vt == "expansion" then
                ceExpanDD:OverrideText(condEditorState.value or "Select...")
            elseif vt == "boolean" then
                ceBoolDD:OverrideText(condEditorState.value ~= nil
                    and Wild.FormatConditionValue(condEditorState, attrDef) or "Select...")
            end
        end
        UpdateCondEditorLayout()
    end

    local function CollectCondEditorValues()
        local attrDef = condEditorState.attr and Wild.ATTR_BY_KEY[condEditorState.attr]
        local vt = attrDef and attrDef.valueType or "string"
        if not condEditorState.ref then
            if vt == "number" or vt == "id" then condEditorState.value = tonumber(ceNumInput:GetText())
            elseif vt == "string" then condEditorState.value = ceStrInput:GetText() end
        end
        if condEditorState.ref then
            condEditorState.offset = tonumber(ceOffsetInput:GetText()) or 0
            if condEditorState.offset == 0 then condEditorState.offset = nil end
            condEditorState.value = nil
        end
    end

    local function ValidateCondition()
        if not condEditorState.attr then print("|cffff6600Wild:|r Select an attribute."); return false end
        if not condEditorState.op then print("|cffff6600Wild:|r Select an operator."); return false end
        if not condEditorState.ref and condEditorState.value == nil then print("|cffff6600Wild:|r Enter a value."); return false end
        return true
    end

    local UpdateSaveBtnAnchor  -- forward declaration

    local function ShowCondEditor(groupIdx, condIdx)
        editingGroupIdx = groupIdx
        editingCondIdx = condIdx
        local group = groupIdx and editorGroups[groupIdx]
        if condIdx and group and group.conditions[condIdx] then
            PopulateCondEditor(group.conditions[condIdx])
        else
            editingCondIdx = nil
            PopulateCondEditor(nil)
        end
        condEditor:Show()
        UpdateSaveBtnAnchor()
    end

    local function HideCondEditor()
        condEditor:Hide()
        editingCondIdx = nil
        editingGroupIdx = nil
        UpdateSaveBtnAnchor()
    end

    ceOkBtn:SetScript("OnClick", function()
        CollectCondEditorValues()
        if not ValidateCondition() then return end
        local saved = {
            attr = condEditorState.attr, op = condEditorState.op,
            value = condEditorState.value, ref = condEditorState.ref,
            offset = condEditorState.offset,
        }
        if editingGroupIdx and editorGroups[editingGroupIdx] then
            local group = editorGroups[editingGroupIdx]
            if editingCondIdx then
                group.conditions[editingCondIdx] = saved
            else
                table.insert(group.conditions, saved)
            end
        end
        HideCondEditor()
        RefreshCondList()
    end)

    ceCancelBtn:SetScript("OnClick", HideCondEditor)

    addCondBtn:SetScript("OnClick", function()
        -- Add a new item include group with no conditions, then open the condition editor for it
        table.insert(editorGroups, { mode = "include", kind = "items", count = 0, conditions = {} })
        local gi = #editorGroups
        RefreshCondList()
        ShowCondEditor(gi, nil)
    end)

    addGoldGroupBtn:SetScript("OnClick", function()
        -- Add a new gold include group
        table.insert(editorGroups, { mode = "include", kind = "gold", gold = 0 })
        RefreshCondList()
    end)

    addExclGroupBtn:SetScript("OnClick", function()
        -- Add a new exclude group with no conditions, then open the condition editor for it
        table.insert(editorGroups, { mode = "exclude", conditions = {} })
        local gi = #editorGroups
        RefreshCondList()
        ShowCondEditor(gi, nil)
    end)

    RefreshCondList = function()
        for _, row in ipairs(condRows) do row:Hide() end
        condEmptyText:SetShown(#editorGroups == 0)
        local yOff = 0
        local rowIdx = 0

        for gi, group in ipairs(editorGroups) do
            -- Group header row
            rowIdx = rowIdx + 1
            local headerRow = condRows[rowIdx]
            if not headerRow then
                headerRow = CreateFrame("Frame", nil, condListFrame)
                headerRow:SetHeight(22)
                headerRow.collapseBtn = CreateFrame("Button", nil, headerRow)
                headerRow.collapseBtn:SetSize(14, 14)
                headerRow.collapseBtn:SetPoint("LEFT", 2, 0)
                headerRow.collapseBtn.label = headerRow.collapseBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                headerRow.collapseBtn.label:SetPoint("CENTER")
                headerRow.text = headerRow:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                headerRow.text:SetPoint("LEFT", 18, 0)
                headerRow.text:SetPoint("RIGHT", headerRow, "RIGHT", -44, 0)
                headerRow.text:SetJustifyH("LEFT")
                headerRow.addBtn = CreateFrame("Button", nil, headerRow)
                headerRow.addBtn:SetSize(14, 14)
                headerRow.addBtn:SetPoint("RIGHT", -38, 0)
                headerRow.addBtn.label = headerRow.addBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                headerRow.addBtn.label:SetPoint("CENTER")
                headerRow.addBtn.label:SetText("|cff44ff44+|r")
                headerRow.addBtn:SetScript("OnEnter", function(self) self.label:SetText("|cff88ff88+|r") end)
                headerRow.addBtn:SetScript("OnLeave", function(self) self.label:SetText("|cff44ff44+|r") end)
                headerRow.toggleBtn = CreateFrame("Button", nil, headerRow)
                headerRow.toggleBtn:SetSize(14, 14)
                headerRow.toggleBtn:SetPoint("RIGHT", -20, 0)
                headerRow.toggleBtn.label = headerRow.toggleBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                headerRow.toggleBtn.label:SetPoint("CENTER")
                headerRow.removeBtn = CreateFrame("Button", nil, headerRow)
                headerRow.removeBtn:SetSize(14, 14)
                headerRow.removeBtn:SetPoint("RIGHT", -2, 0)
                headerRow.removeBtn.label = headerRow.removeBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                headerRow.removeBtn.label:SetPoint("CENTER")
                headerRow.removeBtn.label:SetText("|cffff4444X|r")
                headerRow.removeBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffff0000X|r") end)
                headerRow.removeBtn:SetScript("OnLeave", function(self) self.label:SetText("|cffff4444X|r") end)
                condRows[rowIdx] = headerRow
            end
            -- Ensure header-specific buttons exist (row may have been recycled from a condition row)
            if not headerRow.collapseBtn then
                headerRow.collapseBtn = CreateFrame("Button", nil, headerRow)
                headerRow.collapseBtn:SetSize(14, 14)
                headerRow.collapseBtn:SetPoint("LEFT", 2, 0)
                headerRow.collapseBtn.label = headerRow.collapseBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                headerRow.collapseBtn.label:SetPoint("CENTER")
            end
            if not headerRow.toggleBtn then
                headerRow.toggleBtn = CreateFrame("Button", nil, headerRow)
                headerRow.toggleBtn:SetSize(14, 14)
                headerRow.toggleBtn:SetPoint("RIGHT", -20, 0)
                headerRow.toggleBtn.label = headerRow.toggleBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                headerRow.toggleBtn.label:SetPoint("CENTER")
            end
            if not headerRow.addBtn then
                headerRow.addBtn = CreateFrame("Button", nil, headerRow)
                headerRow.addBtn:SetSize(14, 14)
                headerRow.addBtn:SetPoint("RIGHT", -38, 0)
                headerRow.addBtn.label = headerRow.addBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                headerRow.addBtn.label:SetPoint("CENTER")
                headerRow.addBtn.label:SetText("|cff44ff44+|r")
                headerRow.addBtn:SetScript("OnEnter", function(self) self.label:SetText("|cff88ff88+|r") end)
                headerRow.addBtn:SetScript("OnLeave", function(self) self.label:SetText("|cff44ff44+|r") end)
            end
            headerRow.collapseBtn:Show()
            headerRow.toggleBtn:Show()
            headerRow.addBtn:Show()
            if headerRow.editBtn then headerRow.editBtn:Hide() end
            headerRow:SetPoint("TOPLEFT", condListFrame, "TOPLEFT", 0, -yOff)
            headerRow:SetPoint("RIGHT", condListFrame, "RIGHT", 0, 0)

            local collapsed = group.collapsed
            local collapseIcon = collapsed and "|cffaaaaaa+|r" or "|cffaaaaaa-|r"
            headerRow.collapseBtn.label:SetText(collapseIcon)
            local capturedGiCollapse = gi
            headerRow.collapseBtn:SetScript("OnClick", function()
                editorGroups[capturedGiCollapse].collapsed = not editorGroups[capturedGiCollapse].collapsed
                RefreshCondList()
            end)
            headerRow.collapseBtn:SetScript("OnEnter", function(self)
                local tip = editorGroups[capturedGiCollapse] and editorGroups[capturedGiCollapse].collapsed and "Expand" or "Collapse"
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(tip, 1, 1, 1)
                GameTooltip:Show()
            end)
            headerRow.collapseBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

            local isGold = group.kind == "gold"
            local isExclude = group.mode == "exclude"
            local modeColor = isExclude and "|cffff6666" or "|cff66ff66"
            local capturedGi = gi

            -- Lazily create per-group gold amount input
            if not headerRow.goldInput then
                headerRow.goldInput = CreateFrame("EditBox", nil, headerRow, "InputBoxTemplate")
                headerRow.goldInput:SetSize(80, 18)
                headerRow.goldInput:SetAutoFocus(false)
                headerRow.goldInput:SetNumeric(true)
                headerRow.goldInput:SetMaxLetters(9)
                headerRow.goldInput:SetFontObject("GameFontHighlightSmall")
                headerRow.goldSuffix = headerRow:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                headerRow.goldSuffix:SetPoint("LEFT", headerRow.goldInput, "RIGHT", 4, 0)
                headerRow.goldSuffix:SetText("|cffffd700gold|r")
            end

            -- Lazily create per-group item count input
            if not headerRow.countInput then
                headerRow.countLabel = headerRow:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                headerRow.countLabel:SetText("|cff888888keep:|r")
                headerRow.countInput = CreateFrame("EditBox", nil, headerRow, "InputBoxTemplate")
                headerRow.countInput:SetSize(50, 18)
                headerRow.countInput:SetAutoFocus(false)
                headerRow.countInput:SetNumeric(true)
                headerRow.countInput:SetMaxLetters(5)
                headerRow.countInput:SetFontObject("GameFontHighlightSmall")
            end

            if isGold then
                -- Gold group: show gold input, hide conditions/toggle/add
                headerRow.text:ClearAllPoints()
                headerRow.text:SetPoint("LEFT", 4, 0)
                headerRow.text:SetPoint("RIGHT", headerRow.goldInput, "LEFT", -6, 0)
                local kindLabel = "|cffffd700Gold|r"
                headerRow.text:SetText(modeColor .. "INCLUDE|r (" .. kindLabel .. ")")
                headerRow.goldInput:SetText(tostring(group.gold or 0))
                headerRow.goldInput:ClearAllPoints()
                headerRow.goldInput:SetPoint("RIGHT", headerRow.removeBtn, "LEFT", -30, 0)
                headerRow.goldSuffix:ClearAllPoints()
                headerRow.goldSuffix:SetPoint("LEFT", headerRow.goldInput, "RIGHT", 4, 0)
                headerRow.goldInput:SetScript("OnTextChanged", function(self)
                    if editorGroups[capturedGi] then
                        editorGroups[capturedGi].gold = tonumber(self:GetText()) or 0
                    end
                end)
                headerRow.goldInput:Show()
                headerRow.goldSuffix:Show()
                headerRow.collapseBtn:Hide()
                headerRow.toggleBtn:Hide()
                headerRow.addBtn:Hide()
                headerRow.countInput:Hide()
                headerRow.countLabel:Hide()
            else
                -- Item group (include or exclude): show conditions, toggle, add, count
                headerRow.text:ClearAllPoints()
                headerRow.text:SetPoint("LEFT", 18, 0)
                local condCount = group.conditions and #group.conditions or 0
                local condSummary = ""
                if condCount > 0 then
                    condSummary = " — " .. Wild.GetConditionsSummary(group.conditions)
                else
                    condSummary = " — |cff888888(empty)|r"
                end
                local modeLabel = isExclude and "EXCLUDE" or "INCLUDE"
                headerRow.text:SetText(modeColor .. modeLabel .. "|r" .. condSummary)

                headerRow.goldInput:Hide()
                headerRow.goldSuffix:Hide()
                headerRow.collapseBtn:Show()
                headerRow.addBtn:Show()

                if isExclude then
                    headerRow.text:SetPoint("RIGHT", headerRow, "RIGHT", -56, 0)
                    headerRow.toggleBtn:Show()
                    headerRow.countInput:Hide()
                    headerRow.countLabel:Hide()
                else
                    headerRow.text:SetPoint("RIGHT", headerRow.countLabel, "LEFT", -6, 0)
                    headerRow.toggleBtn:Hide()
                    headerRow.countLabel:ClearAllPoints()
                    headerRow.countLabel:SetPoint("RIGHT", headerRow.removeBtn, "LEFT", -58, 0)
                    headerRow.countInput:ClearAllPoints()
                    headerRow.countInput:SetPoint("LEFT", headerRow.countLabel, "RIGHT", 4, 0)
                    headerRow.countInput:SetText(tostring(group.count or 0))
                    headerRow.countInput:SetScript("OnTextChanged", function(self)
                        if editorGroups[capturedGi] then
                            editorGroups[capturedGi].count = tonumber(self:GetText()) or 0
                        end
                    end)
                    headerRow.countLabel:Show()
                    headerRow.countInput:Show()
                end
            end

            -- Toggle between include/exclude (only for item exclude groups switching back)
            local toggleLabel = isExclude and "|cff66ff66I|r" or "|cffff6666E|r"
            headerRow.toggleBtn.label:SetText(toggleLabel)
            headerRow.toggleBtn:SetScript("OnClick", function()
                editorGroups[capturedGi].mode = editorGroups[capturedGi].mode == "exclude" and "include" or "exclude"
                if editorGroups[capturedGi].mode == "include" then
                    editorGroups[capturedGi].kind = "items"
                    if not editorGroups[capturedGi].count then editorGroups[capturedGi].count = 0 end
                end
                HideCondEditor()
                RefreshCondList()
            end)
            headerRow.toggleBtn:SetScript("OnEnter", function(self)
                local tip = editorGroups[capturedGi] and editorGroups[capturedGi].mode == "exclude" and "Switch to Include" or "Switch to Exclude"
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(tip, 1, 1, 1)
                GameTooltip:Show()
            end)
            headerRow.toggleBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

            -- Add condition to this group
            headerRow.addBtn:SetScript("OnClick", function()
                ShowCondEditor(capturedGi, nil)
            end)
            headerRow.addBtn:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Add condition to this group", 1, 1, 1)
                GameTooltip:Show()
            end)
            headerRow.addBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

            -- Remove this group
            headerRow.removeBtn:SetScript("OnClick", function()
                table.remove(editorGroups, capturedGi)
                HideCondEditor()
                RefreshCondList()
            end)
            headerRow:Show()
            yOff = yOff + 22

            -- Condition rows within this group (skip for gold groups)
            if not isGold and group.conditions and not group.collapsed then
                for ci, cond in ipairs(group.conditions) do
                    rowIdx = rowIdx + 1
                    local row = condRows[rowIdx]
                    if not row then
                        row = CreateFrame("Frame", nil, condListFrame)
                        row:SetHeight(20)
                        row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                        row.text:SetPoint("LEFT", 32, 0)
                        row.text:SetPoint("RIGHT", row, "RIGHT", -44, 0)
                        row.text:SetJustifyH("LEFT")
                        row.editBtn = CreateFrame("Button", nil, row)
                        row.editBtn:SetSize(14, 14)
                        row.editBtn:SetPoint("RIGHT", -20, 0)
                        row.editBtn.label = row.editBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                        row.editBtn.label:SetPoint("CENTER")
                        row.editBtn.label:SetText("|cff88aaff...|r")
                        row.editBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffaaccff...|r") end)
                        row.editBtn:SetScript("OnLeave", function(self) self.label:SetText("|cff88aaff...|r") end)
                        row.removeBtn = CreateFrame("Button", nil, row)
                        row.removeBtn:SetSize(14, 14)
                        row.removeBtn:SetPoint("RIGHT", -2, 0)
                        row.removeBtn.label = row.removeBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                        row.removeBtn.label:SetPoint("CENTER")
                        row.removeBtn.label:SetText("|cffff4444X|r")
                        row.removeBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffff0000X|r") end)
                        row.removeBtn:SetScript("OnLeave", function(self) self.label:SetText("|cffff4444X|r") end)
                        condRows[rowIdx] = row
                    end
                    row:SetPoint("TOPLEFT", condListFrame, "TOPLEFT", 0, -yOff)
                    row:SetPoint("RIGHT", condListFrame, "RIGHT", 0, 0)
                    row.text:ClearAllPoints()
                    row.text:SetPoint("LEFT", 32, 0)
                    row.text:SetPoint("RIGHT", row, "RIGHT", -44, 0)
                    local attrDef = cond.attr and Wild.ATTR_BY_KEY[cond.attr]
                    local attrLbl = attrDef and attrDef.label or (cond.attr or "?")
                    local opLbl = cond.op or "?"
                    for _, op in ipairs(Wild.OPERATORS) do
                        if op.key == cond.op then opLbl = op.label; break end
                    end
                    local valStr = Wild.FormatConditionValue(cond, attrDef)
                    row.text:SetText("|cffcccccc" .. ci .. ".|r " .. attrLbl .. " |cff88aaff" .. opLbl .. "|r " .. (valStr or "?"))
                    -- Item tooltip on hover for item.id conditions
                    row.tooltipItemID = (attrDef and attrDef.valueType == "id") and tonumber(cond.value) or nil
                    row:EnableMouse(true)
                    row:SetScript("OnEnter", function(self)
                        if self.tooltipItemID then
                            GameTooltip:SetOwner(self, "ANCHOR_NONE")
                            local x, y = GetCursorPosition()
                            local scale = UIParent:GetEffectiveScale()
                            GameTooltip:ClearAllPoints()
                            GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 10, y / scale - 10)
                            GameTooltip:SetItemByID(self.tooltipItemID)
                            GameTooltip:Show()
                        end
                    end)
                    row:SetScript("OnLeave", function()
                        GameTooltip:Hide()
                    end)
                    local capturedGi2, capturedCi = gi, ci
                    if not row.editBtn then
                        row.editBtn = CreateFrame("Button", nil, row)
                        row.editBtn:SetSize(14, 14)
                        row.editBtn:SetPoint("RIGHT", -20, 0)
                        row.editBtn.label = row.editBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                        row.editBtn.label:SetPoint("CENTER")
                        row.editBtn.label:SetText("|cff88aaff...|r")
                        row.editBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffaaccff...|r") end)
                        row.editBtn:SetScript("OnLeave", function(self) self.label:SetText("|cff88aaff...|r") end)
                    end
                    row.editBtn:Show()
                    row.editBtn:SetScript("OnClick", function() ShowCondEditor(capturedGi2, capturedCi) end)
                    row.removeBtn:SetScript("OnClick", function()
                        table.remove(editorGroups[capturedGi2].conditions, capturedCi)
                        HideCondEditor()
                        RefreshCondList()
                    end)
                    -- Hide header-only buttons if they exist on recycled rows
                    if row.addBtn then row.addBtn:Hide() end
                    if row.toggleBtn then row.toggleBtn:Hide() end
                    if row.collapseBtn then row.collapseBtn:Hide() end
                    if row.goldInput then row.goldInput:Hide() end
                    if row.goldSuffix then row.goldSuffix:Hide() end
                    if row.countInput then row.countInput:Hide() end
                    if row.countLabel then row.countLabel:Hide() end
                    row:Show()
                    yOff = yOff + 20
                end
            end
        end
        condListFrame:SetHeight(math.max(24, yOff + 4))
        if UpdateSaveBtnAnchor then UpdateSaveBtnAnchor() end
    end

    -- Intent-level Save / Cancel
    local saveBtn = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    saveBtn:SetSize(80, 22)

    local cancelBtn = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    cancelBtn:SetSize(80, 22)
    cancelBtn:SetPoint("LEFT", saveBtn, "RIGHT", 8, 0)
    cancelBtn:SetText("Cancel")

    UpdateSaveBtnAnchor = function()
        saveBtn:ClearAllPoints()
        if condEditor:IsShown() then
            saveBtn:SetPoint("TOPLEFT", condEditor, "BOTTOMLEFT", 2, -8)
        elseif restockCountInput:IsShown() then
            saveBtn:SetPoint("TOPLEFT", restockCountLabel, "BOTTOMLEFT", 0, -16)
        elseif addHoldGoldBtn:IsShown() then
            saveBtn:SetPoint("TOPLEFT", addHoldGoldBtn, "BOTTOMLEFT", -2, -12)
        elseif addCondBtn:IsShown() then
            saveBtn:SetPoint("TOPLEFT", addCondBtn, "BOTTOMLEFT", -2, -12)
        else
            saveBtn:SetPoint("TOPLEFT", actionLabel, "BOTTOMLEFT", 0, -40)
        end
        -- Resize editor to fit content after layout settles
        C_Timer.After(0, function()
            local top = editor:GetTop()
            local bottom = saveBtn:GetBottom()
            if top and bottom then
                editor:SetHeight(top - bottom + 16)
            end
            UpdateIntentsScrollHeight()
        end)
    end

    -- Layout helper — positions rows in table layout based on action
    local function UpdateEditorLayout()
        local action = editorIntent.action or "deposit"
        local isHold = (action == "hold")
        local isMail = (action == "mail")
        local isRestock = (action == "restock")
        local isTransfer = (action == "transfer")
        local needsTarget = (action == "deposit" or action == "withdraw" or action == "hold" or action == "transfer")
        local needsCond = not isRestock

        sourceLabel:SetShown(needsTarget and not isTransfer)
        sourceDD:SetShown(needsTarget)
        transferSourceLabel:SetShown(isTransfer)
        transferSourceDD:SetShown(isTransfer)
        transferTargetLabel:SetShown(isTransfer)
        recipientLabel:SetShown(isMail)
        recipientInput:SetShown(isMail)
        restockItemLabel:SetShown(isRestock)
        restockItemInput:SetShown(isRestock)
        restockCountLabel:SetShown(isRestock)
        restockCountInput:SetShown(isRestock)
        restockInfo:SetShown(isRestock)
        if isRestock then HideCondEditor() end
        -- Root gold/keep fields are removed — now per-group
        goldLabel:SetShown(false)
        goldInput:SetShown(false)
        goldSuffix:SetShown(false)
        goldHint:SetShown(false)
        qtyLabel:SetShown(false)
        qtyAllCB:SetShown(false)
        qtyInput:SetShown(false)
        qtyHint:SetShown(false)
        destroyUnsellableCB:SetShown(action == "sell")
        -- Hold uses simplified table; others use condition groups
        condLabel:SetShown(needsCond and not isHold)
        condListFrame:SetShown(needsCond and not isHold)
        addCondBtn:SetShown(needsCond and not isHold)
        addGoldGroupBtn:SetShown(false) -- replaced by hold table
        addExclGroupBtn:SetShown(needsCond and not isHold)
        holdLabel:SetShown(isHold)
        holdListFrame:SetShown(isHold)
        addHoldGoldBtn:SetShown(isHold)
        addHoldItemBtn:SetShown(isHold)

        -- For transfer, ensure source != target
        if isTransfer then
            if not editorIntent.source then editorIntent.source = "character" end
            if not editorIntent.target then editorIntent.target = "warband" end
            if editorIntent.source == editorIntent.target then
                editorIntent.target = editorIntent.source == "warband" and "character" or "warband"
            end
            local targetText = "Warband Bank"
            for _, opt in ipairs(TARGET_OPTIONS) do
                if opt.value == editorIntent.target then targetText = opt.text; break end
            end
            sourceDD:OverrideText(targetText)
        end

        local lastRowAnchor = actionDD
        if isTransfer then
            PositionEditorRow(transferSourceLabel, transferSourceDD, actionDD, 0)
            PositionEditorRow(transferTargetLabel, sourceDD, transferSourceDD, 0)
            lastRowAnchor = sourceDD
        elseif needsTarget then
            PositionEditorRow(sourceLabel, sourceDD, actionDD, 0)
            lastRowAnchor = sourceDD
        elseif isMail then
            PositionEditorRow(recipientLabel, recipientInput, actionDD, 0)
            lastRowAnchor = recipientInput
        end

        if action == "sell" then
            destroyUnsellableCB:ClearAllPoints()
            destroyUnsellableCB:SetPoint("TOPLEFT", lastRowAnchor, "BOTTOMLEFT", 0, ROW_SPACING - 2)
            lastRowAnchor = destroyUnsellableCB
        end

        if needsCond then
            if isHold then
                holdLabel:ClearAllPoints()
                holdLabel:SetPoint("TOPLEFT", lastRowAnchor, "BOTTOMLEFT", -INPUT_OFFSET, -12)
            else
                condLabel:ClearAllPoints()
                condLabel:SetPoint("TOPLEFT", lastRowAnchor, "BOTTOMLEFT", -INPUT_OFFSET, -12)
            end
        end

        UpdateSaveBtnAnchor()
    end

    actionDD:SetupMenu(function(_, rootDescription)
        for _, opt in ipairs(ACTION_OPTIONS) do
            rootDescription:CreateRadio(opt.text, function(value)
                return editorIntent.action == value
            end, function(value)
                editorIntent.action = value
                actionDD:OverrideText(opt.text)
                UpdateEditorLayout()
            end, opt.value)
        end
    end)

    sourceDD:SetupMenu(function(_, rootDescription)
        local action = editorIntent.action or "deposit"
        local opts
        if action == "transfer" then
            -- For transfer, filter out the source value
            opts = {}
            for _, o in ipairs(TARGET_OPTIONS) do
                if o.value ~= editorIntent.source then
                    opts[#opts + 1] = o
                end
            end
        else
            opts = TARGET_OPTIONS
        end
        for _, opt in ipairs(opts) do
            rootDescription:CreateRadio(opt.text, function(value)
                return editorIntent.target == value
            end, function(value)
                editorIntent.target = value
                sourceDD:OverrideText(opt.text)
                UpdateEditorLayout()
            end, opt.value)
        end
    end)

    transferSourceDD:SetupMenu(function(_, rootDescription)
        -- Filter out the current target value
        local opts = {}
        for _, o in ipairs(TRANSFER_SOURCE_OPTIONS) do
            if o.value ~= editorIntent.target then
                opts[#opts + 1] = o
            end
        end
        for _, opt in ipairs(opts) do
            rootDescription:CreateRadio(opt.text, function(value)
                return editorIntent.source == value
            end, function(value)
                editorIntent.source = value
                transferSourceDD:OverrideText(opt.text)
                UpdateEditorLayout()
            end, opt.value)
        end
    end)

    local function ShowEditor(intentIndex)
        editingIndex = intentIndex
        editingIntent = nil
        HideCondEditor()
        local intents = Wild.db and Wild.db.intents
        if intentIndex and intents and intents[intentIndex] then
            editorTitle:SetText("Edit Intent")
            saveBtn:SetText("Save")
            local intent = intents[intentIndex]
            editingIntent = intent
            editorIntent = {
                action = intent.action or "deposit",
                target = intent.target,
                source = intent.source,
                recipient = intent.recipient,
                destroyUnsellable = intent.destroyUnsellable or false,
            }
            editorActors = {}
            for _, a in ipairs(intent.actors or {}) do
                table.insert(editorActors, { value = a.value, exclude = a.exclude })
            end
            editorGroups = {}
            for _, g in ipairs(intent.groups or {}) do
                local groupCopy = { mode = g.mode or "include", kind = g.kind or "items", conditions = {} }
                if g.kind == "gold" then
                    groupCopy.gold = g.gold or 0
                elseif g.kind == "item" then
                    groupCopy.itemID = g.itemID
                    groupCopy.count = g.count or 0
                else
                    groupCopy.count = g.count or 0
                end
                for _, c in ipairs(g.conditions or {}) do
                    local copy = {}; for k, v in pairs(c) do copy[k] = v end
                    table.insert(groupCopy.conditions, copy)
                end
                table.insert(editorGroups, groupCopy)
            end
        else
            editingIndex = nil
            editingIntent = nil
            editorTitle:SetText("New Intent")
            saveBtn:SetText("Add")
            editorIntent = { action = "deposit", target = "warband" }
            editorActors = {}
            editorGroups = {}
        end

        -- Populate dropdowns
        local actionText = "Deposit"
        for _, opt in ipairs(ACTION_OPTIONS) do
            if opt.value == editorIntent.action then actionText = opt.text; break end
        end
        actionDD:OverrideText(actionText)

        RefreshActorList()

        local targetText = "Warband Bank"
        for _, opt in ipairs(TARGET_OPTIONS) do
            if opt.value == editorIntent.target then targetText = opt.text; break end
        end
        sourceDD:OverrideText(targetText)

        -- Populate transfer source dropdown
        local sourceText = "Personal Bank"
        for _, opt in ipairs(TRANSFER_SOURCE_OPTIONS) do
            if opt.value == editorIntent.source then sourceText = opt.text; break end
        end
        transferSourceDD:OverrideText(sourceText)

        recipientInput:SetText(editorIntent.recipient or "")
        restockItemInput:SetText(editingIntent and tostring(editingIntent.itemID or "") or "")
        restockCountInput:SetText(editingIntent and tostring(editingIntent.count or "") or "")

        -- Destroy unsellable
        destroyUnsellableCB:SetChecked(editorIntent.destroyUnsellable or false)

        RefreshCondList()
        RefreshHoldList()
        UpdateEditorLayout()
        editor:Show()
    end

    local function HideEditor()
        editor:Hide()
        HideCondEditor()
        editingIndex = nil
        editingIntent = nil
        UpdateIntentsScrollHeight()
    end

    saveBtn:SetScript("OnClick", function()
        if editingIndex then
            local currentIndex
            for index, intent in ipairs(Wild.db.intents or {}) do
                if intent == editingIntent then currentIndex = index; break end
            end
            if not currentIndex then
                Wild.Print("|cffff6600Wild:|r This intent changed in another settings window. Reopen it before saving.")
                return
            end
            editingIndex = currentIndex
        end
        local action = editorIntent.action or "deposit"
        local restockItemID, restockCount

        if action == "restock" then
            restockItemID, restockCount = tonumber(restockItemInput:GetText()), tonumber(restockCountInput:GetText())
            local valid, reason = Wild.ValidateIntent({ action = action, itemID = restockItemID, count = restockCount })
            if not valid then Wild.Warn("Vendor", reason); return end
        elseif action == "hold" then
            local hasGold = false
            local hasItems = false
            for _, g in ipairs(editorGroups) do
                if g.kind == "gold" and (g.gold or 0) > 0 then
                    hasGold = true
                elseif g.kind == "item" and g.itemID and (g.count or 0) > 0 then
                    hasItems = true
                end
            end
            if not hasGold and not hasItems then
                print("|cffff6600Wild:|r Hold needs a gold entry with amount or item entries with ID and count (or both).")
                return
            end
            -- Remove incomplete item entries
            for i = #editorGroups, 1, -1 do
                local g = editorGroups[i]
                if g.kind == "item" and (not g.itemID or (g.count or 0) <= 0) then
                    table.remove(editorGroups, i)
                end
            end
        else
            -- Validate: need at least one item include group with conditions
            local hasInclude = false
            for _, g in ipairs(editorGroups) do
                if g.mode ~= "exclude" and g.kind ~= "gold" and g.conditions and #g.conditions > 0 then
                    hasInclude = true
                    break
                end
            end
            if not hasInclude then
                print("|cffff6600Wild:|r Add at least one item group with conditions.")
                return
            end
            -- Remove empty groups
            for i = #editorGroups, 1, -1 do
                local g = editorGroups[i]
                if g.kind ~= "gold" and (not g.conditions or #g.conditions == 0) then
                    table.remove(editorGroups, i)
                end
            end
        end

        if action == "mail" and (not editorIntent.recipient or editorIntent.recipient == "") then
            editorIntent.recipient = recipientInput:GetText()
            if not editorIntent.recipient or editorIntent.recipient == "" then
                print("|cffff6600Wild:|r Enter a recipient name.")
                return
            end
        end

        if not Wild.db.intents then Wild.db.intents = {} end

        local savedIntent = {
            enabled = true,
            action = action,
            actors = {},
            groups = {},
        }

        -- Copy actor filter entries
        for _, a in ipairs(editorActors) do
            table.insert(savedIntent.actors, { value = a.value, exclude = a.exclude or nil })
        end

        -- Preserve enabled state when editing
        if editingIndex and Wild.db.intents[editingIndex] then
            savedIntent.enabled = Wild.db.intents[editingIndex].enabled ~= false
        end

        if action == "deposit" or action == "withdraw" then
            savedIntent.target = editorIntent.target or "warband"
        elseif action == "transfer" then
            savedIntent.source = editorIntent.source or "character"
            savedIntent.target = editorIntent.target or "warband"
        elseif action == "hold" then
            savedIntent.target = editorIntent.target or "warband"
        elseif action == "mail" then
            savedIntent.recipient = recipientInput:GetText() or ""
        elseif action == "restock" then
            savedIntent.itemID, savedIntent.count = restockItemID, restockCount
        end

        if action == "sell" and destroyUnsellableCB:GetChecked() then
            savedIntent.destroyUnsellable = true
        end

        for _, g in ipairs(action ~= "restock" and editorGroups or {}) do
            local savedGroup = { mode = g.mode or "include", kind = g.kind or "items" }
            if g.kind == "gold" then
                savedGroup.gold = g.gold or 0
            elseif g.kind == "item" then
                savedGroup.itemID = g.itemID
                savedGroup.count = g.count or 0
            else
                savedGroup.count = g.count or 0
                savedGroup.conditions = {}
                for _, c in ipairs(g.conditions or {}) do
                    local copy = {}; for k, v in pairs(c) do copy[k] = v end
                    table.insert(savedGroup.conditions, copy)
                end
            end
            table.insert(savedIntent.groups, savedGroup)
        end

        if editingIndex then
            Wild.db.intents[editingIndex] = savedIntent
        else
            table.insert(Wild.db.intents, savedIntent)
        end

        HideEditor()
        RefreshIntentList()
        Wild.NotifySettingsChanged("intents", source)
    end)

    cancelBtn:SetScript("OnClick", HideEditor)
    addBtn:SetScript("OnClick", function() ShowEditor(nil) end)

    RefreshIntentList = function()
        for _, row in ipairs(intentRows) do row:Hide() end
        local intents = Wild.db and Wild.db.intents or {}
        emptyText:SetShown(#intents == 0)

        for i, intent in ipairs(intents) do
            local row = intentRows[i]
            if not row then
                row = CreateFrame("Frame", nil, intentScrollChild)
                row.enableBtn = CreateFrame("CheckButton", nil, row, "InterfaceOptionsCheckButtonTemplate")
                row.enableBtn:SetPoint("LEFT", 2, 0)
                row.enableBtn:SetScale(0.75)
                row.enableBtn.Text:SetText("")
                row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", SUMMARY_LEFT, 0)
                row.text:SetJustifyH("LEFT")
                row.text:SetNonSpaceWrap(true)
                row.upBtn = CreateFrame("Button", nil, row)
                row.upBtn:SetSize(16, 16)
                row.upBtn:SetPoint("RIGHT", -62, 0)
                row.upBtn.label = row.upBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                row.upBtn.label:SetPoint("CENTER")
                row.upBtn.label:SetText("|cff88aaff^|r")
                row.upBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffaaccff^|r") end)
                row.upBtn:SetScript("OnLeave", function(self) self.label:SetText("|cff88aaff^|r") end)
                row.downBtn = CreateFrame("Button", nil, row)
                row.downBtn:SetSize(16, 16)
                row.downBtn:SetPoint("RIGHT", -46, 0)
                row.downBtn.label = row.downBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                row.downBtn.label:SetPoint("CENTER")
                row.downBtn.label:SetText("|cff88aaffv|r")
                row.downBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffaaccffv|r") end)
                row.downBtn:SetScript("OnLeave", function(self) self.label:SetText("|cff88aaffv|r") end)
                row.editBtn = CreateFrame("Button", nil, row)
                row.editBtn:SetSize(16, 16)
                row.editBtn:SetPoint("RIGHT", -22, 0)
                row.editBtn.label = row.editBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                row.editBtn.label:SetPoint("CENTER")
                row.editBtn.label:SetText("|cff88aaff...|r")
                row.editBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffaaccff...|r") end)
                row.editBtn:SetScript("OnLeave", function(self) self.label:SetText("|cff88aaff...|r") end)
                row.removeBtn = CreateFrame("Button", nil, row)
                row.removeBtn:SetSize(16, 16)
                row.removeBtn:SetPoint("RIGHT", -2, 0)
                row.removeBtn.label = row.removeBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                row.removeBtn.label:SetPoint("CENTER")
                row.removeBtn.label:SetText("|cffff4444X|r")
                row.removeBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffff0000X|r") end)
                row.removeBtn:SetScript("OnLeave", function(self) self.label:SetText("|cffff4444X|r") end)
                intentRows[i] = row
            end

            row.text:SetText(Wild.GetIntentSummary(intent))
            row.enableBtn:SetChecked(intent.enabled ~= false)

            local idx = i
            local numIntents = #intents
            row.upBtn:SetShown(idx > 1)
            row.downBtn:SetShown(idx < numIntents)
            row.upBtn:SetScript("OnClick", function()
                if idx > 1 then
                    intents[idx], intents[idx - 1] = intents[idx - 1], intents[idx]
                    HideEditor()
                    RefreshIntentList()
                    Wild.NotifySettingsChanged("intents", source)
                end
            end)
            row.downBtn:SetScript("OnClick", function()
                if idx < numIntents then
                    intents[idx], intents[idx + 1] = intents[idx + 1], intents[idx]
                    HideEditor()
                    RefreshIntentList()
                    Wild.NotifySettingsChanged("intents", source)
                end
            end)
            row.enableBtn:SetScript("OnClick", function(self)
                intents[idx].enabled = self:GetChecked()
                Wild.NotifySettingsChanged("intents", source)
            end)
            row.editBtn:SetScript("OnClick", function() ShowEditor(idx) end)
            row.removeBtn:SetScript("OnClick", function()
                table.remove(Wild.db.intents, idx)
                HideEditor()
                RefreshIntentList()
                Wild.NotifySettingsChanged("intents", source)
            end)

            row:Show()
        end

        local width = intentScroll:GetWidth()
        LayoutIntentRows(width > 0 and width or intentScrollChild:GetWidth())
    end

    panel:SetScript("OnShow", function()
        RefreshIntentList()
    end)

    return panel
end

-- ============================================================
-- Tab: Actors (Character data & labels)
-- ============================================================

local function CreateActorsTab(namespace)
    local panel = CreateFrame("Frame")
    local source = "settings"

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(400)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local function UpdateActorsScrollHeight()
        C_Timer.After(0, function()
            local scTop = sc:GetTop()
            if not scTop then return end
            local lowest
            local children = { sc:GetChildren() }
            for _, child in ipairs(children) do
                if child:IsShown() then
                    local bottom = child:GetBottom()
                    if bottom and (not lowest or bottom < lowest) then
                        lowest = bottom
                    end
                end
            end
            if lowest then
                sc:SetHeight(math.max(400, scTop - lowest + 20))
            end
        end)
    end

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Actors")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Characters are automatically discovered when they log in. You can assign custom labels to group characters together.|r")

    -- =========================================
    -- Section: Custom Labels
    -- =========================================
    local labelSectionTitle = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    labelSectionTitle:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -20)
    labelSectionTitle:SetText("Custom Labels")

    local labelListFrame = CreateFrame("Frame", nil, sc, "BackdropTemplate")
    labelListFrame:SetPoint("TOPLEFT", labelSectionTitle, "BOTTOMLEFT", -4, -8)
    labelListFrame:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    labelListFrame:SetHeight(80)
    labelListFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    labelListFrame:SetBackdropColor(0, 0, 0, 0.2)
    labelListFrame:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.6)

    local labelRows = {}
    local labelEmptyText = labelListFrame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    labelEmptyText:SetPoint("TOPLEFT", 6, -6)
    labelEmptyText:SetText("|cff666666No custom labels. Add one below.|r")

    local RefreshLabelList
    local RefreshCharList

    local addLabelInput = CreateFrame("EditBox", nil, sc, "InputBoxTemplate")
    addLabelInput:SetSize(180, 22)
    addLabelInput:SetPoint("TOPLEFT", labelListFrame, "BOTTOMLEFT", 6, -8)
    addLabelInput:SetAutoFocus(false)
    addLabelInput:SetMaxLetters(30)
    addLabelInput:SetFontObject("GameFontHighlight")

    local addLabelBtn = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    addLabelBtn:SetSize(90, 22)
    addLabelBtn:SetPoint("LEFT", addLabelInput, "RIGHT", 8, 0)
    addLabelBtn:SetText("Add Label")
    addLabelBtn:SetScript("OnClick", function()
        local text = addLabelInput:GetText()
        if not text or text:match("^%s*$") then return end
        text = text:match("^%s*(.-)%s*$") -- trim

        if not Wild.db.actors then Wild.db.actors = { characters = {}, labels = {} } end
        if not Wild.db.actors.labels then Wild.db.actors.labels = {} end

        -- Prevent duplicates
        for _, lbl in ipairs(Wild.db.actors.labels) do
            if lbl.name == text then
                print("|cffff6600Wild:|r Label '" .. text .. "' already exists.")
                return
            end
        end

        table.insert(Wild.db.actors.labels, { name = text })
        addLabelInput:SetText("")
        RefreshLabelList()
        Wild.NotifySettingsChanged("actors", source)
    end)

    addLabelInput:SetScript("OnEnterPressed", function()
        addLabelBtn:Click()
    end)

    RefreshLabelList = function()
        for _, row in ipairs(labelRows) do row:Hide() end
        local labels = Wild.db and Wild.db.actors and Wild.db.actors.labels or {}
        labelEmptyText:SetShown(#labels == 0)

        local yOffset = 0
        for i, lbl in ipairs(labels) do
            local row = labelRows[i]
            if not row then
                row = CreateFrame("Frame", nil, labelListFrame)
                row:SetHeight(22)
                row.enableCB = CreateFrame("CheckButton", nil, row, "InterfaceOptionsCheckButtonTemplate")
                row.enableCB:SetPoint("LEFT", 2, 0)
                row.enableCB:SetScale(0.75)
                row.enableCB.Text:SetText("")
                row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", row.enableCB, "RIGHT", 4, 0)
                row.text:SetPoint("RIGHT", row, "RIGHT", -24, 0)
                row.text:SetJustifyH("LEFT")
                row.removeBtn = CreateFrame("Button", nil, row)
                row.removeBtn:SetSize(16, 16)
                row.removeBtn:SetPoint("RIGHT", -2, 0)
                row.removeBtn.label = row.removeBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                row.removeBtn.label:SetPoint("CENTER")
                row.removeBtn.label:SetText("|cffff4444X|r")
                row.removeBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffff0000X|r") end)
                row.removeBtn:SetScript("OnLeave", function(self) self.label:SetText("|cffff4444X|r") end)
                labelRows[i] = row
            end

            row:SetPoint("TOPLEFT", labelListFrame, "TOPLEFT", 0, -yOffset)
            row:SetPoint("RIGHT", labelListFrame, "RIGHT", 0, 0)
            row.text:SetText(lbl.name)
            row.enableCB:SetChecked(lbl.enabled ~= false)

            if lbl.enabled == false then
                row.text:SetText("|cff666666" .. lbl.name .. "|r")
            else
                row.text:SetText(lbl.name)
            end

            local idx = i
            row.enableCB:SetScript("OnClick", function(self)
                labels[idx].enabled = self:GetChecked()
                RefreshLabelList()
                Wild.NotifySettingsChanged("actors", source)
            end)
            row.removeBtn:SetScript("OnClick", function()
                -- Remove label from all characters
                local chars = Wild.db.actors.characters or {}
                for _, char in pairs(chars) do
                    if char.labels then
                        for j = #char.labels, 1, -1 do
                            if char.labels[j] == lbl.name then
                                table.remove(char.labels, j)
                            end
                        end
                    end
                end
                table.remove(Wild.db.actors.labels, idx)
                RefreshLabelList()
                RefreshCharList()
                Wild.NotifySettingsChanged("actors", source)
            end)

            row:Show()
            yOffset = yOffset + 22
        end

        labelListFrame:SetHeight(math.max(28, yOffset + 4))
        UpdateActorsScrollHeight()
    end

    -- =========================================
    -- Section: Characters
    -- =========================================
    local charSep = sc:CreateTexture(nil, "ARTWORK")
    charSep:SetHeight(1)
    charSep:SetPoint("TOPLEFT", addLabelInput, "BOTTOMLEFT", -6, -20)
    charSep:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    charSep:SetColorTexture(0.3, 0.3, 0.35, 0.6)

    local charSectionTitle = sc:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    charSectionTitle:SetPoint("TOPLEFT", charSep, "BOTTOMLEFT", 0, -12)
    charSectionTitle:SetText("Characters")

    local charListFrame = CreateFrame("Frame", nil, sc)
    charListFrame:SetPoint("TOPLEFT", charSectionTitle, "BOTTOMLEFT", 0, -8)
    charListFrame:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    charListFrame:SetHeight(1)

    local charWidgets = {}
    local charEmptyText = charListFrame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    charEmptyText:SetPoint("TOPLEFT", 0, 0)
    charEmptyText:SetText("|cff666666No characters discovered yet. Log in on your alts.|r")

    local function FormatAutoLabels(char)
        local parts = {}
        -- Class
        local classLabel = Wild.CLASS_LABELS and Wild.CLASS_LABELS[char.class] or char.class
        if classLabel then parts[#parts + 1] = classLabel end
        -- Race
        if char.race then parts[#parts + 1] = char.race end
        -- Faction
        if char.faction then parts[#parts + 1] = char.faction end
        -- Professions
        if char.professions then
            for skillLine, profName in pairs(char.professions) do
                if type(profName) == "string" then
                    parts[#parts + 1] = profName
                elseif Wild.PROFESSION_SKILL_LINES and Wild.PROFESSION_SKILL_LINES[skillLine] then
                    parts[#parts + 1] = Wild.PROFESSION_SKILL_LINES[skillLine]
                end
            end
        end
        return table.concat(parts, ", ")
    end

    local function FormatCustomLabels(char)
        if not char.labels or #char.labels == 0 then return "" end
        return table.concat(char.labels, ", ")
    end

    local function GetSortedCharKeys()
        local keys = {}
        local chars = Wild.db and Wild.db.actors and Wild.db.actors.characters or {}
        for k in pairs(chars) do
            keys[#keys + 1] = k
        end
        -- Sort: current character first, then by name
        local currentFullName = Wild.GetCharKey()
        table.sort(keys, function(a, b)
            if a == currentFullName then return true end
            if b == currentFullName then return false end
            return a < b
        end)
        return keys
    end

    RefreshCharList = function()
        for _, w in ipairs(charWidgets) do w:Hide() end
        local chars = Wild.db and Wild.db.actors and Wild.db.actors.characters or {}
        local keys = GetSortedCharKeys()
        charEmptyText:SetShown(#keys == 0)

        local currentFullName = Wild.GetCharKey()
        local yOffset = 0

        for i, charKey in ipairs(keys) do
            local char = chars[charKey]
            local w = charWidgets[i]
            if not w then
                w = CreateFrame("Frame", nil, charListFrame, "BackdropTemplate")
                w:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                })
                w:SetBackdropColor(0.08, 0.08, 0.12, 0.6)
                w:SetBackdropBorderColor(0.25, 0.25, 0.3, 0.5)

                w.nameText = w:CreateFontString(nil, "ARTWORK", "GameFontNormal")
                w.nameText:SetPoint("TOPLEFT", 8, -6)

                w.infoText = w:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                w.infoText:SetPoint("TOPLEFT", w.nameText, "BOTTOMLEFT", 0, -2)
                w.infoText:SetPoint("RIGHT", w, "RIGHT", -8, 0)
                w.infoText:SetJustifyH("LEFT")

                w.autoLabelsTitle = w:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                w.autoLabelsTitle:SetPoint("TOPLEFT", w.infoText, "BOTTOMLEFT", 0, -4)
                w.autoLabelsTitle:SetText("|cff888888Auto:|r")

                w.autoLabels = w:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                w.autoLabels:SetPoint("LEFT", w.autoLabelsTitle, "RIGHT", 4, 0)
                w.autoLabels:SetPoint("RIGHT", w, "RIGHT", -8, 0)
                w.autoLabels:SetJustifyH("LEFT")

                w.customLabelsTitle = w:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                w.customLabelsTitle:SetPoint("TOPLEFT", w.autoLabelsTitle, "BOTTOMLEFT", 0, -2)
                w.customLabelsTitle:SetText("|cff888888Labels:|r")

                w.customLabels = w:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                w.customLabels:SetPoint("LEFT", w.customLabelsTitle, "RIGHT", 4, 0)
                w.customLabels:SetPoint("RIGHT", w, "RIGHT", -40, 0)
                w.customLabels:SetJustifyH("LEFT")

                w.editBtn = CreateFrame("Button", nil, w)
                w.editBtn:SetSize(16, 16)
                w.editBtn:SetPoint("RIGHT", -6, 0)
                w.editBtn.label = w.editBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                w.editBtn.label:SetPoint("CENTER")
                w.editBtn.label:SetText("|cff88aaff...|r")
                w.editBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffaaccff...|r") end)
                w.editBtn:SetScript("OnLeave", function(self) self.label:SetText("|cff88aaff...|r") end)

                w.removeBtn = CreateFrame("Button", nil, w)
                w.removeBtn:SetSize(16, 16)
                w.removeBtn:SetPoint("TOPRIGHT", -6, -6)
                w.removeBtn.label = w.removeBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                w.removeBtn.label:SetPoint("CENTER")
                w.removeBtn.label:SetText("|cffff4444X|r")
                w.removeBtn:SetScript("OnEnter", function(self) self.label:SetText("|cffff0000X|r") end)
                w.removeBtn:SetScript("OnLeave", function(self) self.label:SetText("|cffff4444X|r") end)

                charWidgets[i] = w
            end

            w:ClearAllPoints()
            w:SetPoint("TOPLEFT", charListFrame, "TOPLEFT", 0, -yOffset)
            w:SetPoint("RIGHT", charListFrame, "RIGHT", 0, 0)

            -- Name with class color
            local classColor = RAID_CLASS_COLORS and RAID_CLASS_COLORS[char.class]
            local nameStr = char.name or charKey
            if classColor then
                nameStr = string.format("|cff%02x%02x%02x%s|r", classColor.r * 255, classColor.g * 255, classColor.b * 255, nameStr)
            end
            if charKey == currentFullName then
                nameStr = nameStr .. "  |cff00ff00(current)|r"
            end
            w.nameText:SetText(nameStr)

            -- Info line: Level, iLvl, Realm
            local infoParts = {}
            if char.level then infoParts[#infoParts + 1] = "Level " .. char.level end
            if char.ilvl and char.ilvl > 0 then infoParts[#infoParts + 1] = "iLvl " .. char.ilvl end
            if char.realm then infoParts[#infoParts + 1] = char.realm end
            w.infoText:SetText("|cffaaaaaa" .. table.concat(infoParts, "  ·  ") .. "|r")

            w.autoLabels:SetText(FormatAutoLabels(char))

            local customStr = FormatCustomLabels(char)
            w.customLabels:SetText(customStr ~= "" and customStr or "|cff666666none|r")

            -- Edit button: toggle label menu
            local thisCharKey = charKey
            w.editBtn:SetScript("OnClick", function(self)
                local labels = Wild.db.actors.labels or {}
                if #labels == 0 then
                    print("|cffff6600Wild:|r Create custom labels first.")
                    return
                end

                MenuUtil.CreateContextMenu(self, function(_, rootDescription)
                    rootDescription:SetScrollMode(MENU_MAX_HEIGHT)
                    local charData = Wild.db.actors.characters[thisCharKey]
                    if not charData then return end

                    for _, lbl in ipairs(labels) do
                        rootDescription:CreateCheckbox(lbl.name, function()
                            local current = Wild.db.actors.characters[thisCharKey]
                            for _, label in ipairs(current and current.labels or {}) do
                                if label == lbl.name then return true end
                            end
                            return false
                        end, function()
                            local current = Wild.db.actors.characters[thisCharKey]
                            local labelExists = false
                            for _, label in ipairs(Wild.db.actors.labels or {}) do
                                if label == lbl then labelExists = true; break end
                            end
                            if not current or not labelExists then
                                Wild.Print("|cffff6600Wild:|r Character labels changed in another settings window. Reopen the label menu.")
                                return MenuResponse.CloseAll
                            end
                            if not current.labels then current.labels = {} end
                            local assigned = false
                            for _, label in ipairs(current.labels) do
                                if label == lbl.name then assigned = true; break end
                            end
                            if assigned then
                                for j = #current.labels, 1, -1 do
                                    if current.labels[j] == lbl.name then
                                        table.remove(current.labels, j)
                                    end
                                end
                            else
                                table.insert(current.labels, lbl.name)
                            end
                            -- Hiding the owner during a list rebuild would close the checkbox menu.
                            local text = FormatCustomLabels(current)
                            w.customLabels:SetText(text ~= "" and text or "|cff666666none|r")
                            Wild.NotifySettingsChanged("actors", source)
                        end)
                    end
                end)
            end)

            -- Remove button: remove character (don't allow removing current)
            w.removeBtn:SetShown(charKey ~= currentFullName)
            w.removeBtn:SetScript("OnClick", function()
                Wild.db.actors.characters[thisCharKey] = nil
                RefreshCharList()
                Wild.NotifySettingsChanged("actors", source)
            end)

            w:SetHeight(76)
            w:Show()
            yOffset = yOffset + 80
        end

        charListFrame:SetHeight(math.max(1, yOffset))
        UpdateActorsScrollHeight()
    end

    panel:SetScript("OnShow", function()
        RefreshLabelList()
        RefreshCharList()
    end)

    return panel
end

-- ============================================================
-- Volume Control tab
-- ============================================================
local function CreateVolumeTab()
    local panel = CreateFrame("Frame")

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Volume Control")

    local desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Show a small draggable Wild icon with quick volume sliders.|r")

    local enableCB = CreateFrame("CheckButton", nil, panel, "InterfaceOptionsCheckButtonTemplate")
    enableCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enableCB.Text:SetText("Enable Volume Button")
    enableCB.tooltipText = "Show a small Wild icon on screen. Left-click for volume controls; right-click for Wild settings. Drag to move."

    enableCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("volumeControl.enabled", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local timeoutLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    timeoutLabel:SetPoint("TOPLEFT", enableCB, "BOTTOMLEFT", 22, -20)
    timeoutLabel:SetText("Auto-hide timeout (seconds)")

    local timeout = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    timeout:SetSize(80, 20)
    timeout:SetPoint("LEFT", timeoutLabel, "RIGHT", 16, 0)
    timeout:SetAutoFocus(false)
    timeout:SetNumeric(false)
    timeout:SetMaxLetters(12)
    timeout:SetScript("OnEnterPressed", function(self)
        if Wild.SetSetting("volumeControl.autoHideDelay", tonumber(self:GetText()), "settings") then
            self:ClearFocus()
        end
    end)
    local function RestoreTimeout(self)
        self:SetText(tostring(Wild.GetSetting("volumeControl.autoHideDelay")))
    end
    timeout:SetScript("OnEditFocusLost", RestoreTimeout)
    timeout:SetScript("OnEscapePressed", function(self)
        RestoreTimeout(self)
        self:ClearFocus()
    end)

    local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", timeoutLabel, "BOTTOMLEFT", 0, -12)
    hint:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("|cff888888The timer starts when the volume panel opens. Each click or adjustment restarts it. " ..
        "It waits while you hold a control. Set 0 to keep the panel open. Press Enter to save.|r")

    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.volumeControl then
            enableCB:SetChecked(Wild.db.volumeControl.enabled)
            RestoreTimeout(timeout)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Durability
-- ============================================================
local function CreateDurabilityTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(800)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Durability")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Show item durability as a rounded percentage on equipment and bag items.|r")

    -- Checkbox: show on equipped items
    local equippedCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    equippedCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    equippedCB.Text:SetText("Show on equipped items")
    equippedCB.tooltipText = "Display durability percentage on each equipment slot in the character panel."

    equippedCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("durability.showEquipped", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        Wild.UpdateDurabilityOverlays()
    end)

    local equippedHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    equippedHint:SetPoint("TOPLEFT", equippedCB, "BOTTOMLEFT", 22, -4)
    equippedHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    equippedHint:SetJustifyH("LEFT")
    equippedHint:SetText("|cff888888Shows a percentage at the bottom of each equipment slot on the character panel. Color changes from green to red as durability decreases.|r")

    -- Checkbox: show total overlay
    local totalCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    totalCB:SetPoint("TOPLEFT", equippedHint, "BOTTOMLEFT", -22, -16)
    totalCB.Text:SetText("Show total durability overlay")
    totalCB.tooltipText = "Display a draggable overlay showing total equipped durability percentage."

    totalCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("durability.showEquippedTotal", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        Wild.UpdateDurabilityOverlays()
    end)

    local totalHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    totalHint:SetPoint("TOPLEFT", totalCB, "BOTTOMLEFT", 22, -4)
    totalHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    totalHint:SetJustifyH("LEFT")
    totalHint:SetText("|cff888888Shows an anvil icon and your total equipment durability in a compact frame that fits its content. Drag it to reposition — the position is saved across sessions.|r")

    -- Checkbox: show on bag items
    local bagsCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    bagsCB:SetPoint("TOPLEFT", totalHint, "BOTTOMLEFT", -22, -16)
    bagsCB.Text:SetText("Show on bag items")
    bagsCB.tooltipText = "Display durability percentage on items in your bags that have durability."

    bagsCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        SetSetting("durability.showBags", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        Wild.UpdateDurabilityOverlays()
    end)

    local bagsHint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    bagsHint:SetPoint("TOPLEFT", bagsCB, "BOTTOMLEFT", 22, -4)
    bagsHint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    bagsHint:SetJustifyH("LEFT")
    bagsHint:SetText("|cff888888Shows a percentage at the bottom of bag item slots that have durability. Useful for tracking the condition of gear in your inventory.|r")

    panel:SetScript("OnShow", function()
        if Wild.db and Wild.db.durability then
            equippedCB:SetChecked(Wild.db.durability.showEquipped)
            totalCB:SetChecked(Wild.db.durability.showEquippedTotal)
            bagsCB:SetChecked(Wild.db.durability.showBags)
        end
    end)

    return panel
end

-- ============================================================
-- Tab: Speed
-- ============================================================
local function CreateSpeedTab()
    local panel = CreateFrame("Frame")

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(300)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Speed")

    local desc = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText("|cff888888Show current movement speed as a rounded percentage. Normal running is 100%; standing still is 0%. Includes swimming, flying, and Skyriding.|r")

    local enabledCB = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
    enabledCB:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -2, -16)
    enabledCB.Text:SetText("Show speed indicator")
    enabledCB.tooltipText = "Display a draggable overlay showing current movement speed."
    enabledCB:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        Wild.SetFeatureEnabled("speed", checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)

    local hint = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", enabledCB, "BOTTOMLEFT", 22, -4)
    hint:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("|cff888888Shows a yellow double-chevron speed icon and percentage in a fixed-width frame sized for four digits plus %. Drag it to reposition it. The position is saved across sessions. Shows -- when the game restricts speed data.|r")

    panel:SetScript("OnShow", function()
        enabledCB:SetChecked(Wild.IsFeatureEnabled("speed"))
    end)

    return panel
end

local function CreateContainerListTab()
    local panel = CreateFrame("Frame")
    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT")
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)
    local sc = CreateFrame("Frame")
    sc:SetWidth(520)
    sc:SetHeight(300)
    scrollFrame:SetScrollChild(sc)
    HookScrollChildWidth(scrollFrame, sc)

    local title = sc:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Container List")
    local description = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    description:SetPoint("RIGHT", sc, "RIGHT", -16, 0)
    description:SetJustifyH("LEFT")
    description:SetText("Checked containers open automatically when safe. Unchecked containers are kept. " ..
        "Choices are saved by item ID and do not change when the discovery default changes.")
    local add = CreateFrame("Button", nil, sc, "UIPanelButtonTemplate")
    add:SetSize(150, 24)
    add:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -12)
    add:SetText("Add by Item ID")
    add:SetScript("OnClick", function() Wild.PromptForContainerID() end)
    local empty = sc:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    empty:SetPoint("TOPLEFT", add, "BOTTOMLEFT", 0, -16)
    empty:SetText("No containers saved. Found containers are added automatically, even when auto-open is off.")
    local rows = {}
    panel:SetScript("OnShow", function()
        for _, row in pairs(rows) do row:Hide() end
        local items = Wild.GetContainers()
        empty:SetShown(#items == 0)
        for index, item in ipairs(items) do
            local row = rows[item.itemID]
            if not row then
                row = CreateFrame("CheckButton", nil, sc, "InterfaceOptionsCheckButtonTemplate")
                row.itemID = item.itemID
                row.tooltipText = "Auto-open this container when safe. Uncheck to keep it unopened."
                row:SetScript("OnClick", function(self)
                    local enabled = self:GetChecked() == true
                    Wild.SetContainerAutoOpen(self.itemID, enabled)
                    PlaySound(enabled and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
                end)
                rows[item.itemID] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", add, "BOTTOMLEFT", -2, -12 - (index - 1) * 30)
            row.Text:SetText(item.name .. " (ID " .. item.itemID .. ")")
            row:SetChecked(item.autoOpen)
            row:Show()
        end
        sc:SetHeight(math.max(300, 180 + #items * 30))
    end)
    return panel
end

local function CreateErrorTextTab()
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Error Text")

    local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    hint:SetPoint("RIGHT", panel, "RIGHT", -28, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("Checked messages are hidden. Quest progress and completion start visible. " ..
        "Other built-in messages start hidden. New unrecognized messages appear below and in the list. Sounds are unchanged.")

    local add = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    add:SetSize(150, 24)
    add:SetPoint("TOPRIGHT", hint, "BOTTOMRIGHT", 0, -10)
    add:SetText("Add Custom Text")
    local input = CreateFrame("EditBox", nil, panel, "InputBoxInstructionsTemplate")
    input:SetAutoFocus(false)
    input:SetHeight(24)
    input:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -10)
    input:SetPoint("RIGHT", add, "LEFT", -8, 0)
    if input.Instructions then input.Instructions:SetText("Exact message text to hide") end
    local function AddCustom()
        if Wild.AddCustomErrorText(input:GetText()) then
            input:SetText("")
            input:ClearFocus()
        end
    end
    add:SetScript("OnClick", AddCustom)
    input:SetScript("OnEnterPressed", AddCustom)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local historyLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    historyLabel:SetPoint("BOTTOMLEFT", 16, 104)
    historyLabel:SetText("Recent Unrecognized Messages (Copy Text and IDs)")
    local history = CreateFrame("ScrollFrame", nil, panel, "InputScrollFrameTemplate")
    history:SetPoint("TOPLEFT", historyLabel, "BOTTOMLEFT", 4, -8)
    history:SetPoint("BOTTOMRIGHT", -38, 12)
    history.CharCount:Hide()
    local log = history.EditBox
    log.Instructions:SetText("No unrecognized messages recorded.")
    history:HookScript("OnSizeChanged", function(_, width) log:SetWidth(math.max(1, width - 18)) end)

    local search = CreateFrame("EditBox", nil, panel, "SearchBoxTemplate")
    search:SetAutoFocus(false)
    search:SetHeight(24)
    search:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 4, -10)
    search:SetPoint("RIGHT", panel, "RIGHT", -28, 0)
    if search.Instructions then search.Instructions:SetText("Search by text, key, or ID") end

    local list = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
    list:SetPoint("TOPLEFT", search, "BOTTOMLEFT", -4, -8)
    list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -36, 128)
    local bar = CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 4, 0)
    local empty = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    empty:SetPoint("TOPLEFT", list)
    empty:SetText("No matching messages.")

    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(42)
    view:SetElementInitializer("Frame", function(row, entry)
        if not row.checkbox then
            local checkbox = CreateFrame("CheckButton", nil, row, "InterfaceOptionsCheckButtonTemplate")
            checkbox:SetPoint("LEFT")
            checkbox.Text:Hide()
            checkbox:SetScript("OnClick", function(self)
                local item = row.entry
                local hidden = self:GetChecked() == true
                if Wild.SetErrorMessageHidden(item.key or item.text, hidden, item.custom) then
                    PlaySound(hidden and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
                end
            end)
            row.checkbox = checkbox

            local remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            remove:SetSize(70, 22)
            remove:SetPoint("RIGHT", -4, 0)
            remove:SetText(REMOVE or "Remove")
            remove:SetScript("OnClick", function() Wild.RemoveCustomErrorText(row.entry.text) end)
            row.remove = remove

            local text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            text:SetPoint("TOPLEFT", checkbox, "RIGHT", 4, 9)
            text:SetJustifyH("LEFT")
            text:SetWordWrap(false)
            row.text = text
            local id = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            id:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -3)
            id:SetJustifyH("LEFT")
            row.id = id
        end
        row.entry = entry
        row.checkbox:SetChecked(entry.hidden)
        row.remove:SetShown(entry.custom == true)
        row.text:SetPoint("TOPRIGHT", row, "RIGHT", entry.custom and -78 or -4, 9)
        row.text:SetText((entry.text:gsub("|", "||"):gsub("[\r\n]+", " ")))
        row.checkbox.tooltipText = row.text:GetText()
        local source = entry.key or (entry.discovered and "Discovered" or "Custom")
        row.id:SetText(source .. (entry.id and "  (ID " .. entry.id .. ")" or "  (no ID)"))
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(list, bar, view)

    local logText = ""
    local function RefreshHistory()
        if log:HasFocus() then return end
        local lines = {}
        for i, entry in ipairs(Wild.GetRecentErrorMessages()) do
            lines[i] = entry.text:gsub("[\r\n]+", "\\n") .. "  (" .. (entry.id and "ID " .. entry.id or "no ID") .. ")"
        end
        local text = table.concat(lines, "\n")
        if logText ~= text then
            logText = text
            log:SetText(logText)
        end
    end
    log:HookScript("OnTextChanged", function(self, userInput)
        if userInput then self:SetText(logText) end
    end)
    log:HookScript("OnEditFocusLost", RefreshHistory)

    local function Refresh(retainPosition)
        local rows = Wild.GetErrorMessages(strtrim(search:GetText()))
        empty:SetShown(#rows == 0)
        list:SetDataProvider(CreateDataProvider(rows), retainPosition)
        RefreshHistory()
    end
    search:HookScript("OnTextChanged", function() if panel:IsVisible() then Refresh(false) end end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    panel.OnRefresh = function() Refresh(true) end
    panel:SetScript("OnShow", panel.OnRefresh)
    return panel
end

local PAGE_FACTORIES = {
    ["LFG"] = CreateLFGTab,
    ["Center Circle"] = CreateCircleTab,
    ["Speed"] = CreateSpeedTab,
    ["Cast History"] = CreateCastHistoryTab,
    ["Intent Rules"] = CreateIntentRulesTab,
    ["Actors"] = CreateActorsTab,
    ["Advanced"] = CreateIntentsTab,
    ["Error Text"] = CreateErrorTextTab,
    ["Character"] = CreateCharacterTab,
    ["Auction House"] = CreateAuctionHouseTab,
    ["Crafting Orders"] = CreateCraftingOrdersTab,
    ["Mail"] = CreateMailTab,
    ["Loot"] = CreateLootTab,
    ["Container List"] = CreateContainerListTab,
    ["Quests"] = CreateQuestsTab,
    ["Dialog Key"] = CreateDialogKeyTab,
    ["Gossip"] = CreateGossipTab,
    ["Darkmoon Faire"] = CreateDarkmoonFaireTab,
    ["Tooltips"] = CreateTooltipTab,
    ["Dungeon Bar"] = CreateDungeonBarTab,
    ["Auto-Reply"] = CreateAutoReplyTab,
    ["Delve"] = CreateDelveTab,
    ["Volume"] = CreateVolumeTab,
    ["Durability"] = CreateDurabilityTab,
}

function Wild.CreateSettingsCanvas(name, namespace)
    local factory = PAGE_FACTORIES[name]
    if not factory then error("Unknown Wild settings page: " .. tostring(name)) end
    local panel = factory(namespace)
    PrepareSettingsPanel(panel)
    panel:Hide()
    return panel
end
