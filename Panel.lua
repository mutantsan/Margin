-- Panel.lua: the profit list, as a widget any host can hold (the free window, the auction house tab).
-- A toolbar (which professions, search, filters), sortable column heads, rows, a scrollbar and a status line.
-- Columns that don't fit the panel's width drop out, least useful first.
local _, M = ...

local R, P = M.Recipes, M.Prices
local Panel = {}
M.Panel = Panel

local ROW_H = 20
local HEAD_H = 18
local TOOL_H = 26
local FOOT_H = 22
local BAR_W = 10
local WHEEL = 3

local GREEN, RED, GREY, GOLD, WHITE, BRONZE =
    "|cff20ff20", "|cffff4040", "|cff9d9d9d", "|cffffd100", "|cffffffff", "|cffc9a25a"

-- Skill-up color of a recipe (orange, yellow, green, grey), as the profession window shows it.
local DIFF = {
    [0] = { 1, 0.5, 0.25 },
    [1] = { 1, 1, 0 },
    [2] = { 0.25, 0.75, 0.25 },
    [3] = { 0.5, 0.5, 0.5 },
}

-- Columns: key, head, width, drop priority (higher drops first when narrow), right aligned, tooltip
local COLUMNS = {
    { key = "name", head = "Recipe", flex = true },
    { key = "can", head = "Can", width = 34, drop = 3, tip = "How many your bags have reagents for." },
    { key = "cost", head = "Cost", width = 74, drop = 1, tip = "Reagents for one craft: vendor price where "
        .. "Auctionator knows it and it's cheaper, else the last auction price." },
    { key = "value", head = "Sells", width = 74, drop = 4, tip = "One craft's result at its last auction "
        .. "price, less the 5% cut. Soulbound or unlisted results: what a vendor pays." },
    { key = "profit", head = "Profit", width = 78, tip = "Sells minus Cost, per craft." },
    { key = "margin", head = "%", width = 44, drop = 2, tip = "Profit as a share of what the reagents cost." },
    { key = "listed", head = "Listed", width = 42, drop = 5, tip = "How many were on the auction house at "
        .. "Auctionator's last scan of the item: more means more competition." },
}

-- Widgets -----------------------------------------------------------------------------------------------------------

