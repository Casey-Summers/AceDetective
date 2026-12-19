local AceDetective = _G.AceDetective

local PANEL_WIDTH = 560
local PANEL_HEIGHT = 640
local CONTENT_LEFT = 18
local CONTENT_TOP = -18
local CONTENT_WIDTH = 360

local TABS = {
    { key = "general", label = "General" },
    { key = "frame", label = "Frame" },
    { key = "colors", label = "Colours" },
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

local function OpenColorPicker(color, setColor)
    if not ColorPickerFrame then
        return
    end

    local previous = { r = color[1], g = color[2], b = color[3] }
    local function ApplyPickerColor()
        local red, green, blue = ColorPickerFrame:GetColorRGB()
        setColor(red, green, blue)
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
                setColor(cancelled.r, cancelled.g, cancelled.b)
            end,
        })
    else
        ColorPickerFrame.func = ApplyPickerColor
        ColorPickerFrame.cancelFunc = function()
            setColor(previous.r, previous.g, previous.b)
        end
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = previous
        ColorPickerFrame:SetColorRGB(color[1], color[2], color[3])
        ColorPickerFrame:Show()
    end
end

-- One compact "[swatch] label" cell. Clicking it opens the colour picker.
local function CreateColorCell(parent, x, y, width, label, color, onColorChanged)
    local cell = CreateFrame("Button", NextControlName("ColorCell"), parent)
    cell:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    cell:SetSize(width, 22)

    local swatch = CreateFrame("Frame", nil, cell, "BackdropTemplate")
    swatch:SetSize(26, 16)
    swatch:SetPoint("LEFT", cell, "LEFT", 0, 0)
    SetBackdrop(swatch, color[1], color[2], color[3], 1)

    local text = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", swatch, "RIGHT", 8, 0)
    text:SetPoint("RIGHT", cell, "RIGHT", 0, 0)
    text:SetJustifyH("LEFT")
    text:SetText(label)

    local highlight = cell:CreateTexture(nil, "BACKGROUND")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.06)
    highlight:Hide()
    cell:SetScript("OnEnter", function() highlight:Show() end)
    cell:SetScript("OnLeave", function() highlight:Hide() end)

    local function SetColor(red, green, blue)
        color[1] = Clamp(red, 0, 1)
        color[2] = Clamp(green, 0, 1)
        color[3] = Clamp(blue, 0, 1)
        swatch:SetBackdropColor(color[1], color[2], color[3], 1)
        onColorChanged(color[1], color[2], color[3])
    end

    cell:SetScript("OnClick", function()
        OpenColorPicker(color, SetColor)
    end)

    return cell
end

local COLOR_COLUMNS = 2
local COLOR_ROW_HEIGHT = 26
local COLOR_CARD_HEADER = 26

-- A titled card holding colour cells laid out in two columns.
local function CreateColorGroup(cursor, title, options, colors, onColorChanged)
    local rows = math.ceil(#options / COLOR_COLUMNS)
    local height = COLOR_CARD_HEADER + rows * COLOR_ROW_HEIGHT + 6

    local card = CreateFrame("Frame", nil, cursor.parent, "BackdropTemplate")
    card:SetPoint("TOPLEFT", cursor.parent, "TOPLEFT", cursor.x, cursor.y)
    card:SetSize(cursor.width, height)
    SetBackdrop(card, 0.08, 0.09, 0.11, 0.94)

    local heading = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    heading:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -8)
    heading:SetText(title)
    heading:SetTextColor(1, 0.82, 0.10)

    local line = card:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.24, 0.26, 0.30, 1)
    line:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -(COLOR_CARD_HEADER - 4))
    line:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -(COLOR_CARD_HEADER - 4))
    line:SetHeight(1)

    local cellWidth = math.floor((cursor.width - 20 - 12) / COLOR_COLUMNS)
    for index, option in ipairs(options) do
        local column = (index - 1) % COLOR_COLUMNS
        local row = math.floor((index - 1) / COLOR_COLUMNS)
        CreateColorCell(
            card,
            10 + column * (cellWidth + 12),
            -(COLOR_CARD_HEADER + row * COLOR_ROW_HEIGHT),
            cellWidth,
            option.label,
            colors[option.status],
            onColorChanged
        )
    end

    StepCursor(cursor, height + 8)
    return card
