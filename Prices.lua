-- Prices.lua: what a recipe costs to make and what it sells for, from Auctionator's price database.
-- Reagents cost the cheaper of Auctionator's vendor price (learned when you visit a vendor) and the last
-- auction price. Results sell for the last auction price, less the auction house's 5% cut; a result that
-- can't go on the auction house (soulbound) or has no auction price is valued at what a vendor pays for it.
local _, M = ...

local P = {}
M.Prices = P

local CALLER = "Margin"
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function API() return Auctionator and Auctionator.API and Auctionator.API.v1 end

local function Call(name, ...)
    local api = API()
    local fn = api and api[name]
    if not fn then return nil end
    local ok, value = pcall(fn, CALLER, ...)
    if ok then return value end
end

function P.Ready()
    return API() ~= nil and Auctionator.Database ~= nil
end

function P.Cut()
    return (Auctionator and Auctionator.Constants and Auctionator.Constants.AfterAHCut) or 0.95
end

-- Last auction price of one item. Gear goes through its link so Auctionator matches the item level.
function P.Auction(itemID)
    local _, link, _, _, _, _, _, _, equipLoc = GetItemInfo(itemID)
    if link and equipLoc and equipLoc ~= "" then
        local price = Call("GetAuctionPriceByItemLink", link)
        if price then return price end
    end
    return Call("GetAuctionPriceByItemID", itemID)
end

function P.Vendor(itemID)
    return Call("GetVendorPriceByItemID", itemID)
end

-- Days since Auctionator last saw the item listed (nil: never, or more than 21 days ago).
function P.Age(itemID)
    return Call("GetAuctionAgeByItemID", itemID)
end

-- How many were listed on the most recent day Auctionator scanned the item. Reads Auctionator's
-- database directly (there is no API for it), so it is only a hint and may be nil.
function P.Listed(itemID)
    local db = Auctionator and Auctionator.Database and Auctionator.Database.db
    local entry = db and db[tostring(itemID)]
    if type(entry) ~= "table" or type(entry.a) ~= "table" then return nil end
    local bestDay, count
    for day, n in pairs(entry.a) do
        local d = tonumber(day)
        if d and (not bestDay or d > bestDay) then bestDay, count = d, n end
    end
    return count
end

-- Unit cost of a reagent: price, and where it comes from ("vendor" or "ah"). nil when nothing is known.
function P.Reagent(itemID)
    local vendor, ah = P.Vendor(itemID), P.Auction(itemID)
    if vendor and (not ah or vendor <= ah) then return vendor, "vendor" end
    if ah then return ah, "ah" end
end

-- Full picture of one recipe. Returns a table:
--   cost (nil if any reagent has no price), partCost (what is known), missing (reagents without a price),
--   yield, ah (unit auction price), value (best sale for one craft), sale ("ah" | "vendor"),
--   profit, margin (profit / cost), age, listed, canMake (from bags), bound
function P.Evaluate(recipe)
    local e = { yield = (recipe.yMin + recipe.yMax) / 2, missing = {} }
    local cost = 0
    for _, mat in ipairs(recipe.re) do
        local unit = P.Reagent(mat[1])
        if unit then
            cost = cost + unit * mat[2]
        else
            e.missing[#e.missing + 1] = mat[1]
        end
    end
    e.partCost = cost
    if #e.missing == 0 then e.cost = cost end

    local out = recipe.out
    local bindType = select(14, GetItemInfo(out))
    local sellPrice = select(11, GetItemInfo(out)) or 0
    e.bound = bindType == 1 or bindType == 4
    e.ah = not e.bound and P.Auction(out) or nil
    local ahValue = e.ah and e.ah * e.yield * P.Cut()
    local vendorValue = sellPrice > 0 and sellPrice * e.yield or nil
    if ahValue and (not vendorValue or ahValue >= vendorValue) then
        e.value, e.sale = ahValue, "ah"
    elseif vendorValue then
        e.value, e.sale = vendorValue, "vendor"
    end
    if e.cost and e.value then
        e.profit = e.value - e.cost
        e.margin = e.cost > 0 and e.profit / e.cost or nil
    end
    e.age = e.ah and P.Age(out)
    e.listed = e.ah and P.Listed(out)

    local can = math.huge
    for _, mat in ipairs(recipe.re) do
        can = math.min(can, math.floor(M.BagsOnly(mat[1]) / mat[2]))
    end
    e.canMake = can == math.huge and 0 or can
    return e
end

-- Every recipe of one character, evaluated. profName limits it to one profession.
-- Rows: { key, prof, id, recipe, e }
function P.Rows(key, profName)
    local rows = {}
    local char = M.db.chars[key or M.CharKey()]
    for name, prof in pairs(char and char.profs or {}) do
        if not profName or profName == name then
            for recipeID, recipe in pairs(prof.recipes or {}) do
                rows[#rows + 1] = { key = key, prof = name, id = recipeID, recipe = recipe, e = P.Evaluate(recipe) }
            end
        end
    end
    return rows
end

-- Auctionator search for a recipe's result and reagents (works while its Shopping tab can run a search).
function P.Search(recipe)
    local api = API()
    if not (api and api.MultiSearchExact) then return false end
    local names = { M.ItemName(recipe.out) }
    for _, mat in ipairs(recipe.re) do names[#names + 1] = M.ItemName(mat[1]) end
    return pcall(api.MultiSearchExact, CALLER, names)
end

M.OnReady(function()
    local api = API()
    if api and api.RegisterForDBUpdate then
        pcall(api.RegisterForDBUpdate, CALLER, M.Changed)
    end
end)
M.On("MERCHANT_CLOSED", M.Changed)
M.On("BAG_UPDATE_DELAYED", M.Changed)
