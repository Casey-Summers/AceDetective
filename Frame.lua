local AceDetective = _G.AceDetective

local MIN_WIDTH = 200
local MAX_WIDTH = 520
local PADDING = 6
local HEADER_HEIGHT = 20
local ROW_GAP = 4
local BASE_ROW_HEIGHT = 34
local NAME_COLUMN_WIDTH = 78
local MIN_BOX_SIZE = 6
local MAX_BOX_SIZE = 32

local FRAME_BG = { 0.035, 0.04, 0.05, 0.94 }
local FRAME_BORDER = { 0.20, 0.22, 0.26, 1 }
local ROW_BG = { 0.075, 0.082, 0.098, 1 }
local ROW_BORDER = { 0.16, 0.175, 0.205, 1 }
local DIVIDER = { 0.20, 0.22, 0.26, 1 }
local TITLE_COLOR = { 0.92, 0.80, 0.45 }
local CATEGORY_COLOR = { 0.55, 0.59, 0.66 }
local NAME_COLOR = { 0.88, 0.90, 0.94 }
local STATS_COLOR = { 0.80, 0.83, 0.88 }

local ROWS = {
    { key = "inventory", category = "Mailbox", name = "Inventory" },
    { key = "tsmWindow", category = "TSM", name = "Window" },
    { key = "readyToPost", category = "TSM", name = "Post" },
}

local function Clamp(value, minimum, maximum)
    if value < minimum then
        return minimum
    end

    if value > maximum then
        return maximum
    end

    return value
end

local function CreateTexture(parent, layer, color, subLevel)
    local texture = parent:CreateTexture(nil, layer or "ARTWORK", nil, subLevel)
    texture:SetTexture("Interface\\Buttons\\WHITE8x8")
    if color then
        texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    end
    return texture
end

