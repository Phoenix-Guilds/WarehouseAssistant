local accountCharacters = WA_AccountCharacters

local COLORS = {
    disabled = {0.15, 0.18, 0.22, 0},
    enabled = {1, 0, 0, 1},
    pendingA = {1, 0.6, 0, 1},
    pendingB = {1, 0.84, 0.02, 1},
    background = {0.06, 0.08, 0.11, 0.94},
    border = {0.38, 0.43, 0.5, 1},
    text = {0.9, 0.92, 0.95, 1},
}

local frame = CreateFrame("Frame", "WarehouseAssistantFrame", UIParent)
frame:SetSize(280, 125)
frame:SetPoint("CENTER")
frame:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile = true, tileSize = 16, edgeSize = 1,
    insets = {left = 1, right = 1, top = 1, bottom = 1}
})
frame:SetBackdropColor(unpack(COLORS.background))
frame:SetBackdropBorderColor(unpack(COLORS.border))
frame:EnableMouse(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

local toggleButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
toggleButton:SetSize(18, 18)
toggleButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -4)
toggleButton:SetText("-")

frame.buttons = {}
local isCollapsed = false
local function ToggleFrame()
    if isCollapsed then
        frame:SetHeight(125)
        toggleButton:SetText("-")
        for _, button in pairs(frame.buttons) do
            button:Show()
            button.colorBackground:Show()
        end
    else
        frame:SetHeight(30)
        toggleButton:SetText("+")
        for _, button in pairs(frame.buttons) do
            button:Hide()
            button.colorBackground:Hide()
        end
    end
    isCollapsed = not isCollapsed
end
toggleButton:SetScript("OnClick", ToggleFrame)

local function CreateButton(parent, account, label, width, x, y, showTooltip, showOnlineName)
    local colorBackground = CreateFrame("Frame", nil, parent)
    colorBackground:SetFrameLevel(parent:GetFrameLevel() + 1)
    colorBackground.texture = colorBackground:CreateTexture(nil, "BACKGROUND")
    colorBackground.texture:SetAllPoints(colorBackground)
    if showOnlineName then
        colorBackground.texture:SetTexture("Interface\\AddOns\\WarehouseAssistant\\RoundedWide.tga")
    else
        colorBackground.texture:SetTexture("Interface\\AddOns\\WarehouseAssistant\\RoundedSquare.tga")
    end

    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetFrameLevel(parent:GetFrameLevel() + 2)
    button:SetSize(width, 24)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    colorBackground:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    colorBackground:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    button:SetText(label)
    if showOnlineName then
        button:SetNormalFontObject("GameFontNormalSmall")
        button:SetHighlightFontObject("GameFontNormalSmall")
        button:SetDisabledFontObject("GameFontNormalSmall")
    end
    button.account = account
    button.label = label
    button.showOnlineName = showOnlineName
    button:SetNormalTexture("")
    button:SetPushedTexture("")
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
    button.colorBackground = colorBackground
    button.colorBackground.texture:SetVertexColor(unpack(COLORS.disabled))
    button:GetFontString():SetTextColor(unpack(COLORS.text))

    if showTooltip then
        button:SetScript("OnEnter", function()
            local tooltip = GameTooltip
            tooltip:SetOwner(button, "ANCHOR_RIGHT")
            tooltip:AddLine("Персонажи аккаунта " .. account)
            for _, character in ipairs(accountCharacters[account]) do
                if character == button.characterOnline then
                    tooltip:AddLine(character, 0, 1, 0)
                else
                    tooltip:AddLine(character, 1, 1, 1)
                end
            end
            tooltip:Show()
        end)
        button:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end

    return button
end

local function SetButtonColor(button, color)
    button.colorBackground.texture:SetVertexColor(unpack(color))
end

