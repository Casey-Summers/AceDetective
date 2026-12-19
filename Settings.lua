local AceDetective = _G.AceDetective

local PANEL_WIDTH = 560
local PANEL_HEIGHT = 640
local CONTENT_LEFT = 18
local CONTENT_TOP = -18
local CONTENT_WIDTH = 340

local TABS = {
    { key = "general", label = "General" },
    { key = "frame", label = "Frame" },
    { key = "events", label = "Events" },
}

local controlIndex = 0

local function NextControlName(kind)
    controlIndex = controlIndex + 1
    return "AceDetectiveSettings" .. kind .. controlIndex
end

local function Clamp(value, minimum, maximum)
    if value < minimum then
        return minimum
    end

    if value > maximum then
        return maximum
    end

    return value
end

local function RoundToStep(value, step)
    return math.floor((value / step) + 0.5) * step
end

local function SetBackdrop(frame, r, g, b, a)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    frame:SetBackdropColor(r, g, b, a)
    frame:SetBackdropBorderColor(0.24, 0.26, 0.30, 1)
end

local function NewCursor(parent)
    return {
        parent = parent,
        x = CONTENT_LEFT,
        y = CONTENT_TOP,
        width = CONTENT_WIDTH,
    }
end

local function StepCursor(cursor, amount)
    cursor.y = cursor.y - amount
end

local function CreateText(cursor, text, fontObject)
    local line = cursor.parent:CreateFontString(nil, "OVERLAY", fontObject or "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", cursor.parent, "TOPLEFT", cursor.x, cursor.y)
    line:SetWidth(cursor.width)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    StepCursor(cursor, 22)
    return line
end

local function CreateCheckButton(cursor, label, checked, onClick)
    local button = CreateFrame("CheckButton", NextControlName("CheckButton"), cursor.parent, "UICheckButtonTemplate")
    local text = button.Text or _G[button:GetName() .. "Text"]
    button:SetPoint("TOPLEFT", cursor.parent, "TOPLEFT", cursor.x - 4, cursor.y)
    button:SetChecked(checked)
    text:SetText(label)
    text:SetTextColor(0.86, 0.88, 0.92)
    button:SetScript("OnClick", function(checkButton)
        onClick(checkButton:GetChecked())
    end)
    StepCursor(cursor, 30)
    return button
end

local function CreateButton(cursor, label, onClick)
    local button = CreateFrame("Button", NextControlName("Button"), cursor.parent, "UIPanelButtonTemplate")
    button:SetSize(120, 24)
    button:SetPoint("TOPLEFT", cursor.parent, "TOPLEFT", cursor.x, cursor.y)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    StepCursor(cursor, 36)
    return button
end

local function CreateColorSwatch(cursor, label, color, onColorChanged)
    local row = CreateFrame("Frame", nil, cursor.parent)
    row:SetPoint("TOPLEFT", cursor.parent, "TOPLEFT", cursor.x, cursor.y)
    row:SetSize(cursor.width, 28)

    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", row, "LEFT", 0, 0)
    text:SetText(label)

    local swatch = CreateFrame("Button", NextControlName("ColorSwatch"), row, "BackdropTemplate")
    swatch:SetSize(30, 20)
    swatch:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    SetBackdrop(swatch, color[1], color[2], color[3], 1)

    local function SetColor(red, green, blue)
        color[1] = Clamp(red, 0, 1)
        color[2] = Clamp(green, 0, 1)
        color[3] = Clamp(blue, 0, 1)
        swatch:SetBackdropColor(color[1], color[2], color[3], 1)
        onColorChanged(color[1], color[2], color[3])
    end

    swatch:SetScript("OnClick", function()
        if not ColorPickerFrame then
            return
        end

        local previous = { r = color[1], g = color[2], b = color[3] }
        local function ApplyPickerColor()
            local red, green, blue = ColorPickerFrame:GetColorRGB()
            SetColor(red, green, blue)
        end

        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({
                r = color[1],
                g = color[2],
                b = color[3],
                hasOpacity = false,
                swatchFunc = ApplyPickerColor,
                cancelFunc = function(previousValues)
                    local cancelled = previousValues or previous
                    SetColor(cancelled.r, cancelled.g, cancelled.b)
                end,
            })
        else
            ColorPickerFrame.func = ApplyPickerColor
            ColorPickerFrame.cancelFunc = function()
                SetColor(previous.r, previous.g, previous.b)
            end
            ColorPickerFrame.hasOpacity = false
            ColorPickerFrame.previousValues = previous
            ColorPickerFrame:SetColorRGB(color[1], color[2], color[3])
            ColorPickerFrame:Show()
        end
    end)

    StepCursor(cursor, 34)
    return swatch
