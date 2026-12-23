-- UI.lua: where the profit list shows up in the game.
--   * Beside the profession window, for the profession that's open (a side tab brings it back if closed).
--   * As a tab in the auction house, for every profession.
--   * In its own window: /margin, or the addon compartment button.
--   * On item tooltips: what crafting the item earns.
local _, M = ...

local R, P, Panel = M.Recipes, M.Prices, M.Panel
local LibAHTab = LibStub("LibAHTab-1-0")

local UI = {}
M.UI = UI

local DOCK_W = 440
local ICON = 133785 -- INV_Misc_Coin_01

local GREY, GREEN, RED, BRONZE = "|cff9d9d9d", "|cff20ff20", "|cffff4040", "|cffc9a25a"

local function Window(name, width, height)
    local f = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
    f:SetSize(width, height)
    f:Hide()
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    if f.Inset then f.Inset:Hide() end
    if f.SetTitle then f:SetTitle("Margin") end
    f:SetToplevel(true)
    f:EnableMouse(true)
    return f
end

-- The free window ---------------------------------------------------------------------------------------------------

local window

local function SavePosition()
    local point, _, relPoint, x, y = window:GetPoint(1)
    M.db.window = { point = point, relPoint = relPoint, x = x, y = y }
end

local function BuildWindow()
    window = Window("MarginFrame", 640, 480)
    window:SetFrameStrata("HIGH")
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function()
        window:StopMovingOrSizing()
        SavePosition()
    end)
    local pos = M.db.window
    if pos and pos.point then
        window:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    else
        window:SetPoint("CENTER")
    end
    tinsert(UISpecialFrames, "MarginFrame")
    window.panel = Panel.New(window)
    window.panel:SetPoint("TOPLEFT", 10, -28)
    window.panel:SetPoint("BOTTOMRIGHT", -8, 6)
end

function UI.Toggle()
    if not window then BuildWindow() end
    window:SetShown(not window:IsShown())
end

