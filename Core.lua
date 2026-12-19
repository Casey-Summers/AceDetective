local ADDON_NAME = ...

local AceDetective = LibStub("AceAddon-3.0"):NewAddon(ADDON_NAME, "AceEvent-3.0", "AceConsole-3.0")
_G.AceDetective = AceDetective

local DEFAULT_DB = {
    visible = true,
    locked = false,
    debug = false,
    mailboxErrorFallback = true,
    statusColors = {
        ready = { 0.48, 0.78, 1.00 },
        mailbox_open = { 0.94, 0.74, 0.30 },
        collecting = { 0.50, 0.90, 0.45 },
        full = { 1.00, 0.25, 0.20 },
    },
    tsmColors = {
        scan_active = { 0.35, 0.65, 1.00 },
        auction_house_open = { 1.00, 0.78, 0.20 },
        posting_auctions = { 0.35, 0.65, 1.00 },
        inactive = { 1.00, 0.25, 0.20 },
        post_ready = { 0.25, 0.90, 0.35 },
        post_not_ready = { 1.00, 0.25, 0.20 },
    },
    collapsedSections = {
        frame_inventory = false,
        events_inventory = false,
    },
    frame = {
        point = "CENTER",
        relativePoint = "CENTER",
        x = 0,
        y = 160,
        width = 260,
        height = 140,
        scale = 1,
        parts = {
            highlightBox = 1,
            eventName = 1,
            eventStats = 1,
            eventCategory = 1,
        },
    },
}

local MAIL_ACTIVITY_GRACE_SECONDS = 8
local FULL_ERROR_DEBOUNCE_SECONDS = 1.5
local TSM_OBSERVER_INTERVAL_SECONDS = 0.2
local LEGACY_TSM_SCAN_ACTIVE_COLOR = { 0.25, 0.90, 0.35 }

local STATUS = {
    READY = "ready",
    MAILBOX_OPEN = "mailbox_open",
    COLLECTING = "collecting",
    FULL = "full",
}

local STATUS_VIEW = {
    [STATUS.READY] = {
        label = "Space",
        detail = "No mailbox activity",
    },
    [STATUS.MAILBOX_OPEN] = {
        label = "Open",
        detail = "Watching inventory",
    },
    [STATUS.COLLECTING] = {
        label = "Collecting",
        detail = "Watching inventory",
    },
    [STATUS.FULL] = {
        label = "Empty",
        detail = "0 free slots",
    },
}

local function CopyDefaults(target, defaults)
    if type(target) ~= "table" then
        target = {}
    end

    for key, value in pairs(defaults) do
        if type(value) == "table" then
            target[key] = CopyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end

    return target
end

local function IsInventoryFullMessage(message)
    return message and ERR_INV_FULL and message == ERR_INV_FULL
end

local function ColorsMatch(first, second)
    return type(first) == "table"
        and first[1] == second[1]
        and first[2] == second[2]
        and first[3] == second[3]
end

function AceDetective:OnInitialize()
    AceDetectiveDB = CopyDefaults(AceDetectiveDB, DEFAULT_DB)
    self.db = AceDetectiveDB
    self:MigrateTSMColors()

    self.state = {
        mailboxOpen = false,
        mailActiveUntil = 0,
        lastFullErrorAt = 0,
        freeSlots = 0,
        status = STATUS.READY,
        auctionHouseOpen = false,
        tsmScanVisible = false,
        tsmPostReady = false,
    }

    self:RegisterChatCommand("acedetective", "HandleSlashCommand")
end

function AceDetective:MigrateTSMColors()
    local scanColor = self.db.tsmColors and self.db.tsmColors.scan_active
    if ColorsMatch(scanColor, LEGACY_TSM_SCAN_ACTIVE_COLOR) then
        local blue = DEFAULT_DB.tsmColors.scan_active
        scanColor[1], scanColor[2], scanColor[3] = blue[1], blue[2], blue[3]
    end
end

function AceDetective:OnEnable()
    self:RegisterEvent("MAIL_SHOW")
    self:RegisterEvent("MAIL_CLOSED")
    self:RegisterEvent("MAIL_INBOX_UPDATE")
    self:RegisterEvent("MAIL_FAILED")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("UI_ERROR_MESSAGE")

    self:RefreshFreeSlots()
    self:CreateStatusFrame()
    self:RegisterSettingsPanel()
    self:ApplyStatus()
    self:StartTSMObserver()
