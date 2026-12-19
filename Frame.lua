local AceDetective = _G.AceDetective

local MIN_WIDTH = 220
local MIN_HEIGHT = 128
local MAX_WIDTH = 520
local MAX_HEIGHT = 220
local CONTENT_BASE_WIDTH = 260
local CONTENT_BASE_HEIGHT = 140
local BASE_ROW_HEIGHT = 34

local function Clamp(value, minimum, maximum)
    if value < minimum then
        return minimum
    end

    if value > maximum then
        return maximum
    end

    return value
end

local function CreateTexture(parent, layer, color)
    local texture = parent:CreateTexture(nil, layer or "ARTWORK")
    texture:SetTexture("Interface\\Buttons\\WHITE8x8")
    if color then
        texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    end
    return texture
end

local function CreateStatusRow(frame, content, name, anchor, categoryText, labelText)
    local row = CreateFrame("Frame", nil, content, "BackdropTemplate")
    row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    row:SetPoint("RIGHT", content, "RIGHT", -7, 0)
    row:SetHeight(BASE_ROW_HEIGHT)
    row:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    row:SetBackdropColor(0.08, 0.09, 0.11, 0.92)
    row:SetBackdropBorderColor(0.28, 0.30, 0.35, 1)
    frame.statusRows[name] = row

    local eventCell = CreateFrame("Frame", nil, row)
    eventCell:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    eventCell:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    eventCell:SetWidth(96)

    local statusCell = CreateFrame("Frame", nil, row)
    statusCell:SetPoint("TOPLEFT", eventCell, "TOPRIGHT", 0, 0)
    statusCell:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)

    local separator = CreateTexture(row, "ARTWORK", { 0.28, 0.30, 0.35, 1 })
    separator:SetPoint("TOPLEFT", eventCell, "TOPRIGHT", 0, -5)
    separator:SetPoint("BOTTOMLEFT", eventCell, "BOTTOMRIGHT", 0, 5)
    separator:SetWidth(1)

    local eventCategory = eventCell:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    eventCategory:SetPoint("TOPLEFT", eventCell, "TOPLEFT", 9, -5)
    eventCategory:SetPoint("RIGHT", eventCell, "RIGHT", -7, 0)
    eventCategory:SetJustifyH("LEFT")
    eventCategory:SetText(categoryText)
    eventCategory:SetTextColor(0.62, 0.66, 0.72)

    local eventLabel = eventCell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    eventLabel:SetPoint("BOTTOMLEFT", eventCell, "BOTTOMLEFT", 9, 5)
    eventLabel:SetPoint("RIGHT", eventCell, "RIGHT", -7, 0)
    eventLabel:SetJustifyH("LEFT")
    eventLabel:SetText(labelText)
    eventLabel:SetTextColor(0.78, 0.82, 0.88)

    local dot = CreateTexture(statusCell, "ARTWORK")
    dot:SetSize(8, 8)
    dot:SetPoint("LEFT", statusCell, "LEFT", 9, 0)

    local label = statusCell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", dot, "RIGHT", 7, 0)
    label:SetPoint("RIGHT", statusCell, "RIGHT", -8, 0)
    label:SetJustifyH("LEFT")

    row.eventCategory = eventCategory
    row.eventLabel = eventLabel
    row.dot = dot
    row.label = label
    row.statusLabel = label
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
    frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetFrameStrata("MEDIUM")
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(0.03, 0.035, 0.045, 0.90)
    frame:SetBackdropBorderColor(0.20, 0.22, 0.26, 0.95)

    local content = CreateFrame("Frame", nil, frame)
    content:SetSize(CONTENT_BASE_WIDTH, CONTENT_BASE_HEIGHT)
    content:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    frame.content = content
    frame.statusRows = {}

    local settingsButton = CreateFrame("Button", nil, content)
    settingsButton:SetSize(18, 18)
    settingsButton:SetPoint("TOPRIGHT", content, "TOPRIGHT", -7, -6)
    settingsButton:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    settingsButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    settingsButton:SetScript("OnClick", function()
        self:OpenSettingsPanel()
    end)
    frame.settingsButton = settingsButton

    local row = CreateFrame("Frame", nil, content, "BackdropTemplate")
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 7, -28)
    row:SetPoint("RIGHT", content, "RIGHT", -7, 0)
    row:SetHeight(BASE_ROW_HEIGHT)
    row:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    row:SetBackdropColor(0.08, 0.09, 0.11, 0.92)
    row:SetBackdropBorderColor(0.28, 0.30, 0.35, 1)
    frame.inventoryRow = row

    local eventCell = CreateFrame("Frame", nil, row)
    eventCell:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    eventCell:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    eventCell:SetWidth(96)
    row.eventCell = eventCell

    local statusCell = CreateFrame("Frame", nil, row)
    statusCell:SetPoint("TOPLEFT", eventCell, "TOPRIGHT", 0, 0)
    statusCell:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.statusCell = statusCell

    local separator = CreateTexture(row, "ARTWORK", { 0.28, 0.30, 0.35, 1 })
    separator:SetPoint("TOPLEFT", eventCell, "TOPRIGHT", 0, -5)
    separator:SetPoint("BOTTOMLEFT", eventCell, "BOTTOMRIGHT", 0, 5)
    separator:SetWidth(1)
    row.separator = separator

    local eventCategory = eventCell:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    eventCategory:SetPoint("TOPLEFT", eventCell, "TOPLEFT", 9, -5)
    eventCategory:SetPoint("RIGHT", eventCell, "RIGHT", -7, 0)
    eventCategory:SetJustifyH("LEFT")
    eventCategory:SetText("Mailbox")
    eventCategory:SetTextColor(0.62, 0.66, 0.72)
    frame.eventCategory = eventCategory

    local eventLabel = eventCell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    eventLabel:SetPoint("BOTTOMLEFT", eventCell, "BOTTOMLEFT", 9, 5)
    eventLabel:SetPoint("RIGHT", eventCell, "RIGHT", -7, 0)
    eventLabel:SetJustifyH("LEFT")
    eventLabel:SetText("Inventory")
    eventLabel:SetTextColor(0.78, 0.82, 0.88)
    frame.eventLabel = eventLabel

    local dot = CreateTexture(statusCell, "ARTWORK")
    dot:SetSize(8, 8)
    dot:SetPoint("LEFT", statusCell, "LEFT", 9, 0)
    frame.dot = dot

    local label = statusCell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", dot, "RIGHT", 7, 0)
    label:SetPoint("RIGHT", statusCell, "RIGHT", -58, 0)
    label:SetJustifyH("LEFT")
    frame.label = label
    row.statusLabel = label

    local slotText = statusCell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slotText:SetPoint("RIGHT", statusCell, "RIGHT", -8, 0)
    slotText:SetJustifyH("RIGHT")
    slotText:SetTextColor(0.72, 0.76, 0.82)
    frame.slotText = slotText
    frame.eventStats = slotText

    frame.statusRows.inventory = row

    CreateStatusRow(frame, content, "tsmWindow", row, "TSM", "Window")
    CreateStatusRow(frame, content, "readyToPost", frame.statusRows.tsmWindow, "TSM", "Post")

    local resizeHandle = CreateFrame("Button", nil, frame)
    resizeHandle:SetSize(14, 14)
    resizeHandle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    resizeHandle:SetFrameLevel(frame:GetFrameLevel() + 3)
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
        self:SaveFramePosition()
    end)

    resizeHandle:SetScript("OnMouseDown", function()
        if not self.db.locked then
            frame:StartSizing("BOTTOMRIGHT")
        end
    end)

    resizeHandle:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        self:SaveFrameSize()
        self:LayoutStatusFrame()
    end)

    frame:SetScript("OnSizeChanged", function()
        self:LayoutStatusFrame()
    end)

    self.statusFrame = frame
    self:RestoreFramePosition()
    self:RestoreFrameSize()
    self:RestoreFrameScale()
    self:UpdateFrameLock()
    self:UpdateFrameVisibility()
    self:LayoutStatusFrame()
    self:ApplyFramePartScales()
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
    self.db.frame.height = math.floor(self.statusFrame:GetHeight() + 0.5)
