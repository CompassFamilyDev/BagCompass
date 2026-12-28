local ADDON, ns = ...
local L = ns.L

ns.ADDON = ADDON
ns.TITLE = "BagCompass"

local PREFIX = "|cff4fc3f7BagCompass|r: "
function ns.Print(msg) print(PREFIX .. tostring(msg)) end

---------------------------------------------------------------------------
-- Container-IDs
---------------------------------------------------------------------------
local BI = (Enum and Enum.BagIndex) or {}
ns.REAGENT_BAG = BI.ReagentBag or 5
ns.BAGS = { BI.Backpack or 0, BI.Bag_1 or 1, BI.Bag_2 or 2, BI.Bag_3 or 3, BI.Bag_4 or 4, ns.REAGENT_BAG }

ns.BANK_BAGS, ns.WARBAND_BAGS = {}, {}
for i = 1, 12 do
	local b = BI["CharacterBankTab_" .. i]
	if b then ns.BANK_BAGS[#ns.BANK_BAGS + 1] = b end
end
if #ns.BANK_BAGS == 0 then
	-- alte Bank ohne Tabs (Fallback)
	ns.BANK_BAGS[1] = BI.Bank or -1
	for i = 1, 7 do
		local b = BI["BankBag_" .. i]
		if b then ns.BANK_BAGS[#ns.BANK_BAGS + 1] = b end
	end
	ns.LEGACY_BANK = true
end
for i = 1, 12 do
	local b = BI["AccountBankTab_" .. i]
	if b then ns.WARBAND_BAGS[#ns.WARBAND_BAGS + 1] = b end
end
ns.HAS_WARBAND = #ns.WARBAND_BAGS > 0

local BT = (Enum and Enum.BankType) or {}
ns.BANKTYPE_CHAR = BT.Character or 0
ns.BANKTYPE_ACCOUNT = BT.Account or 2

ns.IS_PLAYER_BAG, ns.IS_BANK_BAG, ns.IS_WARBAND_BAG = {}, {}, {}
for _, b in ipairs(ns.BAGS) do ns.IS_PLAYER_BAG[b] = true end
for _, b in ipairs(ns.BANK_BAGS) do ns.IS_BANK_BAG[b] = true end
for _, b in ipairs(ns.WARBAND_BAGS) do ns.IS_WARBAND_BAG[b] = true end

---------------------------------------------------------------------------
-- Einstellungen
---------------------------------------------------------------------------
ns.DEFAULTS = {
	-- Aussehen
	skin = "auto",            -- auto | modern | classic | elvui | ellesmere
	scale = 1,
	iconSize = 34,
	spacing = 25,
	bgAlpha = 97,             -- Hintergrund-Deckkraft in % (30 = halbtransparent)             -- Abstände in % (0 = eng, 100 = luftig)
	fontSize = 12,
	cornerTL = "level",       -- count | level | bind | fav | expac | set | junk | none
	cornerTR = "none",
	cornerMR = "none",        -- wie Baganator: Bindung nur im Tooltip
	cornerBL = "metacompass", -- frei für den Upgrade-Pfeil von MetaCompass
	cornerBR = "count",
	fontFace = "default",     -- default | friz | arial | skurri | morpheus | lsm:<Name>
	fontOutline = "OUTLINE",  -- OUTLINE | THICKOUTLINE | NONE
	greyJunk = true,
	qualityText = false,      -- Texte in Seltenheitsfarbe (wie Baganator: aus)

	-- Ansicht
	view = "category",        -- category | grid (eine große Tasche)
	bankView = "category",
	columns = 12,
	bankColumns = 16,
	gearGroup = "none",       -- none | slot | type
	splitExpansion = "all",   -- off | crafting | all
	groupSame = true,
	showSections = true,
	showBagBar = false,       -- wie Baganator: Taschenplätze per Knopf
	showBankBar = true,
	gridPerBag = false,       -- große Tasche: jede Tasche als eigener Block (wie BetterBags)
	replaceGuild = true,
	bankSource = "bank",      -- zuletzt gewählte Bankseite (bank | warband)
	menuScale = 100,          -- Kontextmenüs relativ zur Fensterskalierung      -- Blizzard-Gildenbank durch das BagCompass-Fenster ersetzen
	guildColumns = 14,
	guildView = "grid",

	-- Verhalten
	replaceBank = true,
	combatFreeze = true,
	sellJunk = true,
	sellByExpac = true,       -- Rechtsklick-Verkauf auf Erweiterungs-Label
	sellByCategory = false,   -- ... auf Kategorie-Überschrift (z. B. Waffen)
	sellBySection = false,    -- ... auf Oberkategorie (z. B. Ausrüstung)
	autoRepair = true,
	guildRepair = false,
	tooltipCounts = true,

	point = nil,
	bankPoint = nil,
}

local function ApplyDefaults(t, d)
	for k, v in pairs(d) do
		if t[k] == nil then t[k] = v end
	end
end

function ns.InitDB()
	BagCompassDB = BagCompassDB or {}
	local db = BagCompassDB
	db.settings = db.settings or {}
	ApplyDefaults(db.settings, ns.DEFAULTS)
	db.favorites = db.favorites or {}
	db.collapsed = db.collapsed or {}
	ns.db = db
	ns.s = db.settings
	-- 2.0.6: unten links ist für den MetaCompass-Pfeil reserviert
	if not db.mig206 then
		if db.settings.cornerBL == "bind" then db.settings.cornerBL = "metacompass" end
		if db.settings.cornerTR == "fav" then db.settings.cornerTR = "bind" end
		db.mig206 = true
	end
	-- 2.0.11: Bindung als kleiner Text mitte rechts
	if not db.mig2011 then
		if db.settings.cornerTR == "bind" or db.settings.cornerTR == "bindtext" then db.settings.cornerTR = "none" end
		db.settings.cornerMR = "bindtext"
		db.mig2011 = true
	end
	-- 1.3: "Neu" startet immer aufgeklappt (Zuklappen gilt nur bis zum Schließen der Taschen)
	if db.collapsed then db.collapsed.NEW = nil end
	-- 1.1: Menügröße neu definiert (100 % = kompakt)
	if not db.mig11m then
		db.settings.menuScale = 100
		db.mig11m = true
	end
	-- 1.1: Gildenbank einfach als Raster
	if not db.mig11g then
		db.settings.guildView = "grid"
		db.mig11g = true
	end
	-- 2.1.4: noch enger
	if not db.mig214 then
		if db.settings.spacing == 40 then db.settings.spacing = 25 end
		db.mig214 = true
	end
	-- 2.1.1: kompakter wie Baganator (alter Standard 37px -> 34px)
	if not db.mig211 then
		if db.settings.iconSize == 37 then db.settings.iconSize = 34 end
		db.mig211 = true
	end
	-- 2.0.12: wie Baganator – keine Bindung im Icon
	if not db.mig2012 then
		db.settings.cornerMR = "none"
		db.mig2012 = true
	end
end

function ns.Set(key, value)
	ns.s[key] = value
	ns.Fire("SETTING_CHANGED", key, value)
end

---------------------------------------------------------------------------
-- Kleine Ereignis-Verteilung (intern + WoW-Events)
---------------------------------------------------------------------------
local handlers = {}
local ev = CreateFrame("Frame")
ns.eventFrame = ev

function ns.On(event, fn)
	local list = handlers[event]
	if not list then
		list = {}
		handlers[event] = list
		if event == event:upper() and not event:find("^BC_") and event ~= "SETTING_CHANGED" and event ~= "DATA_CHANGED" then
			pcall(ev.RegisterEvent, ev, event)
		end
	end
	list[#list + 1] = fn
end

function ns.Fire(event, ...)
	local list = handlers[event]
	if not list then return end
	for i = 1, #list do list[i](...) end
end

ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		if ... == ADDON then
			ns.InitDB()
			ns.InitCategories()
			ns.InitData()
			self:UnregisterEvent("ADDON_LOADED")
		end
		return
	elseif event == "PLAYER_LOGIN" then
		ns.InitCharacter()
		ns.InitSkins()
		ns.CreateViews()
		ns.HookBlizzard()
		ns.InitFeatures()
		ns.InitSettings()
		ns.Print(L.MSG_LOADED)
	end
	ns.Fire(event, ...)
end)
