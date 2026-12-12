local ADDON, ns = ...
local L = ns.L

-- Aussehen: modern (flach), classic (Blizzard-Rahmen), elvui, ellesmere.
-- "auto" nimmt ElvUI/EllesmereUI, wenn geladen, sonst modern.

local IsLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded

local ACCENT = { 0.31, 0.76, 0.97 }

ns.SKIN_CHOICES = {
	{ "auto", L.SKIN_AUTO },
	{ "modern", L.SKIN_MODERN },
	{ "classic", L.SKIN_CLASSIC },
	{ "elvui", "ElvUI" },
	{ "ellesmere", "EllesmereUI" },
}

---------------------------------------------------------------------------
-- Basis (modern) – alle anderen Skins überschreiben einzelne Funktionen
---------------------------------------------------------------------------
local modern = {
	name = "modern",
	pad = 8, top = 32, bottom = 26,
	headerColor = { 1, 0.82, 0 },
	sectionColor = ACCENT,
	customColor = { 0.55, 1, 0.55 },
}

function modern.Frame(f)
	f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
	f.BCbg = { 0.07, 0.07, 0.08 }
	ns.ApplyBackground(f)
	f:SetBackdropBorderColor(0, 0, 0, 1)
	local bar = f:CreateTexture(nil, "BORDER")
	bar:SetPoint("TOPLEFT", 1, -1)
	bar:SetPoint("TOPRIGHT", -1, -1)
	bar:SetHeight(f.topH - 3)
	bar:SetColorTexture(1, 1, 1, 0.04)
	local line = f:CreateTexture(nil, "BORDER")
	line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
	line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
	line:SetHeight(1)
	line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.35)
end

function modern.CloseButton(b) end
function modern.Button(b) end
function modern.EditBox(eb) end
function modern.Font(fs) end

-- Flacher Stil wie Baganator: kein Blizzard-Taschenrahmen, Icon füllt das Feld,
-- Seltenheit nur als dünner 1px-Rand

function modern.SlotBackground(b)
	local bg = b:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg:SetAllPoints()
	bg:SetColorTexture(0.11, 0.11, 0.12, 1)
	return bg
end

function modern.ItemButton(b)
	if b.ClearNormalTexture then b:ClearNormalTexture() elseif b.SetNormalTexture then b:SetNormalTexture("") end
	-- Blizzards Taschenfeld-Grafik (Flügelmuster) bei leeren Feldern ausblenden
	local slotBg = b.ItemSlotBackground or (b:GetName() and _G[b:GetName() .. "ItemSlotBackground"])
	if slotBg then slotBg:SetAlpha(0) end
	if b.icon then
		-- Blizzards Masken entfernen (sonst bleibt ein dunkler Ring der Icon-Grafik sichtbar)
		if b.icon.GetNumMaskTextures then
			for i = b.icon:GetNumMaskTextures(), 1, -1 do
				local m = b.icon:GetMaskTexture(i)
				if m then b.icon:RemoveMaskTexture(m) end
			end
		end
		-- Icon füllt das Feld bis an den 1px-Rand, symmetrisch
		b.icon:ClearAllPoints()
		b.icon:SetPoint("TOPLEFT", 1, -1)
		b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	-- 1px-Rand aus vier Linien auf eigener Ebene (pixelgenau, kein Skin räumt ihn weg)
	local f = CreateFrame("Frame", nil, b)
	f:SetAllPoints()
	f:SetFrameLevel(b:GetFrameLevel() + 2)
	local function Line()
		local t = f:CreateTexture(nil, "OVERLAY")
		t:SetColorTexture(1, 1, 1, 1)
		return t
	end
	local top, bottom, left, right = Line(), Line(), Line(), Line()
	top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT")
	bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT")
	left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT")
	right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT")
	local px = PixelUtil and PixelUtil.GetNearestPixelSize
	local one = px and px(1, b:GetEffectiveScale(), 1) or 1
	top:SetHeight(one); bottom:SetHeight(one); left:SetWidth(one); right:SetWidth(one)
	b.BCBorder = { top, bottom, left, right }
end

function modern.Quality(b, quality)
	if b.IconBorder then b.IconBorder:Hide() end
	if b.icon then b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	if not b.BCBorder then return end
	local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	local r, g, bl = 0.25, 0.25, 0.28   -- leeres Feld: dezenter Rand
	if c then r, g, bl = c.r, c.g, c.b end
	for _, t in ipairs(b.BCBorder) do t:SetVertexColor(r, g, bl, 1) end
end

---------------------------------------------------------------------------
-- Klassisch (Blizzard-Rahmen)
---------------------------------------------------------------------------
local classic = setmetatable({ name = "classic", pad = 11, top = 36, bottom = 30 }, { __index = modern })

function classic.Frame(f)
	local bg = f:CreateTexture(nil, "BACKGROUND", nil, -6)
	bg:SetPoint("TOPLEFT", 6, -6)
	bg:SetPoint("BOTTOMRIGHT", -6, 6)
	bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
	bg:SetHorizTile(true)
	bg:SetVertTile(true)
	local shade = f:CreateTexture(nil, "BACKGROUND", nil, -5)
	shade:SetAllPoints(bg)
	shade:SetColorTexture(0, 0, 0, 0.35)
	local border = CreateFrame("Frame", nil, f)
	border:SetAllPoints()
	border:SetFrameLevel(f:GetFrameLevel() + 1)
	local ok = NineSliceUtil and pcall(NineSliceUtil.ApplyLayoutByName, border, "ButtonFrameTemplateNoPortrait")
	if not ok then
		modern.Frame(f)
	end
