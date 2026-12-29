local ADDON, ns = ...
local L = ns.L

local C_Container = C_Container
local ipairs, pairs, wipe, sort, ceil, floor, max, min = ipairs, pairs, wipe, table.sort, math.ceil, math.floor, math.max, math.min
local tremove = table.remove

-- Raster
local BASE = 37          -- Blizzard-Standardgröße der Item-Buttons
local GAP = 2
local HEADER_H = 13
local SECTION_H = 20
local EXP_H = 10
local SECTION_GAP_X, SECTION_GAP_Y = 10, 5
local SUB_GAP_X, SUB_GAP_Y = 6, 3

-- Abstände aus der Einstellung "spacing" (0–100 %, wie Baganators "Kategorie Abstände")
function ns.UpdateSpacing()
	local p = (ns.s.spacing or 25) / 100
	GAP = floor(p * 5 + 0.5)                       -- 0 … 5 px zwischen Icons
	SECTION_GAP_X = floor(3 + p * 12 + 0.5)        -- 3 … 15 px zwischen Kategorien
	SECTION_GAP_Y = floor(2 + p * 8 + 0.5)         -- 2 … 10 px zwischen Zeilen
	SUB_GAP_X = floor(3 + p * 8 + 0.5)
	SUB_GAP_Y = floor(1 + p * 4 + 0.5)
end
function ns.IconGap() return GAP end
local MIN_WIDTH = 380
local reserveLabels = false   -- wird pro Layout gesetzt
local BAR_H, BAR_BTN = 28, 22
local EMPTY_BAG = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
local BACKPACK = "Interface\\Buttons\\Button-Backpack-Up"

local CORNERS = { "TL", "TR", "MR", "BL", "BR" }
local CORNER_POINT = { TL = "TOPLEFT", TR = "TOPRIGHT", MR = "RIGHT", BL = "BOTTOMLEFT", BR = "BOTTOMRIGHT" }
local CORNER_OFS = { TL = { 2, -2 }, TR = { -2, -2 }, MR = { -2, 0 }, BL = { 2, 2 }, BR = { -2, 2 } }
local CORNER_FONT = { MR = 0.85 }  -- Hinweis mitte rechts etwas kleiner

ns.views = {}
ns.cornerWidgets = {}
ns.DOT = "Interface\\Buttons\\WHITE8x8"

---------------------------------------------------------------------------
-- Item-Buttons (gemeinsam für live + gespeichert)
---------------------------------------------------------------------------
-- Buttons bekommen ihre echte Pixelgröße (kein SetScale mehr -> keine halben Pixel)
local function IconScale() return 1 end

-- Schrift der Icon-Texte (Schriftart, Größe, Kontur)
local BUILTIN_FONTS = {
	friz = "Fonts\\FRIZQT__.TTF",
	arial = "Fonts\\ARIALN.TTF",
	skurri = "Fonts\\SKURRI.TTF",
	morpheus = "Fonts\\MORPHEUS.TTF",
}

function ns.IconFontPath()
	local face = ns.s.fontFace or "default"
	if BUILTIN_FONTS[face] then return BUILTIN_FONTS[face] end
	if face:sub(1, 4) == "lsm:" then
		local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
		local path = LSM and LSM:Fetch("font", face:sub(5), true)
		if path then return path end
	end
	return NumberFontNormal:GetFont() or STANDARD_TEXT_FONT
end

local function FontSig()
	return (ns.s.fontSize or 12) .. ":" .. (ns.s.iconSize or BASE) .. ":" .. (ns.s.fontFace or "") .. ":" .. (ns.s.fontOutline or "")
end

local function ApplyFonts(b)
	local size = (ns.s.fontSize or 12) / IconScale()
	local path = ns.IconFontPath()
	local outline = ns.s.fontOutline or "OUTLINE"
	if outline == "NONE" then outline = "" end
	local useSkin = (ns.s.fontFace or "default") == "default"
	for _, pos in ipairs(CORNERS) do
		local fs = b.BCc[pos].fs
		local sz = size * (CORNER_FONT[pos] or 1)
		if not fs:SetFont(path, sz, outline) then fs:SetFont(STANDARD_TEXT_FONT, sz, outline) end
		if useSkin then ns.SkinCall("Font", fs) end
	end
	b.BCFree:SetFont(path, size + 2, outline)
	b.BCfontSig = FontSig()
end

local function Decorate(b)
	b.BCBg = ns.SkinCall("SlotBackground", b)
	b.BCc = {}
	-- eigene Ebene über dem Button: UI-Skins (EllesmereUI, ElvUI) räumen sonst unsere Texturen weg
	local ov = CreateFrame("Frame", nil, b)
	ov:SetAllPoints()
	ov:SetFrameLevel(b:GetFrameLevel() + 4)
	b.BCOverlay = ov
	for _, pos in ipairs(CORNERS) do
		local fs = ov:CreateFontString(nil, "OVERLAY", nil, 7)
		local o = CORNER_OFS[pos]
		fs:SetPoint(CORNER_POINT[pos], o[1], o[2])
		local tex = ov:CreateTexture(nil, "OVERLAY", nil, 7)
		tex:SetSize(14, 14)
		tex:SetPoint(CORNER_POINT[pos], o[1] / 2, o[2] / 2)
		tex:Hide()
		local dotBg = ov:CreateTexture(nil, "OVERLAY", nil, 6)
		dotBg:SetColorTexture(0, 0, 0, 0.9)
		dotBg:SetPoint("TOPLEFT", tex, "TOPLEFT", -1, 1)
		dotBg:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", 1, -1)
		dotBg:Hide()
		b.BCc[pos] = { fs = fs, tex = tex, dotBg = dotBg }
	end
	-- Stapelanzahl zeichnen wir selbst (eigene Schrift + frei wählbare Ecke)
	local native = b.Count or (b:GetName() and _G[b:GetName() .. "Count"])
	if native then native:SetAlpha(0) end
	local free = ov:CreateFontString(nil, "OVERLAY")
	free:SetPoint("CENTER")
	free:SetTextColor(0.7, 0.7, 0.7)
	b.BCFree = free
	ns.SkinCall("ItemButton", b)
	ApplyFonts(b)
	-- alles, was es jetzt schon gibt, gehört uns/Blizzard; später Hinzugefügtes stammt von anderen Addons
	b.BCknown = {}
	for _, r in ipairs({ b:GetRegions() }) do b.BCknown[r] = true end
	for _, c in ipairs({ b:GetChildren() }) do b.BCknown[c] = true end
end

local function Bright(r, g, b, f)
	return r + (1 - r) * f, g + (1 - g) * f, b + (1 - b) * f
end

-- liefert Text, r, g, b  oder  nil, Textur/Atlas
local function CornerValue(kind, it)
	local w = kind and ns.cornerWidgets[kind:match("^w:(.+)$") or (kind == "metacompass" and "metacompass") or ""]
	if w then
		local ok, a, b2, c, d = pcall(w.fn, it)
		if ok then return a, b2, c, d end
		return
	end
	if kind == "count" then
		local n = it.count or 1
		if n > 1 then
			if n >= 10000 then return floor(n / 1000) .. "k", 1, 1, 1 end
			return tostring(n), 1, 1, 1
		end
	elseif kind == "level" then
		if it.keyLevel then return "+" .. it.keyLevel, 1, 1, 1 end
		if it.petLevel then return tostring(it.petLevel), 1, 1, 1 end
		if it.equip and it.ilvl and it.ilvl > 1 then
			if not ns.s.qualityText then return tostring(it.ilvl), 1, 1, 1 end
			local r, g, b = C_Item.GetItemQualityColor(it.quality or 1)
			r, g, b = Bright(r or 1, g or 1, b or 1, 0.45)
			return tostring(it.ilvl), r, g, b
		end
	elseif kind == "bind" then
		-- farbiger Punkt statt Text (passt neben das Itemlevel)
		if it.bindTag == "WuE" then return nil, ns.DOT, 0.75, 0.45, 1 end
		if it.bindTag then return nil, ns.DOT, 0.3, 0.85, 1 end
	elseif kind == "bindtext" then
		if it.bindTag == "WuE" then return L.BIND_WUE_SHORT, 0.9, 0.6, 1 end
		if it.bindTag then return it.bindTag, 0.4, 0.85, 1 end
	elseif kind == "fav" then
		if it.fav or (it.itemID and ns.db.favorites[it.itemID]) then return nil, "Interface\\COMMON\\FavoritesIcon" end
	elseif kind == "expac" then
		if it.expac then
			local t, r, g, b = ns.ExpacLabel(it.expac)
			return t, r, g, b
		end
	elseif kind == "set" then
		if it.inSet then return "Set", 0.4, 1, 0.4 end
	elseif kind == "junk" then
		if it.quality == 0 and not it.noValue then return nil, "Interface\\Buttons\\UI-GroupLoot-Coin-Up" end
	end
end

-- Overlays anderer Addons (z. B. der Upgrade-Pfeil von MetaCompass) in die gewählte Ecke setzen
local BLIZZ_KEYS = {
	"icon", "IconBorder", "IconOverlay", "IconOverlay2", "ProfessionQualityOverlay", "ItemContextOverlay",
	"searchOverlay", "JunkIcon", "UpgradeIcon", "flash", "NewItemTexture", "BattlepayItemTexture",
	"ExtendedSlot", "IconQuestTexture", "Count", "Stock", "SlotBackground", "Cooldown", "ItemSlotBackground",
}

local function IsSmall(obj)
	local w, h = obj:GetSize()
	return w and h and w > 0 and h > 0 and w < BASE * 0.75 and h < BASE * 0.75
end

local function MoveForeign(b, pos)
	if not b.BCknown then return end
	local blizz = {}
	for _, k in ipairs(BLIZZ_KEYS) do
		if b[k] then blizz[b[k]] = true end
	end
	local point = CORNER_POINT[pos]
	local o = CORNER_OFS[pos]
	local function Move(obj)
		if b.BCknown[obj] or blizz[obj] or not IsSmall(obj) then return end
		obj:ClearAllPoints()
		obj:SetPoint(point, b, point, o[1] / 2, o[2] / 2)
	end
	for _, r in ipairs({ b:GetRegions() }) do
		if r:IsObjectType("Texture") then Move(r) end
	end
	for _, c in ipairs({ b:GetChildren() }) do Move(c) end
end

local function ApplyCorners(b, it)
	for _, pos in ipairs(CORNERS) do
		local w = b.BCc[pos]
		w.fs:Hide()
		w.tex:Hide()
		w.dotBg:Hide()
		if it then
			local text, a, g, bl, x = CornerValue(ns.s["corner" .. pos], it)
			if text then
				w.fs:SetText(text)
				w.fs:SetTextColor(a or 1, g or 1, bl or 1)
				w.fs:Show()
			elseif a then
				w.tex:SetTexture(a)
				if a == ns.DOT then
					local sz = 7 / IconScale()
					w.tex:SetSize(sz, sz)
					w.tex:SetVertexColor(g or 1, bl or 1, x or 1)
					w.dotBg:Show()
				else
					w.tex:SetSize(14, 14)
					w.tex:SetVertexColor(1, 1, 1)
				end
				w.tex:Show()
			end
		end
	end
	if it and not ns.cornerWidgets.metacompass then
		for _, pos in ipairs(CORNERS) do
			if ns.s["corner" .. pos] == "metacompass" then
				MoveForeign(b, pos)
				break
			end
		end
	end
end

local function CheckFonts(b)
	if b.BCfontSig ~= FontSig() then ApplyFonts(b) end
end