end

local function CreateSlider(cursor, label, value, minimum, maximum, step, onValueChanged, valueFormat)
    valueFormat = valueFormat or "%.2f"
    local name = NextControlName("Slider")
    local slider = CreateFrame("Slider", name, cursor.parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", cursor.parent, "TOPLEFT", cursor.x + 4, cursor.y - 18)
    slider:SetSize(230, 16)
    slider:SetMinMaxValues(minimum, maximum)
    slider:SetValueStep(step)

    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end

    _G[name .. "Text"]:SetText(label)
    _G[name .. "Low"]:SetText(tostring(minimum))
    _G[name .. "High"]:SetText(tostring(maximum))

    local editBox = CreateFrame("EditBox", NextControlName("EditBox"), cursor.parent, "InputBoxTemplate")
    editBox:SetSize(46, 20)
    editBox:SetPoint("LEFT", slider, "RIGHT", 18, 0)
    editBox:SetAutoFocus(false)
    editBox:SetText((valueFormat):format(value))
    editBox:SetCursorPosition(0)

    local function ApplyValue(rawValue, source)
        local numericValue = tonumber(rawValue)
        if not numericValue then
            editBox:SetText((valueFormat):format(slider:GetValue()))
            editBox:ClearFocus()
            return
        end

        local steppedValue = Clamp(RoundToStep(numericValue, step), minimum, maximum)
        if source ~= "slider" then
            if slider:GetValue() ~= steppedValue then
                slider:SetValue(steppedValue)
                return
            end
        end
        editBox:SetText((valueFormat):format(steppedValue))
        editBox:SetCursorPosition(0)
        onValueChanged(steppedValue)
    end

    slider:SetScript("OnValueChanged", function(_, rawValue)
        ApplyValue(rawValue, "slider")
    end)

    editBox:SetScript("OnEnterPressed", function(box)
        ApplyValue(box:GetText(), "editbox")
        box:ClearFocus()
    end)
    editBox:SetScript("OnEscapePressed", function(box)
        box:SetText((valueFormat):format(slider:GetValue()))
        box:ClearFocus()
    end)
    editBox:SetScript("OnEditFocusLost", function(box)
        ApplyValue(box:GetText(), "editbox")
    end)

    slider:SetValue(value)
    StepCursor(cursor, 56)
    return slider
end

local function CreateCollapsibleSection(cursor, title, collapsedKey)
    local addon = AceDetective
    local collapsed = addon.db.collapsedSections and addon.db.collapsedSections[collapsedKey]
    local section = CreateFrame("Frame", nil, cursor.parent, "BackdropTemplate")
    section:SetPoint("TOPLEFT", cursor.parent, "TOPLEFT", cursor.x, cursor.y)
    section:SetSize(cursor.width, 30)
    SetBackdrop(section, 0.08, 0.09, 0.11, 0.94)

    local button = CreateFrame("Button", nil, section)
    button:SetPoint("TOPLEFT", section, "TOPLEFT", 8, -4)
    button:SetPoint("RIGHT", section, "RIGHT", -8, 0)
    button:SetHeight(22)
    button:SetNormalFontObject("GameFontNormalSmall")
    button:SetHighlightFontObject("GameFontHighlightSmall")
    button:SetText((collapsed and "+ " or "- ") .. title)

    local body = CreateFrame("Frame", nil, cursor.parent)
    body:SetPoint("TOPLEFT", section, "BOTTOMLEFT", 0, -10)
    body:SetSize(cursor.width, 1)
    body:SetShown(not collapsed)

    button:SetScript("OnClick", function()
        addon.db.collapsedSections[collapsedKey] = not addon.db.collapsedSections[collapsedKey]
        addon:RefreshSettingsTab()
    end)

    StepCursor(cursor, collapsed and 40 or 48)
    return body, not collapsed
end

local function ResetFrameSettings(addon)
    addon:ResetFrameSettings()
    addon:RefreshSettingsTab()
end

function AceDetective:RegisterSettingsPanel()
    if self.settingsRegistered then
        return
    end

    self:CreateSettingsFrame()

    if Settings and Settings.RegisterCanvasLayoutCategory then
        local anchor = CreateFrame("Frame", nil, UIParent)
        anchor:Hide()
        anchor:SetScript("OnShow", function()
            self.settingsFrame:SetParent(anchor)
            self.settingsFrame:ClearAllPoints()
            self.settingsFrame:SetAllPoints(anchor)
            self.settingsFrame:Show()
        end)
        anchor:SetScript("OnHide", function()
            self.settingsFrame:Hide()
        end)

        self.settingsAnchor = anchor

        local category = Settings.RegisterCanvasLayoutCategory(anchor, "AceDetective")
        Settings.RegisterAddOnCategory(category)
        self.settingsCategoryID = category:GetID()
    end

    self.settingsRegistered = true
end

function AceDetective:OpenSettingsPanel()
    self:CreateSettingsFrame()

    if Settings and self.settingsCategoryID then
        Settings.OpenToCategory(self.settingsCategoryID)
    elseif self.settingsFrame then
        self.settingsFrame:SetShown(not self.settingsFrame:IsShown())
    end
end

function AceDetective:CreateSettingsFrame()
    if self.settingsFrame then
        return
    end

    local frame = CreateFrame("Frame", "AceDetectiveSettingsFrame", UIParent, "BackdropTemplate")
    frame:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    frame:SetPoint("CENTER")
    frame:Hide()
    SetBackdrop(frame, 0.04, 0.045, 0.055, 0.96)

    local sidebar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    sidebar:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -12)
    sidebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 12)
    sidebar:SetWidth(130)
    SetBackdrop(sidebar, 0.07, 0.075, 0.09, 0.94)
    frame.sidebar = sidebar

    local content = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    content:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 10, 0)
    content:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)
    SetBackdrop(content, 0.065, 0.07, 0.085, 0.94)
    frame.content = content

    frame.tabs = {}
    frame.tabButtons = {}

    for index, tabInfo in ipairs(TABS) do
        local button = CreateFrame("Button", nil, sidebar, "BackdropTemplate")
        button:SetHeight(28)
        button:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, -8 - ((index - 1) * 34))
        button:SetPoint("RIGHT", sidebar, "RIGHT", -8, 0)
        button:SetNormalFontObject("GameFontNormalSmall")
        button:SetHighlightFontObject("GameFontHighlightSmall")
        button:SetText(tabInfo.label)
        button.tabIndex = index
        SetBackdrop(button, 0.10, 0.11, 0.13, 1)
        button:SetScript("OnClick", function(tabButton)
            self:SelectSettingsTab(tabButton.tabIndex)
        end)
        frame.tabButtons[index] = button

        local tab = CreateFrame("Frame", nil, content)
        tab:SetAllPoints(content)
        tab:Hide()
        tab.key = tabInfo.key
        frame.tabs[index] = tab
    end

    self.settingsFrame = frame
    self:SelectSettingsTab(1)
