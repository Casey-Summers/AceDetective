local ADDON_NAME = ...

local AceDetective = LibStub("AceAddon-3.0"):NewAddon(ADDON_NAME, "AceEvent-3.0", "AceConsole-3.0")
_G.AceDetective = AceDetective

local DB_VERSION = 2

local DEFAULT_DB = {
    visible = true,
    locked = false,
    debug = false,
    mailboxErrorFallback = true,
    blockedLog = {},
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
        scan_partial = { 1.00, 0.25, 0.20 },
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
local PROGRESS_SEARCH_INTERVAL_SECONDS = 1
local PROGRESS_SEARCH_MAX_NODES = 3000
local PROGRESS_SEARCH_MAX_CHILDREN = 40
local PROGRESS_SEARCH_MAX_ANCESTORS = 12
local SCAN_DONE_PERCENT = 90
local SCAN_EVAL_DELAY_SECONDS = 0.6
local SCAN_EVAL_RETRY_SECONDS = 0.5
local SCAN_EVAL_MAX_TRIES = 8
local PROGRESS_PATTERN = "(%d+)%s*/%s*(%d+)"

-- Old defaults that are moved to new values once, when upgrading saved settings.
local LEGACY_COLOR_MIGRATIONS = {
    { key = "scan_active", old = { 0.25, 0.90, 0.35 } },
    { key = "posting_auctions", old = { 0.35, 0.65, 1.00 } },
    { key = "post_not_ready", old = { 1.00, 0.25, 0.20 } },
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
        inboxSignature = nil,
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
        tsmProgressPercent = nil,
        scanItemEstimate = nil,
        scanExpected = nil,
        scanActual = nil,
        scanComplete = nil,
        scanMissing = nil,
        scanLastPercent = 0,
        wasScanning = false,
        scanEvalAt = nil,
        scanEvalTries = 0,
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
    self:RegisterEvent("ADDON_ACTION_FORBIDDEN", "OnProtectedAction")
    self:RegisterEvent("ADDON_ACTION_BLOCKED", "OnProtectedAction")

    self:RefreshFreeSlots()
    self:CreateStatusFrame()
    self:RegisterSettingsPanel()
    self:ApplyStatus()
    self:StartObserver()
end

function AceDetective:OnDisable()
    self:StopObserver()
end

-- Protected actions --------------------------------------------------------

-- Blizzard raises these events when insecure code touches a protected function. The first
-- argument is the last addon in the call path, which is not always the one at fault, so
-- both it and the function are recorded for diagnosis (/acedetective blocked).
function AceDetective:OnProtectedAction(event, tainted, protectedFunction)
    if tainted ~= ADDON_NAME then
        return
    end

    local log = self.db.blockedLog
    log[#log + 1] = {
        time = date("%Y-%m-%d %H:%M:%S"),
        event = event,
        func = tostring(protectedFunction),
        stack = debugstack(3, 8, 0),
    }
    while #log > 10 do
        table.remove(log, 1)
    end

    self:Print(("Blizzard blocked %s from calling %s. Saved for /acedetective blocked."):format(
        ADDON_NAME, tostring(protectedFunction)))
end

function AceDetective:PrintBlockedLog()
    local log = self.db.blockedLog
    if #log == 0 then
        self:Print("No blocked actions recorded.")
        return
    end

    for index = math.max(1, #log - 2), #log do
        local entry = log[index]
        self:Print(("%s %s: %s"):format(entry.time, entry.event, entry.func))
        self:Print(entry.stack)
    end
end

-- Mail ----------------------------------------------------------------------

-- Collecting is detected from MAIL_INBOX_UPDATE only. Earlier versions hooked the mail-taking
-- functions (TakeInboxItem etc.); that ran addon code inside Blizzard's protected mail path,
-- so it was removed to keep this addon out of secure execution.
local function InboxSignature()
    local numShown = GetInboxNumItems and GetInboxNumItems() or 0
    local total = numShown
    for index = 1, numShown do
        local _, _, _, _, money, _, _, itemCount = GetInboxHeaderInfo(index)
        total = total + (itemCount or 0) + ((money or 0) > 0 and 1 or 0)
    end
    return total
end

function AceDetective:MAIL_SHOW()
    self.state.mailboxOpen = true
    self.state.mailActiveUntil = 0
    self.state.inboxSignature = nil
    self.state.fullLatched = false
    self:RefreshFreeSlots()
    self:ApplyStatus()
end

function AceDetective:MAIL_CLOSED()
    self.state.mailboxOpen = false
    self.state.inboxSignature = nil
    -- Late bag updates and errors can still arrive just after closing.
    self.state.mailContextUntil = GetTime() + MAIL_ACTIVITY_GRACE_SECONDS
    self:RefreshFreeSlots()
    self:ApplyStatus()
end

function AceDetective:MAIL_INBOX_UPDATE()
    local ok, signature = pcall(InboxSignature)
    signature = ok and signature or nil
    local previous = self.state.inboxSignature
    self.state.inboxSignature = signature

    -- The inbox fills when the mailbox opens; only a shrinking inbox (mails, attachments or
    -- money taken) means collecting.
    if self.state.mailboxOpen and previous and signature and signature < previous then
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
    self.progressBar = nil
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
    -- The Auction House is not used in combat, and not touching UI frames there keeps this
    -- addon away from protected frames.
    if not InCombatLockdown() then
        local ok, err = pcall(self.RefreshTSMState, self)
        if not ok and self.db.debug and err ~= self.lastObserverError then
            self.lastObserverError = err
            self:Print("TSM check failed: " .. tostring(err))
        end
    end

    -- Time-based mail states (collecting ending) change without any event.
    if self:GetComputedStatus() ~= self.state.status then
        self:ApplyStatus()
    end
end

-- TSM does not expose scan/post progress through TSM_API, and its progress state lives in
-- private locals. The only readable source is TSM's own progress bar in the Auctioning
-- scan frame:
--   * Posting/Canceling: its text is "Posting 3 / 40" (TSM's real processed / total).
--   * Scanning: TSM only keeps a 0-1 fraction (queries scanned / total queries), drawn as
--     the width of a mask texture on the bar. There is no integer total, so the fraction is
--     shown as a percentage.
local BAR_MASK_INSET = 2

-- Forbidden frames cannot be touched by addon code at all, so never walk into them.
local function IsUsable(frame)
    return frame and not (frame.IsForbidden and frame:IsForbidden())
end

local function SafeCall(func, ...)
    local ok, a, b, c, d = pcall(func, ...)
    if ok then
        return a, b, c, d
    end
    return nil
end

local function ParseProgressText(text)
    if type(text) ~= "string" then
        return nil
    end

    local current, total = text:match(PROGRESS_PATTERN)
    current, total = tonumber(current), tonumber(total)
    if current and total and total > 0 and current <= total then
        return current, total
    end

    return nil
end

-- TSM's progress bar draws a texture pinned to the right edge (inset 2px top and bottom)
-- whose width is the part of the bar that is NOT filled yet.
local function IsBarMask(texture)
    if texture:GetObjectType() ~= "Texture" or texture:GetNumPoints() ~= 2 then
        return false
    end

    local point1, _, _, x1, y1 = texture:GetPoint(1)
    local point2, _, _, x2, y2 = texture:GetPoint(2)
    local isPair = (point1 == "TOPRIGHT" and point2 == "BOTTOMRIGHT")
        or (point1 == "BOTTOMRIGHT" and point2 == "TOPRIGHT")
    return isPair
        and math.abs((x1 or 0) + BAR_MASK_INSET) < 0.5
        and math.abs((x2 or 0) + BAR_MASK_INSET) < 0.5
        and math.abs(math.abs(y1 or 0) - BAR_MASK_INSET) < 0.5
        and math.abs(math.abs(y2 or 0) - BAR_MASK_INSET) < 0.5
end

local function InspectBarFrame(frame)
    local text, mask
    for _, region in ipairs({ frame:GetRegions() }) do
        local objectType = region:GetObjectType()
        if objectType == "FontString" and not text then
            text = region
        elseif objectType == "Texture" and not mask and SafeCall(IsBarMask, region) then
            mask = region
        end
    end

    if mask and text then
        return { frame = frame, text = text, mask = mask }
    end

    if text and ParseProgressText(text:GetText()) then
        return { frame = frame, text = text }
    end

    return nil
end

local function SearchProgressBar(root)
    local queue = { root }
    local head, visited = 1, 0

    while queue[head] and visited < PROGRESS_SEARCH_MAX_NODES do
        local frame = queue[head]
        head = head + 1
        visited = visited + 1

        if IsUsable(frame) and frame:IsVisible() then
            local found = SafeCall(InspectBarFrame, frame)
            if found then
                return found
            end

            local children = { frame:GetChildren() }
            -- Big containers are item lists/tables, never the progress bar.
            if #children <= PROGRESS_SEARCH_MAX_CHILDREN then
                for _, child in ipairs(children) do
                    queue[#queue + 1] = child
                end
            end
        end
    end

    return nil, visited
end

local function ReadBar(bar)
    if not bar or not IsUsable(bar.frame) or not bar.frame:IsVisible() then
        return nil
    end

    local current, total = ParseProgressText(bar.text:GetText())
    local fraction
    if bar.mask then
        local barWidth = bar.frame:GetWidth() - BAR_MASK_INSET * 2
        if barWidth > 0 then
            if bar.mask:IsShown() then
                fraction = 1 - bar.mask:GetWidth() / barWidth
            else
                fraction = 1
            end
            fraction = math.max(0, math.min(1, fraction))
        end
    end

    return { current = current, total = total, fraction = fraction, text = bar.text:GetText() }
end

-- Finds TSM's progress bar by searching the whole TSM auction window from its top frame.
function AceDetective:FindTSMProgressBar(button)
    local root = button
    for _ = 1, PROGRESS_SEARCH_MAX_ANCESTORS do
        local parent = root:GetParent()
        if not IsUsable(parent) or parent == UIParent then
            break
        end
        root = parent
    end

    return SearchProgressBar(root)
end

function AceDetective:RefreshTSMProgress(button)
    if not button then
        self.progressBar = nil
        return nil
    end

    local reading = ReadBar(self.progressBar)
    if reading then
        return reading
    end

    self.progressBar = nil
    local now = GetTime()
    if self.nextProgressSearchAt and now < self.nextProgressSearchAt then
        return nil
    end
    self.nextProgressSearchAt = now + PROGRESS_SEARCH_INTERVAL_SECONDS

    local bar = SafeCall(self.FindTSMProgressBar, self, button)
    if bar then
        self.progressBar = bar
        return ReadBar(bar)
    end

    return nil
end

-- TSM scans one query per distinct base item that is in a TSM group and can be posted, and
-- only keeps the 0-1 fraction of those queries. The inventory is the one place the query
-- count can be worked out from, so count the same thing: distinct, tradeable base items in
-- bags that belong to a TSM group. This is an estimate (TSM also drops items whose
-- operation says not to post, and only scans the groups you picked).
local function BaseItemString(itemString)
    return itemString and (itemString:match("^([ip]:%d+)") or itemString)
end

function AceDetective:EstimateScanItemCount()
    local api = _G.TSM_API
    if not api or not api.ToItemString or not api.GetGroupPathByItem
        or not C_Container or not C_Container.GetContainerItemInfo then
        return nil
    end

    local seen, count = {}, 0
    local lastBag = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0)
    for bagID = 0, lastBag do
        for slot = 1, (C_Container.GetContainerNumSlots(bagID) or 0) do
            local info = C_Container.GetContainerItemInfo(bagID, slot)
            if info and info.hyperlink and not info.isBound then
                local itemString = SafeCall(api.ToItemString, info.hyperlink)
                local base = BaseItemString(itemString)
                if base and not seen[base] then
                    seen[base] = true
                    local path = SafeCall(api.GetGroupPathByItem, itemString)
                    if path and path ~= "" then
                        count = count + 1
                    end
                end
            end
        end
    end

    return count > 0 and count or nil
end

-- Every item TSM finishes scanning adds one entry to its Auctioning log, and each entry is
-- counted in the "Posting: N Items" or "Skipping: M Items" boxes above the log. Their sum is
-- the number of items TSM actually processed. Read it from those two text boxes.
local function LeadingNumber(text)
    if type(text) ~= "string" then
        return nil
    end

    local digits = text:match("^%s*(%d[%d,%.]*)%s+%S")
    if not digits then
        return nil
    end

    return tonumber((digits:gsub("[,%.]", "")))
end

local function FirstFontStringText(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" then
            return region:IsVisible() and region:GetText() or nil
        end
    end

    return nil
end

local function FindLogCountHeader(frame)
    local children = { frame:GetChildren() }
    if #children < 4 or #children > 12 then
        return nil
    end

    local texts = {}
    for index, child in ipairs(children) do
        texts[index] = child:IsVisible() and FirstFontStringText(child) or false
    end

    -- [label] [N Items] [label] [M Items]
    for index = 1, #texts - 3 do
        local postingText, skippingText = texts[index + 1], texts[index + 3]
        if texts[index] and not LeadingNumber(texts[index])
            and texts[index + 2] and not LeadingNumber(texts[index + 2]) then
            local posting, skipping = LeadingNumber(postingText), LeadingNumber(skippingText)
            if posting and skipping then
                return posting, skipping
            end
        end
    end

    return nil
end

function AceDetective:ReadLogEntryCount(button)
    local root = button
    for _ = 1, PROGRESS_SEARCH_MAX_ANCESTORS do
        local parent = root:GetParent()
        if not IsUsable(parent) or parent == UIParent then
            break
        end
        root = parent
    end

    local queue = { root }
    local head, visited = 1, 0
    while queue[head] and visited < PROGRESS_SEARCH_MAX_NODES do
        local frame = queue[head]
        head = head + 1
        visited = visited + 1

        if IsUsable(frame) and frame:IsVisible() then
            local posting, skipping = SafeCall(FindLogCountHeader, frame)
            if posting then
                return posting + skipping
            end

            local children = { frame:GetChildren() }
            if #children <= PROGRESS_SEARCH_MAX_CHILDREN then
                for _, child in ipairs(children) do
                    queue[#queue + 1] = child
                end
            end
        end
    end

    return nil
end

function AceDetective:ClearScanCheck()
    local state = self.state
    state.scanExpected = nil
    state.scanActual = nil
    state.scanComplete = nil
    state.scanMissing = nil
    state.scanEvalAt = nil
    state.scanEvalTries = 0
end

-- Compares the items TSM should have scanned (counted from the bags when the scan started)
-- with the items it logged. Informational only: it never blocks posting.
function AceDetective:EvaluateScanCompleteness(button)
    local state = self.state
    local actual = self:ReadLogEntryCount(button)
    if not actual then
        state.scanEvalTries = state.scanEvalTries + 1
        -- Could not read TSM's counters: leave the result unknown rather than guess.
        state.scanEvalAt = state.scanEvalTries < SCAN_EVAL_MAX_TRIES and (GetTime() + SCAN_EVAL_RETRY_SECONDS) or nil
        return
    end

    state.scanEvalAt = nil
    state.scanActual = actual
    state.scanMissing = math.max(0, state.scanExpected - actual)
    state.scanComplete = actual >= state.scanExpected

    if self.db.debug then
        self:Print(("Scan check: expected %d items, TSM processed %d: %s"):format(
            state.scanExpected, actual, state.scanComplete and "complete" or "PARTIAL"))
    end
end

function AceDetective:PrintProgressDebug()
    local button = _G.TSMAuctioningBtn
    if not button then
        self:Print("TSMAuctioningBtn not found (TSM not loaded or Auctioning tab never opened).")
        return
    end

    self:Print(("Button visible: %s, enabled: %s, text: %s"):format(
        tostring(button:IsVisible()), tostring(button:IsEnabled()), tostring(button:GetText())))

    self.progressBar = nil
    self.nextProgressSearchAt = nil
    local reading = self:RefreshTSMProgress(button)
    if not reading then
        self:Print("No TSM progress bar found under the button's TSM window.")
        return
    end

    self:Print(("Bar text: %q, x/y: %s/%s, fill: %s"):format(
        tostring(reading.text), tostring(reading.current), tostring(reading.total),
        reading.fraction and ("%d%%"):format(reading.fraction * 100 + 0.5) or "n/a"))
    self:Print(("Has fill mask: %s, items in bags TSM should scan: %s, items TSM has logged: %s"):format(
        tostring(self.progressBar.mask ~= nil), tostring(self:EstimateScanItemCount()),
        tostring(self:ReadLogEntryCount(button))))
    self:Print(("Last scan check: complete=%s, missing=%s"):format(
        tostring(self.state.scanComplete), tostring(self.state.scanMissing)))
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

    local reading = self:RefreshTSMProgress(tsmScanVisible and button or nil)
    local progressCurrent = reading and reading.current
    local progressTotal = reading and reading.total
    local progressPercent = reading and reading.fraction and math.floor(reading.fraction * 100 + 0.5) or nil

    local state = self.state
    local scanning = tsmScanVisible and not tsmPostReady and progressPercent ~= nil and progressTotal == nil
    if not scanning then
        state.scanItemEstimate = nil
    elseif state.scanItemEstimate == nil then
        -- Worked out once per scan, when it starts, so bag changes while scanning do not move it.
        state.scanItemEstimate = self:EstimateScanItemCount() or false
        self:ClearScanCheck()
        state.scanExpected = state.scanItemEstimate or nil
    end

    if scanning then
        state.scanLastPercent = progressPercent
    elseif state.wasScanning and tsmPostReady and state.scanExpected
        and state.scanLastPercent >= SCAN_DONE_PERCENT then
        -- The scan just finished; give TSM a moment to update its counters, then compare.
        state.scanEvalAt = GetTime() + SCAN_EVAL_DELAY_SECONDS
        state.scanEvalTries = 0
    end
    state.wasScanning = scanning

    if not tsmScanVisible then
        self:ClearScanCheck()
    elseif state.scanEvalAt and GetTime() >= state.scanEvalAt then
        self:EvaluateScanCompleteness(button)
    end
    local scanComplete = state.scanComplete

    if state.auctionHouseOpen == auctionHouseOpen
        and state.tsmScanVisible == tsmScanVisible
        and state.tsmPostReady == tsmPostReady
        and state.tsmProgressCurrent == progressCurrent
        and state.tsmProgressTotal == progressTotal
        and state.tsmProgressPercent == progressPercent
        and state.appliedScanComplete == scanComplete then
        return
    end

    state.appliedScanComplete = scanComplete

    state.auctionHouseOpen = auctionHouseOpen
    state.tsmScanVisible = tsmScanVisible
    state.tsmPostReady = tsmPostReady
    state.tsmProgressCurrent = progressCurrent
    state.tsmProgressTotal = progressTotal
    state.tsmProgressPercent = progressPercent
    self:ApplyTSMStatus()
end

function AceDetective:ApplyTSMStatus()
    if not self.statusFrame or not self.state then
        return
    end

    local state = self.state
    local windowLabel, windowColor = "Closed", self:GetTSMColor("inactive")
    if state.tsmScanVisible and state.scanComplete == false then
        -- TSM did not scan everything it should have. Posting is still allowed.
        windowLabel = "Partial"
        windowColor = self:GetTSMColor("scan_partial")
    elseif state.tsmPostReady then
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
    if state.tsmScanVisible then
        if state.tsmProgressTotal then
            progressText = ("%d / %d"):format(state.tsmProgressCurrent, state.tsmProgressTotal)
        elseif state.tsmProgressPercent and not state.tsmPostReady then
            local estimate = state.scanItemEstimate
            if estimate then
                local percent = state.tsmProgressPercent
                local current = percent >= 100 and estimate or math.min(estimate, math.floor(percent / 100 * estimate) + 1)
                progressText = ("~%d / %d"):format(current, estimate)
            else
                progressText = ("%d%%"):format(state.tsmProgressPercent)
            end
        end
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
    elseif command == "blocked" then
        self:PrintBlockedLog()
        return
    elseif command == "progress" then
        self:PrintProgressDebug()
        return
    elseif command == "debug" then
        self.db.debug = not self.db.debug
        self:Print("Debug " .. (self.db.debug and "enabled." or "disabled."))
    elseif command == "settings" or command == "config" or command == "options" then
        self:OpenSettingsPanel()
        return
    else
        self:Print("Commands: show, hide, lock, unlock, reset, debug, progress, blocked, settings")
        return
    end

    self:RefreshSettingsTab()
end