local warehouseAccounts = {"01", "02", "03", "04", "05"}
local warehouseButtonWidth = 36
local specialButtonGap = 12
local specialRowWidth = 262
local specialButtonWidth = (specialRowWidth - 2 * specialButtonGap) / 3
local warehouseGap = (specialRowWidth - #warehouseAccounts * warehouseButtonWidth) / (#warehouseAccounts - 1)
local warehouseLeft = (280 - specialRowWidth) / 2
local pendingButton
local hasOfficerChatAccess = false
WarehouseAssistantCharDB = WarehouseAssistantCharDB or {}
local pendingStateSync
local pendingStateNeedsSync = true
local ADDON_MESSAGE_PREFIX = "WarehouseAssist"

local function ClearSavedPendingAccount()
    WarehouseAssistantCharDB.pendingAccount = nil
end

local function BroadcastPendingState(action, account)
    if hasOfficerChatAccess and IsInGuild() and SendAddonMessage then
        -- Addon sync must never prevent the actual officer-chat command from being sent.
        pcall(SendAddonMessage, ADDON_MESSAGE_PREFIX, action .. ":" .. account, "GUILD")
    end
end

local function BeginPendingStateSync()
    if pendingButton then
        pendingButton.pending = false
        pendingButton.pendingRemote = false
        SetButtonColor(pendingButton, COLORS.disabled)
        pendingButton = nil
    end

    if not hasOfficerChatAccess or not IsInGuild() then
        ClearSavedPendingAccount()
        pendingStateSync = nil
        return
    end

    local token = tostring(math.floor(GetTime() * 1000)) .. tostring(math.random(100000, 999999))
    pendingStateSync = {
        token = token,
        candidate = WarehouseAssistantCharDB.pendingAccount,
        responses = {},
        elapsed = 0,
    }
    if SendAddonMessage then
        pcall(SendAddonMessage, ADDON_MESSAGE_PREFIX, "QUERY:" .. token, "GUILD")
    end
end

local function FinishPendingStateSync()
    local sync = pendingStateSync
    if not sync then
        return
    end
    pendingStateSync = nil

    local account
    local restoredLocalRequest = false
    if sync.liveAccount then
        if sync.liveAccount ~= "NONE" then
            account = sync.liveAccount
            restoredLocalRequest = account == sync.candidate
        end
    elseif sync.candidate and sync.responses[sync.candidate] then
        account = sync.candidate
        restoredLocalRequest = true
    else
        for responseAccount in pairs(sync.responses) do
            if responseAccount ~= "NONE" then
                account = responseAccount
                break
            end
        end
    end

    if not restoredLocalRequest then
        ClearSavedPendingAccount()
    else
        WarehouseAssistantCharDB.pendingAccount = account
    end

    local button = account and frame.buttons[account]
    if not button then
        return
    end

    if pendingButton and pendingButton ~= button then
        pendingButton.pending = false
        pendingButton.pendingRemote = false
        SetButtonColor(pendingButton, COLORS.disabled)
    end

    if button.characterOnline then
        button.pending = false
        button.pendingRemote = false
        pendingButton = nil
        ClearSavedPendingAccount()
        SetButtonColor(button, COLORS.enabled)
    else
        button.pending = true
        button.pendingRemote = not restoredLocalRequest
        button.blinkElapsed = 0
        button.blinkBright = false
        button.pendingCancelName = button.chatName or button.label
        pendingButton = button
    end
end

local function UpdateOfficerChatAccess()
    local _, _, rankIndex = GetGuildInfo("player")
    if not IsInGuild() or not rankIndex or not GuildControlSetRank or not GuildControlGetRankFlags then
        hasOfficerChatAccess = false
    else
        GuildControlSetRank(rankIndex + 1)
        local _, _, canListenOfficerChat, canSpeakOfficerChat = GuildControlGetRankFlags()
        hasOfficerChatAccess = canListenOfficerChat and canSpeakOfficerChat or false
    end

    if not hasOfficerChatAccess and pendingButton then
        pendingButton.pending = false
        pendingButton.pendingRemote = false
        SetButtonColor(pendingButton, COLORS.disabled)
        pendingButton = nil
    end
    if not hasOfficerChatAccess then
        ClearSavedPendingAccount()
        pendingStateSync = nil
    end

end

local function HandleAccountClick(button, cancelName, destinationName)
    if not hasOfficerChatAccess then
        return
    end

    if button.characterOnline then
        return
    end

    pendingStateSync = nil

    local previousButton = pendingButton
    local message

    if previousButton and previousButton ~= button then
        previousButton.pending = false
        previousButton.pendingRemote = false
        SetButtonColor(previousButton, COLORS.disabled)
        message = "Отмена захода на " .. previousButton.pendingCancelName .. "! Захожу на " .. destinationName
    else
        message = "На " .. cancelName
    end

    button.pending = true
    button.pendingRemote = false
    button.blinkElapsed = 0
    button.blinkBright = false
    button.pendingCancelName = cancelName
    pendingButton = button
    WarehouseAssistantCharDB.pendingAccount = button.account

    SendChatMessage(message, "OFFICER")

    BroadcastPendingState("SET", button.account)
end

local function HandleButtonMouseClick(button, mouseButton, cancelName, destinationName)
    if button.pending and button.pendingRemote then
        return
    end

    if mouseButton == "RightButton" then
        if hasOfficerChatAccess and pendingButton == button then
            button.pending = false
            pendingButton = nil
            ClearSavedPendingAccount()
            pendingStateSync = nil
            SetButtonColor(button, COLORS.disabled)
            SendChatMessage("Отмена захода на " .. button.pendingCancelName, "OFFICER")
            BroadcastPendingState("CLEAR", button.account)
        end
        return
    end

    HandleAccountClick(button, cancelName, destinationName)
end

for i, account in ipairs(warehouseAccounts) do
    local x = warehouseLeft + (i - 1) * (warehouseButtonWidth + warehouseGap)
    local button = CreateButton(frame, account, account, warehouseButtonWidth, x, -52, true, false)
    button:SetSize(warehouseButtonWidth, warehouseButtonWidth)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(self, mouseButton)
        HandleButtonMouseClick(self, mouseButton, self.label, self.label)
    end)
    frame.buttons[account] = button