-- Addon compartment (the minimap's addon menu).
function Margin_OnCompartmentClick() UI.Toggle() end

-- Beside the profession window ---------------------------------------------------------------------------------------

local dock, sideTab

local function DockProfession()
    if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then return end
    local TS = C_TradeSkillUI
    for _, check in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
        if TS[check] then
            local ok, yes = pcall(TS[check])
            if ok and yes then return end
        end
    end
    local name = R.WindowProfession()
    local prof = name and M.Char().profs[name]
    if prof and (next(prof.recipes or {}) or not prof.scanned) then return name end
end

local function UpdateDock()
    if not dock then return end
    local name = DockProfession()
    local want = name ~= nil and M.db.dock
    sideTab:SetShown(name ~= nil and not M.db.dock)
    if want then
        if dock.panel.prof ~= name or dock.panel.key ~= M.CharKey() then dock.panel:SetSource(M.CharKey(), name) end
        dock:Show()
        if dock.SetTitle then dock:SetTitle("Margin: " .. name) end
    else
        dock:Hide()
    end
end

local function BuildDock()
    if dock or not ProfessionsFrame then return end
    dock = Window("MarginDock", DOCK_W, 400)
    dock:SetParent(ProfessionsFrame)
    dock:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 2, 0)
    dock:SetPoint("BOTTOMLEFT", ProfessionsFrame, "BOTTOMRIGHT", 2, 0)
    local close = dock.CloseButton or (dock.TitleContainer and dock.TitleContainer.CloseButton)
    if close then
        close:SetScript("OnClick", function()
            M.db.dock = false
            UpdateDock()
        end)
    end
    dock.panel = Panel.New(dock, { locked = true })
    dock.panel:SetPoint("TOPLEFT", 10, -28)
    dock.panel:SetPoint("BOTTOMRIGHT", -8, 6)

    -- Side tab on the profession window's edge, to bring the list back.
    sideTab = CreateFrame("Button", nil, ProfessionsFrame)
    sideTab:SetSize(36, 36)
    sideTab:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 0, -64)
    local bg = sideTab:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.04, 0.03, 0.9)
    for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
        { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
        local line = sideTab:CreateTexture(nil, "BORDER")
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        if edge[3] then line:SetWidth(edge[3]) else line:SetHeight(edge[4]) end
        line:SetColorTexture(0.42, 0.32, 0.19, 1) -- Forever rim
    end
    local icon = sideTab:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER", -2, 0)
    icon:SetTexture(ICON)
    sideTab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    sideTab:SetScript("OnClick", function()
        M.db.dock = true
        UpdateDock()
    end)
    sideTab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Margin", 1, 1, 1)
        GameTooltip:AddLine("What this profession can craft for the most profit.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    sideTab:SetScript("OnLeave", GameTooltip_Hide)
    sideTab:Hide()

    ProfessionsFrame:HookScript("OnShow", function() C_Timer.After(0, UpdateDock) end)
    ProfessionsFrame:HookScript("OnHide", function() dock:Hide() end)
end

local function HookProfessions()
    if ProfessionsFrame then
        BuildDock()
        UpdateDock()
    end
end

M.On("ADDON_LOADED", function(_, name)
    if name == "Blizzard_Professions" then HookProfessions() end
end)
M.OnReady(function()
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_Professions") then HookProfessions() end
end)
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_LIST_UPDATE" }) do
    M.On(event, function()
        if not dock then HookProfessions() end
        C_Timer.After(0.4, UpdateDock)
    end)
end
M.OnChanged(UpdateDock)

-- The auction house tab ---------------------------------------------------------------------------------------------

local ahTab

local function BuildAHTab()
    if ahTab or not AuctionHouseFrame then return end
    ahTab = CreateFrame("Frame", "MarginAHFrame", AuctionHouseFrame)
    ahTab:SetPoint("TOPLEFT", 4, -28)
    ahTab:SetPoint("BOTTOMRIGHT", -4, 27)
    ahTab.panel = Panel.New(ahTab)
    ahTab.panel:SetPoint("TOPLEFT", 62, -4)  -- clears the portrait in the auction house's corner
    ahTab.panel:SetPoint("BOTTOMRIGHT", -2, 2)
    LibAHTab:CreateTab("Margin", ahTab, "Margin", "Margin")
end

M.On("AUCTION_HOUSE_SHOW", function() C_Timer.After(0, BuildAHTab) end)

-- Tooltips ----------------------------------------------------------------------------------------------------------

local byOutput
M.OnChanged(function() byOutput = nil end)

local function AddLines(tooltip, itemID)
    if not (M.db and M.db.tooltip) or UI.inRowTooltip then return end
    byOutput = byOutput or R.ByOutput()
    local list = byOutput[itemID]
    if not list then return end
    local me = M.CharKey()
    tooltip:AddLine(" ")
    for i, entry in ipairs(list) do
        if i > 3 then break end
        local e = P.Evaluate(entry.recipe)
        local who = entry.key == me and entry.prof or (entry.prof .. ", " .. (entry.key:match("^[^-]+") or entry.key))
        local right
        if e.profit then
            right = (e.profit >= 0 and GREEN .. "+" or RED) .. "|r" .. M.Money(e.profit)
        else
            right = GREY .. "unknown|r"
        end
        tooltip:AddDoubleLine(BRONZE .. "Margin|r " .. GREY .. "(" .. who .. ")|r", right)
        if e.cost then
            tooltip:AddDoubleLine(GREY .. "  reagents per craft|r", M.Money(e.cost))
        end
    end
end

M.OnReady(function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
            local id = data and data.id
            if id == nil or (issecretvalue and issecretvalue(id)) or type(id) ~= "number" then return end
            AddLines(tooltip, id)
        end)
    end
end)

-- Item names arrive a moment after first asked for: redraw once they do.
local namesSoon = false
M.On("GET_ITEM_INFO_RECEIVED", function()
    if namesSoon then return end
    namesSoon = true
    C_Timer.After(0.5, function()
        namesSoon = false
        M.Changed()
    end)
end)