local function Label(parent, text, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    fs:SetText(text or "")
    fs:SetWordWrap(false)
    return fs
end

local function Inset(parent)
    local ok, frame = pcall(CreateFrame, "Frame", nil, parent, "InsetFrameTemplate")
    if ok then return frame end
    return CreateFrame("Frame", nil, parent)
end

local function Check(parent, text, tip, get, set)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(22, 22)
    c.label = Label(c, text)
    c.label:SetPoint("LEFT", c, "RIGHT", 0, 1)
    c:SetHitRectInsets(0, -math.ceil(c.label:GetStringWidth()) - 4, 0, 0)
    c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text, 1, 1, 1)
        GameTooltip:AddLine(tip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", GameTooltip_Hide)
    c.Sync = function(self) self:SetChecked(get()) end
    c.width = 22 + c.label:GetStringWidth() + 10
    return c
end

local function InsertLink(link)
    if ChatEdit_InsertLink then return ChatEdit_InsertLink(link) end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then return ChatFrameUtil.InsertLink(link) end
end

local function HasTemplate(name)
    return C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo(name) ~= nil
end

function Panel.AHOpen()
    return AuctionHouseFrame and AuctionHouseFrame:IsShown() or false
end

-- Text --------------------------------------------------------------------------------------------------------------

local function ShortName(key)
    return key == M.CharKey() and "you" or (key:match("^[^-]+") or key)
end

local function Percent(margin)
    if not margin then return GREY .. "-|r" end
    local pct = margin * 100
    local color = pct > 0 and GREEN or (pct < 0 and RED or WHITE)
    if pct >= 1000 then return color .. ">999%|r" end
    return ("%s%d%%|r"):format(color, math.floor(pct + 0.5))
end

local function ProfitText(e)
    if not e.profit then
        if e.cost and not e.value then return GREY .. "no price|r" end
        return GREY .. "?|r"
    end
    local text = M.ShortMoney(e.profit)
    if e.profit > 0 then text = GREEN .. "+|r" .. text end
    if e.sale == "vendor" then text = text .. GREY .. " v|r" end
    if e.age and e.age >= M.db.staleDays then text = text .. GOLD .. "*|r" end
    return text
end

-- The row tooltip: the item, then how the numbers add up.
local function RowTooltip(row)
    local r = row.data
    if not r then return end
    local recipe, e = r.recipe, r.e
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    M.UI.inRowTooltip = true
    GameTooltip:SetItemByID(recipe.out)
    M.UI.inRowTooltip = false
    GameTooltip:AddLine(" ")
    local made = recipe.yMin == recipe.yMax and recipe.yMin or (recipe.yMin .. "-" .. recipe.yMax)
    GameTooltip:AddLine(("%s%s|r  %s(%s, makes %s)|r"):format(BRONZE, recipe.n or "", GREY, r.prof, made))
    for _, mat in ipairs(recipe.re) do
        local unit, source = P.Reagent(mat[1])
        local have = M.Have(mat[1])
        local haveColor = have >= mat[2] and GREEN or RED
        local right
        if unit then
            right = ("%s %s(%s)|r"):format(M.Money(unit * mat[2]), GREY, source == "vendor" and "vendor" or "AH")
        else
            right = RED .. "no price|r"
        end
        GameTooltip:AddDoubleLine(("%dx %s %s(have %d)|r"):format(mat[2], M.ItemLink(mat[1]), haveColor, have),
            right, 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Reagents", e.cost and M.Money(e.cost)
        or (M.Money(e.partCost) .. RED .. " + unpriced|r"), 1, 0.82, 0, 1, 1, 1)
    if e.sale == "ah" then
        GameTooltip:AddDoubleLine(("Sells (%s x %s, less 5%%)"):format(e.yield, M.Money(e.ah)),
            M.Money(e.value), 1, 0.82, 0, 1, 1, 1)
    elseif e.sale == "vendor" then
        GameTooltip:AddDoubleLine(e.bound and "Vendor (soulbound)" or "Vendor (no auction price)",
            M.Money(e.value), 1, 0.82, 0, 1, 1, 1)
    else
        GameTooltip:AddDoubleLine("Sells", "no price", 1, 0.82, 0, 1, 0.25, 0.25)
    end
    if e.profit then
        GameTooltip:AddDoubleLine("Profit per craft", M.Money(e.profit), 1, 0.82, 0,
            e.profit >= 0 and 0.13 or 1, e.profit >= 0 and 1 or 0.25, e.profit >= 0 and 0.13 or 0.25)
    end
    if e.ah then
        local age = e.age and (e.age == 0 and "today" or (e.age == 1 and "1 day ago" or (e.age .. " days ago")))
            or "over 3 weeks ago"
        local stale = e.age and e.age < M.db.staleDays
        GameTooltip:AddDoubleLine("Auction price seen", age, 0.6, 0.6, 0.6,
            stale and 0.6 or 1, stale and 0.6 or 0.82, stale and 0.6 or 0)
        if e.listed then GameTooltip:AddDoubleLine("Listed at that scan", e.listed, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6) end
    end
    GameTooltip:AddLine(" ")
    if r.key == M.CharKey() and ProfessionsFrame and ProfessionsFrame:IsShown() then
        GameTooltip:AddLine("Click: show the recipe", 0.5, 0.8, 1)
    end
    GameTooltip:AddLine("Shift-click: link the item", 0.5, 0.8, 1)
    if Panel.AHOpen() then GameTooltip:AddLine("Right-click: search it and its reagents on the AH", 0.5, 0.8, 1) end
    GameTooltip:Show()
end

-- Sorting -----------------------------------------------------------------------------------------------------------

local SORT = {
    name = function(r) return M.ItemName(r.recipe.out, r.recipe.n) end,
    can = function(r) return r.e.canMake end,
    cost = function(r) return r.e.cost end,
    value = function(r) return r.e.value end,
    profit = function(r) return r.e.profit end,
    margin = function(r) return r.e.margin end,
    listed = function(r) return r.e.listed end,
}

local function Sort(rows)
    local get, desc = SORT[M.db.sort] or SORT.profit, M.db.sortDesc
    for _, r in ipairs(rows) do r.sortValue = get(r) end
    table.sort(rows, function(a, b)
        local x, y = a.sortValue, b.sortValue
        if x == nil or y == nil then
            if x ~= nil then return true end   -- unknown values always go last
            if y ~= nil then return false end
            return a.id < b.id
        end
        if x == y then return a.id < b.id end
        if desc then return x > y end
        return x < y
    end)
end

-- The panel ---------------------------------------------------------------------------------------------------------

local PanelMixin = {}

-- Which recipes: key = character ("Name-Realm"), prof = profession name or nil for all.
function PanelMixin:SetSource(key, prof)
    self.key, self.prof = key or M.CharKey(), prof
    self.offset = 0
    self:Refresh()
end

function PanelMixin:SourceText()
    local text = self.prof or "All professions"
    if self.key ~= M.CharKey() then text = text .. GREY .. " (" .. ShortName(self.key) .. ")|r" end
    return text
end

function PanelMixin:BuildMenu(root)
    for _, key in ipairs(R.Characters()) do
        if key ~= M.CharKey() or #R.Characters() > 1 then
            root:CreateTitle(key == M.CharKey() and "This character" or (key:match("^[^-]+") or key))
        end
        root:CreateRadio("All professions", function() return self.key == key and self.prof == nil end,
            function() self:SetSource(key, nil) end)
        for _, prof in ipairs(R.Professions(key)) do
            local text = prof.name
            if not next(prof.recipes or {}) then text = text .. GREY .. " (not read yet)|r" end
            root:CreateRadio(text, function() return self.key == key and self.prof == prof.name end,
                function() self:SetSource(key, prof.name) end)
        end
    end
end

function PanelMixin:MakeChooser()
    local panel = self
    if HasTemplate("WowStyle1DropdownTemplate") then
        local ok, dd = pcall(CreateFrame, "DropdownButton", nil, self, "WowStyle1DropdownTemplate")
        if ok and dd and dd.SetupMenu then
            dd:SetWidth(170)
            dd:SetupMenu(function(_, root) panel:BuildMenu(root) end)
            function dd:ShowChoice()
                if self.OverrideText then self:OverrideText(panel:SourceText())
                elseif self.GenerateMenu then self:GenerateMenu() end
            end
            return dd
        end
    end
    -- Without the modern dropdown: click for the next profession.
    local b = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
    b:SetSize(170, 22)
    b:SetScript("OnClick", function()
        local profs = R.Professions(panel.key)
        local nextProf
        if panel.prof == nil then nextProf = profs[1] and profs[1].name
        else
            for i, p in ipairs(profs) do
                if p.name == panel.prof then nextProf = profs[i + 1] and profs[i + 1].name end
            end
        end
        panel:SetSource(panel.key, nextProf)
    end)
    function b:ShowChoice() self:SetText(panel:SourceText()) end
    return b
end

function PanelMixin:BuildToolbar(locked)
    local x = 0
    if not locked then
        self.chooser = self:MakeChooser()
        self.chooser:SetPoint("TOPLEFT", 2, -2)
        x = 178
    else
        self.title = Label(self, "", "GameFontNormal")
        self.title:SetPoint("TOPLEFT", 6, -6)
    end

    local ok, search = pcall(CreateFrame, "EditBox", nil, self, "SearchBoxTemplate")
    if not ok then search = CreateFrame("EditBox", nil, self, "InputBoxTemplate") end
    search:SetSize(locked and 120 or 150, 20)
    search:SetAutoFocus(false)
    search:HookScript("OnTextChanged", function() self.offset = 0 self:Refresh() end)
    search:HookScript("OnEnterPressed", search.ClearFocus)
    if search.Instructions then search.Instructions:SetText("Search") end
    self.search = search

    self.priced = Check(self, "Priced", "Hide recipes whose cost or sale price isn't known.",
        function() return M.db.hideUnpriced end,
        function(v) M.db.hideUnpriced = v self:Refresh() end)
    self.canMake = Check(self, "In bags", "Only recipes your bags hold the reagents for.",
        function() return M.db.onlyCanMake end,
        function(v) M.db.onlyCanMake = v self:Refresh() end)

    self.canMake:SetPoint("TOPRIGHT", -self.canMake.width + 22, -2)
    self.priced:SetPoint("RIGHT", self.canMake, "LEFT", -self.priced.width + 22, 0)
    if locked then
        search:SetPoint("RIGHT", self.priced, "LEFT", -10, 0)
        self.title:SetPoint("RIGHT", search, "LEFT", -8, 0)
    else
        search:SetPoint("TOPLEFT", x + 8, -3)
    end
end

function PanelMixin:BuildHeader()
    local head = CreateFrame("Frame", nil, self.inset)
    head:SetHeight(HEAD_H)
    head:SetPoint("TOPLEFT", 4, -4)
    head:SetPoint("TOPRIGHT", -(BAR_W + 6), -4)
    self.head = head
    self.heads = {}
    for _, col in ipairs(COLUMNS) do
        local b = CreateFrame("Button", nil, head)
        b:SetHeight(HEAD_H)
        b.text = Label(b, col.head, "GameFontNormalSmall")
        b.text:SetAllPoints()
        b.text:SetJustifyH(col.flex and "LEFT" or "RIGHT")
        b.col = col
        b:SetScript("OnClick", function()
            if M.db.sort == col.key then M.db.sortDesc = not M.db.sortDesc
            else M.db.sort, M.db.sortDesc = col.key, col.key ~= "name" end
            self:Refresh()
        end)
        b:SetScript("OnEnter", function()
            GameTooltip:SetOwner(b, "ANCHOR_TOP")
            GameTooltip:SetText(col.head == "%" and "Margin" or col.head, 1, 1, 1)
            if col.tip then GameTooltip:AddLine(col.tip, nil, nil, nil, true) end
            GameTooltip:AddLine("Click to sort.", 0.5, 0.8, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        self.heads[col.key] = b
    end
    local line = self.inset:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -1)
    line:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -1)
    line:SetColorTexture(0.79, 0.64, 0.35, 0.35)
end

function PanelMixin:BuildBar()
    local bar = CreateFrame("Slider", nil, self.inset)
    bar:SetPoint("TOPRIGHT", -4, -(HEAD_H + 8))
    bar:SetPoint("BOTTOMRIGHT", -4, 4)
    bar:SetWidth(BAR_W)
    bar:SetOrientation("VERTICAL")
    bar:SetValueStep(1)
    if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0, 0, 0, 0.4)
    bar.thumb = bar:CreateTexture(nil, "OVERLAY")
    bar.thumb:SetColorTexture(0.79, 0.64, 0.35, 0.85)
    bar.thumb:SetSize(BAR_W - 2, 30)
    bar:SetThumbTexture(bar.thumb)
    bar:SetScript("OnValueChanged", function(b, value)
        if b.syncing then return end
        local new = math.floor(value + 0.5)
        if new ~= self.offset then
            self.offset = new
            self:Paint()
        end
    end)
    bar:Hide()
    self.bar = bar
    self.inset:EnableMouseWheel(true)
    self.inset:SetScript("OnMouseWheel", function(_, delta)
        self.offset = self.offset - delta * WHEEL
        self:Paint()
    end)
