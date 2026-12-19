local ADDON_NAME = ...

local AceDetective = LibStub("AceAddon-3.0"):NewAddon(ADDON_NAME, "AceEvent-3.0", "AceConsole-3.0")
_G.AceDetective = AceDetective

local DB_VERSION = 2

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
        posting_auctions = { 0.72, 0.42, 1.00 },
        inactive = { 1.00, 0.25, 0.20 },
        post_ready = { 0.25, 0.90, 0.35 },
        post_not_ready = { 1.00, 0.50, 0.10 },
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
        scale = 1,
        boxSize = 14,
        showHeader = true,
        parts = {
            highlightBox = 1,
            eventName = 1,
            eventStats = 1,
            eventCategory = 1,
        },
    },
}
AceDetective.DEFAULT_DB = DEFAULT_DB

local MAIL_ACTIVITY_GRACE_SECONDS = 8
local OBSERVER_INTERVAL_SECONDS = 0.2
local PROGRESS_SEARCH_INTERVAL_SECONDS = 0.5
local PROGRESS_SEARCH_MAX_NODES = 300
local PROGRESS_SEARCH_MAX_DEPTH = 5
local PROGRESS_SEARCH_MAX_ANCESTORS = 3
local PROGRESS_PATTERN = "(%d+)%s*/%s*(%d+)"

-- Old defaults that are moved to new values once, when upgrading saved settings.
local LEGACY_COLOR_MIGRATIONS = {
    { key = "scan_active", old = { 0.25, 0.90, 0.35 } },
    { key = "posting_auctions", old = { 0.35, 0.65, 1.00 } },
    { key = "post_not_ready", old = { 1.00, 0.25, 0.20 } },
}

local MAIL_TAKE_FUNCTIONS = {
    "TakeInboxItem",
    "TakeInboxMoney",
    "AutoLootMailItem",
}

local STATUS = {
    READY = "ready",
    MAILBOX_OPEN = "mailbox_open",
    COLLECTING = "collecting",
    FULL = "full",
}

