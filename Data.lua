local ADDON, ns = ...
local L = ns.L

-- Eigenes Sync-Modul: merkt sich Taschen, Bank, Kriegsmeutenbank, Ausrüstung
-- und Gold aller Charaktere. Grundlage für Charakteransicht + Tooltip-Zählung.

local C_Container, C_Item = C_Container, C_Item
local pairs, ipairs, wipe = pairs, ipairs, wipe

local WARBAND = "_warband"

---------------------------------------------------------------------------
-- Init
---------------------------------------------------------------------------
function ns.InitData()
	local db = ns.db
	db.chars = db.chars or {}
	db.warband = db.warband or {}
	db.warband.bags = db.warband.bags or {}
	db.guilds = db.guilds or {}
end

-- erst bei PLAYER_LOGIN: vorher kennt WoW den Realm oft noch nicht
function ns.InitCharacter()
	local db = ns.db
	local name, realm = UnitFullName("player")
	if not realm or realm == "" then realm = GetNormalizedRealmName() end
	if not realm or realm == "" then realm = (GetRealmName() or ""):gsub("[%s%-]", "") end
	name = name or UnitName("player") or "?"
	ns.charKey = name .. "-" .. realm

	-- kaputte Einträge ohne Realm aus 2.0.0 aufräumen
	local chars = db.chars
	for key, c in pairs(chars) do
		if key ~= ns.charKey and (not c.realm or c.realm == "" or key:sub(-1) == "-") then
			local nm = c.name or key:match("^(.-)%-")
			if nm == name then
				local mine = chars[ns.charKey]
				if not mine then
					chars[ns.charKey] = c
				elseif (not mine.bank or next(mine.bank) == nil) and c.bank and next(c.bank) then
					mine.bank, mine.bankTabs, mine.bankSeen = c.bank, c.bankTabs, c.bankSeen
				end
				chars[key] = nil
			else
				for k2, c2 in pairs(chars) do
					if k2 ~= key and c2.name == nm and c2.realm and c2.realm ~= "" then
						chars[key] = nil
						break
					end
				end
			end
		end
	end

	local c = chars[ns.charKey] or {}
	chars[ns.charKey] = c
	local _, classFile = UnitClass("player")
	c.name, c.realm, c.class = name, realm, classFile
	c.bags = c.bags or {}
	c.bank = c.bank or {}
	c.equipped = c.equipped or {}
	c.bankTabs = c.bankTabs or {}
	c.bagItems = c.bagItems or {}
end

function ns.MyChar() return ns.db.chars[ns.charKey] end

