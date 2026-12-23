-- Recipes.lua: which professions you have, and the recipes you know in each.
-- Forever can't open a profession window from an addon, so recipes are read when you open the window yourself,
-- and kept per character in MarginDB.chars[key].profs[name]:
--   { name, icon, skill, max, scanned = time(), enchants = n,
--     recipes = { [recipeID] = { n = name, out = itemID, yMin, yMax, re = { { itemID, count } }, diff } } }
local _, M = ...

local R = {}
M.Recipes = R

local TS = C_TradeSkillUI

-- Professions -------------------------------------------------------------------------------------------------------

-- Skills with no recipe window: Herbalism, Skinning, Fishing, Archaeology. (Mining stays: it smelts.)
local GATHERING = { [182] = true, [393] = true, [356] = true, [794] = true }

-- What GetProfessions says you have right now: { { name, icon, skill, max } }
function R.Owned()
    local out = {}
    if not (GetProfessions and GetProfessionInfo) then return out end
    local slots = { GetProfessions() }
    for i = 1, select("#", GetProfessions()) do
        local index = slots[i]
        if index then
            local name, icon, skill, max, _, _, skillLine = GetProfessionInfo(index)
            if name and not GATHERING[skillLine] then
                out[#out + 1] = { name = name, icon = icon, skill = skill, max = max }
            end
        end
    end
    return out
end

-- Brings this character's profession list in line with the spellbook: new ones added, dropped ones removed,
-- skill levels updated.
function R.SyncOwned()
    if not M.db then return end
    local owned = R.Owned()
    if #owned == 0 then return end -- not loaded yet; never wipe on an empty answer
    local char = M.Char()
    local keep = {}
    for _, p in ipairs(owned) do
        keep[p.name] = true
        local prof = char.profs[p.name]
        if not prof then
            prof = { name = p.name, recipes = {} }
            char.profs[p.name] = prof
        end
        prof.icon, prof.skill, prof.max, prof.owned = p.icon, p.skill, p.max, true
    end
    -- Drop professions you unlearned. Windows that aren't a spellbook profession (say, Smelting) stay.
    for name, prof in pairs(char.profs) do
        if prof.owned and not keep[name] then char.profs[name] = nil end
    end
    M.Changed()
end

-- The profession window ---------------------------------------------------------------------------------------------

-- True when the open window shows your own profession (not a linked, guild or NPC one).
local function IsOwnWindow()
    if not (TS and TS.GetBaseProfessionInfo) then return false end
    if TS.IsTradeSkillReady and not TS.IsTradeSkillReady() then return false end
    if TS.IsDataSourceChanging and TS.IsDataSourceChanging() then return false end
    for _, check in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting", "IsRuneforging" }) do
        local fn = TS[check]
        if fn then
            local ok, yes = pcall(fn)
            if ok and yes then return false end
        end
    end
    return true
end

-- Name of the profession in the open window, if any.
function R.WindowProfession()
    if not (TS and TS.GetBaseProfessionInfo) then return end
    local ok, info = pcall(TS.GetBaseProfessionInfo)
    if not (ok and info) then return end
    return info.parentProfessionName or info.professionName, info
end

local BASIC = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic

local function Reagents(schematic)
    local re = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        local wanted = slot.required
        if wanted == nil then wanted = (BASIC == nil or slot.reagentType == nil or slot.reagentType == BASIC) end
        local first = slot.reagents and slot.reagents[1]
        if wanted and first and first.itemID and (slot.quantityRequired or 0) > 0 then
            re[#re + 1] = { first.itemID, slot.quantityRequired }
        end
    end
    return re
end

local announced = {}

local function Scan()
    if not M.db or not IsOwnWindow() then return end
    local name, info = R.WindowProfession()
    if not name or not TS.GetAllRecipeIDs then return end
    local ids = TS.GetAllRecipeIDs()
    if not ids or #ids == 0 then return end

    local char = M.Char()
    local prof = char.profs[name] or { name = name }
    char.profs[name] = prof
    prof.skill = info.skillLevel or prof.skill
    prof.max = info.maxSkillLevel or prof.max
    local recipes, count, enchants = {}, 0, 0
    for _, recipeID in ipairs(ids) do
        local r = TS.GetRecipeInfo(recipeID)
        if r and r.learned and not r.isDummyRecipe and not r.isGatheringRecipe and not r.isRecraft then
            local ok, s = pcall(TS.GetRecipeSchematic, recipeID, false)
            if ok and s then
                local out = s.outputItemID
                if out then
                    local re = Reagents(s)
                    if #re > 0 then
                        recipes[recipeID] = {
                            n = r.name, out = out, re = re, diff = r.relativeDifficulty,
                            yMin = math.max(1, s.quantityMin or 1), yMax = math.max(1, s.quantityMax or s.quantityMin or 1),
                        }
                        count = count + 1
                    end
                elseif r.isEnchantingRecipe then
                    enchants = enchants + 1
                end
            end
        end
    end
    if count == 0 and enchants == 0 then return end
    prof.recipes, prof.enchants, prof.scanned = recipes, enchants, time()
    if prof.icon == nil then
        for _, p in ipairs(R.Owned()) do
            if p.name == name then prof.icon = p.icon end
        end
    end
    if not announced[name] then
        announced[name] = true
        local extra = enchants > 0 and (" (%d enchants skipped: they make no item to sell)"):format(enchants) or ""
        M.Print(("read %d %s recipes%s."):format(count, name, extra))
    end
    M.Changed()
end

local scanSoon = false
local function ScanSoon()
    if scanSoon then return end
    scanSoon = true
    C_Timer.After(0.3, function()
        scanSoon = false
        Scan()
    end)
end

M.On("TRADE_SKILL_SHOW", ScanSoon)
M.On("TRADE_SKILL_LIST_UPDATE", ScanSoon)
M.On("TRADE_SKILL_DATA_SOURCE_CHANGED", ScanSoon)
M.On("NEW_RECIPE_LEARNED", ScanSoon)
M.On("SKILL_LINES_CHANGED", R.SyncOwned)
M.On("PLAYER_LOGIN", function() C_Timer.After(2, R.SyncOwned) end)

-- Reading -----------------------------------------------------------------------------------------------------------

-- Professions of a character, sorted by name. Includes ones whose window was never opened (no recipes yet).
function R.Professions(key)
    local char = M.db.chars[key or M.CharKey()]
    local out = {}
    for _, prof in pairs(char and char.profs or {}) do out[#out + 1] = prof end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Characters that know at least one recipe, this one first.
function R.Characters()
    local me, out = M.CharKey(), {}
    for key, char in pairs(M.db.chars) do
        local any = false
        for _, prof in pairs(char.profs or {}) do
            if next(prof.recipes or {}) then any = true break end
        end
        if any or key == me then out[#out + 1] = key end
    end
    table.sort(out, function(a, b)
        if (a == me) ~= (b == me) then return a == me end
        return a < b
    end)
    return out
end

-- Every recipe (of every character) that makes an item: [itemID] = { { key, prof, recipeID, recipe } }
function R.ByOutput()
    local out = {}
    for key, char in pairs(M.db.chars) do
        for name, prof in pairs(char.profs or {}) do
            for recipeID, recipe in pairs(prof.recipes or {}) do
                local list = out[recipe.out]
                if not list then list = {} out[recipe.out] = list end
                list[#list + 1] = { key = key, prof = name, id = recipeID, recipe = recipe }
            end
        end
    end
    return out
end

-- Opens the recipe in the profession window if that profession is the one showing.
function R.Select(recipeID)
    if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then return false end
    local page = ProfessionsFrame.CraftingPage
    local list = page and page.RecipeList
    local info = TS.GetRecipeInfo(recipeID)
    if list and list.SelectRecipe and info then
        if pcall(list.SelectRecipe, list, info, true) then return true end
    end
    if TS.OpenRecipe then return pcall(TS.OpenRecipe, recipeID) end
    return false
end