end

function AceDetective:ClearSettingsTab(tab)
    for _, region in ipairs({ tab:GetRegions() }) do
        region:Hide()
        region:SetParent(nil)
    end

    for _, child in ipairs({ tab:GetChildren() }) do
        child:Hide()
        child:SetParent(nil)
    end
end

function AceDetective:PopulateSettingsTab(tab, key)
    self:ClearSettingsTab(tab)

    local cursor = NewCursor(tab)
    local title = CreateText(cursor, key:sub(1, 1):upper() .. key:sub(2), "GameFontNormal")
    StepCursor(cursor, 4)

    if key == "general" then
        CreateText(cursor, "Core controls for the compact status frame.")
        CreateCheckButton(cursor, "Show status frame", self.db.visible, function(checked)
            self.db.visible = checked
            self:UpdateFrameVisibility()
        end)
        CreateCheckButton(cursor, "Debug logging", self.db.debug, function(checked)
            self.db.debug = checked
        end)
    elseif key == "frame" then
        CreateText(cursor, "Drag while unlocked. Resize from the bottom-right handle.")
        CreateCheckButton(cursor, "Lock frame position and size", self.db.locked, function(checked)
            self.db.locked = checked
            self:UpdateFrameLock()
        end)
        CreateCheckButton(cursor, "Show title bar", self.db.frame.showHeader ~= false, function(checked)
            self.db.frame.showHeader = checked
            self:LayoutStatusFrame()
        end)
        CreateSlider(cursor, "Frame scale", self.db.frame.scale or 1, 0.5, 2, 0.05, function(value)
            self.db.frame.scale = value
            self:RestoreFrameScale()
        end)
        CreateButton(cursor, "Reset Frame", function()
            ResetFrameSettings(self)
        end)

        local body, expanded = CreateCollapsibleSection(cursor, "Status Entries", "frame_inventory")
        if expanded then
            local bodyCursor = NewCursor(body)
            bodyCursor.x = 12
            bodyCursor.y = -2
            bodyCursor.width = 300

            local parts = self.db.frame.parts
            CreateSlider(bodyCursor, "Colour box size", self:GetBoxSize(), 6, 32, 1, function(value)
                self.db.frame.boxSize = value
                self:LayoutStatusFrame()
            end, "%d")
            CreateSlider(bodyCursor, "Highlight box height", parts.highlightBox, 0.75, 1.75, 0.05, function(value)
                parts.highlightBox = value
                self:ApplyFramePartScales()
            end)
            CreateSlider(bodyCursor, "Event name text size", parts.eventName, 0.75, 1.75, 0.05, function(value)
                parts.eventName = value
                self:ApplyFramePartScales()
            end)
            CreateSlider(bodyCursor, "Event stats text size", parts.eventStats, 0.75, 1.75, 0.05, function(value)
                parts.eventStats = value
                self:ApplyFramePartScales()
            end)
            CreateSlider(bodyCursor, "Event category text size", parts.eventCategory, 0.75, 1.75, 0.05, function(value)
                parts.eventCategory = value
                self:ApplyFramePartScales()
            end)
        end
    elseif key == "events" then
        CreateText(cursor, "Event-specific behavior settings.")

        local body, expanded = CreateCollapsibleSection(cursor, "Status Tracking", "events_inventory")
        if expanded then
            local bodyCursor = NewCursor(body)
            bodyCursor.x = 12
            bodyCursor.y = -2
            bodyCursor.width = 300

            CreateText(bodyCursor, "Mailbox status follows mailbox, mail-taking, bag and inventory-full events. Profession bags are not counted as free space. Auction House open/close comes from game events; TSM state and scan progress are checked every 0.2 seconds.")
            StepCursor(bodyCursor, 44)
            CreateCheckButton(bodyCursor, "Use mailbox error fallback", self.db.mailboxErrorFallback, function(checked)
                self.db.mailboxErrorFallback = checked
            end)

            CreateText(bodyCursor, "Status colours")

            local colors = self.db.statusColors
            local colorOptions = {
                { status = "ready", label = "Space available" },
                { status = "mailbox_open", label = "Mailbox open" },
                { status = "collecting", label = "Collecting mail" },
                { status = "full", label = "Inventory full" },
            }

            for _, option in ipairs(colorOptions) do
                CreateColorSwatch(bodyCursor, option.label, colors[option.status], function()
                    self:ApplyStatus()
                end)
            end

            CreateText(bodyCursor, "TSM activity colours")

            local tsmColors = self.db.tsmColors
            local tsmColorOptions = {
                { status = "scan_active", label = "TSM scan active" },
                { status = "auction_house_open", label = "Auction House open" },
                { status = "posting_auctions", label = "Posting auctions" },
                { status = "inactive", label = "TSM inactive" },
                { status = "post_ready", label = "Ready to post" },
                { status = "post_not_ready", label = "Not ready to post" },
                { status = "scan_partial", label = "Partial scan (items skipped)" },
            }

            for _, option in ipairs(tsmColorOptions) do
                CreateColorSwatch(bodyCursor, option.label, tsmColors[option.status], function()
                    self:ApplyTSMStatus()
                end)
            end

            CreateButton(bodyCursor, "Reset Colours", function()
                self:ResetStatusColors()
                self:RefreshSettingsTab()
            end)
        end
    end

    title:SetTextColor(1, 0.82, 0.10)
end

function AceDetective:RefreshSettingsTab()
    if not self.settingsFrame or not self.selectedSettingsTab then
        return
    end

    local tab = self.settingsFrame.tabs[self.selectedSettingsTab]
    if tab then
        self:PopulateSettingsTab(tab, tab.key)
    end
end

function AceDetective:SelectSettingsTab(index)
    if not self.settingsFrame then
        return
    end

    self.selectedSettingsTab = index

    for tabIndex, tab in ipairs(self.settingsFrame.tabs) do
        local selected = tabIndex == index
        local button = self.settingsFrame.tabButtons[tabIndex]

        tab:SetShown(selected)
        button:SetBackdropColor(selected and 0.16 or 0.10, selected and 0.17 or 0.11, selected and 0.20 or 0.13, 1)
        button:SetBackdropBorderColor(selected and 0.42 or 0.24, selected and 0.48 or 0.26, selected and 0.58 or 0.30, 1)

        if selected then
            self:PopulateSettingsTab(tab, tab.key)
        end
    end
end
