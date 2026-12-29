local ADDON, ns = ...
local L = ns.L

local C_Item = C_Item
local ipairs, pairs, tinsert, tremove, lower, wipe, sort = ipairs, pairs, table.insert, table.remove, string.lower, wipe, table.sort

---------------------------------------------------------------------------
-- Item-Klassen (Enum.ItemClass mit Fallback-Zahlen)
---------------------------------------------------------------------------
local IC = (Enum and Enum.ItemClass) or {}
local CL = {
	CONSUMABLE = IC.Consumable or 0, CONTAINER = IC.Container or 1, WEAPON = IC.Weapon or 2,
	GEM = IC.Gem or 3, ARMOR = IC.Armor or 4, REAGENT = IC.Reagent or 5, TRADE = IC.Tradegoods or 7,
	ENHANCE = IC.ItemEnhancement or 8, RECIPE = IC.Recipe or 9, QUEST = IC.Questitem or 12,
	MISC = IC.Miscellaneous or 15, BATTLEPET = IC.Battlepet or 17, PROFESSION = IC.Profession or 19,
	HOUSING = IC.Housing,
}
ns.ITEMCLASS = CL

-- Unterklassen Verbrauchbares
local SUB_POTION, SUB_ELIXIR, SUB_FLASK, SUB_FOOD, SUB_ENHANCE, SUB_VANTUS = 1, 2, 3, 5, 6, 9
-- Unterklassen Sonstiges
local SUB_MISC_REAGENT, SUB_MISC_PET, SUB_MISC_MOUNT = 1, 2, 5

local HEARTH_IDS = {
	[6948] = true,    -- Ruhestein
	[140192] = true,  -- Dalaran-Ruhestein
	[110560] = true,  -- Garnisons-Ruhestein
	[141605] = true,  -- Flugmeisterpfeife
	[128353] = true,  -- Admiralskompass
}

local KEYSTONE_IDS = { [180653] = true, [158923] = true, [151086] = true, [138019] = true }

local function IsKeystone(id)
	if not id then return false end
	if KEYSTONE_IDS[id] then return true end
	if C_Item.IsItemKeystoneByID then
		local ok, res = pcall(C_Item.IsItemKeystoneByID, id)
		return ok and res and true or false
	end
	return false
end

local function IsToy(id)
	if not id or not C_ToyBox or not C_ToyBox.GetToyInfo then return false end
	return C_ToyBox.GetToyInfo(id) ~= nil
end

local function IsConsum(it, ...)
	if it.classID ~= CL.CONSUMABLE then return false end
	for i = 1, select("#", ...) do
		if it.subClassID == select(i, ...) then return true end
	end
	return false
end