local function SetFlatBackdrop(frame, background, border)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    frame:SetBackdropColor(background[1], background[2], background[3], background[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

local function CreateStatusRow(frame, info)
    local row = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    SetFlatBackdrop(row, ROW_BG, ROW_BORDER)

    -- Thin accent strip on the left edge, in the status colour.
    local accent = CreateTexture(row, "ARTWORK")
    accent:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -1)
    accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 1, 1)
    accent:SetWidth(2)

    -- The colour box: a solid square with a dark 1px outline, always fully opaque.
    local boxBorder = CreateTexture(row, "ARTWORK", { 0, 0, 0, 1 }, 0)
    local box = CreateTexture(row, "ARTWORK", nil, 1)
    box:SetPoint("TOPLEFT", boxBorder, "TOPLEFT", 1, -1)
    box:SetPoint("BOTTOMRIGHT", boxBorder, "BOTTOMRIGHT", -1, 1)

    local textBlock = CreateFrame("Frame", nil, row)

    local category = textBlock:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    category:SetPoint("BOTTOMLEFT", textBlock, "LEFT", 0, 1)
    category:SetPoint("RIGHT", textBlock, "RIGHT", 0, 0)
    category:SetJustifyH("LEFT")
    category:SetText(info.category:upper())
    category:SetTextColor(CATEGORY_COLOR[1], CATEGORY_COLOR[2], CATEGORY_COLOR[3])

    local name = textBlock:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("TOPLEFT", textBlock, "LEFT", 0, -1)
    name:SetPoint("RIGHT", textBlock, "RIGHT", 0, 0)
    name:SetJustifyH("LEFT")
    name:SetText(info.name)
    name:SetTextColor(NAME_COLOR[1], NAME_COLOR[2], NAME_COLOR[3])

    local divider = CreateTexture(row, "ARTWORK", DIVIDER)
    divider:SetWidth(1)

    local stats = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stats:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    stats:SetJustifyH("RIGHT")
    stats:SetTextColor(STATS_COLOR[1], STATS_COLOR[2], STATS_COLOR[3])

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("RIGHT", stats, "LEFT", -6, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)

    row.accent = accent
    row.boxBorder = boxBorder
    row.box = box
    row.textBlock = textBlock
    row.eventCategory = category
    row.eventLabel = name
    row.divider = divider
    row.statusLabel = label
    row.label = label
    row.stats = stats

    frame.statusRows[info.key] = row
    frame.rowOrder[#frame.rowOrder + 1] = row
    return row
end

function AceDetective:CreateStatusFrame()
    if self.statusFrame then
        return
    end

    local frame = CreateFrame("Frame", "AceDetectiveStatusFrame", UIParent, "BackdropTemplate")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetUserPlaced(false)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetFrameStrata("MEDIUM")
    SetFlatBackdrop(frame, FRAME_BG, FRAME_BORDER)

    frame.statusRows = {}
    frame.rowOrder = {}

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -PADDING)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PADDING, -PADDING)
    header:SetHeight(HEADER_HEIGHT)
    frame.header = header

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("LEFT", header, "LEFT", 4, 1)
    title:SetText("AceDetective")
    title:SetTextColor(TITLE_COLOR[1], TITLE_COLOR[2], TITLE_COLOR[3])
    frame.title = title

    local settingsButton = CreateFrame("Button", nil, header)
    settingsButton:SetSize(16, 16)
    settingsButton:SetPoint("RIGHT", header, "RIGHT", -2, 1)
    settingsButton:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    settingsButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    settingsButton:GetNormalTexture():SetVertexColor(0.80, 0.82, 0.86)
    settingsButton:SetScript("OnClick", function()
        self:OpenSettingsPanel()
    end)
    settingsButton:SetScript("OnEnter", function(button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:SetText("AceDetective settings")
        GameTooltip:Show()
    end)
    settingsButton:SetScript("OnLeave", GameTooltip_Hide)
    frame.settingsButton = settingsButton

    local headerLine = CreateTexture(header, "ARTWORK", DIVIDER)
    headerLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    headerLine:SetHeight(1)

    for _, info in ipairs(ROWS) do
        CreateStatusRow(frame, info)
    end

    -- Shown in place of the header when the title bar is turned off.
    local cornerSettings = CreateFrame("Button", nil, frame)
    cornerSettings:SetSize(12, 12)
    cornerSettings:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    cornerSettings:SetFrameLevel(frame:GetFrameLevel() + 5)
    cornerSettings:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    cornerSettings:GetNormalTexture():SetVertexColor(0.70, 0.72, 0.76, 0.8)
    cornerSettings:SetScript("OnClick", function()
        self:OpenSettingsPanel()
    end)
    frame.cornerSettings = cornerSettings

    local resizeHandle = CreateFrame("Button", nil, frame)
    resizeHandle:SetSize(12, 12)
    resizeHandle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    resizeHandle:SetFrameLevel(frame:GetFrameLevel() + 5)
    resizeHandle:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeHandle:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeHandle:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    frame.resizeHandle = resizeHandle

    frame:SetScript("OnDragStart", function()
        if not self.db.locked then
            frame:StartMoving()
        end
    end)

    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        frame:SetUserPlaced(false)
        self:SaveFramePosition()
    end)

    resizeHandle:SetScript("OnMouseDown", function()
        if not self.db.locked then
            self.isSizing = true
            frame:StartSizing("RIGHT")
        end
    end)

    resizeHandle:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        frame:SetUserPlaced(false)
        self.isSizing = false
        self:SaveFrameSize()
        self:SaveFramePosition()
        self:LayoutStatusFrame()
    end)

    frame:SetScript("OnSizeChanged", function()
        if not self.inLayout then
            self:LayoutStatusFrame()
        end
    end)

    self.statusFrame = frame
    self:RestoreFramePosition()
    self:RestoreFrameScale()
    self:UpdateFrameLock()
    self:UpdateFrameVisibility()
    self:LayoutStatusFrame()
end

function AceDetective:SaveFramePosition()
    if not self.statusFrame then
        return
    end

    local point, _, relativePoint, x, y = self.statusFrame:GetPoint(1)
    self.db.frame.point = point or "CENTER"
    self.db.frame.relativePoint = relativePoint or "CENTER"
    self.db.frame.x = x or 0
    self.db.frame.y = y or 0
end

function AceDetective:RestoreFramePosition()
    if not self.statusFrame then
        return
    end

    local position = self.db.frame
    self.statusFrame:ClearAllPoints()
    self.statusFrame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
end

function AceDetective:SaveFrameSize()
    if not self.statusFrame then
        return
    end

    self.db.frame.width = math.floor(self.statusFrame:GetWidth() + 0.5)
end

-- Kept for older callers; the height now follows the content.
function AceDetective:RestoreFrameSize()
    self:LayoutStatusFrame()
end

function AceDetective:RestoreFrameScale()
    if not self.statusFrame then
        return
    end

    self.statusFrame:SetScale(Clamp(self.db.frame.scale or 1, 0.5, 2))
end

local function ApplyFontScale(fontString, scale)
    if not fontString then
        return
    end

    if fontString.SetTextScale then
        fontString:SetTextScale(scale)
    else
        fontString:SetScale(scale)
    end
end

function AceDetective:GetBoxSize()
    return Clamp(math.floor((self.db.frame.boxSize or 14) + 0.5), MIN_BOX_SIZE, MAX_BOX_SIZE)
end

