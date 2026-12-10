local accountCharacters = WA_AccountCharacters

local COLORS = {
    disabled = {0.15, 0.18, 0.22, 1},
    enabled = {0.75, 0.08, 0.08, 1},
    background = {0.06, 0.08, 0.11, 0.94},
    border = {0.38, 0.43, 0.5, 1},
    text = {0.9, 0.92, 0.95, 1},
}

local frame = CreateFrame("Frame", "WarehouseAssistantFrame", UIParent)
frame:SetSize(280, 120)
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
        frame:SetHeight(120)
        toggleButton:SetText("-")
        for _, button in pairs(frame.buttons) do
            button:Show()
        end
    else
        frame:SetHeight(30)
        toggleButton:SetText("+")
        for _, button in pairs(frame.buttons) do
            button:Hide()
        end
    end
    isCollapsed = not isCollapsed
end
toggleButton:SetScript("OnClick", ToggleFrame)

local function CreateButton(parent, account, label, width, x, y, showTooltip, showOnlineName)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetText(label)
    if showOnlineName then
        button:SetNormalFontObject("GameFontNormalSmall")
        button:SetHighlightFontObject("GameFontNormalSmall")
        button:SetDisabledFontObject("GameFontNormalSmall")
    end
    button.account = account
    button.label = label
    button.showOnlineName = showOnlineName
    button:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8x8"})
    button:SetBackdropColor(unpack(COLORS.disabled))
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

local warehouseAccounts = {"01", "02", "03", "04", "05"}
local warehouseButtonWidth = 44
local specialButtonWidth = 82
local specialButtonGap = 8
local specialRowWidth = 3 * specialButtonWidth + 2 * specialButtonGap
local warehouseGap = (specialRowWidth - #warehouseAccounts * warehouseButtonWidth) / (#warehouseAccounts - 1)
local warehouseLeft = (280 - specialRowWidth) / 2
for i, account in ipairs(warehouseAccounts) do
    local x = warehouseLeft + (i - 1) * (warehouseButtonWidth + warehouseGap)
    local button = CreateButton(frame, account, account, warehouseButtonWidth, x, -53, true, false)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", function(self)
        SendChatMessage("На " .. self.label, "OFFICER")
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
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", function(self)
            SendChatMessage("На " .. self.chatName, "OFFICER")
        end)
        frame.buttons[accountInfo.account] = button
    end
end

AddSpecialButtons(WA_SpecialAccountCharacters.craft, -24)
AddSpecialButtons(WA_SpecialAccountCharacters.farm, -82)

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
        button:SetBackdropColor(unpack(COLORS.enabled))
    else
        button:SetBackdropColor(unpack(COLORS.disabled))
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

    GuildRoster()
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

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        CheckGuildRoster()
    end
end)

local CHECK_INTERVAL = 1
local lastUpdate = 0

frame:SetScript("OnUpdate", function(self, elapsed)
    lastUpdate = lastUpdate + elapsed
    if lastUpdate >= CHECK_INTERVAL then
        lastUpdate = 0
        CheckGuildRoster()
    end
end)

SLASH_WAREHOUSE1 = "/wh"
SlashCmdList["WAREHOUSE"] = CheckGuildRoster