end

function AceDetective:RestoreFrameSize()
    if not self.statusFrame then
        return
    end

    self.statusFrame:SetSize(self.db.frame.width or CONTENT_BASE_WIDTH, self.db.frame.height or CONTENT_BASE_HEIGHT)
end

function AceDetective:RestoreFrameScale()
    if not self.statusFrame then
        return
    end

    self.statusFrame:SetScale(self.db.frame.scale or 1)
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

function AceDetective:ApplyFramePartScales()
    local frame = self.statusFrame
    if not frame or not frame.statusRows then
        return
    end

    local parts = self.db.frame.parts or {}
    local highlightScale = Clamp(parts.highlightBox or 1, 0.75, 1.75)

    for _, row in pairs(frame.statusRows) do
        row:SetHeight(BASE_ROW_HEIGHT * highlightScale)
        ApplyFontScale(row.eventLabel, Clamp(parts.eventName or 1, 0.75, 1.75))
        ApplyFontScale(row.eventCategory, Clamp(parts.eventCategory or 1, 0.75, 1.75))
        ApplyFontScale(row.statusLabel, Clamp(parts.eventStats or 1, 0.75, 1.75))
    end
    ApplyFontScale(frame.eventStats, Clamp(parts.eventStats or 1, 0.75, 1.75))
end

function AceDetective:LayoutStatusFrame()
    local frame = self.statusFrame
    if not frame or not frame.content then
        return
    end

    local width = frame:GetWidth()
    local height = frame:GetHeight()
    local contentScale = Clamp(math.min(width / CONTENT_BASE_WIDTH, height / CONTENT_BASE_HEIGHT), 0.76, 1.55)

    frame.content:SetScale(contentScale)
    frame.content:ClearAllPoints()
    frame.content:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    frame.content:SetSize(width / contentScale, height / contentScale)
    self:ApplyFramePartScales()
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
    self.statusFrame:SetAlpha(self.db.locked and 0.92 or 1)

    if self.statusFrame.resizeHandle then
        self.statusFrame.resizeHandle:SetShown(unlocked)
        self.statusFrame.resizeHandle:EnableMouse(unlocked)
    end

    if self.statusFrame.settingsButton then
        self.statusFrame.settingsButton:EnableMouse(true)
    end
end

function AceDetective:UpdateStatusFrame(view, freeSlots, color)
    if not self.statusFrame or not view then
        return
    end

    local frame = self.statusFrame
    color = color or { 1, 1, 1 }

    frame.dot:SetVertexColor(color[1], color[2], color[3], 1)
    frame.label:SetText(view.label)
    frame.label:SetTextColor(color[1], color[2], color[3])
    frame.slotText:SetText(("%d free"):format(freeSlots or 0))
end

function AceDetective:UpdateTrackedStatusRow(rowName, labelText, color)
    local frame = self.statusFrame
    local row = frame and frame.statusRows and frame.statusRows[rowName]
    if not row then
        return
    end

    color = color or { 1, 1, 1 }
    row.dot:SetVertexColor(color[1], color[2], color[3], 1)
    row.label:SetText(labelText)
    row.label:SetTextColor(color[1], color[2], color[3])
end
