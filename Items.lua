local ADDON, ns = ...
local L = ns.L

local C_Container, C_Item, C_NewItems = C_Container, C_Item, C_NewItems
local lower = string.lower

---------------------------------------------------------------------------
-- Erweiterungen
---------------------------------------------------------------------------
-- Kurzname + Farbe je Erweiterung (Index = expansionID aus GetItemInfo)
ns.EXPAC = {
	[0]  = { "Classic", 0.85, 0.75, 0.55 },
	[1]  = { "BC",      0.45, 0.85, 0.35 },
	[2]  = { "WotLK",   0.55, 0.80, 1.00 },
	[3]  = { "Cata",    1.00, 0.50, 0.25 },
	[4]  = { "MoP",     0.35, 0.90, 0.65 },
	[5]  = { "WoD",     0.80, 0.45, 0.30 },
	[6]  = { "Legion",  0.40, 1.00, 0.40 },
	[7]  = { "BfA",     0.35, 0.60, 1.00 },
	[8]  = { "SL",      0.70, 0.70, 0.85 },
	[9]  = { "DF",      0.95, 0.40, 0.40 },
	[10] = { "TWW",     0.95, 0.75, 0.30 },
	[11] = { "MN",      0.75, 0.45, 1.00 },
	[12] = { "TLT",     0.40, 0.90, 0.95 },
}

function ns.ExpacLabel(id)
	if id == nil or id < 0 then return "?", 0.6, 0.6, 0.6 end
	local e = ns.EXPAC[id]
	if e then return e[1], e[2], e[3], e[4] end
	return tostring(id), 0.8, 0.8, 0.8
end

function ns.ExpacName(id)
	if id == nil or id < 0 then return L.EXPAC_UNKNOWN end
	return _G["EXPANSION_NAME" .. id] or ns.ExpacLabel(id)
end

-- Erweiterung + "ist Herstellungsreagenz" aus einem GetItemInfo-Aufruf
local function InfoExtra(linkOrID)
	if not linkOrID then return nil, nil end
	local x, _, craftReagent = select(15, C_Item.GetItemInfo(linkOrID))
	if type(x) ~= "number" or x < 0 or x >= 50 then x = nil end
	return x, craftReagent and true or false
end

---------------------------------------------------------------------------
-- Gemeinsame Felder
---------------------------------------------------------------------------
local CLASS_WEAPON, CLASS_ARMOR = 2, 4

local function IsEquippable(classID, equipLoc)
	if classID == CLASS_WEAPON or classID == CLASS_ARMOR then return true end
	return equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" and equipLoc ~= "INVTYPE_BAG"
end

local function Fill(it)
	local idOrLink = it.link or it.itemID
	local itemType, itemSubType, equipLoc, classID, subClassID
	local _
	if it.itemID then
		_, itemType, itemSubType, equipLoc, _, classID, subClassID = C_Item.GetItemInfoInstant(idOrLink)
	end
	it.classID, it.subClassID, it.equipLoc, it.subType = classID, subClassID, equipLoc, itemSubType
	it.equip = IsEquippable(classID, equipLoc) and true or false
	it.expac, it.craftReagent = InfoExtra(idOrLink)

	local link = it.link
	if link then
		local lvl = link:match("|Hkeystone:%d+:%d+:(%d+)")
		if lvl then it.keyLevel = tonumber(lvl) end
		local plvl = link:match("|Hbattlepet:%d+:(%d+)")
		if plvl then it.petLevel = tonumber(plvl) end
	end

	local name = link and link:match("%[(.-)%]") or ""
	if name == "" and it.itemID then name = C_Item.GetItemNameByID(it.itemID) or "" end
	it.name = name
	it.search = lower(name .. " " .. (itemType or "") .. " " .. (itemSubType or ""))
	return it
end

---------------------------------------------------------------------------
-- Live (eigene Taschen / offene Bank)
---------------------------------------------------------------------------
function ns.ItemFromInfo(bag, slot, info)
	local it = {
		live = true,
		bag = bag, slot = slot,
		itemID = info.itemID,
		link = info.hyperlink,
		icon = info.iconFileID,
		count = info.stackCount or 1,
		quality = info.quality or 1,
		locked = info.isLocked,
		noValue = info.hasNoValue,
		isBound = info.isBound,
	}
	Fill(it)

	local q = C_Container.GetContainerItemQuestInfo(bag, slot)
	if q then
		it.isQuest = q.isQuestItem or (q.questID ~= nil)
		it.questID, it.questActive = q.questID, q.isActive
	end
	it.isNew = C_NewItems and C_NewItems.IsNewItem(bag, slot) or false
	if C_Container.GetContainerItemEquipmentSetInfo then
		it.inSet = C_Container.GetContainerItemEquipmentSetInfo(bag, slot) and true or false
	end

	if it.equip then
		local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
		if loc and loc:IsValid() then
			it.ilvl = C_Item.GetCurrentItemLevel(loc)
			if not it.isBound and it.quality >= 2 then
				if C_Item.IsBoundToAccountUntilEquip and C_Item.IsBoundToAccountUntilEquip(loc) then
					it.bindTag = "WuE"
				else
					it.bindTag = "BoE"
				end
			end
		end
	end
	return it
end

---------------------------------------------------------------------------
-- Gespeichert (andere Charaktere / Bank nicht offen)
---------------------------------------------------------------------------
function ns.ItemFromRecord(bag, slot, rec)
	local it = {
		live = false,
		bag = bag, slot = slot,
		itemID = rec.i,
		link = rec.l,
		icon = C_Item.GetItemIconByID(rec.i),
		count = rec.c or 1,
		quality = rec.q or 1,
		isBound = rec.b,
	}
	Fill(it)
	if it.quality == nil and it.link then
		it.quality = C_Item.GetItemQualityByID(it.link) or 1
	end
	if it.equip and it.link then
		it.ilvl = C_Item.GetDetailedItemLevelInfo(it.link)
		if rec.t then
			it.bindTag = rec.t
		elseif not it.isBound and it.quality >= 2 and not rec.g then
			-- alte Daten ohne gespeicherte Bindung: in der Kriegsmeutenbank ist es fast immer "Kriegsmeute"
			it.bindTag = ns.IS_WARBAND_BAG[bag] and "WuE" or "BoE"
		end
	end
	if bag >= (ns.GUILD_BAG_BASE or 1000) then it.guild = true end
	return it
end

---------------------------------------------------------------------------
-- Sortierung innerhalb einer Kategorie
---------------------------------------------------------------------------
function ns.SortItems(a, b)
	if a.quality ~= b.quality then return a.quality > b.quality end
	local ia, ib = a.ilvl or 0, b.ilvl or 0
	if ia ~= ib then return ia > ib end
	if a.name ~= b.name then return a.name < b.name end
	if a.count ~= b.count then return a.count > b.count end
	if a.bag ~= b.bag then return a.bag < b.bag end
	return a.slot < b.slot
end

---------------------------------------------------------------------------
-- Plunder
---------------------------------------------------------------------------
function ns.JunkInfo()
	local value, list = 0, {}
	for _, bag in ipairs(ns.BAGS) do
		for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.quality == 0 and not info.hasNoValue and not info.isLocked then
				local price = select(11, C_Item.GetItemInfo(info.hyperlink or info.itemID)) or 0
				value = value + price * (info.stackCount or 1)
				list[#list + 1] = { bag = bag, slot = slot }
			end
		end
	end
	return value, list
end