---------------------------------------------------------------------------
-- Snapshots
---------------------------------------------------------------------------
-- Bindung (BoE / Kriegsmeute bis zum Anlegen) beim Speichern merken,
-- damit gespeicherte Ansichten genauso einsortieren wie live
local function BindTag(bag, slot, info)
	if info.isBound or (info.quality or 0) < 2 then return nil end
	local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(info.itemID)
	local equip = classID == 2 or classID == 4 or (equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" and equipLoc ~= "INVTYPE_BAG")
	if not equip then return nil end
	local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
	if loc and loc:IsValid() and C_Item.IsBoundToAccountUntilEquip and C_Item.IsBoundToAccountUntilEquip(loc) then
		return "WuE"
	end
	return "BoE"
end

local function Snapshot(bag)
	local n = C_Container.GetContainerNumSlots(bag) or 0
	local t = { size = n, items = {} }
	for slot = 1, n do
		local info = C_Container.GetContainerItemInfo(bag, slot)
		if info and info.itemID then
			t.items[slot] = {
				i = info.itemID,
				l = info.hyperlink,
				c = info.stackCount or 1,
				q = info.quality,
				b = info.isBound or nil,
				t = BindTag(bag, slot, info),
			}
		end
	end
	return t
end

local function TabData(bankType)
	if not C_Bank or not C_Bank.FetchPurchasedBankTabData then return nil end
	local ok, tabs = pcall(C_Bank.FetchPurchasedBankTabData, bankType)
	if not ok or type(tabs) ~= "table" then return nil end
	local out = {}
	for _, t in ipairs(tabs) do
		if t.ID then out[t.ID] = { name = t.name, icon = t.icon } end
	end
	return out
end

local function CountKeys(t)
	local n = 0
	if t then for _ in pairs(t) do n = n + 1 end end
	return n
end

local function Changed()
	ns.summaryDirty = true
	ns.Fire("DATA_CHANGED")
end

local dirtyBags = {}

local function FlushBags()
	if not ns.charKey then return end
	local c = ns.MyChar()
	local changed = false
	for bag in pairs(dirtyBags) do
		if ns.IS_PLAYER_BAG[bag] then
			c.bags[bag] = Snapshot(bag)
			if bag > 0 and C_Container.ContainerIDToInventoryID then
				local inv = C_Container.ContainerIDToInventoryID(bag)
				c.bagItems[bag] = inv and GetInventoryItemID("player", inv) or nil
			end
			changed = true
		elseif ns.bankOpen and ns.IS_BANK_BAG[bag] then
			c.bank[bag] = Snapshot(bag)
			changed = true
		elseif ns.bankOpen and ns.IS_WARBAND_BAG[bag] then
			ns.db.warband.bags[bag] = Snapshot(bag)
			ns.db.warband.updated = time()
			changed = true
		end
	end
	wipe(dirtyBags)
	if changed then
		c.updated = time()
		Changed()
	end
end

function ns.SnapshotAllBags()
	for _, bag in ipairs(ns.BAGS) do dirtyBags[bag] = true end
	FlushBags()
end

function ns.SnapshotBank()
	if not ns.bankOpen then return end
	local c = ns.MyChar()
	local snaps, any = {}, false
	for _, bag in ipairs(ns.BANK_BAGS) do
		snaps[bag] = Snapshot(bag)
		if snaps[bag].size > 0 then any = true end
	end
	-- nur übernehmen, wenn WoW wirklich Bankplätze liefert
	local tabs = TabData(ns.BANKTYPE_CHAR)
	if any or (tabs and next(tabs) == nil) then
		if c.bankSeen and CountKeys(tabs) > CountKeys(c.bankTabs) then ns.Print(L.MSG_TAB_BOUGHT) end
		c.bank = snaps
		c.bankTabs = tabs or c.bankTabs
		c.bankSeen = time()
	end
	if ns.HAS_WARBAND then
		local w = ns.db.warband
		local any = false
		for _, bag in ipairs(ns.WARBAND_BAGS) do
			local snap = Snapshot(bag)
			if snap.size > 0 then any = true end
			w.bags[bag] = snap
		end
		if any then
			local wt = TabData(ns.BANKTYPE_ACCOUNT)
			if w.updated and CountKeys(wt) > CountKeys(w.tabs) then ns.Print(L.MSG_TAB_BOUGHT) end
			w.tabs = wt or w.tabs
			w.updated = time()
		end
		if C_Bank and C_Bank.FetchDepositedMoney then
			local ok, money = pcall(C_Bank.FetchDepositedMoney, ns.BANKTYPE_ACCOUNT)
			if ok and money then w.money = money end
		end
	end
	Changed()
end

local function SnapshotEquipped()
	local c = ns.MyChar()
	wipe(c.equipped)
	for slot = 1, 19 do
		local link = GetInventoryItemLink("player", slot)
		local id = GetInventoryItemID("player", slot)
		if id then c.equipped[slot] = { i = id, l = link, c = 1 } end
	end
	Changed()
end

local function SnapshotMeta()
	local c = ns.MyChar()
	c.money = GetMoney()
	c.level = UnitLevel("player")
	c.faction = UnitFactionGroup("player")
	local _, race = UnitRace("player")
	c.race = race
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local flushTimer
ns.On("BAG_UPDATE", function(bag)
	if bag then dirtyBags[bag] = true end
end)
ns.On("BAG_UPDATE_DELAYED", function()
	if flushTimer then return end
	flushTimer = C_Timer.NewTimer(0.3, function()
		flushTimer = nil
		FlushBags()
	end)
end)
ns.On("PLAYER_LOGIN", function()
	SnapshotMeta()
	C_Timer.After(2, function()
		ns.SnapshotAllBags()
		SnapshotEquipped()
	end)
end)
ns.On("PLAYER_MONEY", function()
	if not ns.charKey then return end
	ns.MyChar().money = GetMoney()
	Changed()
end)
ns.On("PLAYER_LEVEL_UP", function(level) if ns.charKey then ns.MyChar().level = level end end)
ns.On("PLAYER_EQUIPMENT_CHANGED", function()
	C_Timer.After(0.2, SnapshotEquipped)
end)
ns.On("BANKFRAME_OPENED", function()
	ns.bankOpen = true
	C_Timer.After(0.3, ns.SnapshotBank)
end)
ns.On("BANKFRAME_CLOSED", function()
	-- kein Snapshot hier: beim Schließen meldet WoW die Fächer schon als leer
	ns.bankOpen = false
end)
ns.On("PLAYERBANKSLOTS_CHANGED", function()
	if ns.LEGACY_BANK then dirtyBags[ns.BANK_BAGS[1]] = true end
end)
ns.On("ACCOUNT_MONEY", function()
	if C_Bank and C_Bank.FetchDepositedMoney then
		local ok, money = pcall(C_Bank.FetchDepositedMoney, ns.BANKTYPE_ACCOUNT)
		if ok and money then ns.db.warband.money = money; Changed() end
	end
end)
local function TabsChanged()
	if ns.bankOpen then C_Timer.After(0.3, ns.SnapshotBank) end
end
ns.On("BANK_TABS_CHANGED", TabsChanged)
ns.On("BANK_TAB_SETTINGS_UPDATED", TabsChanged)
ns.On("PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED", TabsChanged)
ns.On("BAG_CONTAINER_UPDATE", function()
	for _, bag in ipairs(ns.BAGS) do dirtyBags[bag] = true end
end)

---------------------------------------------------------------------------
-- Gildenbank
---------------------------------------------------------------------------
ns.GUILD_BAG_BASE = 1000                -- Fach n wird als "Tasche" 1000+n gespeichert
local GUILD_SLOTS = MAX_GUILDBANK_SLOTS_PER_TAB or 98

function ns.MyGuildKey()
	if not IsInGuild() then return nil end
	local name, _, _, realm = GetGuildInfo("player")
	if not name then return nil end
	realm = (realm and realm ~= "") and realm or (GetNormalizedRealmName() or "")
	return name .. "-" .. realm, name, realm
end

local function SnapshotGuildTab(g, tab)
	local name, icon, viewable = GetGuildBankTabInfo(tab)
	if not viewable then return false end
	local t = { size = GUILD_SLOTS, items = {}, name = name, icon = icon }
	local any = false
	for slot = 1, GUILD_SLOTS do
		local link = GetGuildBankItemLink(tab, slot)
		if link then
			local _, count, _, _, quality = GetGuildBankItemInfo(tab, slot)
			local id = C_Item.GetItemInfoInstant(link)
			if id then
				t.items[slot] = { i = id, l = link, c = count or 1, q = quality }
				any = true
			end
		end
	end
	-- leere Antworten nur übernehmen, wenn das Fach sicher geladen ist
	if any or ns.guildLoaded[tab] or tab == GetCurrentGuildBankTab() then
		g.bags[ns.GUILD_BAG_BASE + tab] = t
		return true
	end
	return false
end

function ns.SnapshotGuild()
	if not ns.guildBankOpen then return end
	local key, name, realm = ns.MyGuildKey()
	if not key then return end
	local guilds = ns.db.guilds
	local g = guilds[key] or { bags = {} }
	guilds[key] = g
	g.name, g.realm = name, realm
	g.bags = g.bags or {}
	g.numTabs = GetNumGuildBankTabs() or 0
	for bag in pairs(g.bags) do
		if bag - ns.GUILD_BAG_BASE > g.numTabs then g.bags[bag] = nil end
	end
	for tab = 1, g.numTabs do SnapshotGuildTab(g, tab) end
	g.money = GetGuildBankMoney and GetGuildBankMoney() or g.money
	g.updated = time()
	ns.MyChar().guild = key
	Changed()
end

ns.guildLoaded = {}
local guildTimer
local function QueueGuild()
	if guildTimer then return end
	guildTimer = C_Timer.NewTimer(0.3, function() guildTimer = nil; ns.SnapshotGuild() end)
end

-- Fächer nacheinander anfragen: der Server beantwortet schnelle Mehrfach-Anfragen nicht zuverlässig
local queue, pending, pendingTimer = {}, nil, nil
local function QueryNext()
	pending = nil
	if pendingTimer then pendingTimer:Cancel(); pendingTimer = nil end
	if not ns.guildBankOpen then wipe(queue); return end
	local tab = table.remove(queue, 1)
	if not tab then QueueGuild(); return end
	pending = tab
	QueryGuildBankTab(tab)
	pendingTimer = C_Timer.NewTimer(1.5, function()   -- keine Antwort: trotzdem weiter
		pendingTimer = nil
		if pending == tab then QueryNext() end
	end)
end

local function GuildOpened()
	if ns.guildBankOpen then return end   -- beide Events (Interaction + GUILDBANKFRAME_OPENED)
	ns.guildBankOpen = true
	wipe(ns.guildLoaded)
	wipe(queue)
	local cur = GetCurrentGuildBankTab and GetCurrentGuildBankTab()
	for tab = 1, (GetNumGuildBankTabs() or 0) do
		local _, _, viewable = GetGuildBankTabInfo(tab)
		if viewable then queue[#queue + 1] = tab end
	end
	-- das gerade gewählte Fach zuerst
	for i, tab in ipairs(queue) do
		if tab == cur then table.remove(queue, i); table.insert(queue, 1, tab); break end
	end
	QueryNext()
	ns.Fire("BC_GUILDBANK_OPENED")
end

local function GuildClosed()
	if not ns.guildBankOpen then return end
	ns.guildBankOpen = false
	wipe(queue)
	ns.Fire("BC_GUILDBANK_CLOSED")
end

-- ein Fach neu anfragen (z. B. nach Klick in der Fachleiste)
function ns.QueryGuildTab(tab)
	if not ns.guildBankOpen then return end
	if SetCurrentGuildBankTab then SetCurrentGuildBankTab(tab) end
	QueryGuildBankTab(tab)
end

local function SlotsChanged()
	if not ns.guildBankOpen then return end
	if pending then
		ns.guildLoaded[pending] = true
		QueryNext()
	end
	QueueGuild()
end

local GUILD_TYPE = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(t) if GUILD_TYPE and t == GUILD_TYPE then GuildOpened() end end)
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(t) if GUILD_TYPE and t == GUILD_TYPE then GuildClosed() end end)
ns.On("GUILDBANKFRAME_OPENED", GuildOpened)
ns.On("GUILDBANKFRAME_CLOSED", GuildClosed)
ns.On("GUILDBANKBAGSLOTS_CHANGED", SlotsChanged)
ns.On("GUILDBANK_UPDATE_TABS", function() if ns.guildBankOpen then QueueGuild() end end)
ns.On("GUILDBANK_UPDATE_MONEY", function() if ns.guildBankOpen then QueueGuild() end end)