function AceDetective:GetRowHeight()
    local parts = self.db.frame.parts or {}
    local highlightScale = Clamp(parts.highlightBox or 1, 0.75, 1.75)
    return math.max(math.floor(BASE_ROW_HEIGHT * highlightScale + 0.5), self:GetBoxSize() + 12)
end

-- Kept as the entry point the settings sliders call.
function AceDetective:ApplyFramePartScales()
    self:LayoutStatusFrame()
end

function AceDetective:LayoutStatusFrame()
    local frame = self.statusFrame
    if not frame then
        return
    end

    self.inLayout = true

    local parts = self.db.frame.parts or {}
    local nameScale = Clamp(parts.eventName or 1, 0.75, 1.75)
    local categoryScale = Clamp(parts.eventCategory or 1, 0.75, 1.75)
    local statsScale = Clamp(parts.eventStats or 1, 0.75, 1.75)
    local boxSize = self:GetBoxSize()
    local rowHeight = self:GetRowHeight()
    local showHeader = self.db.frame.showHeader ~= false
    local nameWidth = math.floor(NAME_COLUMN_WIDTH * math.max(nameScale, categoryScale) + 0.5)

    frame.header:SetShown(showHeader)
    frame.cornerSettings:SetShown(not showHeader)

    local top = showHeader and (PADDING + HEADER_HEIGHT + ROW_GAP) or PADDING
    for index, row in ipairs(frame.rowOrder) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -(top + (index - 1) * (rowHeight + ROW_GAP)))
        row:SetPoint("RIGHT", frame, "RIGHT", -PADDING, 0)
        row:SetHeight(rowHeight)

        row.boxBorder:ClearAllPoints()
        row.boxBorder:SetPoint("LEFT", row, "LEFT", 10, 0)
        row.boxBorder:SetSize(boxSize + 2, boxSize + 2)

        row.textBlock:ClearAllPoints()
        row.textBlock:SetPoint("LEFT", row.boxBorder, "RIGHT", 10, 0)
        row.textBlock:SetSize(nameWidth, rowHeight)

        row.divider:ClearAllPoints()
        row.divider:SetPoint("TOPLEFT", row.textBlock, "TOPRIGHT", 6, -7)
        row.divider:SetPoint("BOTTOMLEFT", row.textBlock, "BOTTOMRIGHT", 6, 7)

        row.statusLabel:ClearAllPoints()
        row.statusLabel:SetPoint("LEFT", row.divider, "RIGHT", 10, 0)
        row.statusLabel:SetPoint("RIGHT", row.stats, "LEFT", -6, 0)

        ApplyFontScale(row.eventLabel, nameScale)
        ApplyFontScale(row.eventCategory, categoryScale)
        ApplyFontScale(row.statusLabel, statsScale)
        ApplyFontScale(row.stats, statsScale)
    end

    local rowCount = #frame.rowOrder
    local height = top + rowCount * rowHeight + (rowCount - 1) * ROW_GAP + PADDING
    local minimumWidth = math.max(MIN_WIDTH, 10 + boxSize + 10 + nameWidth + 140)
    local width = Clamp(self.db.frame.width or 260, minimumWidth, MAX_WIDTH)

    frame:SetResizeBounds(minimumWidth, height, MAX_WIDTH, height)
    if math.abs(frame:GetHeight() - height) > 0.5 then
        frame:SetHeight(height)
    end
    if not self.isSizing and math.abs(frame:GetWidth() - width) > 0.5 then
        frame:SetWidth(width)
    end

    self.inLayout = false
end

function AceDetective:UpdateFrameVisibility()
    if not self.statusFrame then
        return
    end

    self.statusFrame:SetShown(self.db.visible)
end

function AceDetective:UpdateFrameLock()
    if not self.statusFrame then
        return
    end

    local unlocked = not self.db.locked
    self.statusFrame:EnableMouse(true)
    -- Always fully opaque so the colour boxes show exactly the configured colours.
    self.statusFrame:SetAlpha(1)

    if self.statusFrame.resizeHandle then
        self.statusFrame.resizeHandle:SetShown(unlocked)
        self.statusFrame.resizeHandle:EnableMouse(unlocked)
    end
end

function AceDetective:UpdateTrackedStatusRow(rowName, labelText, color, statsText)
    local frame = self.statusFrame
    local row = frame and frame.statusRows and frame.statusRows[rowName]
    if not row then
        return
    end

    color = color or { 1, 1, 1 }
    row.box:SetVertexColor(color[1], color[2], color[3], 1)
    row.accent:SetVertexColor(color[1], color[2], color[3], 1)
    row.statusLabel:SetText(labelText)
    row.statusLabel:SetTextColor(color[1], color[2], color[3])
    row.stats:SetText(statsText or "")
end