end

local function AddSpecialButtons(group, y)
    local buttonWidth = specialButtonWidth
    local gap = specialButtonGap
    local rowWidth = #group * buttonWidth + (#group - 1) * gap
    local left = (280 - rowWidth) / 2

    for i, accountInfo in ipairs(group) do
        local x = left + (i - 1) * (buttonWidth + gap)
        local button = CreateButton(
            frame,
            accountInfo.account,
            accountInfo.character,
            buttonWidth,
            x,
            y,
            false,
            true
        )
        button.chatName = accountInfo.chatName
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnClick", function(self, mouseButton)
            HandleButtonMouseClick(self, mouseButton, self.chatName, self.chatName)
        end)
        frame.buttons[accountInfo.account] = button
    end
end

AddSpecialButtons(WA_SpecialAccountCharacters.craft, -24)
AddSpecialButtons(WA_SpecialAccountCharacters.farm, -92)

local function FindOnlineCharacter(characters, guildMembers)
    for _, characterName in ipairs(characters) do
        if guildMembers[characterName] then
            return characterName
        end
    end
end

local function UpdateButton(button, characters, guildMembers)
    local characterOnline = FindOnlineCharacter(characters, guildMembers)
    button.characterOnline = characterOnline

    if characterOnline then
        local wasRemotePending = button.pendingRemote
        button.pending = false
        button.pendingRemote = false
        if pendingButton == button then
            pendingButton = nil
            if not wasRemotePending then
                ClearSavedPendingAccount()
            end
            BroadcastPendingState("CLEAR", button.account)
        end
        SetButtonColor(button, COLORS.enabled)
    else
        if not button.pending then
            SetButtonColor(button, COLORS.disabled)
        end
    end

    if button.showOnlineName then
        button:SetText(characterOnline or button.label)
        if characterOnline then
            button:GetFontString():SetTextColor(0, 1, 0)
        else
            button:GetFontString():SetTextColor(unpack(COLORS.text))
        end
    end
end

local function CheckGuildRoster()
    if not IsInGuild() then
        return false
    end

    local guildMembers = {}

    for i = 1, GetNumGuildMembers() do
        local name, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
        if isOnline then
            local cleanedName = name:match("^(%S+)-?")
            guildMembers[cleanedName] = true
        end
    end

    for _, account in ipairs(warehouseAccounts) do
        UpdateButton(frame.buttons[account], accountCharacters[account], guildMembers)
    end

    for _, group in ipairs({WA_SpecialAccountCharacters.craft, WA_SpecialAccountCharacters.farm}) do
        for _, accountInfo in ipairs(group) do
            UpdateButton(frame.buttons[accountInfo.account], {accountInfo.character}, guildMembers)
        end
    end