local function UpdateItemButton(b, it, searchFn)
	CheckFonts(b)
	b.BCItem = it
	SetItemButtonTexture(b, it.icon)
	SetItemButtonCount(b, 1)  -- Blizzard-Zahl aus, wir zeichnen selbst (Ecke)
	SetItemButtonQuality(b, it.quality, it.link, false, it.isBound)
	ns.SkinCall("Quality", b, it.quality)
	local grey = ns.s.greyJunk and it.quality == 0
	-- Bank/Gildenbank offen: Items, die dort nicht hineindürfen, abdunkeln (wie bei Baganator)
	local blocked = it.live and ns.ItemBlockedByTarget and ns.ItemBlockedByTarget(it)
	b.BCBlocked = blocked and true or nil
	SetItemButtonDesaturated(b, it.locked or grey or blocked)
	if it.live then
		if b.UpdateQuestItem then b:UpdateQuestItem(it.isQuest, it.questID, it.questActive) end
		if b.UpdateNewItem then b:UpdateNewItem(it.quality) end
		if b.UpdateJunkItem then b:UpdateJunkItem(it.quality, it.noValue) end
		if b.UpdateCooldown then b:UpdateCooldown(it.icon) end
	end
	ApplyCorners(b, it)
	b.BCFree:Hide()
	if searchFn and not searchFn(it) then b:SetAlpha(0.2) elseif blocked then b:SetAlpha(0.4) else b:SetAlpha(1) end
	b:Show()
end

local function UpdateEmptyButton(b, label)
	CheckFonts(b)
	b.BCItem = nil
	SetItemButtonTexture(b, nil)
	SetItemButtonCount(b, 0)
	SetItemButtonQuality(b, nil)
	ns.SkinCall("Quality", b, nil)
	SetItemButtonDesaturated(b, false)
	if b.UpdateQuestItem then b:UpdateQuestItem(false) end
	if b.UpdateNewItem then b:UpdateNewItem() end
	if b.UpdateJunkItem then b:UpdateJunkItem() end
	if b.UpdateCooldown then b:UpdateCooldown(nil) end
	ApplyCorners(b, nil)
	if label then
		b.BCFree:SetText(label)
		b.BCFree:Show()
	else
		b.BCFree:Hide()
	end
	b:SetAlpha(1)
	b:Show()
end

ns.ICON_BASE = BASE
ns.DecorateItemButton = Decorate
ns.UpdateItemButton = UpdateItemButton

-- Alt+Klick: Favorit an/aus bzw. manuelle Zuordnung lösen
local function OnItemClick(self, mouse)
	if mouse == "LeftButton" and IsAltKeyDown() and self.BCItem and self.BCItem.itemID then
		local id = self.BCItem.itemID
		ClearCursor()
		if ns.db.assign[id] then
			ns.UnassignItem(id)
		else
			local fav = ns.db.favorites
			fav[id] = (not fav[id]) or nil
			ns.RequestUpdate(true)
		end
	end
end

-- Gespeicherte Items: nur Tooltip + Shift-/Strg-Klick
local function CachedOnEnter(self)
	local it = self.BCItem
	if not it then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if it.link then GameTooltip:SetHyperlink(it.link) else GameTooltip:SetItemByID(it.itemID) end
	GameTooltip:Show()
end

-- Gildenbank live: Linksklick nimmt auf / legt ab, Rechtsklick holt ins Inventar
local function GuildLive(btn)
	local v = btn.BCView
	return v and v.kind == "guild" and ns.guildBankOpen and (v.charKey == nil or v.charKey == ns.MyGuildKey())
end

local function GuildSlot(btn)
	local bag = btn.BCBag
	if not bag or bag < ns.GUILD_BAG_BASE then return end
	return bag - ns.GUILD_BAG_BASE, btn.BCSlot
end

local function CachedOnClick(self, mouse)
	if GuildLive(self) and not IsModifiedClick() then
		local tab, slot = GuildSlot(self)
		if tab and slot then
			if mouse == "RightButton" and self.BCItem then
				AutoStoreGuildBankItem(tab, slot)
			else
				PickupGuildBankItem(tab, slot)
			end
			return
		end
	end
	local it = self.BCItem
	if not it then return end
	if IsModifiedClick() and it.link then
		HandleModifiedItemClick(it.link)
		return
	end
	OnItemClick(self, mouse)
end

---------------------------------------------------------------------------
-- Überschriften
---------------------------------------------------------------------------
local function CursorItemID()
	local kind, id = GetCursorInfo()
	if kind == "item" then return id end
end