end

function classic.ItemButton(b) end
function classic.Quality() end
function classic.SlotBackground(b)
	local bg = b:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg:SetAllPoints()
	if not bg:SetAtlas("bags-item-slot64") then bg:SetColorTexture(0.12, 0.12, 0.14, 0.9) end
	return bg
end

---------------------------------------------------------------------------
-- ElvUI
---------------------------------------------------------------------------
local elvui = setmetatable({ name = "elvui", pad = 6, top = 30, bottom = 24 }, { __index = modern })
local E, S

local function ElvFont(fs, size)
	if E and E.media and E.media.normFont and fs then
		local _, sz = fs:GetFont()
		fs:SetFont(E.media.normFont, size or sz or 12, "OUTLINE")
	end
end

function elvui.Frame(f)
	if not f.SetTemplate then return modern.Frame(f) end
	f:SetTemplate("Transparent")
	-- deckend in ElvUIs Hintergrundfarbe (sonst scheint die Spielwelt stark durch)
	local c = E and E.media and E.media.backdropcolor
	if c and f.SetBackdropColor then
		f.BCbg = { c[1] or c.r or 0.1, c[2] or c.g or 0.1, c[3] or c.b or 0.1 }
		ns.ApplyBackground(f)
	end
end
function elvui.CloseButton(b) if S and S.HandleCloseButton then S:HandleCloseButton(b) end end
function elvui.Button(b) if S and S.HandleButton then S:HandleButton(b) end end
function elvui.EditBox(eb) if S and S.HandleEditBox then S:HandleEditBox(eb) end end
function elvui.Font(fs) ElvFont(fs) end
function elvui.SlotBackground(b)
	local bg = b:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg:SetAllPoints()
	local c = E and E.media and E.media.backdropcolor
	if c then bg:SetColorTexture(c[1], c[2], c[3], 1) else bg:SetColorTexture(0.1, 0.1, 0.1, 1) end
	return bg
end
-- Item-Buttons zeichnet BagCompass selbst (ElvUIs Item-Skin entfernt sonst die Icon-Grafik)
elvui.ItemButton = modern.ItemButton
elvui.Quality = modern.Quality

---------------------------------------------------------------------------
-- EllesmereUI (über dessen öffentliche Skin-Schnittstelle)
---------------------------------------------------------------------------
local ellesmere = setmetatable({ name = "ellesmere", pad = 6, top = 30, bottom = 24 }, { __index = modern })
local ES

local function Later(fn)
	if ES then fn() else C_Timer.After(0, function() if ES then fn() end end) end
end

function ellesmere.Frame(f)
	-- nur ein schlichter Hintergrund; Rahmen und Kopf macht EllesmereUI (kein doppelter Kopfbalken)
	f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
	f.BCbg = { 0.07, 0.07, 0.08 }
	ns.ApplyBackground(f)
	f:SetBackdropBorderColor(0, 0, 0, 1)
	Later(function() pcall(ES.Shell, f) end)
end
function ellesmere.CloseButton(b) Later(function() pcall(ES.CloseButton, b) end) end
function ellesmere.Button(b) Later(function() pcall(ES.Button, b); pcall(ES.StateButtonLabel, b) end) end
function ellesmere.EditBox(eb) Later(function() pcall(ES.EditBox, eb) end) end
function ellesmere.Font(fs) Later(function() pcall(ES.Font, fs) end) end
-- Item-Buttons zeichnen wir selbst (EllesmereUIs Item-Skin verschiebt das Icon bei eigener Größe)
ellesmere.ItemButton = modern.ItemButton

---------------------------------------------------------------------------
-- Auswahl
---------------------------------------------------------------------------
local SKINS = { modern = modern, classic = classic, elvui = elvui, ellesmere = ellesmere }

local function Resolve(choice)
	local elvOK = IsLoaded("ElvUI") and ElvUI ~= nil
	local ellOK = IsLoaded("EllesmereUI") and EllesmereUI ~= nil and EllesmereUI.RegisterSkin ~= nil
	if choice == "auto" then
		if elvOK then return "elvui" end
		if ellOK then return "ellesmere" end
		return "modern"
	end
	if choice == "elvui" and not elvOK then return "modern" end
	if choice == "ellesmere" and not ellOK then return "modern" end
	return SKINS[choice] and choice or "modern"
end

function ns.InitSkins()
	local name = Resolve(ns.s.skin)
	if name == "elvui" then
		E = ElvUI[1]
		S = E and E.GetModule and E:GetModule("Skins", true)
		if E and E.media and E.media.rgbvaluecolor then
			local c = E.media.rgbvaluecolor
			elvui.sectionColor = { c[1] or c.r, c[2] or c.g, c[3] or c.b }
		end
	elseif name == "ellesmere" then
		pcall(EllesmereUI.RegisterSkin, ADDON, function(handle) ES = handle end)
	end
	ns.skin = SKINS[name]
	ns.skinName = name
end

-- Hintergrund-Deckkraft aus der Einstellung "bgAlpha" (in %)
function ns.ApplyBackground(f)
	if not f or not f.BCbg or not f.SetBackdropColor then return end
	local a = (ns.s and ns.s.bgAlpha or 97) / 100
	f:SetBackdropColor(f.BCbg[1], f.BCbg[2], f.BCbg[3], a)
end

-- Taschen-/Bankfenster rahmen
function ns.SkinCall(fn, ...)
	local f = ns.skin and ns.skin[fn]
	if f then return f(...) end
end