end

frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_GUILD_UPDATE")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("PLAYER_LOGOUT")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        UpdateOfficerChatAccess()
        if IsInGuild() then
            GuildRoster()
        end
        CheckGuildRoster()
        if pendingStateNeedsSync then
            pendingStateNeedsSync = false
            BeginPendingStateSync()
        end
    elseif event == "PLAYER_GUILD_UPDATE" then
        UpdateOfficerChatAccess()
        if IsInGuild() then
            GuildRoster()
        end
        CheckGuildRoster()
    elseif event == "GUILD_ROSTER_UPDATE" then
        UpdateOfficerChatAccess()
        CheckGuildRoster()
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, message, channel, sender = ...
        if prefix ~= ADDON_MESSAGE_PREFIX or (channel ~= "OFFICER" and channel ~= "GUILD") or not hasOfficerChatAccess then
            return
        end

        local senderName = sender and sender:match("^([^-]+)")
        if senderName == UnitName("player") then
            return
        end

        local queryToken = message:match("^QUERY:(%d+)$")
        if queryToken then
            local account = pendingButton and pendingButton.account or "NONE"
            if SendAddonMessage then
                pcall(SendAddonMessage, ADDON_MESSAGE_PREFIX, "STATE:" .. queryToken .. ":" .. account, "GUILD")
            end
            return
        end

        local stateToken, stateAccount = message:match("^STATE:(%d+):([%w]+)$")
        if stateToken and pendingStateSync and stateToken == pendingStateSync.token then
            pendingStateSync.responses[stateAccount] = true
            return
        end

        local action, account = message:match("^(%u+):([%w%d]+)$")
        local button = account and frame.buttons[account]
        if not button then
            return
        end

        if action == "SET" then
            if pendingStateSync then
                pendingStateSync.liveAccount = account
            end
            if not pendingStateSync then
                ClearSavedPendingAccount()
            end
            if pendingButton then
                pendingButton.pending = false
                pendingButton.pendingRemote = false
                SetButtonColor(pendingButton, COLORS.disabled)
            end
            if not button.characterOnline then
                button.pending = true
                button.pendingRemote = true
                button.blinkElapsed = 0
                button.blinkBright = false
                button.pendingCancelName = button.chatName or button.label
                pendingButton = button
            else
                button.pending = false
                button.pendingRemote = false
                pendingButton = nil
                SetButtonColor(button, COLORS.enabled)
            end
        elseif action == "CLEAR" and pendingButton == button then
            if pendingStateSync then
                pendingStateSync.liveAccount = "NONE"
            else
                ClearSavedPendingAccount()
            end
            button.pending = false
            button.pendingRemote = false
            pendingButton = nil
            SetButtonColor(button, COLORS.disabled)
        elseif action == "CLEAR" and pendingStateSync and pendingStateSync.candidate == account then
            pendingStateSync.liveAccount = "NONE"
        end
    elseif event == "PLAYER_LOGOUT" then
        pendingStateNeedsSync = true
    end
end)

frame:SetScript("OnUpdate", function(self, elapsed)
    if pendingStateSync then
        pendingStateSync.elapsed = pendingStateSync.elapsed + elapsed
        if pendingStateSync.elapsed >= 1.25 then
            FinishPendingStateSync()
        end
    end

    for _, button in pairs(self.buttons) do
        if button.pending then
            button.blinkElapsed = (button.blinkElapsed or 0) + elapsed
            if button.blinkElapsed >= 0.45 then
                button.blinkElapsed = button.blinkElapsed - 0.45
                button.blinkBright = not button.blinkBright
            end
            SetButtonColor(button, button.blinkBright and COLORS.pendingB or COLORS.pendingA)
        end
    end

end)

SLASH_WAREHOUSE1 = "/wh"
SlashCmdList["WAREHOUSE"] = CheckGuildRoster