-- alle Einträge eines Blocks (über alle Erweiterungs-Gruppen)
local function SectionEntries(sec, out)
	for _, g in ipairs(sec.groups) do
		for _, e in ipairs(g.entries) do out[#out + 1] = e end
	end
	return out
end

-- Maus reagiert nur auf der Schrift, nicht auf der ganzen Zeilenbreite
local function FitHitToText(frame, textWidth)
	frame:SetHitRectInsets(0, math.max(0, frame:GetWidth() - textWidth - 4), 0, 0)
end

local function OnHeaderClick(self, mouse)
	if mouse == "RightButton" then
		-- beim Händler verkaufen (falls eingeschaltet), Strg+Rechtsklick öffnet das Menü
		if self.menuKey and ns.HeaderSells(self.BCView, "sellByCategory") and not IsControlKeyDown() then
			ns.SellEntries(self.BCView, SectionEntries(self.BCSec, {}), IsShiftKeyDown())
		elseif self.menuKey then
			ns.OpenCategoryMenu(self, self.menuKey)
		end
		return
	end
	local id = CursorItemID()
	if id then
		if self.menuKey then
			ClearCursor()
			ns.AssignItem(id, self.menuKey)
		end
		return
	end
	-- "Neu" wird nicht zugeklappt: Linksklick sortiert alles in die Kategorien ein
	if self.menuKey == "NEW" then
		if C_NewItems and C_NewItems.ClearAll then C_NewItems.ClearAll() end
		ns.RequestUpdate(true)
		return
	end
	if not self.catKey then return end
	local c = ns.db.collapsed
	c[self.catKey] = (not c[self.catKey]) or nil
	ns.RequestUpdate(true)
end

local function OnHeaderEnter(self)
	if not self.menuKey then return end
	self.text:SetTextColor(1, 1, 1)
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	if CursorItemID() and self.menuKey ~= "NEW" then
		GameTooltip:SetText(L.TT_ASSIGN:format(ns.CategoryName(self.menuKey)), 0.4, 1, 0.4)
	else
		GameTooltip:SetText(ns.CategoryName(self.menuKey))
		local isNew = self.menuKey == "NEW"
		if isNew then GameTooltip:AddLine(L.HINT_NEW, 0.8, 0.8, 0.8, true) end
		if ns.HeaderSells(self.BCView, "sellByCategory") then
			GameTooltip:AddLine(L.HINT_SELL_HEADER, 1, 0.82, 0.2, true)
		elseif not isNew then
			GameTooltip:AddLine(L.HINT_HEADER, 0.8, 0.8, 0.8, true)
		end
		if not isNew then GameTooltip:AddLine(L.HINT_ASSIGN, 0.8, 0.8, 0.8, true) end
		local c = ns.db.custom[self.menuKey]
		if c and c.query ~= "" then GameTooltip:AddLine(L.TT_QUERY:format(c.query), 0.4, 0.76, 1, true) end
	end
	GameTooltip:Show()
end

local function OnHeaderLeave(self)
	self.text:SetTextColor(self.r or 1, self.g or 0.82, self.b or 0)
	GameTooltip_Hide()
end

---------------------------------------------------------------------------
-- View-Objekt
---------------------------------------------------------------------------
local View = {}
View.__index = View

function View:IsBank() return self.kind == "bank" end

function View:SettingKey(base)
	if self.kind == "guild" then
		if base == "columns" then return "guildColumns" end
		if base == "view" then return "guildView" end
		if base == "point" then return "guildPoint" end
	end
	if self.kind == "bank" then
		if base == "columns" then return "bankColumns" end
		if base == "view" then return "bankView" end
		if base == "point" then return "bankPoint" end
	end
	return base
end

local function WarbandUsable()
	if not ns.HAS_WARBAND then return false end
	if C_Bank and C_Bank.FetchBankLockedReason then
		local ok, reason = pcall(C_Bank.FetchBankLockedReason, ns.BANKTYPE_ACCOUNT)
		if ok and reason ~= nil then return false end
	end
	return true
end

local function CanMoveWarbandMoney(fn)
	if not (C_Bank and C_Bank[fn]) then return false end
	local ok, can = pcall(C_Bank[fn], ns.BANKTYPE_ACCOUNT)
	return ok and can and true or false
end

function View:IsLive()
	if self.kind == "guild" then return false end   -- Gilde: immer aus den (live mitgeschriebenen) Daten
	if self.kind == "bags" then return self.charKey == ns.charKey end
	if not ns.bankOpen then return false end
	if self.source == "warband" then return WarbandUsable() end
	return self.charKey == ns.charKey
end

function View:AllContainers()
	if self.source == "guild" then return ns.GuildContainers(self.charKey) end
	if self.source == "warband" then return ns.WARBAND_BAGS end
	if self.source == "bank" then return ns.BANK_BAGS end
	return ns.BAGS
end

local function GuildIsLive(v)
	return v.kind == "guild" and ns.guildBankOpen and (v.charKey == nil or v.charKey == ns.MyGuildKey())
end

-- mit Fach-Filter (Bank)
function View:Containers()
	local all = self:AllContainers()
	if self.kind == "guild" and GuildIsLive(self) and GetCurrentGuildBankTab then
		local cur = GetCurrentGuildBankTab()
		if cur and cur > 0 and all[cur] then self.tabFilter = all[cur] end
	end
	if self.tabFilter then
		for _, b in ipairs(all) do
			if b == self.tabFilter then return { b } end
		end
		self.tabFilter = nil
	end
	-- Gildenbank: immer genau ein Fach (an der Bank das gerade gewählte)
	if self.kind == "guild" and all[1] then
		local cur = GuildIsLive(self) and GetCurrentGuildBankTab and GetCurrentGuildBankTab()
		self.tabFilter = (cur and cur > 0 and cur <= #all) and all[cur] or all[1]
		return { self.tabFilter }
	end
	return all
end

function View:BagSize(bag)
	if self.live then return C_Container.GetContainerNumSlots(bag) or 0 end
	local stored = ns.GetStored(self.charKey, self.source)
	local d = stored and stored[bag]
	if self.kind == "guild" then return (d and d.size) or (MAX_GUILDBANK_SLOTS_PER_TAB or 98) end
	return d and d.size or 0
end

function View:BankType()
	return self.source == "warband" and ns.BANKTYPE_ACCOUNT or ns.BANKTYPE_CHAR
end

---------------------------------------------------------------------------
-- Buttons beschaffen
---------------------------------------------------------------------------
-- Rechtsklick-Einlagern an der Bank.
-- WICHTIG: Am BankPanel wird kein Wert gesetzt (es wird nur nach der Bank ausgeblendet,
-- siehe ParkBankPanel in Features.lua). Blizzards Rechtsklick-Code liest
-- dessen Banktyp bei jedem Rechtsklick (auch fern der Bank); ein von uns gesetzter Wert
-- verseucht das ("taint") und blockiert dann jede geschützte Item-Benutzung.
-- Stattdessen übernehmen wir an der Bank den Rechtsklick der Taschen-Items selbst.
local function BankTakeover()
	return ns.bankOpen and ns.s.replaceBank and ns.bank and ns.bank.frame and ns.bank.frame:IsShown()
end

local function ApplyBagClicks(b)
	if BankTakeover() then
		b:RegisterForClicks("LeftButtonUp")
	else
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end
end

local function BagRightUp(b, mouse)
	if mouse ~= "RightButton" or not BankTakeover() or not b:IsMouseOver() then return end
	if CursorHasItem() or IsModifiedClick() then return end
	local bag, slot = b:GetParent():GetID(), b:GetID()
	if not C_Container.GetContainerItemID(bag, slot) then return end
	C_Container.UseContainerItem(bag, slot, nil, ns.bank:BankType())
end

function View:GetLiveButton(bag, slot)
	local list = self.live_buttons[bag]
	if not list then list = {}; self.live_buttons[bag] = list end
	local b = list[slot]
	if b then return b end

	local holder = self.holders[bag]
	if not holder then
		holder = CreateFrame("Frame", nil, self.content)
		holder:SetID(bag)            -- Blizzard: GetBagID() -> parent:GetID()
		holder:SetAllPoints(self.content)
		self.holders[bag] = holder
	end
	b = CreateFrame("ItemButton", "BagCompassItem" .. (bag + 100) .. "_" .. slot, holder, "ContainerFrameItemButtonTemplate")
	b:SetID(slot)
	b:ClearAllPoints()
	b:SetSize(BASE, BASE)
	Decorate(b)
	b:HookScript("OnClick", OnItemClick)
	if self.kind == "bags" then
		b:HookScript("OnMouseUp", BagRightUp)
		ApplyBagClicks(b)
	end
	b:Hide()
	list[slot] = b
	return b
end

function View:GetCachedButton()
	self.cachedUsed = self.cachedUsed + 1
	local b = self.cached[self.cachedUsed]
	if b then return b end
	b = CreateFrame("ItemButton", nil, self.content)
	b:SetSize(BASE, BASE)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnEnter", CachedOnEnter)
	b:SetScript("OnLeave", GameTooltip_Hide)
	b:SetScript("OnClick", CachedOnClick)
	b:SetScript("OnReceiveDrag", function(btn) if GuildLive(btn) then CachedOnClick(btn, "LeftButton") end end)
	b:RegisterForDrag("LeftButton")
	b:SetScript("OnDragStart", function(btn) if GuildLive(btn) and btn.BCItem then CachedOnClick(btn, "LeftButton") end end)
	b.BCView = self
	Decorate(b)
	self.cached[self.cachedUsed] = b
	return b
end

function View:GetHeader(i)
	local h = self.headers[i]
	if h then return h end
	h = CreateFrame("Button", nil, self.content)
	h:SetHeight(HEADER_H)
	h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	h.text:SetPoint("LEFT", 0, 1)
	h.text:SetPoint("RIGHT")
	h.text:SetJustifyH("LEFT")
	h.text:SetWordWrap(false)
	ns.SkinCall("Font", h.text)
	h:SetScript("OnClick", OnHeaderClick)
	h:SetScript("OnEnter", OnHeaderEnter)
	h:SetScript("OnLeave", OnHeaderLeave)
	h:SetScript("OnReceiveDrag", function(self) OnHeaderClick(self, "LeftButton") end)
	self.headers[i] = h
	return h
end

-- Abschnitt wie bei Baganator: Trennlinie oben über die ganze Breite,
-- darunter Pfeil + Titel in derselben Goldfarbe wie die Kategorien, etwas größer
function View:GetSectionHeader(i)
	local h = self.secHeaders[i]
	if h then return h end
	local col = ns.skin.headerColor
	h = CreateFrame("Button", nil, self.content)
	h:SetHeight(SECTION_H)
	h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	h.line = h:CreateTexture(nil, "ARTWORK")
	h.line:SetHeight(1)
	h.line:SetPoint("TOPLEFT", 0, 0)
	h.line:SetPoint("TOPRIGHT", 0, 0)
	h.line:SetColorTexture(col[1], col[2], col[3], 0.3)
	h.arrow = h:CreateTexture(nil, "OVERLAY")
	h.arrow:SetSize(10, 10)
	h.arrow:SetPoint("LEFT", 0, -3)
	h.arrow:SetVertexColor(col[1], col[2], col[3])
	h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	h.text:SetPoint("LEFT", h.arrow, "RIGHT", 4, 1)
	h.text:SetJustifyH("LEFT")
	h.text:SetTextColor(col[1], col[2], col[3])
	ns.SkinCall("Font", h.text)
	h:SetScript("OnClick", function(btn, mouse)
		if mouse == "RightButton" then
			if ns.HeaderSells(btn.BCView, "sellBySection") and not IsControlKeyDown() then
				ns.SellEntries(btn.BCView, btn.BCEntries, IsShiftKeyDown())
			else
				ns.OpenSectionMenu(btn, btn.secKey)
			end
		else
			local c = ns.db.collapsed
			c[btn.secKey] = (not c[btn.secKey]) or nil
			ns.RequestUpdate(true)
		end
	end)
	h:SetScript("OnEnter", function(btn)
		btn.text:SetTextColor(1, 1, 1); btn.arrow:SetVertexColor(1, 1, 1)
		if ns.HeaderSells(btn.BCView, "sellBySection") then
			GameTooltip:SetOwner(btn, "ANCHOR_TOPLEFT")
			GameTooltip:SetText(ns.CategoryName(btn.secKey))
			GameTooltip:AddLine(L.HINT_SELL_HEADER, 1, 0.82, 0.2, true)
			GameTooltip:Show()
		end
	end)
	h:SetScript("OnLeave", function(btn)
		btn.text:SetTextColor(col[1], col[2], col[3]); btn.arrow:SetVertexColor(col[1], col[2], col[3])
		GameTooltip_Hide()
	end)
	self.secHeaders[i] = h
	return h
end

function View:GetExpLabel(i)
	local e = self.expLabels[i]
	if e then return e end
	e = CreateFrame("Frame", nil, self.content)
	e:SetHeight(EXP_H)
	e.text = e:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	e.text:SetPoint("BOTTOMLEFT", 0, 2)  -- 2px Abstand zum Icon, keine Linie mehr
	ns.SkinCall("Font", e.text)
	e.line = e:CreateTexture(nil, "ARTWORK")
	e.line:SetHeight(1)
	e.line:Hide()
	e.line:SetPoint("BOTTOMLEFT", 0, 1)
	e.line:SetPoint("BOTTOMRIGHT", 0, 1)
	e:EnableMouse(true)
	e.BCView = self
	e:SetScript("OnMouseUp", function(lab, mouse)
		if mouse == "RightButton" and lab:IsMouseOver() and lab.BCGroup then
			local action = ns.LabelAction(lab.BCView)
			if action == "sell" and not ns.s.sellByExpac then return end
			if action then ns.RunLabelAction(action, lab.BCGroup.entries, IsShiftKeyDown()) end
		end
	end)
	e:SetScript("OnEnter", function(self)
		if not self.expac then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(ns.ExpacName(self.expac >= 0 and self.expac or nil))
		local action = ns.LabelAction(self.BCView)
		if action == "sell" and not ns.s.sellByExpac then action = nil end
		if action then GameTooltip:AddLine(L["HINT_LABEL_" .. action], 1, 0.82, 0.2, true) end
		GameTooltip:Show()
	end)
	e:SetScript("OnLeave", GameTooltip_Hide)
	self.expLabels[i] = e
	return e
end

---------------------------------------------------------------------------
-- Scannen
---------------------------------------------------------------------------
function View:Scan()
	local items, free, freeReagent = {}, {}, {}
	local total, used = 0, 0
	self.live = self:IsLive()
	local bags = self:Containers()
	if self.live then
		for _, bag in ipairs(bags) do
			for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
				total = total + 1
				local info = C_Container.GetContainerItemInfo(bag, slot)
				if info and info.itemID then
					used = used + 1
					items[#items + 1] = ns.ItemFromInfo(bag, slot, info)
				elseif bag == ns.REAGENT_BAG then
					freeReagent[#freeReagent + 1] = { bag = bag, slot = slot }
				else
					free[#free + 1] = { bag = bag, slot = slot }
				end
			end
		end
	else
		local stored = ns.GetStored(self.charKey, self.source) or {}
		for _, bag in ipairs(bags) do
			local d = stored[bag]
			if d and d.items then
				for slot = 1, (d.size or 0) do
					total = total + 1
					local rec = d.items[slot]
					if rec and rec.i then
						used = used + 1
						items[#items + 1] = ns.ItemFromRecord(bag, slot, rec)
					elseif bag == ns.REAGENT_BAG then
						freeReagent[#freeReagent + 1] = { bag = bag, slot = slot }
					else
						free[#free + 1] = { bag = bag, slot = slot }
					end
				end
			end
		end
	end
	self.hasData = total > 0
	self.slotsTotal, self.slotsUsed = total, used
	return items, free, freeReagent
end

---------------------------------------------------------------------------
-- Abschnitte bauen
---------------------------------------------------------------------------
local function MergeIdentical(items)
	if not ns.s.groupSame then return items end
	local out, byKey = {}, {}
	for _, it in ipairs(items) do
		local k
		if it.equip then
			k = it.link
		elseif it.itemID then
			k = it.itemID .. (it.isBound and ":b" or "")
		end
		local ex = k and byKey[k]
		if ex then
			ex.count = ex.count + it.count
			ex.group = ex.group or { { bag = ex.bag, slot = ex.slot } }
			ex.group[#ex.group + 1] = { bag = it.bag, slot = it.slot }
			ex.locked = ex.locked or it.locked
		else
			if k then byKey[k] = it end
			out[#out + 1] = it
		end
	end
	return out
end

local function MakeGroups(key, entries)
	if not ns.ShouldSplitExpansion(key) then return { { entries = entries } } end
	local byX, order = {}, {}
	for _, it in ipairs(entries) do
		local x = it.expac or -1
		local g = byX[x]
		if not g then
			g = { expac = x, entries = {} }
			byX[x] = g
			order[#order + 1] = g
		end
		g.entries[#g.entries + 1] = it
	end
	-- auch bei nur einer Erweiterung beschriften: gleiche Höhe wie die Nachbarn
	sort(order, function(a, b)
		if (a.expac < 0) ~= (b.expac < 0) then return b.expac < 0 end
		return a.expac > b.expac
	end)
	for _, g in ipairs(order) do
		g.label, g.r, g.g, g.b = ns.ExpacLabel(g.expac >= 0 and g.expac or nil)
	end
	return order
end

local function Single(entries) return { { entries = entries } } end

function View:BuildSections()
	local sections = self.sections
	wipe(sections)
	local items, free, freeReagent = self:Scan()
	if not self.hasData then return end

	if ns.s[self:SettingKey("view")] == "grid" then
		-- eine große Tasche: alle Plätze in Taschenreihenfolge
		local byPos = {}
		for _, it in ipairs(items) do
			ns.Categorize(it)  -- für die Suche nach #Kategorie
			byPos[it.bag * 10000 + it.slot] = it
		end
		local hasTabs = self.kind ~= "bags"
		local split = hasTabs or ns.s.gridPerBag
		local tabs = hasTabs and ns.GetTabInfo(self.charKey, self.source)
		local all = {}
		for i, bag in ipairs(self:Containers()) do
			local list = split and {} or all
			for slot = 1, self:BagSize(bag) do
				list[#list + 1] = byPos[bag * 10000 + slot] or { bag = bag, slot = slot, empty = true }
			end
			if split and #list > 0 then
				local name
				if hasTabs then
					local t = tabs and tabs[bag]
					name = (t and t.name and t.name ~= "") and t.name or L.BANK_TAB:format(i)
				elseif bag == ns.REAGENT_BAG then
					name = L.CAT_REAGENT
				elseif bag == 0 then
					name = BACKPACK_TOOLTIP or L.CAT_BAGS
				else
					name = (self.live and C_Container.GetBagName and C_Container.GetBagName(bag)) or L.BAG_N:format(i - 1)
				end
				sections[#sections + 1] = { kind = "cat", key = "TAB" .. i, name = name, count = #list, groups = Single(list) }
			end
		end
		if #all > 0 then
			sections[#sections + 1] = { kind = "cat", key = "ALL", name = L.CAT_ALLBAGS, count = #all, groups = Single(all) }
		end
		return
	end

	-- 1) einsortieren
	local groups = {}
	for _, it in ipairs(items) do
		local key, sub, rank = ns.Categorize(it)
		local g = groups[key]
		if not g then g = {}; groups[key] = g end
		local gk = sub and (key .. ":" .. sub) or key
		local sg = g[gk]
		if not sg then
			sg = { key = gk, label = sub, rank = rank or 0, items = {} }
			g[gk] = sg
		end
		sg.items[#sg.items + 1] = it
	end
	local collapsed = ns.db.collapsed

	-- 2) eine Kategorie (ggf. mit Untergruppen) ausgeben
	local function EmitCategory(key, parent)
		local g = groups[key]
		if not g then return 0 end
		local list = {}
		for _, sg in pairs(g) do list[#list + 1] = sg end
		sort(list, function(a, b)
			if a.rank ~= b.rank then return a.rank < b.rank end
			return (a.label or "") < (b.label or "")
		end)
		local total = 0
		for _, sg in ipairs(list) do
			local entries = MergeIdentical(sg.items)
			sort(entries, ns.SortItems)
			total = total + #sg.items
			sections[#sections + 1] = {
				kind = "cat", key = sg.key, menuKey = key, parent = parent,
				name = sg.label or ns.CategoryName(key),
				count = #sg.items, groups = MakeGroups(key, entries),
			}
		end
		groups[key] = nil
		return total
	end

	-- 3) Anzeige-Reihenfolge, Abschnitte nur mit Inhalt
	local curSection
	for _, e in ipairs(ns.LayoutOrder()) do
		if e.isSection then
			curSection = { kind = "section", key = e.key, name = ns.CategoryName(e.key), count = 0, entries = {} }
			sections[#sections + 1] = curSection
		else
			if not e.parent then curSection = nil end
			local first = #sections + 1
			local n = EmitCategory(e.key, e.parent)
			if curSection and e.parent == curSection.key then
				for j = first, #sections do SectionEntries(sections[j], curSection.entries) end
			end
			if curSection and e.parent == curSection.key then
				curSection.count = curSection.count + n
			end
		end
	end
	for i = #sections, 1, -1 do
		local sec = sections[i]
		if sec.kind == "section" then
			if sec.count == 0 then
				tremove(sections, i)
			elseif collapsed[sec.key] then
				for j = #sections, i + 1, -1 do
					if sections[j].parent == sec.key then tremove(sections, j) end
				end
			end
		end
	end
	for key in pairs(groups) do EmitCategory(key, nil) end

	-- 4) freie Plätze
	local freeList = {}
	if free[1] then
		freeList[#freeList + 1] = { bag = free[1].bag, slot = free[1].slot, empty = true, label = #free }
	end
	if freeReagent[1] then
		freeList[#freeList + 1] = { bag = freeReagent[1].bag, slot = freeReagent[1].slot, empty = true, label = #freeReagent }
	end
	if #freeList > 0 then
		sections[#sections + 1] = { kind = "cat", key = "FREE", name = L.CAT_FREE, groups = Single(freeList) }
	end
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
-- Größe eines Kategorie-Blocks inkl. Erweiterungs-Untergruppen
local function Measure(sec, cols, CELL, collapsed)
	if collapsed then return 3 * CELL - GAP, HEADER_H end
	local gs = sec.groups
	if #gs == 1 and not gs[1].label then
		local n = #gs[1].entries
		-- Erweiterungen aktiv: Label-Zeile freihalten, damit alle Icons einer Zeile gleich hoch stehen
		local reserve = (reserveLabels and sec.rowReserve) and EXP_H or 0
		gs[1].x, gs[1].y = 0, reserve
		return max(min(n, cols), 1) * CELL - GAP, HEADER_H + reserve + ceil(n / cols) * CELL
	end
	local maxPx = cols * CELL - GAP
	local x, y, rowH, widest = 0, 0, 0, 0   -- x = Ende der letzten Gruppe (ohne Abstand)
	for _, g in ipairs(gs) do
		local n = #g.entries
		local gw = max(min(n, cols), 1) * CELL - GAP
		local gh = EXP_H + ceil(n / cols) * CELL
		local gx
		if x == 0 then
			gx = 0
		elseif x + SUB_GAP_X + gw <= maxPx then
			gx = x + SUB_GAP_X
		elseif x + 1 + gw <= maxPx then
			gx = x + 1   -- eng nachrücken statt neue Zeile (nie über die Breite hinaus)
		else
			-- +5: das Label soll näher an seinen eigenen Icons stehen als am Icon der Gruppe darüber
			y = y + rowH + SUB_GAP_Y + 5
			rowH, gx = 0, 0
		end
		g.x, g.y, g.w = gx, y, gw
		x = gx + gw
		rowH = max(rowH, gh)
		widest = max(widest, x)
	end
	return max(widest, 2 * CELL - GAP), HEADER_H + y + rowH
end

function View:Layout()
	self.pending = false
	local frame = self.frame
	if not frame then return end
	self.dirty = false
	local s = ns.s
	local skin = ns.skin

	for _, list in pairs(self.live_buttons) do
		for _, b in pairs(list) do
			b:Hide()
			b:ClearAllPoints()
			b.BCItem = nil
		end
	end
	for _, b in ipairs(self.cached) do b:Hide(); b.BCItem = nil end
	self.cachedUsed = 0
	for _, h in ipairs(self.headers) do h:Hide() end
	for _, h in ipairs(self.secHeaders) do h:Hide() end
	for _, e in ipairs(self.expLabels) do e:Hide() end

	self:BuildSections()
	ns.UpdateSpacing()

	local scale = IconScale()
	local SIZE = s.iconSize or BASE
	local CELL = SIZE + GAP
	local cols = s[self:SettingKey("columns")] or 12
	local maxW = cols * CELL - GAP
	local x, y, rowH = 0, 0, 0
	local collapsed = ns.db.collapsed
	local isCat = s[self:SettingKey("view")] ~= "grid"
	reserveLabels = isCat and s.splitExpansion ~= "off"
	local curParent
	local hi, si, ei = 0, 0, 0
	local maxRight = 0
	local searchFn = self.searchFn

	local function NewLine()
		if x > 0 or rowH > 0 then y = y + rowH + SECTION_GAP_Y end
		x, rowH = 0, 0
	end

	local function Place(e, px, py)
		local b
		if self.live then b = self:GetLiveButton(e.bag, e.slot) else b = self:GetCachedButton() end
		b:ClearAllPoints()
		b:SetScale(1)
		b:SetSize(SIZE, SIZE)
		b:SetPoint("TOPLEFT", self.content, "TOPLEFT", px, -py)
		b.BCBag, b.BCSlot = e.bag, e.slot
		if e.empty then UpdateEmptyButton(b, e.label) else UpdateItemButton(b, e, searchFn) end
	end

	-- Lücken füllen: innerhalb eines Abschnitts die nächste Kategorie vorziehen,
	-- die noch in die angefangene Zeile passt (Reihenfolge bleibt sonst erhalten)
	if isCat then
		local packed, run = {}, {}
		local function Flush()
			local used, left, px = {}, #run, 0
			while left > 0 do
				local placed = false
				for i, sec in ipairs(run) do
					if not used[i] and (px == 0 or px + sec._w <= maxW) then
						used[i] = true
						packed[#packed + 1] = sec
						px = px + sec._w + SECTION_GAP_X
						left = left - 1
						placed = true
						break
					end
				end
				if not placed then px = 0 end
			end
			wipe(run)
		end
		local runParent
		for _, sec in ipairs(self.sections) do
			if sec.kind == "cat" and sec.key ~= "FREE" and (#run == 0 or sec.parent == runParent) then
				sec._w = Measure(sec, cols, CELL, collapsed[sec.key])
				runParent = sec.parent
				run[#run + 1] = sec
			else
				Flush()
				if sec.kind == "cat" and sec.key ~= "FREE" then
					sec._w = Measure(sec, cols, CELL, collapsed[sec.key])
					runParent = sec.parent
					run[1] = sec
				else
					packed[#packed + 1] = sec
				end
			end
		end
		Flush()
		wipe(self.sections)
		for i, sec in ipairs(packed) do self.sections[i] = sec end
	end

	-- Label-Zeile nur in Zeilen freihalten, in denen wirklich ein Erweiterungs-Label steht
	if reserveLabels then
		local rx, rParent, row = 0, nil, {}
		local function EndRow()
			local has = false
			for _, r in ipairs(row) do
				if r.groups and r.groups[1] and r.groups[1].label and not collapsed[r.key] then has = true end
			end
			for _, r in ipairs(row) do r.rowReserve = has end
			wipe(row)
			rx = 0
		end
		for _, sec in ipairs(self.sections) do
			sec.rowReserve = nil
			if sec.kind == "section" then
				EndRow()
				rParent = sec.key
			else
				if sec.parent ~= rParent then EndRow(); rParent = sec.parent end
				local w = Measure(sec, cols, CELL, collapsed[sec.key])
				if rx > 0 and rx + w > maxW then EndRow() end
				row[#row + 1] = sec
				rx = rx + w + SECTION_GAP_X
			end
		end
		EndRow()
	end

	for _, sec in ipairs(self.sections) do
		if sec.kind == "section" then
			NewLine()
			si = si + 1
			local h = self:GetSectionHeader(si)
			h.secKey = sec.key
			h.BCView, h.BCEntries = self, sec.entries
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
			h:SetWidth(maxW)
			h.text:SetText(sec.name .. " |cff888888" .. sec.count .. "|r")
			local arrow = collapsed[sec.key] and "friendslist-categorybutton-arrow-right" or "friendslist-categorybutton-arrow-down"
			if not h.arrow:SetAtlas(arrow) then
				h.arrow:SetTexture(collapsed[sec.key] and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
			end
			h:Show()
			y = y + SECTION_H
			curParent = sec.key
		else
			if sec.parent ~= curParent then
				NewLine()
				curParent = sec.parent
			end
			local isCollapsed = isCat and collapsed[sec.key]
			local secW, secH = Measure(sec, cols, CELL, isCollapsed)
			if x > 0 and x + secW > maxW then
				x = 0
				y = y + rowH + SECTION_GAP_Y
				rowH = 0
			end

			hi = hi + 1
			local h = self:GetHeader(hi)
			h.catKey = isCat and sec.key or nil
			h.menuKey = isCat and sec.key ~= "FREE" and sec.menuKey or nil
			h.BCView, h.BCSec = self, sec
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
			h:SetWidth(secW)
			local title = sec.name or sec.key
			if sec.key ~= "FREE" and sec.count then title = title .. " |cff888888" .. sec.count .. "|r" end
			if isCollapsed then title = "+ " .. title end
			h.text:SetText(title)
			local col = (sec.menuKey and ns.db.custom[sec.menuKey]) and skin.customColor or skin.headerColor
			h.r, h.g, h.b = col[1], col[2], col[3]
			h.text:SetTextColor(h.r, h.g, h.b)
			FitHitToText(h, h.text:GetStringWidth())
			h:Show()

			if not isCollapsed then
				for _, g in ipairs(sec.groups) do
					local gx, gy = x + (g.x or 0), y + HEADER_H + (g.y or 0)
					if g.label then
						ei = ei + 1
						local lab = self:GetExpLabel(ei)
						lab.expac = g.expac
						lab.BCGroup = g
						lab:ClearAllPoints()
						lab:SetPoint("TOPLEFT", self.content, "TOPLEFT", gx, -gy)
						lab:SetWidth(g.w)
						lab.text:SetText(g.label)
						lab.text:SetTextColor(g.r, g.g, g.b)
						lab.line:SetColorTexture(g.r, g.g, g.b, 0.5)
						FitHitToText(lab, lab.text:GetStringWidth())
						lab:Show()
						gy = gy + EXP_H
					end
					for j, e in ipairs(g.entries) do
						local col2 = (j - 1) % cols
						local row = floor((j - 1) / cols)
						Place(e, gx + col2 * CELL, gy + row * CELL)
					end
				end
			end

			maxRight = max(maxRight, x + secW)
			x = x + secW + SECTION_GAP_X
			rowH = max(rowH, secH)
		end
	end

	local contentH = max(y + rowH, CELL)
	if not self.hasData then contentH = 60 end

	local barShown
	if self.kind == "bags" then barShown = s.showBagBar
	elseif self.kind == "guild" then barShown = true   -- Fachwahl
	else barShown = s.showBankBar end
	local barH = barShown and BAR_H or 0
	self.bar:SetShown(barShown)
	self.content:ClearAllPoints()
	self.content:SetPoint("TOPLEFT", skin.pad, -(skin.top + barH))
	if barShown then self:UpdateBar() end
	self.missing:SetShown(not self.hasData)
	if not self.hasData then self.missing:SetText(self:MissingText()) end

	-- Fenster auf die tatsächlich genutzte Breite (große Tasche: volle Spaltenbreite)
	local usedW = isCat and maxRight or max(maxW, maxRight)
	if usedW <= 0 then usedW = maxW end
	local minWidth = MIN_WIDTH
	if self.kind == "bank" then
		self:UpdateChrome()   -- erst Beschriftungen setzen, dann messen
		minWidth = max(minWidth, self:FooterWidth())
	end
	for i2 = 1, si do
		local sh = self.secHeaders[i2]
		sh:SetWidth(max(usedW, minWidth - skin.pad * 2))
		FitHitToText(sh, 14 + sh.text:GetStringWidth())
	end
	local width = max(usedW + skin.pad * 2, minWidth)
	self.content:SetSize(width - skin.pad * 2, contentH)
	frame:SetSize(width, contentH + barH + skin.top + skin.bottom + 4)
	if self.kind == "guild" then self:UpdateGuildMode() end
	self:UpdateChrome()
end

-- Breite, die die Bank-Fußzeile braucht, damit sich nichts überlappt
function View:FooterWidth()
	local f, skin = self.frame, ns.skin
	local w = skin.pad * 2 + 14 + f.money:GetStringWidth() + f.tabChar:GetWidth()
	if ns.HAS_WARBAND then w = w + 4 + f.tabWarband:GetWidth() end
	if self.live then w = w + 10 + f.deposit:GetWidth() end
	if self.live and self.source == "warband" then w = w + 8 + f.wDeposit:GetWidth() + 4 + f.wWithdraw:GetWidth() end
	return w + 12
end

function View:MissingText()
	if self.kind == "guild" then return L.MISSING_GUILD end
	if self.kind == "bank" then
		if self.live then return L.NO_TAB_YET end
		if self.source == "warband" then return L.MISSING_WARBAND end
		local c = ns.db.chars[self.charKey]
		return L.MISSING_BANK:format(c and c.name or "?")
	end
	return L.MISSING_BAGS
end

---------------------------------------------------------------------------
-- Aktualisieren
---------------------------------------------------------------------------
function View:RefreshInPlace()
	for _, list in pairs(self.live_buttons) do
		for _, b in pairs(list) do
			if b:IsShown() and b.BCItem then
				local it = b.BCItem
				local info = C_Container.GetContainerItemInfo(it.bag, it.slot)
				if not info or info.itemID ~= it.itemID then
					UpdateEmptyButton(b)
				else
					local count = info.stackCount or 1
					if it.group then
						count = 0
						for _, g in ipairs(it.group) do
							local gi = C_Container.GetContainerItemInfo(g.bag, g.slot)
							if gi and gi.itemID == it.itemID then count = count + (gi.stackCount or 1) end
						end
					end
					it.count, it.locked = count, info.isLocked
					ApplyCorners(b, it)
					SetItemButtonDesaturated(b, it.locked or b.BCBlocked)
				end
			end
		end
	end
	self:UpdateChrome()
end

function View:RequestUpdate(force)
	self.dirty = true
	if not self.frame:IsShown() then return end
	if not force and self.live and ns.s.combatFreeze and InCombatLockdown() then
		self.combatDirty = true
		self:RefreshInPlace()
		return
	end
	if self.pending then return end
	self.pending = true
	C_Timer.After(force and 0 or 0.05, function() self:Layout() end)
end

function ns.RequestUpdate(force)
	for _, v in ipairs(ns.views) do v:RequestUpdate(force) end
end

function ns.OnCombatEnd()
	for _, v in ipairs(ns.views) do
		if v.combatDirty then
			v.combatDirty = false
			v:RequestUpdate(true)
		end
	end
end

function View:ApplySearch()
	local fn = self.searchFn
	local function Apply(b)
		if b:IsShown() and b.BCItem then
			b:SetAlpha((fn and not fn(b.BCItem)) and 0.2 or (b.BCBlocked and 0.4 or 1))
		end
	end
	for _, list in pairs(self.live_buttons) do
		for _, b in pairs(list) do Apply(b) end
	end
	for i = 1, self.cachedUsed do Apply(self.cached[i]) end
end

function View:UpdateLock(bag, slot)
	local b = self.live_buttons[bag] and self.live_buttons[bag][slot]
	if not b or not b:IsShown() then return end
	local info = C_Container.GetContainerItemInfo(bag, slot)
	SetItemButtonDesaturated(b, (info and info.isLocked) or b.BCBlocked)
end

function View:UpdateCooldowns()
	if not self.frame:IsShown() or not self.live then return end
	for _, list in pairs(self.live_buttons) do
		for _, b in pairs(list) do
			if b:IsShown() and b.BCItem and b.UpdateCooldown then b:UpdateCooldown(b.BCItem.icon) end
		end
	end
end

---------------------------------------------------------------------------
-- Kopf- und Fußzeile
---------------------------------------------------------------------------
function View:UpdateChrome()
	local f = self.frame
	local c = ns.db.chars[self.charKey] or ns.MyChar()

	-- Titel / Charakterwahl
	local title
	if self.kind == "guild" then
		local g = self.charKey and ns.db.guilds[self.charKey]
		title = "|cff40ff40<" .. ((g and g.name) or L.GUILD_BANK) .. ">|r"
		if g and g.realm and g.realm ~= ns.MyChar().realm then title = title .. "|cff888888-" .. g.realm .. "|r" end
	elseif self.kind == "bank" and self.source == "warband" then
		title = "|cff4fc3f7" .. L.WARBAND_BANK .. "|r"
	else
		title = ns.ClassColored(c, true)
		if self.kind == "bank" then title = L.BANK_OF:format(title) end
	end
	if self.kind == "guild" then
		if not (ns.guildBankOpen and self.charKey == ns.MyGuildKey()) then title = title .. " |cff888888(" .. L.OFFLINE .. ")|r" end
	elseif not self.live then
		title = title .. " |cff888888(" .. L.OFFLINE .. ")|r"
	end
	f.charText:SetText(title)
	f.charBtn:SetWidth(min(f.charText:GetStringWidth() + 22, 220))

	-- Gold
	local money
	if self.kind == "guild" then
		local g = self.charKey and ns.db.guilds[self.charKey]
		money = g and g.money
	elseif self.kind == "bank" and self.source == "warband" then
		money = ns.db.warband.money
	elseif self.live and self.kind == "bags" then
		money = GetMoney()
	elseif self.kind == "bags" then
		money = c.money
	end
	f.money:SetText(money and GetMoneyString(money, true) or "")

	-- Plätze
	if self.slotsTotal and self.slotsTotal > 0 then
		local freeSlots = self.slotsTotal - self.slotsUsed
		f.slots:SetText(L.FREE_SLOTS:format(freeSlots, self.slotsTotal))
		if freeSlots <= 5 and self.live then f.slots:SetTextColor(1, 0.3, 0.3) else f.slots:SetTextColor(0.8, 0.8, 0.8) end
	else
		f.slots:SetText("")
	end

	-- Buttons je nach Modus
	if f.sortBtn then f.sortBtn:SetEnabled(self.live) f.sortBtn:SetAlpha(self.live and 1 or 0.35) end
	if f.sell then
		local show = false
		if self.live and ns.merchantOpen then
			local value, list = ns.JunkInfo()
			if #list > 0 then
				f.sell:SetText(L.BTN_SELL .. "  " .. GetMoneyString(value, true))
				f.sell:SetWidth(f.sell:GetTextWidth() + 20)
				show = true
			end
		end
		f.sell:SetShown(show)
	end
	if f.gDeposit then
		local live = GuildIsLive(self)
		f.gDeposit:SetShown(live and StaticPopupDialogs["GUILDBANK_DEPOSIT"] ~= nil)
		f.gWithdraw:SetShown(live and StaticPopupDialogs["GUILDBANK_WITHDRAW"] ~= nil and CanWithdrawGuildBankMoney and CanWithdrawGuildBankMoney())
	end
	if self.kind == "bank" then
		f.tabChar:SetEnabled(self.source ~= "bank")
		f.tabWarband:SetEnabled(self.source ~= "warband")
		f.tabWarband:SetShown(ns.HAS_WARBAND)
		f.deposit:SetShown(self.live)
		local label = self.source == "warband" and L.BTN_DEPOSIT_WARBAND or L.BTN_DEPOSIT
		if f.deposit:GetText() ~= label then
			f.deposit:SetText(label)
			f.deposit:SetWidth(f.deposit:GetTextWidth() + 20)
		end
		local gold = self.live and self.source == "warband"
		f.wDeposit:SetShown(gold and StaticPopupDialogs["BANK_MONEY_DEPOSIT"] ~= nil)
		f.wWithdraw:SetShown(gold and StaticPopupDialogs["BANK_MONEY_WITHDRAW"] ~= nil)
		if gold then
			f.wDeposit:SetEnabled(CanMoveWarbandMoney("CanDepositMoney"))
			f.wWithdraw:SetEnabled(CanMoveWarbandMoney("CanWithdrawMoney"))
		end
	end
end

function View:SyncBankPanel()
	if not ns.bags or not ns.bags.live_buttons then return end
	for _, list in pairs(ns.bags.live_buttons) do
		for _, b in pairs(list) do ApplyBagClicks(b) end
	end
end
ns.SyncBagClicks = function() View.SyncBankPanel(ns.bags) end

---------------------------------------------------------------------------
-- Fenster bauen
---------------------------------------------------------------------------
-- Kopfzeilen-Knopf im flachen Stil: dunkles Feld, 1px-Rand, einfarbiges goldenes Symbol.
-- icon = { atlas, fallbackTexture }
local GOLD = { 1, 0.82, 0.35 }
local function IconButton(parent, icon, tooltip, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(20, 20)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.1, 0.1, 0.12, 0.9)
	local edges = {}
	for i = 1, 4 do
		local e = b:CreateTexture(nil, "BORDER")
		e:SetColorTexture(1, 1, 1, 1)
		e:SetVertexColor(0.3, 0.3, 0.33, 1)
		edges[i] = e
	end
	edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT"); edges[1]:SetHeight(1)
	edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(1)
	edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT"); edges[3]:SetWidth(1)
	edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(1)
	local t = b:CreateTexture(nil, "ARTWORK")
	t:SetPoint("TOPLEFT", 2, -2)
	t:SetPoint("BOTTOMRIGHT", -2, 2)
	if not (icon[1] and t:SetAtlas(icon[1])) then
		t:SetTexture(icon[2])
		t:SetTexCoord(0.1, 0.9, 0.1, 0.9)
	end
	t:SetDesaturated(true)
	t:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
	b.icon = t
	local function Hover(on)
		t:SetVertexColor(on and 1 or GOLD[1], on and 1 or GOLD[2], on and 1 or GOLD[3])
		for _, e in ipairs(edges) do
			if on then e:SetVertexColor(0.31, 0.76, 0.97, 1) else e:SetVertexColor(0.3, 0.3, 0.33, 1) end
		end
	end
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function(self)
		Hover(true)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(type(tooltip) == "function" and tooltip() or tooltip)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() Hover(false); GameTooltip_Hide() end)
	return b
end

local function SmallButton(parent, text, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetHeight(20)
	b:SetText(text)
	b:SetWidth(b:GetTextWidth() + 20)
	b:SetScript("OnClick", onClick)
	ns.SkinCall("Button", b)
	return b
end

-- Gold ein-/auszahlen (Kriegsmeutenbank). Zweiter Klick schließt das Fenster wieder.
local function WarbandMoneyPopup(which, other)
	StaticPopup_Hide(other)
	if StaticPopup_Visible(which) then
		StaticPopup_Hide(which)
	else
		StaticPopup_Show(which, nil, nil, { bankType = ns.BANKTYPE_ACCOUNT })
	end
end

---------------------------------------------------------------------------
-- Gildenbank: Log, Geldlog, Info (wie die Blizzard-Reiter)
---------------------------------------------------------------------------
local function LogTime(y, m, d, h)
	if RecentTimeDate then
		local ok, txt = pcall(RecentTimeDate, y, m, d, h)
		if ok and txt then return (GUILD_BANK_LOG_TIME or " (%s)"):format(txt) end
	end
	return ""
end

local function Fmt(global, fallback, ...)
	local f = _G[global] or fallback
	local ok, txt = pcall(string.format, f, ...)
	return ok and txt or ""
end

function View:CreateGuildPanel(f, pad, skin)
	self.gMode = "items"
	local modes = {}
	local last
	for _, m in ipairs({ { "info", GUILD_BANK_TAB_INFO or L.GLOG_INFO }, { "money", GUILD_BANK_MONEY_LOG or L.GLOG_MONEY }, { "log", GUILD_BANK_LOG or L.GLOG_LOG } }) do
		local b = SmallButton(self.bar, m[2], function()
			self.gMode = (self.gMode == m[1]) and "items" or m[1]
			self:UpdateGuildMode(true)
		end)
		b:SetHeight(18)
		if last then b:SetPoint("RIGHT", last, "LEFT", -3, 0) else b:SetPoint("RIGHT", self.bar, "RIGHT", 0, 0) end
		b.mode = m[1]
		modes[#modes + 1] = b
		last = b
	end
	self.gModeButtons = modes

	local panel = CreateFrame("Frame", nil, f)
	panel:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, 0)
	panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -pad, skin.bottom)
	panel:Hide()
	self.gPanel = panel

	-- Log-Anzeige
	local log = CreateFrame("ScrollingMessageFrame", nil, panel)
	log:SetAllPoints()
	log:SetFontObject(GameFontHighlightSmall)
	log:SetJustifyH("LEFT")
	log:SetFading(false)
	log:SetMaxLines(500)
	log:SetHyperlinksEnabled(true)
	log:EnableMouseWheel(true)
	log:SetScript("OnMouseWheel", function(fr, d) if d > 0 then fr:ScrollUp() else fr:ScrollDown() end end)
	log:SetScript("OnHyperlinkEnter", function(fr, link)
		GameTooltip:SetOwner(fr, "ANCHOR_CURSOR")
		GameTooltip:SetHyperlink(link)
		GameTooltip:Show()
	end)
	log:SetScript("OnHyperlinkLeave", GameTooltip_Hide)
	log:SetScript("OnHyperlinkClick", function(_, link, text) HandleModifiedItemClick(text) end)
	self.gLog = log

	-- Info-Text (editierbar mit Rechten)
	local sf = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
	sf:SetPoint("TOPLEFT", 0, 0)
	sf:SetPoint("BOTTOMRIGHT", -22, 26)
	local eb = CreateFrame("EditBox", nil, sf)
	eb:SetMultiLine(true)
	eb:SetAutoFocus(false)
	eb:SetFontObject(GameFontHighlightSmall)
	eb:SetMaxLetters(MAX_GUILDBANK_TAB_TEXT_LENGTH or 500)
	eb:SetWidth(300)
	eb:SetScript("OnEscapePressed", eb.ClearFocus)
	sf:SetScrollChild(eb)
	sf:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(w) end)
	sf:EnableMouse(true)
	sf:SetScript("OnMouseDown", function() if eb:IsEnabled() then eb:SetFocus() end end)
	local save = SmallButton(panel, SAVE or "Save", function()
		local tab = self.tabFilter and self.tabFilter - ns.GUILD_BAG_BASE
		if tab and SetGuildBankText then SetGuildBankText(tab, eb:GetText()) end
		eb:ClearFocus()
	end)
	save:SetPoint("BOTTOMRIGHT", 0, 2)
	self.gInfo, self.gInfoScroll, self.gInfoSave = eb, sf, save

	local function Refresh() if self.frame:IsShown() and self.gMode ~= "items" then self:UpdateGuildMode() end end
	ns.On("GUILDBANKLOG_UPDATE", Refresh)
	ns.On("GUILDBANK_UPDATE_TEXT", Refresh)
end

function View:UpdateGuildMode(query)
	if not self.gPanel then return end
	local mode = self.gMode or "items"
	local live = GuildIsLive(self)
	if not live then mode = "items"; self.gMode = "items" end
	for _, b in ipairs(self.gModeButtons) do
		b:SetShown(live)
		if b.LockHighlight then if b.mode == mode then b:LockHighlight() else b:UnlockHighlight() end end
	end
	self.content:SetShown(mode == "items")
	self.gPanel:SetShown(mode ~= "items")
	if mode == "items" then return end

	local tab = self.tabFilter and (self.tabFilter - ns.GUILD_BAG_BASE) or (GetCurrentGuildBankTab and GetCurrentGuildBankTab()) or 1
	local log, eb = self.gLog, self.gInfo
	log:SetShown(mode ~= "info")
	self.gInfoScroll:SetShown(mode == "info")
	self.gInfoSave:SetShown(false)

	if mode == "info" then
		if query and QueryGuildBankText then QueryGuildBankText(tab) end
		if not eb:HasFocus() then eb:SetText(GetGuildBankText and GetGuildBankText(tab) or "") end
		local canEdit = CanEditGuildTabInfo and CanEditGuildTabInfo(tab)
		eb:SetEnabled(canEdit and true or false)
		self.gInfoSave:SetShown(canEdit and true or false)
		return
	end

	log:Clear()
	if mode == "log" then
		if query and QueryGuildBankLog then QueryGuildBankLog(tab) end
		local n = GetNumGuildBankTransactions and GetNumGuildBankTransactions(tab) or 0
		for i = 1, n do
			local typ, name, link, count, tab1, tab2, y, m, d, h = GetGuildBankTransaction(tab, i)
			name = NORMAL_FONT_COLOR_CODE .. (name or UNKNOWN or "?") .. FONT_COLOR_CODE_CLOSE
			local msg
			if typ == "deposit" then
				msg = Fmt("GUILDBANK_DEPOSIT_FORMAT", "%s deposited %s", name, link or "?")
			elseif typ == "withdraw" then
				msg = Fmt("GUILDBANK_WITHDRAW_FORMAT", "%s withdrew %s", name, link or "?")
			elseif typ == "move" then
				msg = Fmt("GUILDBANK_MOVE_FORMAT", "%s moved %s from %s to %s", name, link or "?",
					(GetGuildBankTabInfo(tab1 or 0)) or "?", (GetGuildBankTabInfo(tab2 or 0)) or "?")
			end
			if msg then
				if count and count > 1 then msg = msg .. Fmt("GUILDBANK_LOG_QUANTITY", " x %d", count) end
				log:AddMessage(msg .. LogTime(y, m, d, h))
			end
		end
		if n == 0 then log:AddMessage("|cff888888" .. (GUILD_BANK_LOG_EMPTY or L.GLOG_EMPTY) .. "|r") end
	else
		if query and QueryGuildBankLog then QueryGuildBankLog((MAX_GUILDBANK_TABS or 8) + 1) end
		local n = GetNumGuildBankMoneyTransactions and GetNumGuildBankMoneyTransactions() or 0
		for i = 1, n do
			local typ, name, amount, y, m, d, h = GetGuildBankMoneyTransaction(i)
			name = NORMAL_FONT_COLOR_CODE .. (name or UNKNOWN or "?") .. FONT_COLOR_CODE_CLOSE
			local money = GetMoneyString(amount or 0, true)
			local fmt = ({
				deposit = "GUILDBANK_DEPOSIT_MONEY_FORMAT",
				withdraw = "GUILDBANK_WITHDRAW_MONEY_FORMAT",
				repair = "GUILDBANK_REPAIR_MONEY_FORMAT",
				withdrawForTab = "GUILDBANK_WITHDRAWFORTAB_MONEY_FORMAT",
				buyTab = "GUILDBANK_BUYTAB_MONEY_FORMAT",
				depositSummary = "GUILDBANK_AWARD_MONEY_SUMMARY_FORMAT",
			})[typ]
			local msg
			if typ == "depositSummary" then
				msg = Fmt(fmt, "%s", money)
			elseif fmt then
				msg = Fmt(fmt, "%s %s", name, money)
			end
			if msg and msg ~= "" then log:AddMessage(msg .. LogTime(y, m, d, h)) end
		end
		if n == 0 then log:AddMessage("|cff888888" .. (GUILD_BANK_LOG_EMPTY or L.GLOG_EMPTY) .. "|r") end
	end
	log:ScrollToBottom()
end


function View:SavePosition()
	local point, _, relPoint, x, y = self.frame:GetPoint(1)
	ns.s[self:SettingKey("point")] = { point, relPoint, x, y }
end

function View:RestorePosition()
	local f = self.frame
	f:ClearAllPoints()
	local p = ns.s[self:SettingKey("point")]
	if p then
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	elseif self.kind == "bank" then
		f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 60, -110)
	elseif self.kind == "guild" then
		f:SetPoint("TOP", UIParent, "TOP", 0, -110)
	else
		f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 110)
	end
end

function View:ApplyScale()
	self.frame:SetScale(ns.s.scale or 1)
end

function View:Build()
	local skin = ns.skin
	local isBank = self.kind == "bank"
	local isGuild = self.kind == "guild"
	local FRAME_NAMES = { bags = "BagCompassFrame", bank = "BagCompassBankFrame", guild = "BagCompassGuildFrame" }
	local f = CreateFrame("Frame", FRAME_NAMES[self.kind], UIParent, "BackdropTemplate")
	self.frame = f
	f.view = self
	f.topH = skin.top
	f:Hide()
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(frame)
		frame:StopMovingOrSizing()
		self:SavePosition()
	end)
	tinsert(UISpecialFrames, f:GetName())
	ns.SkinCall("Frame", f)
	C_Timer.After(0.2, function() ns.ApplyBackground(f) end)  -- nach evtl. verzögertem Skin

	local pad = skin.pad

	-- Kopfzeile: Charakterwahl
	local charBtn = CreateFrame("Button", nil, f)
	charBtn:SetHeight(20)
	charBtn:SetPoint("TOPLEFT", pad, -(skin.top - 20) / 2 - 1)
	local charText = charBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	charText:SetPoint("LEFT", 0, 0)
	charText:SetJustifyH("LEFT")
	charText:SetWordWrap(false)
	ns.SkinCall("Font", charText)
	local arrow = charBtn:CreateTexture(nil, "OVERLAY")
	arrow:SetSize(12, 12)
	arrow:SetPoint("LEFT", charText, "RIGHT", 4, -1)
	if not arrow:SetAtlas("friendslist-categorybutton-arrow-down") then
		arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
	end
	local hl = charBtn:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.08)
	charBtn:SetScript("OnClick", function(btn) ns.OpenCharacterMenu(btn, self) end)
	charBtn:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(L.TT_CHARS)
		GameTooltip:AddLine(L.TT_TOTAL_GOLD:format(GetMoneyString(ns.TotalGold(), true)), 1, 1, 1)
		GameTooltip:Show()
	end)
	charBtn:SetScript("OnLeave", GameTooltip_Hide)
	f.charBtn, f.charText = charBtn, charText

	-- Kopfzeile rechts
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButtonNoScripts")
	-- alles in der Kopfzeile auf dieselbe Mittellinie wie Name und Suche
	close:SetSize(22, 22)
	close:SetPoint("RIGHT", f, "TOPRIGHT", -pad + 4, -skin.top / 2 - 1)
	close:SetScript("OnClick", function() f:Hide() end)
	ns.SkinCall("CloseButton", close)

	local opt = IconButton(f, { nil, "Interface\\WorldMap\\Gear_64Grey" },
		L.BTN_OPTIONS .. "\n|cff999999" .. L.HINT_FAV .. "\n" .. L.HINT_ASSIGN .. "|r", function(btn, mouse)
		if mouse == "RightButton" then ns.OpenOptions() else ns.OpenMenu(btn, self) end
	end)
	opt:SetPoint("RIGHT", close, "LEFT", -2, 0)

	local viewBtn = IconButton(f, { nil, "Interface\\Icons\\INV_Misc_Bag_10" }, L.BTN_VIEW, function()
		local key = self:SettingKey("view")
		ns.s[key] = (ns.s[key] == "grid") and "category" or "grid"
		self:RequestUpdate(true)
	end)
	viewBtn:SetPoint("RIGHT", opt, "LEFT", -4, 0)

	local sortBtn = IconButton(f, { "bags-button-autosort-up", "Interface\\Icons\\INV_Pet_Broom" }, L.BTN_SORT, function() self:Sort() end)
	sortBtn:SetPoint("RIGHT", viewBtn, "LEFT", -4, 0)
	f.sortBtn = sortBtn
	local leftMost = sortBtn

	if self.kind == "bags" then
		local bankBtn = IconButton(f, { "Banker", "Interface\\Icons\\INV_Misc_Coin_02" }, L.BTN_BANK, function()
			ns.bank:Open(self.charKey, "bank")
		end)
		bankBtn:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
		leftMost = bankBtn
	end
	local barKey = (isBank or isGuild) and "showBankBar" or "showBagBar"
	local barBtn = IconButton(f, { nil, "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag" }, (isBank or isGuild) and L.BTN_TABBAR or L.BTN_BAGBAR, function()
		ns.s[barKey] = not ns.s[barKey]
		self:RequestUpdate(true)
	end)
	barBtn:SetPoint("RIGHT", leftMost, "LEFT", -4, 0)
	if isGuild then barBtn:Hide() else leftMost = barBtn end

	local search = CreateFrame("EditBox", f:GetName() .. "Search", f, "SearchBoxTemplate")
	search:SetHeight(20)
	search:SetPoint("LEFT", charBtn, "RIGHT", 12, 0)
	search:SetPoint("RIGHT", leftMost, "LEFT", -10, 0)
	search:SetAutoFocus(false)
	if search.Instructions then search.Instructions:SetText(L.SEARCH) end
	search:HookScript("OnTextChanged", function(eb)
		self.searchFn = ns.CompileQuery(eb:GetText())
		self:ApplySearch()
	end)
	search:HookScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
	search:HookScript("OnEnter", function(eb)
		GameTooltip:SetOwner(eb, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L.SEARCH_HELP_TITLE)
		GameTooltip:AddLine(L.SEARCH_HELP, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	search:HookScript("OnLeave", GameTooltip_Hide)
	ns.SkinCall("EditBox", search)
	f.search = search

	-- Leiste: Taschen bzw. Bankfächer
	local bar = CreateFrame("Frame", nil, f)
	bar:SetHeight(BAR_H)
	bar:SetPoint("TOPLEFT", pad, -skin.top - 2)
	bar:SetPoint("RIGHT", f, "RIGHT", -pad, 0)
	bar:Hide()
	self.bar = bar
	self.barButtons = {}
	if isBank then
		self.buy = {}
		for _, bt in ipairs({ ns.BANKTYPE_CHAR, ns.BANKTYPE_ACCOUNT }) do
			local ok, buy = pcall(CreateFrame, "Button", nil, bar, "BankPanelPurchaseButtonScriptTemplate")
			if ok and buy then
				buy:SetAttribute("overrideBankType", bt)
				buy:SetSize(BAR_BTN, BAR_BTN)
				local icon = buy:CreateTexture(nil, "ARTWORK")
				icon:SetAllPoints()
				icon:SetTexture(EMPTY_BAG)
				local plus = buy:CreateFontString(nil, "OVERLAY", "GameFontGreenLarge")
				plus:SetPoint("CENTER", 0, 0)
				plus:SetText("+")
				local hl = buy:CreateTexture(nil, "HIGHLIGHT")
				hl:SetAllPoints()
				hl:SetColorTexture(1, 1, 1, 0.2)
				buy:SetScript("OnEnter", function(btn)
					GameTooltip:SetOwner(btn, "ANCHOR_TOP")
					GameTooltip:SetText(L.BTN_BUY_TAB)
					if C_Bank and C_Bank.FetchNextPurchasableBankTabData then
						local okc, data = pcall(C_Bank.FetchNextPurchasableBankTabData, bt)
						if okc and data and data.tabCost then
							local col = data.tabCost > GetMoney() and RED_FONT_COLOR or WHITE_FONT_COLOR
							GameTooltip:AddLine(L.COST:format(col:WrapTextInColorCode(GetMoneyString(data.tabCost, true))))
						end
					end
					GameTooltip:Show()
				end)
				buy:SetScript("OnLeave", GameTooltip_Hide)
				buy:Hide()
				self.buy[bt] = buy
			end
		end
	end

	-- Inhalt
	local content = CreateFrame("Frame", nil, f)
	content:SetPoint("TOPLEFT", pad, -skin.top)
	content:SetSize(100, 100)
	self.content = content
	if isGuild then self:CreateGuildPanel(f, pad, skin) end   -- braucht content als Anker

	local missing = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	missing:SetPoint("TOPLEFT", 0, -10)
	missing:SetPoint("RIGHT")
	missing:SetJustifyH("LEFT")
	missing:Hide()
	self.missing = missing

	-- Fußzeile
	local money = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	money:SetPoint("BOTTOMRIGHT", -pad - 14, (skin.bottom - 12) / 2)
	f.money = money

	local slots = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.slots = slots

	if isBank then
		f.tabChar = SmallButton(f, L.TAB_CHARACTER, function() self:SetSource("bank") end)
		f.tabChar:SetPoint("BOTTOMLEFT", pad, (skin.bottom - 20) / 2)
		f.tabWarband = SmallButton(f, L.TAB_WARBAND, function() self:SetSource("warband") end)
		f.tabWarband:SetPoint("LEFT", f.tabChar, "RIGHT", 4, 0)
		f.deposit = SmallButton(f, L.BTN_DEPOSIT, function()
			if C_Bank and C_Bank.AutoDepositItemsIntoBank then
				C_Bank.AutoDepositItemsIntoBank(self:BankType())
			elseif DepositReagentBank then
				DepositReagentBank()
			end
		end)
		f.deposit:SetPoint("LEFT", ns.HAS_WARBAND and f.tabWarband or f.tabChar, "RIGHT", 10, 0)
		slots:SetPoint("RIGHT", self.bar, "RIGHT", 0, 0)  -- Bank: freie Plätze rechts in der Fächerleiste
		-- Gold der Kriegsmeutenbank: links neben dem Kontostand, Blizzards eigene Eingabefenster
		f.wWithdraw = SmallButton(f, L.BTN_GWITHDRAW, function() WarbandMoneyPopup("BANK_MONEY_WITHDRAW", "BANK_MONEY_DEPOSIT") end)
		f.wWithdraw:SetPoint("RIGHT", money, "LEFT", -8, 0)
		f.wDeposit = SmallButton(f, L.BTN_GDEPOSIT, function() WarbandMoneyPopup("BANK_MONEY_DEPOSIT", "BANK_MONEY_WITHDRAW") end)
		f.wDeposit:SetPoint("RIGHT", f.wWithdraw, "LEFT", -4, 0)
	else
		slots:SetPoint("BOTTOMLEFT", pad, (skin.bottom - 10) / 2)
		local sell = SmallButton(f, L.BTN_SELL, function() ns.SellJunk() end)
		sell:SetPoint("LEFT", slots, "RIGHT", 10, 0)
		sell:Hide()
		f.sell = sell
		if isGuild then
			f.gDeposit = SmallButton(f, L.BTN_GDEPOSIT, function() StaticPopup_Show("GUILDBANK_DEPOSIT") end)
			f.gDeposit:SetPoint("LEFT", slots, "RIGHT", 10, 0)
			f.gWithdraw = SmallButton(f, L.BTN_GWITHDRAW, function() StaticPopup_Show("GUILDBANK_WITHDRAW") end)
			f.gWithdraw:SetPoint("LEFT", f.gDeposit, "RIGHT", 4, 0)
		end
	end

	-- Größe ziehen = Spaltenanzahl ändern
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(14, 14)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function()
		local key = self:SettingKey("columns")
		local startX = GetCursorPosition()
		local startCols = ns.s[key]
		local cell = (ns.s.iconSize or BASE) + GAP
		grip:SetScript("OnUpdate", function()
			local cx = GetCursorPosition()
			local dx = (cx - startX) / (f:GetEffectiveScale())
			local cols = max(6, min(40, startCols + floor(dx / cell + 0.5)))
			if cols ~= ns.s[key] then
				ns.s[key] = cols
				self:Layout()
			end
		end)
	end)
	grip:SetScript("OnMouseUp", function() grip:SetScript("OnUpdate", nil) end)
	grip:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(L.TT_RESIZE)
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", GameTooltip_Hide)

	f:SetScript("OnShow", function()
		PlaySound(SOUNDKIT.IG_BACKPACK_OPEN)
		self:SyncBankPanel()
		if self.dirty then self:Layout() else self:UpdateChrome() end
	end)
	f:SetScript("OnHide", function()
		PlaySound(SOUNDKIT.IG_BACKPACK_CLOSE)
		search:ClearFocus()
		if search:GetText() ~= "" then search:SetText("") end
		if self.kind == "bags" then
			if self.live and C_NewItems and C_NewItems.ClearAll then C_NewItems.ClearAll() end
			-- "Neu" startet bei den nächsten neuen Items wieder aufgeklappt
			ns.db.collapsed.NEW = nil
			-- Blizzard-Status mitziehen, damit B nicht doppelt gedrückt werden muss
			if not ns.syncing then ns.HideBlizzardBags() end
		elseif self.kind == "guild" then
			if ns.guildBankOpen and ns.s.replaceGuild and not ns.guildClosing then
				if C_PlayerInteractionManager and Enum.PlayerInteractionType then
					C_PlayerInteractionManager.ClearInteraction(Enum.PlayerInteractionType.GuildBanker)
				elseif CloseGuildBankFrame then
					CloseGuildBankFrame()
				end
			end
		elseif ns.bankOpen and ns.s.replaceBank then
			if C_Bank and C_Bank.CloseBankFrame then C_Bank.CloseBankFrame() elseif CloseBankFrame then CloseBankFrame() end
		end
		if self.kind == "bank" and ns.SyncBagClicks then ns.SyncBagClicks() end
		-- beim nächsten Öffnen wieder den eigenen Charakter zeigen
		if self.kind ~= "guild" and self.charKey ~= ns.charKey then
			self.charKey = ns.charKey
		end
		if self.kind == "bags" then self.tabFilter = nil end
		self.dirty = true
	end)

	self:ApplyScale()
	self:RestorePosition()
end

---------------------------------------------------------------------------
-- Leiste: Taschen (anlegen/tauschen) bzw. Bankfächer (filtern/kaufen)
---------------------------------------------------------------------------
function View:HighlightBag(bag)
	if not bag then return self:ApplySearch() end
	local function Apply(b)
		if b:IsShown() then b:SetAlpha(b.BCBag == bag and 1 or 0.25) end
	end
	for _, list in pairs(self.live_buttons) do
		for _, b in pairs(list) do Apply(b) end
	end
	for i = 1, self.cachedUsed do Apply(self.cached[i]) end
end

local function BarOnClick(btn)
	local v = btn.view
	if btn.mode == "bag" then
		if CursorHasItem() then
			if v.live and btn.invID and not InCombatLockdown() then PutItemInBag(btn.invID) end
		else
			v.tabFilter = (v.tabFilter == btn.bag) and nil or btn.bag
			v:RequestUpdate(true)
		end
	elseif btn.mode == "tab" then
		if v.kind == "guild" then
			v.tabFilter = btn.bag
			if GuildIsLive(v) then
				ns.QueryGuildTab(btn.bag - ns.GUILD_BAG_BASE)
				if v.gMode and v.gMode ~= "items" then v:UpdateGuildMode(true) end
			end
		else
			v.tabFilter = (v.tabFilter == btn.bag) and nil or btn.bag
		end
		v:RequestUpdate(true)
	elseif btn.mode == "all" then
		v.tabFilter = nil
		v:RequestUpdate(true)
	end
end

local function BarOnEnter(btn)
	local v = btn.view
	GameTooltip:SetOwner(btn, "ANCHOR_TOP")
	if btn.mode == "bag" and v.live and btn.invID and GetInventoryItemID("player", btn.invID) then
		GameTooltip:SetInventoryItem("player", btn.invID)
	else
		GameTooltip:SetText(btn.title or "")
	end
	if btn.size then
		GameTooltip:AddLine(L.BAR_SLOTS:format(btn.free or 0, btn.size), 1, 1, 1)
	end
	if btn.hint then GameTooltip:AddLine(btn.hint, 0.7, 0.7, 0.7, true) end
	GameTooltip:Show()
	if btn.bag then v:HighlightBag(btn.bag) end
end

local function BarOnLeave(btn)
	GameTooltip_Hide()
	if btn.bag then btn.view:HighlightBag(nil) end
end

function View:GetBarButton(i)
	local b = self.barButtons[i]
	if b then return b end
	b = CreateFrame("Button", nil, self.bar)
	b:SetSize(BAR_BTN, BAR_BTN)
	b.view = self
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	b.count:SetPoint("BOTTOMRIGHT", -1, 1)
	b.sel = b:CreateTexture(nil, "OVERLAY")
	b.sel:SetPoint("TOPLEFT", -2, 2)
	b.sel:SetPoint("BOTTOMRIGHT", 2, -2)
	b.sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.sel:SetBlendMode("ADD")
	b.sel:Hide()
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.2)
	b:SetScript("OnClick", BarOnClick)
	b:SetScript("OnEnter", BarOnEnter)
	b:SetScript("OnLeave", BarOnLeave)
	b:SetScript("OnDragStart", function(btn)
		if btn.mode == "bag" and btn.view.live and btn.invID and not InCombatLockdown() then PickupBagFromSlot(btn.invID) end
	end)
	b:SetScript("OnReceiveDrag", function(btn)
		if btn.mode == "bag" and btn.view.live and btn.invID and not InCombatLockdown() then PutItemInBag(btn.invID) end
	end)
	self.barButtons[i] = b
	return b
end

local function FreeOf(view, bag, size)
	if view.live then return C_Container.GetContainerNumFreeSlots(bag) or 0 end
	local stored = ns.GetStored(view.charKey, view.source)
	local d = stored and stored[bag]
	local used = 0
	if d and d.items then for _ in pairs(d.items) do used = used + 1 end end
	return size - used
end

function View:UpdateBar()
	for _, b in ipairs(self.barButtons) do b:Hide() end
	if self.buy then for _, b in pairs(self.buy) do b:Hide() end end
	local i, x = 0, 0
	local function Next()
		i = i + 1
		local b = self:GetBarButton(i)
		b:ClearAllPoints()
		b:SetPoint("LEFT", self.bar, "LEFT", x, 0)
		x = x + BAR_BTN + 4
		b.sel:Hide()
		b.count:SetText("")
		b.icon:SetDesaturated(false)
		b.bag, b.invID, b.size, b.free, b.hint, b.title = nil, nil, nil, nil, nil, nil
		b:Show()
		return b
	end

	if self.kind == "bags" then
		local c = ns.db.chars[self.charKey]
		for _, bag in ipairs(ns.BAGS) do
			local b = Next()
			b.mode, b.bag = "bag", bag
			local size = self:BagSize(bag)
			b.size, b.free = size, FreeOf(self, bag, size)
			local tex
			if bag == 0 then
				tex = BACKPACK
				b.title = BACKPACK_TOOLTIP or L.CAT_BAGS
			else
				b.invID = C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(bag)
				if self.live then
					tex = b.invID and GetInventoryItemTexture("player", b.invID)
				else
					local id = c and c.bagItems and c.bagItems[bag]
					tex = id and C_Item.GetItemIconByID(id)
				end
				b.title = (bag == ns.REAGENT_BAG) and L.CAT_REAGENT or L.CAT_BAGS
				if self.live then b.hint = tex and L.BAR_BAG_HINT or L.BAR_EMPTY_HINT end
			end
			if not b.hint then b.hint = L.BAR_BAGONLY_HINT end
			b.sel:SetShown(self.tabFilter == bag)
			b.icon:SetTexture(tex or EMPTY_BAG)
			if size > 0 then b.count:SetText(b.free) end
		end
	else
		local tabs = ns.GetTabInfo(self.charKey, self.source)
		if self.kind ~= "guild" then
			local all = Next()
			all.mode, all.title = "all", L.BAR_ALL_TABS
			all.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
			all.sel:SetShown(self.tabFilter == nil)
		end
		for n, bag in ipairs(self:AllContainers()) do
			local size = self:BagSize(bag)
			if size > 0 then
				local b = Next()
				local t = tabs and tabs[bag]
				b.mode, b.bag = "tab", bag
				b.size, b.free = size, FreeOf(self, bag, size)
				b.title = (t and t.name and t.name ~= "") and t.name or L.BANK_TAB:format(n)
				b.hint = (self.kind ~= "guild") and L.BAR_TAB_HINT or nil
				-- Blizzard setzt für Fächer ohne gewähltes Symbol das Fragezeichen (134400)
				local icon = t and t.icon
				if not icon or icon == 0 or icon == 134400 or icon == "Interface\\Icons\\INV_Misc_QuestionMark" then
					icon = "Interface\\Icons\\INV_Misc_Bag_07"
				end
				b.icon:SetTexture(icon)
				b.count:SetText(b.free)
				b.sel:SetShown(self.tabFilter == bag)
			end
		end
		-- Fach kaufen (sicherer Blizzard-Button, Typ per Attribut)
		local bt = self:BankType()
		local buy = self.buy and self.buy[bt]
		if buy and self.live and C_Bank and C_Bank.CanPurchaseBankTab then
			local ok1, can = pcall(C_Bank.CanPurchaseBankTab, bt)
			local ok2, maxed = pcall(C_Bank.HasMaxBankTabs, bt)
			if ok1 and can and not (ok2 and maxed) then
				buy:ClearAllPoints()
				buy:SetPoint("LEFT", self.bar, "LEFT", x + 6, 0)
				buy:Show()
			end
		end
	end
end

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------
function View:Sort()
	if not self.live then return end
	PlaySound(SOUNDKIT.UI_BAG_SORTING_01 or 73400)
	if self.kind == "bags" then
		C_Container.SortBags()
	elseif C_Container.SortBank then
		C_Container.SortBank(self:BankType())
	elseif self.source == "warband" and C_Container.SortAccountBankBags then
		C_Container.SortAccountBankBags()
	elseif C_Container.SortBankBags then
		C_Container.SortBankBags()
	end
end

function View:SetCharacter(key)
	self.charKey = key or ns.charKey
	if self.kind == "bank" and self.source == "warband" then self.source = "bank" end
	self:RequestUpdate(true)
	if self.frame:IsShown() then self:Layout() end
end

function View:SetSource(source)
	self.source = source
	-- zuletzt gewählte Bankseite merken (auch über /reload und Logout)
	if self.kind == "bank" and (source == "bank" or source == "warband") then ns.s.bankSource = source end
	self.tabFilter = nil
	if self.kind == "bank" and source ~= "warband" then
		StaticPopup_Hide("BANK_MONEY_DEPOSIT")
		StaticPopup_Hide("BANK_MONEY_WITHDRAW")
	end
	self:SyncBankPanel()
	self:RequestUpdate(true)
	if self.kind == "bank" and ns.bags then ns.bags:RequestUpdate(true) end   -- Abdunkeln der Taschen-Items je Bankseite
end

function View:Open(charKey, source)
	if self.kind == "guild" then
		if charKey ~= self.charKey then self.tabFilter = nil end
		self.charKey = charKey or ns.MyGuildKey() or self.charKey
		self.dirty = true
		if self.frame:IsShown() then self:Layout() else self.frame:Show() end
		return
	end
	self.charKey = charKey or ns.charKey
	if source and source ~= self.source then self.tabFilter = nil end
	if source then self.source = source end
	self.dirty = true
	if self.frame:IsShown() then self:Layout() else self.frame:Show() end
end

function View:Show() if not self.frame:IsShown() then self.frame:Show() end end
function View:Hide() if self.frame:IsShown() then self.frame:Hide() end end
function View:Toggle()
	if self.frame:IsShown() then self.frame:Hide() else self.frame:Show() end
end

local function NewView(kind)
	local v = setmetatable({
		kind = kind,
		charKey = ns.charKey,
		source = (kind == "bank") and "bank" or (kind == "guild") and "guild" or "bags",
		live_buttons = {}, holders = {}, cached = {}, cachedUsed = 0,
		headers = {}, secHeaders = {}, expLabels = {}, sections = {},
		dirty = true,
	}, View)
	v:Build()
	ns.views[#ns.views + 1] = v
	return v
end

function ns.CreateViews()
	ns.bags = NewView("bags")
	ns.bank = NewView("bank")
	ns.guild = NewView("guild")
	ns.guild.charKey = nil   -- Gilden-Schlüssel, wird beim Öffnen gesetzt
end

function ns.ApplyBackgroundAll()
	for _, v in ipairs(ns.views) do ns.ApplyBackground(v.frame) end
	if BagCompassOptions then ns.ApplyBackground(BagCompassOptions) end
end

function ns.ApplyScaleAll()
	for _, v in ipairs(ns.views) do v:ApplyScale() end
end

function ns.ResetPositions()
	ns.s.point, ns.s.bankPoint = nil, nil
	for _, v in ipairs(ns.views) do v:RestorePosition() end
end

-- Kompatibilität für bestehende Aufrufe
function ns.Show() ns.bags:Show() end
function ns.Hide() ns.bags:Hide() end
function ns.Toggle() ns.bags:Toggle() end
function ns.UpdateFooter()
	for _, v in ipairs(ns.views) do
		if v.frame:IsShown() then v:UpdateChrome() end
	end
end

---------------------------------------------------------------------------
-- Events für die Ansichten
---------------------------------------------------------------------------
ns.On("BAG_UPDATE_DELAYED", function() ns.RequestUpdate() end)
ns.On("ITEM_LOCK_CHANGED", function(bag, slot)
	if bag and slot then
		for _, v in ipairs(ns.views) do v:UpdateLock(bag, slot) end
	end
end)
ns.On("BAG_UPDATE_COOLDOWN", function()
	for _, v in ipairs(ns.views) do v:UpdateCooldowns() end
end)
ns.On("UNIT_QUEST_LOG_CHANGED", function(unit) if unit == "player" then ns.RequestUpdate() end end)
ns.On("BAG_NEW_ITEMS_UPDATED", function() ns.RequestUpdate() end)

local infoTimer
ns.On("GET_ITEM_INFO_RECEIVED", function()
	if infoTimer then return end
	infoTimer = C_Timer.NewTimer(0.3, function()
		infoTimer = nil
		ns.RequestUpdate()
	end)
end)
ns.On("PLAYER_MONEY", function() ns.UpdateFooter() end)
ns.On("ACCOUNT_MONEY", function() if ns.bank then ns.bank:RequestUpdate() end end)
ns.On("PLAYER_REGEN_ENABLED", function() ns.OnCombatEnd() end)
ns.On("DATA_CHANGED", function()
	for _, v in ipairs(ns.views) do
		if not v.live then v:RequestUpdate() end
	end
end)
ns.On("PLAYERBANKSLOTS_CHANGED", function() if ns.bank then ns.bank:RequestUpdate() end end)
local function BankTabsChanged()
	if not ns.bank then return end
	C_Timer.After(0.4, function()
		ns.bank:SyncBankPanel()
		ns.bank:RequestUpdate(true)
	end)
end
ns.On("BANK_TABS_CHANGED", BankTabsChanged)
ns.On("PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED", BankTabsChanged)
ns.On("BAG_CONTAINER_UPDATE", function() ns.RequestUpdate(true) end)