end

function AceDetective:OnDisable()
    self:StopTSMObserver()
end

function AceDetective:MAIL_SHOW()
    self.state.mailboxOpen = true
    self.state.mailActiveUntil = 0
    self:RefreshFreeSlots()
    self:ApplyStatus()
end

function AceDetective:MAIL_CLOSED()
    self.state.mailboxOpen = false
    self.state.mailActiveUntil = GetTime() + MAIL_ACTIVITY_GRACE_SECONDS
    self:RefreshFreeSlots()
    self:ApplyStatus()

    C_Timer.After(MAIL_ACTIVITY_GRACE_SECONDS, function()
        if self.state and not self:IsMailContextActive() then
            self:ApplyStatus()
        end
    end)
end

function AceDetective:MAIL_INBOX_UPDATE()
    self:MarkMailActivity()
    self:RefreshFreeSlots()
    self:ApplyStatus()
end

function AceDetective:MAIL_FAILED()
    self:MarkMailActivity()
    self:RefreshFreeSlots()
    self:ApplyStatus()
end

function AceDetective:BAG_UPDATE_DELAYED()
    self:RefreshFreeSlots()
    self:ApplyStatus()
end

function AceDetective:UI_ERROR_MESSAGE(_, _, message)
    if not self.db.mailboxErrorFallback then
        return
    end

    if not self:IsMailContextActive() or not IsInventoryFullMessage(message) then
        return
    end

    local now = GetTime()
    if now - self.state.lastFullErrorAt < FULL_ERROR_DEBOUNCE_SECONDS then
        return
    end

    self.state.lastFullErrorAt = now
    self.state.freeSlots = 0
    self:ApplyStatus(STATUS.FULL)
end

function AceDetective:MarkMailActivity()
    self.state.mailActiveUntil = GetTime() + MAIL_ACTIVITY_GRACE_SECONDS
end

function AceDetective:IsMailContextActive()
    return self.state.mailboxOpen or GetTime() <= self.state.mailActiveUntil
end

function AceDetective:RefreshFreeSlots()
    local total = 0
    local getFreeSlots = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    local lastBag = NUM_BAG_SLOTS or 4

    for bagID = 0, lastBag do
        local freeSlots = getFreeSlots and getFreeSlots(bagID) or 0
        total = total + (freeSlots or 0)
    end

    self.state.freeSlots = total
    return total
end

function AceDetective:GetComputedStatus(forcedStatus)
    if forcedStatus then
        return forcedStatus
    end

    if self.state.freeSlots == 0 then
        return STATUS.FULL
    end

    if self.state.mailboxOpen then
        return self.state.mailActiveUntil > GetTime() and STATUS.COLLECTING or STATUS.MAILBOX_OPEN
    end

    if self:IsMailContextActive() then
        return STATUS.COLLECTING
    end

    return STATUS.READY
end

function AceDetective:ApplyStatus(forcedStatus)
    local status = self:GetComputedStatus(forcedStatus)
    self.state.status = status

    if self.statusFrame then
        self:UpdateStatusFrame(STATUS_VIEW[status], self.state.freeSlots, self:GetStatusColor(status))
    end

    self:ApplyTSMStatus()

    if self.db.debug then
        self:Print(("Status: %s, free slots: %d"):format(status, self.state.freeSlots))
    end
end

function AceDetective:StartTSMObserver()
    if self.tsmObserver then
        return
    end

    self:RefreshTSMState()
    self.tsmObserver = C_Timer.NewTicker(TSM_OBSERVER_INTERVAL_SECONDS, function()
        self:RefreshTSMState()
    end)
end

function AceDetective:StopTSMObserver()
    if not self.tsmObserver then
        return
    end

    self.tsmObserver:Cancel()
    self.tsmObserver = nil
end