---------------------------------------------------------------------------
-- Eingebaute Kategorien
---------------------------------------------------------------------------
local CATS = {
	NEW        = { name = L.CAT_NEW },
	FAV        = { name = L.CAT_FAV },
	JUNK       = { name = L.CAT_JUNK,       test = function(it) return it.quality == 0 and not it.noValue end },
	QUEST      = { name = L.CAT_QUEST,      test = function(it) return it.isQuest or it.classID == CL.QUEST end },
	KEYSTONE   = { name = L.CAT_KEYSTONE,   test = function(it) return IsKeystone(it.itemID) end },
	HEARTH     = { name = L.CAT_HEARTH,     test = function(it)
		if HEARTH_IDS[it.itemID] then return true end
		local n = lower(it.name or "")
		return n:find("hearthstone", 1, true) or n:find("ruhestein", 1, true)
	end },
	SETS       = { name = L.CAT_SETS,       section = "S_GEAR",    test = function(it) return it.equip and it.inSet end },
	WARBOUND   = { name = L.CAT_WARBOUND,   section = "S_GEAR",    test = function(it) return it.bindTag == "WuE" end },
	BOE        = { name = L.CAT_BOE,        section = "S_GEAR",    test = function(it) return it.bindTag == "BoE" end },
	WEAPON     = { name = L.CAT_WEAPON,     section = "S_GEAR",    test = function(it) return it.equip and it.classID == CL.WEAPON end },
	ARMOR      = { name = L.CAT_ARMOR,      section = "S_GEAR",    test = function(it) return it.equip end },
	POTION     = { name = L.CAT_POTION,     section = "S_CONSUM",  test = function(it) return IsConsum(it, SUB_POTION) end },
	FLASK      = { name = L.CAT_FLASK,      section = "S_CONSUM",  test = function(it) return IsConsum(it, SUB_FLASK, SUB_ELIXIR) end },
	FOOD       = { name = L.CAT_FOOD,       section = "S_CONSUM",  test = function(it) return IsConsum(it, SUB_FOOD) end },
	ENHANCE    = { name = L.CAT_ENHANCE,    section = "S_CONSUM",  test = function(it)
		return it.classID == CL.ENHANCE or IsConsum(it, SUB_ENHANCE, SUB_VANTUS)
	end },
	CONSUM     = { name = L.CAT_CONSUM,     section = "S_CONSUM",  test = function(it) return it.classID == CL.CONSUMABLE end },
	REAGENTS   = { name = L.CAT_REAGENTS,   section = "S_CRAFT",   test = function(it) return it.craftReagent end },
	-- wie Baganator: nur Blizzards Itemklasse "Handwerkswaren"; Klasse "Reagenz" und
	-- "Verschiedenes > Reagenz" (z. B. Tauschwährungen wie Ätzende Seele) landen in "Verschiedenes"
	TRADE      = { name = L.CAT_TRADE,      section = "S_CRAFT",   test = function(it) return it.classID == CL.TRADE end },
	GEM        = { name = L.CAT_GEM,        section = "S_CRAFT",   test = function(it) return it.classID == CL.GEM end },
	RECIPE     = { name = L.CAT_RECIPE,     section = "S_CRAFT",   test = function(it) return it.classID == CL.RECIPE end },
	PROFESSION = { name = L.CAT_PROFESSION, section = "S_CRAFT",   test = function(it) return it.classID == CL.PROFESSION end },
	PET        = { name = L.CAT_PET,        section = "S_COLLECT", test = function(it)
		return it.classID == CL.BATTLEPET or (it.classID == CL.MISC and it.subClassID == SUB_MISC_PET)
	end },
	MOUNT      = { name = L.CAT_MOUNT,      section = "S_COLLECT", test = function(it) return it.classID == CL.MISC and it.subClassID == SUB_MISC_MOUNT end },
	TOY        = { name = L.CAT_TOY,        section = "S_COLLECT", test = function(it) return IsToy(it.itemID) end },
	HOUSING    = { name = L.CAT_HOUSING,    section = "S_COLLECT", test = function(it) return CL.HOUSING ~= nil and it.classID == CL.HOUSING end },
	CONTAINER  = { name = L.CAT_CONTAINER,  test = function(it) return it.classID == CL.CONTAINER end },
	MISC       = { name = L.CAT_MISC,       test = function() return true end, fixed = true },
}
ns.CATS = CATS

-- Reihenfolge, in der die Regeln greifen (erste passende sichtbare gewinnt).
-- Ausgeblendete Kategorien werden übersprungen -> Items rutschen in die nächste passende.
local RULE_ORDER = {
	"JUNK", "QUEST", "KEYSTONE", "HEARTH", "PROFESSION", "PET", "MOUNT", "TOY", "HOUSING",
	"SETS", "WARBOUND", "BOE", "WEAPON", "ARMOR",
	"POTION", "FLASK", "FOOD", "ENHANCE", "CONSUM",
	"GEM", "RECIPE", "REAGENTS", "TRADE", "CONTAINER", "MISC",
}

local SECTIONS = {
	S_GEAR    = { name = L.SEC_GEAR },
	S_CONSUM  = { name = L.SEC_CONSUM },
	S_CRAFT   = { name = L.SEC_CRAFT },
	S_COLLECT = { name = L.SEC_COLLECT },
}
ns.SECTIONS = SECTIONS