end

function PanelMixin:Row(i)
    local row = self.rowFrames[i]
    if row then return row end
    row = CreateFrame("Button", nil, self.inset)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 4, -(HEAD_H + 6) - (i - 1) * ROW_H)
    row:SetPoint("RIGHT", self.head, "RIGHT")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.035 or 0)
    row.diff = row:CreateTexture(nil, "ARTWORK")
    row.diff:SetSize(2, ROW_H - 4)
    row.diff:SetPoint("LEFT", 0, 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H - 4, ROW_H - 4)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.cells = {}
    for _, col in ipairs(COLUMNS) do
        local fs = Label(row, "", col.key == "name" and "GameFontHighlight" or "GameFontHighlightSmall")
        fs:SetJustifyH(col.flex and "LEFT" or "RIGHT")
        row.cells[col.key] = fs
    end
    row:SetScript("OnEnter", RowTooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(b, button)
        local r = b.data
        if not r then return end
        if IsModifiedClick("CHATLINK") or IsShiftKeyDown() then
            local _, link = (C_Item and C_Item.GetItemInfo or GetItemInfo)(r.recipe.out)
            if link then InsertLink(link) end
        elseif button == "RightButton" then
            if not Panel.AHOpen() then return M.Print("open the auction house to search for it.") end
            if not P.Search(r.recipe) then M.Print("Auctionator couldn't start the search.") end
        elseif r.key == M.CharKey() then
            R.Select(r.id)
        end
    end)
    self.rowFrames[i] = row
    self:LayoutRow(row)
    return row
