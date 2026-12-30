local ADDON, ns = ...
local L = ns.L

-- LibDataBroker-Quellen für Datenleisten:
--   EllesmereUI: Data Bars > Block "Broker Plugin" > BagCompass Gold / BagCompass Taschen
--   ElvUI: Datatexte > BagCompass Gold / BagCompass Taschen
--   Titan Panel, Bazooka, ChocolateBar … ebenso.
-- LibDataBroker selbst bringen ElvUI/EllesmereUI (oder andere Addons) mit.

local GOLD_ICON = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t"

local function Gold(copper)
	return BreakUpLargeNumbers(math.floor((copper or 0) / 10000)) .. GOLD_ICON
end

local gold, bags

-- WoW-Marke: der Server liefert immer den Preis der eigenen Region
local REGIONS = { "US", "KR", "EU", "TW", "CN" }
local TOKEN_REFRESH = 300   -- Sekunden

local function TokenPrice()
	local price = C_WowTokenPublic and C_WowTokenPublic.GetCurrentMarketPrice()
	if price and price > 0 then return price end
end

local function TokenLabel()
	local region = GetCurrentRegion and REGIONS[GetCurrentRegion()]
	return region and (L.LDB_TOKEN .. " (" .. region .. ")") or L.LDB_TOKEN
end

local function RequestTokenPrice()
	if C_WowTokenPublic and C_WowTokenPublic.UpdateMarketPrice then C_WowTokenPublic.UpdateMarketPrice() end
end

local function AddTokenLine(tt)
	local price = TokenPrice()
	tt:AddDoubleLine(TokenLabel(), price and GetMoneyString(price, true) or "…", 0.31, 0.76, 0.97, 1, 1, 1)
end

-- Sitzung: Einnahmen / Ausgaben seit dem Login
local session = { earned = 0, spent = 0 }
local lastMoney
local MAX_CHARS = 5

local function Signed(copper, positive)
	local str = GetMoneyString(math.abs(copper), true)
	if copper == 0 then return str end
	return positive and ("|cff4fe04f+|r" .. str) or ("|cffff5555-|r" .. str)
end

local tipOwner, tipObj

local function GoldTooltip(tt)
	tipObj, tipOwner = tt, tt.GetOwner and tt:GetOwner()

	-- Sitzung
	tt:AddLine(L.LDB_SESSION, 0.31, 0.76, 0.97)
	tt:AddDoubleLine(L.LDB_EARNED, Signed(session.earned, true), 1, 1, 1, 1, 1, 1)
	tt:AddDoubleLine(L.LDB_SPENT, Signed(session.spent, false), 1, 1, 1, 1, 1, 1)
	local net = session.earned - session.spent
	tt:AddDoubleLine(L.LDB_NET, Signed(net, net >= 0), 1, 0.82, 0, 1, 1, 1)

	-- Charaktere (reichste zuerst), mit Shift alle
	tt:AddLine(" ")
	tt:AddLine(L.TT_CHARS, 0.31, 0.76, 0.97)
	local list = {}
	for key, c in pairs(ns.db.chars) do
		if c.money then list[#list + 1] = { key = key, c = c } end
	end
	table.sort(list, function(a, b) return (a.c.money or 0) > (b.c.money or 0) end)
	local showAll = IsShiftKeyDown()
	local limit = showAll and #list or math.min(#list, MAX_CHARS)
	for i = 1, limit do
		local e = list[i]
		local name = ns.ClassColored(e.c, true)
		if e.key == ns.charKey then name = "> " .. name end
		tt:AddDoubleLine(name, GetMoneyString(e.c.money, true), 1, 1, 1, 1, 1, 1)
	end
	if #list > limit then
		tt:AddLine(L.LDB_MORE:format(#list - limit), 0.6, 0.6, 0.6)
	end
	local w = ns.db.warband.money
	if w and w > 0 then
		tt:AddDoubleLine("|cff4fc3f7" .. L.WARBAND_BANK .. "|r", GetMoneyString(w, true), 1, 1, 1, 1, 1, 1)
	end

	tt:AddLine(" ")
	tt:AddDoubleLine(L.TT_TOTAL, GetMoneyString(ns.TotalGold(), true), 1, 0.82, 0, 1, 0.82, 0)
	tt:AddLine(" ")
	AddTokenLine(tt)
	tt:AddLine(" ")
	tt:AddLine(L.LDB_HINT, 0.6, 0.6, 0.6)
end

-- Shift drücken/loslassen: offenen Tooltip neu aufbauen
ns.On("MODIFIER_STATE_CHANGED", function(key)
	if not tipObj or not tipObj:IsShown() then return end
	if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
	if tipObj.GetOwner and tipObj:GetOwner() ~= tipOwner then return end
	tipObj:ClearLines()
	GoldTooltip(tipObj)
	tipObj:Show()
end)

ns.On("PLAYER_MONEY", function()
	local now = GetMoney()
	if lastMoney then
		local d = now - lastMoney
		if d > 0 then session.earned = session.earned + d else session.spent = session.spent - d end
	end
	lastMoney = now
end)

local function FreeSlots()
	local free, total = 0, 0
	for _, bag in ipairs(ns.BAGS) do
		local n = C_Container.GetContainerNumSlots(bag) or 0
		total = total + n
		free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0)
	end
	return free, total
end

local function BagsTooltip(tt)
	local free, total = FreeSlots()
	tt:AddDoubleLine(L.LDB_FREE, free .. " / " .. total, 1, 1, 1, 1, 1, 1)
	tt:AddLine(" ")
	tt:AddLine(L.LDB_HINT, 0.6, 0.6, 0.6)
end

local function OnClick(_, button)
	if button == "RightButton" then ns.OpenOptions() else ns.Toggle() end
end

local function Update()
	if gold then gold.text = GetMoneyString(GetMoney(), true) end
	if bags then
		local free, total = FreeSlots()
		local col = free <= 5 and "|cffff5555" or ""
		bags.text = col .. free .. "|r/" .. total
	end
end

ns.On("PLAYER_LOGIN", function()
	local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
	if not LDB then return end
	gold = LDB:NewDataObject("BagCompass Gold", {
		type = "data source",
		label = L.LDB_GOLD,
		icon = "Interface\\Icons\\INV_Misc_Coin_01",
		text = "",
		OnClick = OnClick,
		OnTooltipShow = GoldTooltip,
	})
	bags = LDB:NewDataObject("BagCompass Bags", {
		type = "data source",
		label = L.LDB_BAGS,
		icon = "Interface\\Icons\\INV_Misc_Bag_08",
		text = "",
		OnClick = OnClick,
		OnTooltipShow = BagsTooltip,
	})
	C_Timer.After(1, Update)
end)
ns.On("PLAYER_LOGIN", function() lastMoney = GetMoney() end)

local pending
local function Queue()
	if pending then return end
	pending = true
	C_Timer.After(0.5, function() pending = false; Update() end)
end
-- Preis beim Login und danach regelmäßig anfragen; der Tooltip liest ihn beim Öffnen
ns.On("PLAYER_LOGIN", function()
	RequestTokenPrice()
	C_Timer.NewTicker(TOKEN_REFRESH, RequestTokenPrice)
end)
ns.On("DATA_CHANGED", Queue)
ns.On("PLAYER_MONEY", Queue)
ns.On("BAG_UPDATE_DELAYED", Queue)