-- Anzeige-Reihenfolge (Abschnitte + Kategorien in einer flachen Liste)
local DEFAULT_ORDER = {
	"NEW", "FAV", "HEARTH", "KEYSTONE", "QUEST",
	"S_GEAR", "SETS", "WARBOUND", "BOE", "WEAPON", "ARMOR",
	"S_CONSUM", "POTION", "FLASK", "FOOD", "ENHANCE", "CONSUM",
	"S_CRAFT", "REAGENTS", "TRADE", "GEM", "RECIPE", "PROFESSION",
	"S_COLLECT", "PET", "MOUNT", "TOY", "HOUSING",
	"CONTAINER", "MISC", "JUNK",
}

-- Reihenfolge der Plätze, wenn Ausrüstung nach Platz gruppiert wird
local SLOT_RANK = {}
for i, loc in ipairs({
	"INVTYPE_2HWEAPON", "INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_WEAPONOFFHAND",
	"INVTYPE_SHIELD", "INVTYPE_HOLDABLE", "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT",
	"INVTYPE_HEAD", "INVTYPE_NECK", "INVTYPE_SHOULDER", "INVTYPE_CLOAK", "INVTYPE_CHEST", "INVTYPE_ROBE",
	"INVTYPE_WRIST", "INVTYPE_HAND", "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET",
	"INVTYPE_FINGER", "INVTYPE_TRINKET", "INVTYPE_BODY", "INVTYPE_TABARD",
}) do SLOT_RANK[loc] = i end
-- Robe und Brust zusammenlegen
local SLOT_ALIAS = { INVTYPE_ROBE = "INVTYPE_CHEST" }

---------------------------------------------------------------------------
-- Suchsyntax (Suchfeld + eigene Kategorien)
--   Wörter      -> alle müssen passen (UND)
--   a|b         -> eines davon (ODER)
--   !wort       -> darf nicht passen
--   ilvl>600    -> Itemlevel-Vergleich (>, <, >=, <=, =)
--   #boe #wue #gebunden #plunder #quest #gear #set #neu #fav
--   #episch #selten #ungewöhnlich #legendär ...
--   #tränke     -> beliebiger Kategoriename
---------------------------------------------------------------------------
local QUALITY_WORDS = {
	poor = 0, schlecht = 0, common = 1, ["gewöhnlich"] = 1, uncommon = 2, ["ungewöhnlich"] = 2,
	rare = 3, selten = 3, epic = 4, episch = 4, legendary = 5, ["legendär"] = 5,
	artifact = 6, artefakt = 6, heirloom = 7, ["erbstück"] = 7,
}

local KEYWORDS = {
	boe = function(it) return it.bindTag == "BoE" end,
	wue = function(it) return it.bindTag == "WuE" end,
	bound = function(it) return it.isBound end,
	equip = function(it) return it.equip end,
	set = function(it) return it.inSet end,
	new = function(it) return it.isNew end,
	fav = function(it) return it.itemID and ns.db.favorites[it.itemID] and true or false end,
	junk = function(it) return it.quality == 0 end,
	quest = function(it) return it.isQuest or it.classID == CL.QUEST end,
	consumable = function(it) return it.classID == CL.CONSUMABLE end,
	crafting = function(it) return CATS.TRADE.test(it) or it.classID == CL.GEM or it.classID == CL.RECIPE end,
	toy = function(it) return IsToy(it.itemID) end,
	pet = function(it) return CATS.PET.test(it) end,
	mount = function(it) return CATS.MOUNT.test(it) end,
	keystone = function(it) return IsKeystone(it.itemID) end,
}
KEYWORDS.warbound, KEYWORDS.kriegsmeute = KEYWORDS.wue, KEYWORDS.wue
KEYWORDS.soulbound, KEYWORDS.gebunden = KEYWORDS.bound, KEYWORDS.bound
KEYWORDS.gear, KEYWORDS["ausrüstung"] = KEYWORDS.equip, KEYWORDS.equip
KEYWORDS.neu = KEYWORDS.new
KEYWORDS.plunder = KEYWORDS.junk
KEYWORDS.verbrauchbar = KEYWORDS.consumable
KEYWORDS.handwerk, KEYWORDS.reagent = KEYWORDS.crafting, KEYWORDS.crafting
KEYWORDS.spielzeug, KEYWORDS.haustier, KEYWORDS.reittier = KEYWORDS.toy, KEYWORDS.pet, KEYWORDS.mount
KEYWORDS["schlüsselstein"] = KEYWORDS.keystone
for word, q in pairs(QUALITY_WORDS) do
	if not KEYWORDS[word] then
		KEYWORDS[word] = function(it) return it.quality == q end
	end