function ns.GetGuilds()
	local list = {}
	for key, g in pairs(ns.db.guilds) do list[#list + 1] = { key = key, g = g } end
	table.sort(list, function(a, b) return (a.g.name or a.key) < (b.g.name or b.key) end)
	return list
end

function ns.DeleteGuild(key)
	if not key then return end
	ns.db.guilds[key] = nil
	for _, c in pairs(ns.db.chars) do
		if c.guild == key then c.guild = nil end
	end
	ns.Print(L.MSG_GUILD_DELETED:format(key))
	Changed()
end

function ns.GuildContainers(key)
	local g = key and ns.db.guilds[key]
	local list = {}
	for tab = 1, (g and g.numTabs or 0) do list[#list + 1] = ns.GUILD_BAG_BASE + tab end
	return list
end

---------------------------------------------------------------------------
-- Abfragen
---------------------------------------------------------------------------
-- Container-Daten einer Quelle: "bags" | "bank" | "warband"
function ns.GetStored(charKey, source)
	if source == "warband" then return ns.db.warband.bags end
	if source == "guild" then
		local g = ns.db.guilds[charKey]
		return g and g.bags
	end
	local c = ns.db.chars[charKey]
	if not c then return nil end
	if source == "bank" then return c.bank end
	return c.bags
end

function ns.GetTabInfo(charKey, source)
	if source == "warband" then return ns.db.warband.tabs end
	if source == "guild" then
		local g = ns.db.guilds[charKey]
		local out = {}
		if g and g.bags then
			for bag, t in pairs(g.bags) do out[bag] = { name = t.name, icon = t.icon } end
		end
		return out
	end
	local c = ns.db.chars[charKey]
	return c and c.bankTabs
end

function ns.ClassColored(c, withRealm)
	local name = c.name or "?"
	if c.class and C_ClassColor and C_ClassColor.GetClassColor then
		local col = C_ClassColor.GetClassColor(c.class)
		if col then name = col:WrapTextInColorCode(name) end
	end
	if withRealm and c.realm and c.realm ~= "" and c.realm ~= ns.MyChar().realm then
		name = name .. "|cff888888-" .. c.realm .. "|r"
	end
	return name
end

-- Sortiert: aktueller Char, dann gleicher Realm, dann Name
function ns.GetCharacters()
	local list, myRealm = {}, ns.MyChar().realm
	for key, c in pairs(ns.db.chars) do
		list[#list + 1] = { key = key, c = c }
	end
	table.sort(list, function(a, b)
		if (a.key == ns.charKey) ~= (b.key == ns.charKey) then return a.key == ns.charKey end
		local ra, rb = a.c.realm == myRealm, b.c.realm == myRealm
		if ra ~= rb then return ra end
		if (a.c.realm or "") ~= (b.c.realm or "") then return (a.c.realm or "") < (b.c.realm or "") end
		return (a.c.name or "") < (b.c.name or "")
	end)
	return list
end

function ns.DeleteCharacter(key)
	if not key or key == ns.charKey then return end
	ns.db.chars[key] = nil
	ns.Print(L.MSG_CHAR_DELETED:format(key))
	Changed()
end

function ns.TotalGold()
	local sum = 0
	for _, c in pairs(ns.db.chars) do sum = sum + (c.money or 0) end
	return sum + (ns.db.warband.money or 0)
end

---------------------------------------------------------------------------
-- Zusammenfassung für Tooltips
---------------------------------------------------------------------------
local summary = {}
ns.summaryDirty = true

local function AddContainers(key, field, containers)
	if not containers then return end
	for _, bagData in pairs(containers) do
		if type(bagData) == "table" and bagData.items then
			for _, rec in pairs(bagData.items) do
				local e = summary[rec.i]
				if not e then e = {}; summary[rec.i] = e end
				local ce = e[key]
				if not ce then ce = { bags = 0, bank = 0, equip = 0, warband = 0, guild = 0 }; e[key] = ce end
				ce[field] = ce[field] + (rec.c or 1)
			end
		end
	end
end

local function Rebuild()
	wipe(summary)
	for key, c in pairs(ns.db.chars) do
		AddContainers(key, "bags", c.bags)
		AddContainers(key, "bank", c.bank)
		if c.equipped then
			for _, rec in pairs(c.equipped) do
				local e = summary[rec.i]
				if not e then e = {}; summary[rec.i] = e end
				local ce = e[key]
				if not ce then ce = { bags = 0, bank = 0, equip = 0, warband = 0, guild = 0 }; e[key] = ce end
				ce.equip = ce.equip + 1
			end
		end
	end
	AddContainers(WARBAND, "warband", ns.db.warband.bags)
	for key, g in pairs(ns.db.guilds) do AddContainers("guild:" .. key, "guild", g.bags) end
	ns.summaryDirty = false
end

function ns.GetItemSummary(itemID)
	if ns.summaryDirty then Rebuild() end
	return summary[itemID], WARBAND
end