end

-- A button pinned to the top-right corner of a tab, so it never falls off the bottom.
local function CreateCornerButton(tab, label, onClick)
    local button = CreateFrame("Button", NextControlName("Button"), tab, "UIPanelButtonTemplate")
    button:SetSize(110, 22)
    button:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -14, -14)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    return button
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

    local label = key
    for _, info in ipairs(TABS) do
        if info.key == key then
            label = info.label
        end
    end

    local cursor = NewCursor(tab)
    local title = CreateText(cursor, label, "GameFontNormal")
    title:SetTextColor(1, 0.82, 0.10)
    StepCursor(cursor, 6)

    if key == "general" then
        CreateCheckButton(cursor, "Show status frame", self.db.visible, function(checked)
            self.db.visible = checked
            self:UpdateFrameVisibility()
        end)
        CreateCheckButton(cursor, "Treat \"inventory full\" errors as Full while mailing", self.db.mailboxErrorFallback, function(checked)
            self.db.mailboxErrorFallback = checked
        end)
        CreateCheckButton(cursor, "Debug logging", self.db.debug, function(checked)
            self.db.debug = checked
        end)
    elseif key == "frame" then
        CreateCornerButton(tab, "Reset Frame", function()
            ResetFrameSettings(self)
        end)
        CreateCheckButton(cursor, "Lock position and size", self.db.locked, function(checked)
            self.db.locked = checked
            self:UpdateFrameLock()
        end)
        CreateCheckButton(cursor, "Show title bar", self.db.frame.showHeader ~= false, function(checked)
            self.db.frame.showHeader = checked
            self:LayoutStatusFrame()
        end)

        local parts = self.db.frame.parts
        CreateSlider(cursor, "Frame scale", self.db.frame.scale or 1, 0.5, 2, 0.05, function(value)
            self.db.frame.scale = value
            self:RestoreFrameScale()
        end)
        CreateSlider(cursor, "Colour box size", self:GetBoxSize(), 6, 32, 1, function(value)
            self.db.frame.boxSize = value
            self:LayoutStatusFrame()
        end, "%d")
        CreateSlider(cursor, "Row height", parts.highlightBox, 0.75, 1.75, 0.05, function(value)
            parts.highlightBox = value
            self:ApplyFramePartScales()
        end)
        CreateSlider(cursor, "Name text size", parts.eventName, 0.75, 1.75, 0.05, function(value)
            parts.eventName = value
            self:ApplyFramePartScales()
        end)
        CreateSlider(cursor, "Status text size", parts.eventStats, 0.75, 1.75, 0.05, function(value)
            parts.eventStats = value
            self:ApplyFramePartScales()
        end)
        CreateSlider(cursor, "Category text size", parts.eventCategory, 0.75, 1.75, 0.05, function(value)
            parts.eventCategory = value
            self:ApplyFramePartScales()
        end)
    elseif key == "colors" then
        CreateCornerButton(tab, "Reset Colours", function()
            self:ResetStatusColors()
            self:RefreshSettingsTab()
        end)

        local function OnMailboxColor() self:ApplyStatus() end
        local function OnTSMColor() self:ApplyTSMStatus() end

        CreateColorGroup(cursor, "Mailbox", {
            { status = "ready", label = "Space free" },
            { status = "mailbox_open", label = "Open" },
            { status = "collecting", label = "Collecting" },
            { status = "full", label = "Full" },
        }, self.db.statusColors, OnMailboxColor)

        CreateColorGroup(cursor, "TSM Window", {
            { status = "inactive", label = "Closed" },
            { status = "auction_house_open", label = "AH open" },
            { status = "scan_active", label = "Scanning" },
            { status = "posting_auctions", label = "Posting" },
            { status = "scan_partial", label = "Partial scan" },
        }, self.db.tsmColors, OnTSMColor)

        CreateColorGroup(cursor, "TSM Post", {
            { status = "post_ready", label = "Ready" },
            { status = "post_not_ready", label = "Not ready" },
        }, self.db.tsmColors, OnTSMColor)

        CreateText(cursor, "Click a colour to change it.", "GameFontDisableSmall")
    end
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