function AceDetective:RefreshTSMState()
    local auctionHouseOpen = AuctionHouseFrame and AuctionHouseFrame:IsVisible() or false
    local button = _G.TSMAuctioningBtn
    local tsmScanVisible = button and button:IsVisible() or false
    local tsmPostReady = tsmScanVisible
        and button:IsEnabled()
        and button:GetText() ~= CANCEL
        or false

    if self.state.auctionHouseOpen == auctionHouseOpen
        and self.state.tsmScanVisible == tsmScanVisible
        and self.state.tsmPostReady == tsmPostReady then
        return
    end

    self.state.auctionHouseOpen = auctionHouseOpen
    self.state.tsmScanVisible = tsmScanVisible
    self.state.tsmPostReady = tsmPostReady
    self:ApplyTSMStatus()
end

function AceDetective:ApplyTSMStatus()
    if not self.statusFrame or not self.state then
        return
    end

    local windowLabel, windowColor = "Closed", self:GetTSMColor("inactive")
    if self.state.tsmPostReady then
        windowLabel = "Posting Auctions"
        windowColor = self:GetTSMColor("posting_auctions")
    elseif self.state.tsmScanVisible then
        windowLabel = "Scanning"
        windowColor = self:GetTSMColor("scan_active")
    elseif self.state.auctionHouseOpen then
        windowLabel = "AH Open"
        windowColor = self:GetTSMColor("auction_house_open")
    end

    local postReady = self.state.tsmPostReady
    self:UpdateTrackedStatusRow("tsmWindow", windowLabel, windowColor)
    self:UpdateTrackedStatusRow("readyToPost", postReady and "Ready" or "Not Ready", self:GetTSMColor(postReady and "post_ready" or "post_not_ready"))
end

function AceDetective:GetStatusColor(status)
    local colors = self.db.statusColors or {}
    return colors[status] or DEFAULT_DB.statusColors[status] or { 1, 1, 1 }
end

function AceDetective:GetTSMColor(status)
    local colors = self.db.tsmColors or {}
    return colors[status] or DEFAULT_DB.tsmColors[status] or { 1, 1, 1 }
end

function AceDetective:ResetStatusColors()
    for status, color in pairs(DEFAULT_DB.statusColors) do
        self.db.statusColors[status] = { color[1], color[2], color[3] }
    end

    for status, color in pairs(DEFAULT_DB.tsmColors) do
        self.db.tsmColors[status] = { color[1], color[2], color[3] }
    end

    self:ApplyStatus()
end

function AceDetective:HandleSlashCommand(input)
    local command = (input or ""):lower():match("^%s*(.-)%s*$")

    if command == "show" then
        self.db.visible = true
        self:UpdateFrameVisibility()
    elseif command == "hide" then
        self.db.visible = false
        self:UpdateFrameVisibility()
    elseif command == "lock" then
        self.db.locked = true
        self:UpdateFrameLock()
    elseif command == "unlock" then
        self.db.locked = false
        self:UpdateFrameLock()
    elseif command == "reset" then
        self.db.frame.point = DEFAULT_DB.frame.point
        self.db.frame.relativePoint = DEFAULT_DB.frame.relativePoint
        self.db.frame.x = DEFAULT_DB.frame.x
        self.db.frame.y = DEFAULT_DB.frame.y
        self.db.frame.width = DEFAULT_DB.frame.width
        self.db.frame.height = DEFAULT_DB.frame.height
        self.db.frame.scale = DEFAULT_DB.frame.scale
        self.db.frame.parts.highlightBox = DEFAULT_DB.frame.parts.highlightBox
        self.db.frame.parts.eventName = DEFAULT_DB.frame.parts.eventName
        self.db.frame.parts.eventStats = DEFAULT_DB.frame.parts.eventStats
        self.db.frame.parts.eventCategory = DEFAULT_DB.frame.parts.eventCategory
        self:ResetStatusColors()
        self:RestoreFramePosition()
        self:RestoreFrameSize()
        self:RestoreFrameScale()
        self:ApplyFramePartScales()
    elseif command == "debug" then
        self.db.debug = not self.db.debug
        self:Print("Debug " .. (self.db.debug and "enabled." or "disabled."))
    elseif command == "settings" or command == "config" or command == "options" then
        self:OpenSettingsPanel()
    else
        self:Print("Commands: show, hide, lock, unlock, reset, debug, settings")
    end
end
