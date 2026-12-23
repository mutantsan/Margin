-- Core.lua: the namespace, saved settings, events, money and item helpers.
local ADDON, M = ...
_G.Margin = M

M.TAG = "|cffc9a25aMargin|r"
M.NAME = ADDON

local DEFAULTS = {
    chars = {},          -- ["Name-Realm"] = { class, profs = { [name] = profession } } (see Recipes.lua)
    sort = "profit",     -- column the list is sorted by
    sortDesc = true,
    hideUnpriced = false, -- hide recipes whose result has no auction price
    onlyCanMake = false,  -- only recipes your bags cover
    staleDays = 3,        -- prices older than this many days get a warning
    dock = true,          -- open beside the profession window
    tooltip = true,       -- profit line on crafted items' tooltips
    window = {},          -- saved position of the free window
}

local function Fill(db, defaults)
    for key, value in pairs(defaults) do
        if db[key] == nil then
            if type(value) == "table" then
                db[key] = {}
                Fill(db[key], value)
            else
                db[key] = value
            end
        end
    end
    return db
end

function M.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(M.TAG .. ": " .. tostring(msg))
end

-- Events: M.On(event, fn); several modules may listen to one event.
local events = CreateFrame("Frame")
local handlers = {}

function M.On(event, fn)
    if not handlers[event] then
        if not pcall(events.RegisterEvent, events, event) then return end
        handlers[event] = {}
    end
    local list = handlers[event]
    list[#list + 1] = fn
end

events:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do list[i](event, ...) end
end)

-- Ready callbacks run once the saved variables are in.
local ready = {}
function M.OnReady(fn) ready[#ready + 1] = fn end

M.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    MarginDB = Fill(type(MarginDB) == "table" and MarginDB or {}, DEFAULTS)
    M.db = MarginDB
    for i = 1, #ready do ready[i]() end
end)

-- Change listeners: anything that alters recipes or prices calls M.Changed(); the UI redraws once, shortly after.
local listeners, pending = {}, false
function M.OnChanged(fn) listeners[#listeners + 1] = fn end
function M.Changed()
    if pending then return end
    pending = true
    C_Timer.After(0.1, function()
        pending = false
        for i = 1, #listeners do listeners[i]() end
    end)
end

-- The character -----------------------------------------------------------------------------------------------------

function M.CharKey()
    local name = UnitName("player")
    local realm = GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName() or ""
    return name .. "-" .. realm
end

function M.Char(key)
    key = key or M.CharKey()
    local c = M.db.chars[key]
    if not c then
        c = { profs = {} }
        M.db.chars[key] = c
    end
    if key == M.CharKey() then c.class = select(2, UnitClass("player")) end
    return c
end

-- Money -------------------------------------------------------------------------------------------------------------

local CoinString = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString

function M.Money(copper)
    if not copper then return "|cff9d9d9d?|r" end
    copper = math.floor(copper + 0.5)
    if copper < 0 then return "|cffff4040-|r" .. CoinString(-copper) end
    return CoinString(copper)
end

-- Short form for narrow columns: 12g 34s, 5s 20c, 80c.
function M.ShortMoney(copper)
    if not copper then return "|cff9d9d9d?|r" end
    local neg = copper < 0
    copper = math.floor(math.abs(copper) + 0.5)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local text
    if g >= 100 then text = ("%d|cffffd100g|r"):format(g)
    elseif g > 0 then text = ("%d|cffffd100g|r %d|cffc7c7cfs|r"):format(g, s)
    elseif s > 0 then text = ("%d|cffc7c7cfs|r %d|cffeda55fc|r"):format(s, c)
    else text = ("%d|cffeda55fc|r"):format(c) end
    return neg and ("|cffff4040-|r" .. text) or text
end

-- Items -------------------------------------------------------------------------------------------------------------

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local RequestLoad = C_Item and C_Item.RequestLoadItemDataByID

function M.ItemName(id, fallback)
    local name = GetItemInfo(id)
    if not name and RequestLoad then RequestLoad(id) end
    return name or fallback or ("item " .. id)
end

function M.ItemLink(id, fallback)
    local _, link = GetItemInfo(id)
    if link then return link end
    if RequestLoad then RequestLoad(id) end
    return "|cff9d9d9d" .. (fallback or ("item " .. id)) .. "|r"
end

function M.ItemIcon(id)
    return select(5, GetItemInfoInstant(id)) or 134400
end

function M.ItemQualityColor(id)
    local quality = select(3, GetItemInfo(id))
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    return color and color.hex or "|cffffffff"
end

-- Bags, plus bank and reagent bank as far as the client remembers them.
function M.Have(id)
    local ok, n = pcall(GetItemCount, id, true, false, true)
    if ok and n then return n end
    return GetItemCount(id, true) or 0
end

function M.BagsOnly(id)
    return GetItemCount(id) or 0
end

-- Slash ------------------------------------------------------------------------------------------------------------

SLASH_MARGIN1 = "/margin"
SlashCmdList.MARGIN = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "forget" then
        M.db.chars[M.CharKey()] = nil
        M.Print("forgot this character's recipes. Open each profession window to learn them again.")
        return M.Changed()
    end
    if msg == "tooltip" then
        M.db.tooltip = not M.db.tooltip
        return M.Print("tooltip profit lines " .. (M.db.tooltip and "on" or "off") .. ".")
    end
    if msg == "help" then
        M.Print("/margin - the window. /margin tooltip - toggle tooltip lines. "
            .. "/margin forget - drop this character's learned recipes.")
        return
    end
    M.UI.Toggle()
end