end

local CMP = {
	[">"] = function(a, b) return a > b end, ["<"] = function(a, b) return a < b end,
	[">="] = function(a, b) return a >= b end, ["<="] = function(a, b) return a <= b end,
	["="] = function(a, b) return a == b end, ["=="] = function(a, b) return a == b end,
}

local function CompileAtom(a)
	local op, num = a:match("^i?lvl([<>=]=?)(%d+)$")
	if op and CMP[op] then
		local f, n = CMP[op], tonumber(num)
		return function(it) return it.ilvl ~= nil and f(it.ilvl, n) end
	end
	if a:sub(1, 1) == "#" then
		local kw = a:sub(2)
		if kw == "" then return function() return true end end
		if KEYWORDS[kw] then return KEYWORDS[kw] end
		return function(it) return it.catText ~= nil and it.catText:find(kw, 1, true) ~= nil end
	end
	return function(it) return it.search ~= nil and it.search:find(a, 1, true) ~= nil end
end

function ns.CompileQuery(text)
	text = lower(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" then return nil end
	local terms = {}
	for tok in text:gmatch("%S+") do
		local neg = false
		if tok:sub(1, 1) == "!" and #tok > 1 then
			neg, tok = true, tok:sub(2)
		end
		local alts = {}
		for alt in tok:gmatch("[^|]+") do alts[#alts + 1] = CompileAtom(alt) end
		if #alts > 0 then terms[#terms + 1] = { neg = neg, alts = alts } end
	end
	if #terms == 0 then return nil end
	return function(it)
		for _, t in ipairs(terms) do
			local hit = false
			for _, f in ipairs(t.alts) do
				if f(it) then hit = true break end
			end
			if hit == t.neg then return false end
		end
		return true
	end
end

---------------------------------------------------------------------------
-- Datenbank / Reihenfolge
---------------------------------------------------------------------------
local customFn = {}

function ns.IsCustom(key) return ns.db.custom[key] ~= nil end
function ns.IsSection(key) return SECTIONS[key] ~= nil end
function ns.ParentOf(key) return CATS[key] and CATS[key].section or nil end

function ns.CategoryName(key)
	if CATS[key] then return CATS[key].name end
	if SECTIONS[key] then return SECTIONS[key].name end
	local c = ns.db.custom[key]
	if c then return c.name end
	if key == "FREE" then return L.CAT_FREE end
	if key == "BAGS" then return L.CAT_BAGS end
	if key == "REAGENT" then return L.CAT_REAGENT end
	return key
end

function ns.CanHide(key)
	if key == "NEW" then return false end   -- "Neu" lässt sich nicht ausblenden
	return (CATS[key] and not CATS[key].fixed) or ns.db.custom[key] ~= nil
end

function ns.IsCategoryActive(key)
	if not (CATS[key] or ns.db.custom[key]) then return false end
	if key == "NEW" then return false end
	return not ns.db.hidden[key]
end

local function Known(key)
	return CATS[key] ~= nil or SECTIONS[key] ~= nil or ns.db.custom[key] ~= nil
end

local function IndexOf(list, v)
	for i, x in ipairs(list) do if x == v then return i end end
end

local function CompileCustom(key)
	local c = ns.db.custom[key]
	customFn[key] = c and ns.CompileQuery(c.query) or nil
end

-- fehlende Standard-Einträge ergänzen, unbekannte entfernen
local function ReconcileOrder()
	local db = ns.db
	local order = db.order
	for i = #order, 1, -1 do
		if not Known(order[i]) or IndexOf(order, order[i]) ~= i then tremove(order, i) end
	end
	for i, key in ipairs(DEFAULT_ORDER) do
		if not IndexOf(order, key) then
			local prev = DEFAULT_ORDER[i - 1]
			local pos = prev and IndexOf(order, prev)
			tinsert(order, pos and (pos + 1) or 1, key)
		end
	end
	for key in pairs(db.custom) do
		if not IndexOf(order, key) then
			tinsert(order, (IndexOf(order, "FAV") or 0) + 1, key)
		end
	end
end

function ns.InitCategories()
	local db, s = ns.db, ns.s
	db.hidden = db.hidden or {}
	db.assign = db.assign or {}
	db.custom = db.custom or {}
	db.customNext = db.customNext or 1
	db.order = db.order or {}

	-- Übernahme der alten Schalter aus 1.1.x
	if s.showSets == false then db.hidden.SETS = true end
	s.showNew, s.showSets = nil, nil
	db.hidden.NEW = nil   -- früher ausgeblendetes "Neu" wieder anzeigen

	ReconcileOrder()
	for key in pairs(db.custom) do CompileCustom(key) end
end

function ns.ResetCategories()
	wipe(ns.db.order)
	wipe(ns.db.hidden)
	ReconcileOrder()
	ns.RequestUpdate(true)
end

---------------------------------------------------------------------------
-- Einordnen
---------------------------------------------------------------------------
local function SubLabel(it)
	local mode = ns.s.gearGroup
	if mode == "slot" then
		local loc = SLOT_ALIAS[it.equipLoc] or it.equipLoc
		local label = loc and _G[loc]
		if not label or label == "" then label = it.subType or "?" end
		return label, SLOT_RANK[loc] or 99
	elseif mode == "type" then
		local label = it.subType
		if not label or label == "" then label = "?" end
		return label, 0
	end
end

-- Liefert: Kategorie-Schlüssel, optional Untergruppen-Label + Rang
function ns.Categorize(it)
	local db = ns.db
	local hidden = db.hidden

	local builtin = "MISC"
	for _, key in ipairs(RULE_ORDER) do
		if (key == "MISC" or not hidden[key]) and CATS[key].test(it) then
			builtin = key
			break
		end
	end
	it.catText = lower(CATS[builtin].name)

	local key = builtin
	local assigned = it.itemID and db.assign[it.itemID]
	if assigned and ns.IsCategoryActive(assigned) then
		key = assigned
	elseif it.itemID and db.favorites[it.itemID] and not hidden.FAV then
		key = "FAV"
	elseif it.isNew and not hidden.NEW then
		key = "NEW"
	else
		for _, k in ipairs(db.order) do
			local f = customFn[k]
			if f and not hidden[k] and f(it) then
				key = k
				break
			end
		end
	end

	if key ~= builtin then
		it.catText = it.catText .. " " .. lower(ns.CategoryName(key))
	end

	if (key == "WEAPON" or key == "ARMOR") and ns.s.gearGroup ~= "none" then
		return key, SubLabel(it)
	end
	return key
end

---------------------------------------------------------------------------
-- Anzeige-Reihenfolge
--   liefert flache Liste { key=, isSection=, parent= }
---------------------------------------------------------------------------
function ns.LayoutOrder()
	local order = ns.db.order
	local out = {}
	if not ns.s.showSections then
		for _, k in ipairs(order) do
			if not SECTIONS[k] then out[#out + 1] = { key = k } end
		end
		return out
	end
	for _, k in ipairs(order) do
		if ns.ParentOf(k) == nil then
			if SECTIONS[k] then
				out[#out + 1] = { key = k, isSection = true }
				for _, c in ipairs(order) do
					if ns.ParentOf(c) == k then out[#out + 1] = { key = c, parent = k } end
				end
			else
				out[#out + 1] = { key = k }
			end
		end
	end
	return out
end

function ns.MoveCategory(key, dir)
	local order = ns.db.order
	local flat = not ns.s.showSections
	local function P(k) if flat then return nil end return ns.ParentOf(k) end
	local parent = P(key)
	local sib = {}
	for i, k in ipairs(order) do
		if P(k) == parent and not (flat and SECTIONS[k]) then
			sib[#sib + 1] = i
		end
	end
	for n, i in ipairs(sib) do
		if order[i] == key then
			local j = sib[n + dir]
			if j then
				order[i], order[j] = order[j], order[i]
				ns.RequestUpdate(true)
			end
			return
		end
	end
end

function ns.SetHidden(key, hide)
	if not ns.CanHide(key) and key ~= "FAV" then return end
	ns.db.hidden[key] = hide and true or nil
	ns.RequestUpdate(true)
end

---------------------------------------------------------------------------
-- Eigene Kategorien
---------------------------------------------------------------------------
function ns.CreateCustom(name, query)
	local db = ns.db
	name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then return end
	local key = "C" .. db.customNext
	db.customNext = db.customNext + 1
	db.custom[key] = { name = name, query = query or "" }
	-- hinter die letzte eigene Kategorie bzw. hinter Favoriten
	local pos = IndexOf(db.order, "FAV") or 0
	for i, k in ipairs(db.order) do
		if db.custom[k] and k ~= key then pos = i end
	end
	tinsert(db.order, pos + 1, key)
	CompileCustom(key)
	ns.RequestUpdate(true)
	return key
end

function ns.SetCustomQuery(key, query)
	local c = ns.db.custom[key]
	if not c then return end
	c.query = query or ""
	CompileCustom(key)
	ns.RequestUpdate(true)
end

function ns.RenameCustom(key, name)
	local c = ns.db.custom[key]
	name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if not c or name == "" then return end
	c.name = name
	ns.RequestUpdate(true)
end

function ns.DeleteCustom(key)
	local db = ns.db
	if not db.custom[key] then return end
	db.custom[key] = nil
	customFn[key] = nil
	db.hidden[key] = nil
	db.collapsed[key] = nil
	local i = IndexOf(db.order, key)
	if i then tremove(db.order, i) end
	for id, k in pairs(db.assign) do
		if k == key then db.assign[id] = nil end
	end
	ns.RequestUpdate(true)
end

---------------------------------------------------------------------------
-- Manuelle Zuordnung (Item auf Überschrift legen)
---------------------------------------------------------------------------
function ns.AssignItem(itemID, key)
	if not itemID or not key or key == "NEW" or key == "FREE" then return end
	local db = ns.db
	if key == "FAV" then
		db.favorites[itemID] = true
		db.assign[itemID] = nil
	else
		db.assign[itemID] = key
		db.favorites[itemID] = nil
	end
	local link = select(2, C_Item.GetItemInfo(itemID)) or ("item:" .. itemID)
	ns.Print(L.MSG_ASSIGNED:format(link, ns.CategoryName(key)))
	ns.RequestUpdate(true)
end

function ns.AssignedCount(key)
	local n = 0
	for _, k in pairs(ns.db.assign) do
		if k == key then n = n + 1 end
	end
	if key == "FAV" then
		for _ in pairs(ns.db.favorites) do n = n + 1 end
	end
	return n
end

function ns.ClearAssigned(key)
	local db = ns.db
	for id, k in pairs(db.assign) do
		if k == key then db.assign[id] = nil end
	end
	if key == "FAV" then wipe(db.favorites) end
	ns.RequestUpdate(true)
end

function ns.UnassignItem(itemID)
	if not itemID then return end
	ns.db.assign[itemID] = nil
	ns.db.favorites[itemID] = nil
	ns.RequestUpdate(true)
end

---------------------------------------------------------------------------
-- Trennung nach Erweiterung
---------------------------------------------------------------------------
local SPLIT_NEVER = { NEW = true, FAV = true, JUNK = true, HEARTH = true, KEYSTONE = true, QUEST = true, SETS = true }
local SPLIT_CRAFTING = {
	REAGENTS = true, TRADE = true, GEM = true, RECIPE = true, PROFESSION = true,
	POTION = true, FLASK = true, FOOD = true, ENHANCE = true, CONSUM = true,
}

function ns.ShouldSplitExpansion(key)
	local mode = ns.s.splitExpansion
	if mode == "off" or SPLIT_NEVER[key] then return false end
	if mode == "all" then return true end
	return SPLIT_CRAFTING[key] or false
end