end

-- Lays out the column heads and every row for the current width.
function PanelMixin:Layout()
    local width = self.head:GetWidth()
    if not width or width <= 0 then return end
    local shown = {}
    for _, col in ipairs(COLUMNS) do shown[col.key] = true end
    local function Needed()
        local w = 150 -- room the name column needs
        for _, col in ipairs(COLUMNS) do
            if shown[col.key] and col.width then w = w + col.width + 4 end
        end
        return w
    end
    for drop = 5, 1, -1 do
        if Needed() <= width then break end
        for _, col in ipairs(COLUMNS) do
            if col.drop == drop then shown[col.key] = false end
        end
    end
    self.shown = shown
    -- Heads right to left.
    local right = 0
    for i = #COLUMNS, 1, -1 do
        local col = COLUMNS[i]
        local b = self.heads[col.key]
        b:ClearAllPoints()
        b:SetShown(shown[col.key])
        if col.flex then
            b:SetPoint("LEFT", self.head, "LEFT", ROW_H + 2, 0)
            b:SetPoint("RIGHT", self.head, "RIGHT", -right - 6, 0)
        elseif shown[col.key] then
            b:SetWidth(col.width)
            b:SetPoint("RIGHT", self.head, "RIGHT", -right, 0)
            right = right + col.width + 4
        end
    end
    for _, row in ipairs(self.rowFrames) do self:LayoutRow(row) end