local STATUS_VIEW = {
    [STATUS.READY] = { label = "Space" },
    [STATUS.MAILBOX_OPEN] = { label = "Open" },
    [STATUS.COLLECTING] = { label = "Collecting" },
    [STATUS.FULL] = { label = "Full" },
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

local function SetColor(target, source)
    target[1], target[2], target[3] = source[1], source[2], source[3]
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
    self:MigrateSettings()

    self.state = {
        mailboxOpen = false,
        mailActiveUntil = 0,
        mailContextUntil = 0,
        inboxCount = nil,
        fullLatched = false,
        fullLatchSlots = 0,
        freeSlots = 0,
        status = nil,
        auctionHouseEventOpen = false,
        auctionHouseOpen = false,
        tsmScanVisible = false,
        tsmPostReady = false,
        tsmProgressCurrent = nil,
        tsmProgressTotal = nil,
    }

    self:RegisterChatCommand("acedetective", "HandleSlashCommand")
end

function AceDetective:MigrateSettings()
    local version = self.db.dbVersion or 1
    if version < 2 then
        for _, migration in ipairs(LEGACY_COLOR_MIGRATIONS) do
            local color = self.db.tsmColors[migration.key]
            if ColorsMatch(color, migration.old) then
                SetColor(color, DEFAULT_DB.tsmColors[migration.key])
            end
        end
        -- Frame height is now worked out from the content.
        self.db.frame.height = nil
    end
    self.db.dbVersion = DB_VERSION
end

function AceDetective:OnEnable()
    self:RegisterEvent("MAIL_SHOW")
    self:RegisterEvent("MAIL_CLOSED")
    self:RegisterEvent("MAIL_INBOX_UPDATE")
    self:RegisterEvent("MAIL_FAILED")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("UI_ERROR_MESSAGE")
    self:RegisterEvent("AUCTION_HOUSE_SHOW")
    self:RegisterEvent("AUCTION_HOUSE_CLOSED")

    self:HookMailFunctions()
    self:RefreshFreeSlots()
    self:CreateStatusFrame()
    self:RegisterSettingsPanel()
    self:ApplyStatus()
    self:StartObserver()
end

function AceDetective:OnDisable()
    self:StopObserver()
end

-- Mail ----------------------------------------------------------------------

function AceDetective:HookMailFunctions()
    if self.mailHooksInstalled then
        return
    end

    for _, name in ipairs(MAIL_TAKE_FUNCTIONS) do
        if type(_G[name]) == "function" then
            hooksecurefunc(name, function()
                self:OnMailTaken()
            end)
        end
    end

    self.mailHooksInstalled = true
end

function AceDetective:OnMailTaken()
    if not self.state.mailboxOpen then
        return
    end

    self:MarkMailActivity()
    self:ApplyStatus()
end

function AceDetective:MAIL_SHOW()
    self.state.mailboxOpen = true
    self.state.mailActiveUntil = 0
    self.state.inboxCount = nil
    self.state.fullLatched = false
    self:RefreshFreeSlots()
    self:ApplyStatus()
end

function AceDetective:MAIL_CLOSED()
    self.state.mailboxOpen = false
    self.state.inboxCount = nil
    -- Late bag updates and errors can still arrive just after closing.
    self.state.mailContextUntil = GetTime() + MAIL_ACTIVITY_GRACE_SECONDS
    self:RefreshFreeSlots()
    self:ApplyStatus()
end

function AceDetective:MAIL_INBOX_UPDATE()
    local count = GetInboxNumItems and GetInboxNumItems() or nil
    local previous = self.state.inboxCount
    self.state.inboxCount = count

    -- The inbox fills when the mailbox opens; only a shrinking inbox means collecting.
    if self.state.mailboxOpen and previous and count and count < previous then
        self:MarkMailActivity()
    end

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

    -- Stays full until bag space actually goes up or the mailbox is opened again.
    self:RefreshFreeSlots()
    self.state.fullLatched = true
    self.state.fullLatchSlots = self.state.freeSlots
    self:ApplyStatus()
end

function AceDetective:MarkMailActivity()
    local untilTime = GetTime() + MAIL_ACTIVITY_GRACE_SECONDS
    self.state.mailActiveUntil = untilTime
    self.state.mailContextUntil = math.max(self.state.mailContextUntil, untilTime)
end

function AceDetective:IsMailContextActive()
    return self.state.mailboxOpen or GetTime() <= self.state.mailContextUntil
end

function AceDetective:RefreshFreeSlots()
    local total = 0
    local getFreeSlots = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    local lastBag = NUM_BAG_SLOTS or 4

    if getFreeSlots then
        for bagID = 0, lastBag do
            local freeSlots, bagFamily = getFreeSlots(bagID)
            -- Family 0 is a normal bag. Profession bags only hold their own items.
            if freeSlots and (bagFamily == nil or bagFamily == 0) then
                total = total + freeSlots
            end
        end
    end

    self.state.freeSlots = total

    if self.state.fullLatched and total > self.state.fullLatchSlots then
        self.state.fullLatched = false
    end

    return total
end

function AceDetective:GetComputedStatus()
    if self.state.freeSlots == 0 or self.state.fullLatched then
        return STATUS.FULL
    end

    if GetTime() < self.state.mailActiveUntil then
        return STATUS.COLLECTING
    end

    if self.state.mailboxOpen then
        return STATUS.MAILBOX_OPEN
    end

    return STATUS.READY
end

function AceDetective:ApplyStatus()
    local status = self:GetComputedStatus()
    local changed = status ~= self.state.status
    self.state.status = status

    if self.statusFrame then
        self:UpdateTrackedStatusRow(
            "inventory",
            STATUS_VIEW[status].label,
            self:GetStatusColor(status),
            ("%d free"):format(self.state.freeSlots)
        )
    end

    self:ApplyTSMStatus()

    if changed and self.db.debug then
        self:Print(("Status: %s, free slots: %d"):format(status, self.state.freeSlots))
    end
end

-- Auction House and TSM -----------------------------------------------------

function AceDetective:AUCTION_HOUSE_SHOW()
    self.state.auctionHouseEventOpen = true
    self:RefreshTSMState()
end

function AceDetective:AUCTION_HOUSE_CLOSED()
    self.state.auctionHouseEventOpen = false
    self.progressRegion = nil
    self:RefreshTSMState()
end

function AceDetective:StartObserver()
    if self.observer then
        return
    end

    self:ObserverTick()
    self.observer = C_Timer.NewTicker(OBSERVER_INTERVAL_SECONDS, function()
        self:ObserverTick()
    end)
end

function AceDetective:StopObserver()
    if not self.observer then
        return
    end

    self.observer:Cancel()
    self.observer = nil
end

function AceDetective:ObserverTick()
    self:RefreshTSMState()

    -- Time-based mail states (collecting ending) change without any event.
    if self:GetComputedStatus() ~= self.state.status then
        self:ApplyStatus()
    end
end

local function ReadProgress(region)
    if not region or not region:IsVisible() then
        return nil
    end

    local objectType = region:GetObjectType()
    if objectType == "FontString" then
        local text = region:GetText()
        if type(text) ~= "string" then
            return nil
        end

        local current, total = text:match(PROGRESS_PATTERN)
        current, total = tonumber(current), tonumber(total)
        if current and total and total > 0 and current <= total then
            return current, total
        end
    elseif objectType == "StatusBar" then
        local minimum, maximum = region:GetMinMaxValues()
        local range = (maximum or 0) - (minimum or 0)
        -- Ignore 0-1 percentage bars; they carry no item count.
        if range >= 2 and range == math.floor(range) then
            return math.floor(region:GetValue() - minimum + 0.5), range
        end
    end

    return nil
end

local function SearchProgress(root)
    local queue = { { frame = root, depth = 0 } }
    local head, visited = 1, 0

    while queue[head] and visited < PROGRESS_SEARCH_MAX_NODES do
        local node = queue[head]
        head = head + 1
        visited = visited + 1

        local frame = node.frame
        if frame:IsVisible() then
            if ReadProgress(frame) then
                return frame
            end

            for _, region in ipairs({ frame:GetRegions() }) do
                if ReadProgress(region) then
                    return region
                end
            end

            if node.depth < PROGRESS_SEARCH_MAX_DEPTH then
                for _, child in ipairs({ frame:GetChildren() }) do
                    queue[#queue + 1] = { frame = child, depth = node.depth + 1 }
                end
            end
        end
    end

    return nil
end

-- Finds TSM's "x / y" progress text near its post button, searching outward.
function AceDetective:FindTSMProgressRegion(button)
    local root = button:GetParent()
    for _ = 1, PROGRESS_SEARCH_MAX_ANCESTORS do
        if not root then
            return nil
        end

        local found = SearchProgress(root)
        if found then
            return found
        end

        root = root:GetParent()
        if root == UIParent then
            return nil
        end
    end

    return nil
end

function AceDetective:RefreshTSMProgress(button)
    if not button then
        self.progressRegion = nil
        return nil, nil
    end

    local current, total = ReadProgress(self.progressRegion)
    if current then
        return current, total
    end

    self.progressRegion = nil
    local now = GetTime()
    if self.nextProgressSearchAt and now < self.nextProgressSearchAt then
        return nil, nil
    end
    self.nextProgressSearchAt = now + PROGRESS_SEARCH_INTERVAL_SECONDS

    local ok, region = pcall(self.FindTSMProgressRegion, self, button)
    if ok and region then
        self.progressRegion = region
        return ReadProgress(region)
    end

    return nil, nil
end

function AceDetective:RefreshTSMState()
    local blizzardFrameOpen = AuctionHouseFrame and AuctionHouseFrame:IsVisible() or false
    local button = _G.TSMAuctioningBtn
    local tsmScanVisible = button and button:IsVisible() or false
    -- TSM's own AH window can hide Blizzard's, so the open event and TSM's button count too.
    local auctionHouseOpen = self.state.auctionHouseEventOpen or blizzardFrameOpen or tsmScanVisible
    local tsmPostReady = tsmScanVisible
        and button:IsEnabled()
        and button:GetText() ~= CANCEL
        or false

    local progressCurrent, progressTotal = self:RefreshTSMProgress(tsmScanVisible and button or nil)

    local state = self.state
    if state.auctionHouseOpen == auctionHouseOpen
        and state.tsmScanVisible == tsmScanVisible
        and state.tsmPostReady == tsmPostReady
        and state.tsmProgressCurrent == progressCurrent
        and state.tsmProgressTotal == progressTotal then
        return
    end

    state.auctionHouseOpen = auctionHouseOpen
    state.tsmScanVisible = tsmScanVisible
    state.tsmPostReady = tsmPostReady
    state.tsmProgressCurrent = progressCurrent
    state.tsmProgressTotal = progressTotal
    self:ApplyTSMStatus()
end

function AceDetective:ApplyTSMStatus()
    if not self.statusFrame or not self.state then
        return
    end

    local state = self.state
    local windowLabel, windowColor = "Closed", self:GetTSMColor("inactive")
    if state.tsmPostReady then
        windowLabel = "Posting"
        windowColor = self:GetTSMColor("posting_auctions")
    elseif state.tsmScanVisible then
        windowLabel = "Scanning"
        windowColor = self:GetTSMColor("scan_active")
    elseif state.auctionHouseOpen then
        windowLabel = "AH Open"
        windowColor = self:GetTSMColor("auction_house_open")
    end

    local progressText
    if state.tsmScanVisible and state.tsmProgressTotal then
        progressText = ("%d / %d"):format(state.tsmProgressCurrent, state.tsmProgressTotal)
    end

    local postReady = state.tsmPostReady
    self:UpdateTrackedStatusRow("tsmWindow", windowLabel, windowColor, progressText)
    self:UpdateTrackedStatusRow(
        "readyToPost",
        postReady and "Ready" or "Not Ready",
        self:GetTSMColor(postReady and "post_ready" or "post_not_ready")
    )
end

-- Colours and commands ------------------------------------------------------

function AceDetective:GetStatusColor(status)
    local colors = self.db.statusColors or {}
    return colors[status] or DEFAULT_DB.statusColors[status] or { 1, 1, 1 }
end

function AceDetective:GetTSMColor(status)
    local colors = self.db.tsmColors or {}
    return colors[status] or DEFAULT_DB.tsmColors[status] or { 1, 1, 1 }
end

function AceDetective:ResetStatusColors()
    -- Update in place so open colour swatches keep pointing at the live tables.
    for group, defaults in pairs({ statusColors = DEFAULT_DB.statusColors, tsmColors = DEFAULT_DB.tsmColors }) do
        for status, color in pairs(defaults) do
            if type(self.db[group][status]) == "table" then
                SetColor(self.db[group][status], color)
            else
                self.db[group][status] = { color[1], color[2], color[3] }
            end
        end
    end

    self:ApplyStatus()
end

function AceDetective:ResetFrameSettings()
    local frameDefaults = DEFAULT_DB.frame
    local frameSettings = self.db.frame
    for key, value in pairs(frameDefaults) do
        if type(value) ~= "table" then
            frameSettings[key] = value
        end
    end
    for key, value in pairs(frameDefaults.parts) do
        frameSettings.parts[key] = value
    end

    self:RestoreFramePosition()
    self:RestoreFrameScale()
    self:LayoutStatusFrame()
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
        self:ResetFrameSettings()
        self:ResetStatusColors()
    elseif command == "debug" then
        self.db.debug = not self.db.debug
        self:Print("Debug " .. (self.db.debug and "enabled." or "disabled."))
    elseif command == "settings" or command == "config" or command == "options" then
        self:OpenSettingsPanel()
        return
    else
        self:Print("Commands: show, hide, lock, unlock, reset, debug, settings")
        return
    end

    self:RefreshSettingsTab()
end