end

function PanelMixin:LayoutRow(row)
    for _, col in ipairs(COLUMNS) do
        local fs, b = row.cells[col.key], self.heads[col.key]
        fs:ClearAllPoints()
        fs:SetShown(b:IsShown())
        if b:IsShown() then
            fs:SetPoint("TOP", row, "TOP", 0, 0)
            fs:SetPoint("BOTTOM", row, "BOTTOM", 0, 0)
            fs:SetPoint("LEFT", b, "LEFT", 0, 0)
            fs:SetPoint("RIGHT", b, "RIGHT", 0, 0)
        end
    end
end

function PanelMixin:Filter(all)
    local text = strtrim(self.search:GetText() or ""):lower()
    local rows = {}
    for _, r in ipairs(all) do
        local keep = true
        if M.db.hideUnpriced and not r.e.profit then keep = false end
        if keep and M.db.onlyCanMake and r.e.canMake < 1 then keep = false end
        if keep and text ~= "" then
            local name = M.ItemName(r.recipe.out, r.recipe.n):lower()
            keep = name:find(text, 1, true) or (r.recipe.n or ""):lower():find(text, 1, true)
        end
        if keep then rows[#rows + 1] = r end
    end
    return rows
end

-- What to tell the player when the list is empty or incomplete.
function PanelMixin:Hint(all)
    if not P.Ready() then return RED .. "Auctionator isn't loaded.|r" end
    local unread = {}
    for _, prof in ipairs(R.Professions(self.key)) do
        if (not self.prof or self.prof == prof.name) and not prof.scanned then unread[#unread + 1] = prof.name end
    end
    if #R.Professions(self.key) == 0 then
        return "No professions on this character yet."
    end
    if #unread > 0 then
        local who = self.key == M.CharKey() and "your" or (ShortName(self.key) .. "'s")
        return ("Open %s %s window once so Margin can read the recipes."):format(who, table.concat(unread, ", "))
    end
    if #all == 0 then return "None of these recipes make an item to sell." end
end

function PanelMixin:Refresh()
    if not self:IsVisible() then return end
    if self.chooser then self.chooser:ShowChoice() end
    if self.title then self.title:SetText(self.prof or "") end
    self.priced:Sync()
    self.canMake:Sync()
    for key, b in pairs(self.heads) do
        local arrow = M.db.sort == key and (M.db.sortDesc and " v" or " ^") or ""
        b.text:SetText(b.col.head .. arrow)
    end
    self.all = P.Rows(self.key, self.prof)
    local profs = {}
    for _, r in ipairs(self.all) do profs[r.prof] = true end
    self.multiProf = next(profs) ~= nil and next(profs, next(profs)) ~= nil
    self.rows = self:Filter(self.all)
    Sort(self.rows)
    self:Paint()
end

function PanelMixin:Paint()
    local rows = self.rows or {}
    self:Layout()
    local listH = self.inset:GetHeight() - HEAD_H - 10
    local visible = math.max(1, math.floor(listH / ROW_H))
    local maxOffset = math.max(0, #rows - visible)
    self.offset = math.max(0, math.min(self.offset or 0, maxOffset))
    local bar = self.bar
    bar.syncing = true
    bar:SetMinMaxValues(0, maxOffset)
    bar:SetValue(self.offset)
    bar.syncing = false
    bar:SetShown(maxOffset > 0)
    bar.thumb:SetHeight(math.max(24, bar:GetHeight() * visible / math.max(1, #rows)))

    for i = 1, math.max(visible, #self.rowFrames) do
        local row = self:Row(i)
        local r = i <= visible and rows[self.offset + i]
        row.data = r or nil
        row:SetShown(r and true or false)
        if r then
            local recipe, e = r.recipe, r.e
            row.icon:SetTexture(M.ItemIcon(recipe.out))
            local d = DIFF[recipe.diff or -1]
            row.diff:SetShown(d ~= nil and r.key == M.CharKey())
            if d then row.diff:SetColorTexture(d[1], d[2], d[3], 0.9) end
            local name = M.ItemQualityColor(recipe.out) .. M.ItemName(recipe.out, recipe.n) .. "|r"
            if recipe.yMax > 1 then name = name .. GREY .. " x" .. (e.yield == math.floor(e.yield)
                and e.yield or ("%.1f"):format(e.yield)) .. "|r" end
            if self.prof == nil and self.multiProf then name = name .. GREY .. "  " .. r.prof .. "|r" end
            local c = row.cells
            c.name:SetText(name)
            c.can:SetText(e.canMake > 0 and (WHITE .. e.canMake .. "|r") or (GREY .. "0|r"))
            c.cost:SetText(e.cost and M.ShortMoney(e.cost) or (GREY .. "?|r"))
            c.value:SetText(e.value and M.ShortMoney(e.value) or (GREY .. "?|r"))
            c.profit:SetText(ProfitText(e))
            c.margin:SetText(Percent(e.margin))
            c.listed:SetText(e.listed and (GREY .. e.listed .. "|r") or (GREY .. "-|r"))
            if row:IsMouseOver() and GameTooltip:GetOwner() == row then RowTooltip(row) end
        end
    end

    -- Status line.
    local hint = self:Hint(self.all or {})
    local profitable = 0
    for _, r in ipairs(self.all or {}) do
        if r.e.profit and r.e.profit > 0 then profitable = profitable + 1 end
    end
    self.empty:SetText(#rows == 0 and (hint or "Nothing matches.") or "")
    if #rows > 0 and hint then
        self.status:SetText(GOLD .. hint .. "|r")
    else
        self.status:SetText(("%d recipes, %s%d profitable|r.  %sv|r = vendor sale  %s*|r = price %d+ days old")
            :format(#(self.all or {}), GREEN, profitable, GREY, GOLD, M.db.staleDays))
    end
end

-- opts.locked: no profession chooser (the host sets the source, e.g. the open profession window).
function Panel.New(parent, opts)
    opts = opts or {}
    local self = CreateFrame("Frame", nil, parent)
    Mixin(self, PanelMixin)
    self.rowFrames = {}
    self.offset = 0
    self.key = M.CharKey()
    self.multiProf = true

    self:BuildToolbar(opts.locked)
    self.inset = Inset(self)
    self.inset:SetPoint("TOPLEFT", 0, -TOOL_H - 2)
    self.inset:SetPoint("BOTTOMRIGHT", 0, FOOT_H)
    self:BuildHeader()
    self:BuildBar()
    self.empty = Label(self.inset, "", "GameFontDisable")
    self.empty:SetPoint("CENTER", 0, -10)
    self.empty:SetWidth(300)
    self.empty:SetWordWrap(true)
    self.status = Label(self, "", "GameFontDisableSmall")
    self.status:SetPoint("BOTTOMLEFT", 4, 5)
    self.status:SetPoint("BOTTOMRIGHT", -4, 5)
    self.status:SetJustifyH("LEFT")

    self:SetScript("OnShow", function() self:Refresh() end)
    self.inset:SetScript("OnSizeChanged", function() if self:IsVisible() then self:Paint() end end)
    M.OnChanged(function() self:Refresh() end)
    return self
end
