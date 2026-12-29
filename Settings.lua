local ADDON, ns = ...
local L = ns.L

-- Eigenes Optionsfenster mit Live-Vorschau.
-- Unter Esc > Optionen > AddOns gibt es nur einen Knopf, der es öffnet.

local W, H = 840, 560
local SIDE_W, PREVIEW_W = 140, 250
local ROW = 30
local LABEL_W, CTRL_X, CTRL_W, SLIDER_W = 140, 150, 200, 160

local NEEDS_RELOAD = { skin = true, replaceBank = true }

local win, pages, current
local preview

---------------------------------------------------------------------------
-- Wert setzen
---------------------------------------------------------------------------
local function Apply(key, value)
	ns.s[key] = value
	if key == "scale" then
		ns.ApplyScaleAll()
	elseif key == "bgAlpha" then
		ns.ApplyBackgroundAll()
	elseif NEEDS_RELOAD[key] then
		win.reload:Show()
	else
		ns.RequestUpdate(true)
	end
	if preview then preview:Refresh() end
end

---------------------------------------------------------------------------
-- Bausteine
---------------------------------------------------------------------------
local function Label(parent, text, x, y, font)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetJustifyH("LEFT")
	fs:SetText(text)
	return fs
end

local function Checkbox(page, key, text, tip)
	local y = page.y
	local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb:SetPoint("TOPLEFT", 0, y)
	local fs = Label(page, text, 30, y - 5)
	fs:SetWidth(300)
	cb:SetScript("OnClick", function(btn) Apply(key, btn:GetChecked() and true or false) end)
	if tip then
		cb:SetScript("OnEnter", function(btn)
			GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
			GameTooltip:SetText(tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		cb:SetScript("OnLeave", GameTooltip_Hide)
	end
	page.refresh[#page.refresh + 1] = function() cb:SetChecked(ns.s[key] and true or false) end
	page.y = y - ROW + 2
	return cb
end

-- ein Font-Objekt je Schriftdatei für die Vorschau im Schriftart-Menü
local previewFonts, previewCount = {}, 0
local function PreviewFont(path)
	local font = previewFonts[path]
	if not font then
		previewCount = previewCount + 1
		font = CreateFont("BagCompassPreviewFont" .. previewCount)
		font:SetFontObject(GameFontHighlight)
		pcall(font.SetFont, font, path, 13, "")   -- Datei fehlt: es bleibt die Standardschrift
		previewFonts[path] = font
	end
	return font
end

local function Dropdown(page, key, text, choices, tip)
	local y = page.y
	Label(page, text, 0, y - 6):SetWidth(LABEL_W)
	local ok, dd = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
	if ok and dd and dd.SetupMenu then
		dd:SetWidth(CTRL_W)
		dd:SetPoint("TOPLEFT", CTRL_X, y)
		dd:SetupMenu(function(_, root)
			local list = type(choices) == "function" and choices() or choices
			if #list > 14 and root.SetScrollMode then root:SetScrollMode(360) end
			for _, c in ipairs(list) do
				local el = root:CreateRadio(c[2],
					function() return ns.s[key] == c[1] end,
					function() Apply(key, c[1]) end)
				if c[3] and el and el.AddInitializer then
					el:AddInitializer(function(btn)
						-- Blizzard-Menüs verbieten SetFont -> eigenes Font-Objekt zuweisen
						local fs, font = btn.fontString or btn.Text, PreviewFont(c[3])
						if fs and font then fs:SetFontObject(font) end
					end)
				end
			end
		end)
		page.refresh[#page.refresh + 1] = function() if dd.GenerateMenu then dd:GenerateMenu() end end
	else
		-- Fallback: Klick schaltet weiter
		local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
		b:SetSize(CTRL_W, 22)
		b:SetPoint("TOPLEFT", CTRL_X, y)
		local function List() return type(choices) == "function" and choices() or choices end
		local function Text()
			for _, c in ipairs(List()) do if c[1] == ns.s[key] then return c[2] end end
			return "?"
		end
		b:SetScript("OnClick", function(btn)
			local list = List()
			for i, c in ipairs(list) do
				if c[1] == ns.s[key] then
					Apply(key, list[i % #list + 1][1])
					break
				end
			end
			btn:SetText(Text())
		end)
		page.refresh[#page.refresh + 1] = function() b:SetText(Text()) end
		dd = b
	end
	if tip then
		dd:HookScript("OnEnter", function(btn)
			GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
			GameTooltip:SetText(tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		dd:HookScript("OnLeave", GameTooltip_Hide)
	end
	page.y = y - ROW - 2
	return dd
end

-- Mehrfachauswahl: worauf verkauft ein Rechtsklick beim Händler?
local function SellDropdown(page)
	local y = page.y
	Label(page, L.OPT_QUICKSELL, 0, y - 6):SetWidth(LABEL_W)
	local dd = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
	dd:SetWidth(CTRL_W)
	dd:SetPoint("TOPLEFT", CTRL_X, y)
	dd:SetDefaultText(L.QS_NONE)
	dd:SetupMenu(function(_, root)
		for _, c in ipairs({ { "sellByExpac", L.QS_EXPAC }, { "sellByCategory", L.QS_CATEGORY }, { "sellBySection", L.QS_SECTION } }) do
			root:CreateCheckbox(c[2],
				function() return ns.s[c[1]] == true end,
				function() Apply(c[1], not ns.s[c[1]]) end)
		end
	end)
	dd:HookScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.OPT_QUICKSELL_TIP, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	dd:HookScript("OnLeave", GameTooltip_Hide)
	page.refresh[#page.refresh + 1] = function() dd:GenerateMenu() end
	page.y = y - ROW - 2
end

local function Slider(page, key, text, lo, hi, step, fmt)
	local y = page.y
	Label(page, text, 0, y - 6):SetWidth(LABEL_W)
	local sl = CreateFrame("Frame", nil, page, "MinimalSliderWithSteppersTemplate")
	sl:SetWidth(SLIDER_W)
	sl:SetPoint("TOPLEFT", CTRL_X, y - 2)
	local formatters = { [MinimalSliderWithSteppersMixin.Label.Right] = fmt }
	local busy = false
	sl:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
		if busy then return end
		value = math.floor(value / step + 0.5) * step
		if math.abs((ns.s[key] or 0) - value) > step / 10 then Apply(key, value) end
	end, sl)
	page.refresh[#page.refresh + 1] = function()
		busy = true
		sl:Init(ns.s[key] or lo, lo, hi, math.floor((hi - lo) / step + 0.5), formatters)
		busy = false
	end
	page.y = y - ROW - 2
	return sl
end

local function Button(page, text, onClick, x)
	local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	b:SetHeight(22)
	b:SetText(text)
	b:SetWidth(b:GetTextWidth() + 24)
	b:SetPoint("TOPLEFT", x or 0, page.y)
	b:SetScript("OnClick", onClick)
	ns.SkinCall("Button", b)
	if not x then page.y = page.y - ROW end
	return b
end

local function Header(page, text)
	page.y = page.y - 4
	local fs = Label(page, text, 0, page.y, "GameFontNormalMed2")
	local col = ns.skin.headerColor
	fs:SetTextColor(col[1], col[2], col[3])
	local line = page:CreateTexture(nil, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
	line:SetPoint("RIGHT", page, "RIGHT", 0, 0)
	line:SetColorTexture(col[1], col[2], col[3], 0.35)
	page.y = page.y - 24
end

local function NewPage(name)
	local p = CreateFrame("Frame", nil, win.body)
	p:SetAllPoints()
	p:Hide()
	p.y = 0
	p.refresh = {}
	p.name = name
	pages[#pages + 1] = p
	return p
end

---------------------------------------------------------------------------
-- Vorschau
---------------------------------------------------------------------------
local SAMPLE = {
	{ icon = "Interface\\Icons\\INV_Sword_39", quality = 4, equip = true, ilvl = 684, bindTag = "BoE", expac = 11, fav = true },
	{ icon = "Interface\\Icons\\INV_Relics_Hourglass", quality = 4, keyLevel = 12, expac = 11 },
	{ icon = "Interface\\Icons\\INV_Chest_Plate04", quality = 3, equip = true, ilvl = 662, bindTag = "WuE", inSet = true, expac = 10 },
	{ icon = "Interface\\Icons\\INV_Potion_54", quality = 1, count = 20, expac = 11 },
	{ icon = "Interface\\Icons\\INV_Box_PetCarrier_01", quality = 3, petLevel = 25 },
	{ icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", quality = 0 },
}
local SAMPLE_CAT = {
	{ icon = "Interface\\Icons\\INV_Misc_Herb_Felblossom", quality = 2, count = 87, expac = 11 },
	{ icon = "Interface\\Icons\\INV_Misc_Herb_02", quality = 1, count = 200, expac = 11 },
	{ icon = "Interface\\Icons\\INV_Ore_Copper_01", quality = 1, count = 45, expac = 10 },
	{ icon = "Interface\\Icons\\INV_Fabric_Linen_01", quality = 1, count = 12, expac = 9 },
}

local function CreatePreview(parent)
	local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	p:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
	p:SetBackdropColor(0, 0, 0, 0.35)
	p:SetBackdropBorderColor(1, 1, 1, 0.08)
	local title = Label(p, L.PREVIEW, 10, -8, "GameFontNormal")
	local hint = Label(p, L.PREVIEW_HINT, 10, -24, "GameFontDisableSmall")
	hint:SetWidth(PREVIEW_W - 20)

	p.buttons, p.labels = {}, {}
	local function Btn(i)
		local b = p.buttons[i]
		if b then return b end
		b = CreateFrame("ItemButton", nil, p)
		b:SetSize(ns.ICON_BASE, ns.ICON_BASE)
		b:EnableMouse(false)
		ns.DecorateItemButton(b)
		p.buttons[i] = b
		return b
	end
	local function Lab(i)
		local e = p.labels[i]
		if e then return e end
		e = CreateFrame("Frame", nil, p)
		e:SetHeight(13)
		e.text = e:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		e.text:SetPoint("BOTTOMLEFT", 0, 2)  -- 2px Abstand zum Icon, keine Linie mehr
		e.line = e:CreateTexture(nil, "ARTWORK")
		e.line:SetHeight(1)
		e.line:Hide()
	e.line:Hide()
		e.line:SetPoint("BOTTOMLEFT", 0, 1)
		e.line:SetPoint("BOTTOMRIGHT", 0, 1)
		p.labels[i] = e
		return e
	end
	local header = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	p.legend = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	local header2 = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")

	function p:Refresh()
		local size = ns.s.iconSize or 37
		local scale = size / ns.ICON_BASE
		ns.UpdateSpacing()
		local gap = ns.IconGap()
		local cell = size + gap
		local perRow = math.max(1, math.floor((PREVIEW_W - 20 + gap) / cell))
		for _, b in ipairs(self.buttons) do b:Hide() end
		for _, e in ipairs(self.labels) do e:Hide() end
		local n = 0
		local function Put(it, x, y)
			n = n + 1
			local b = Btn(n)
			b:SetScale(1)
			b:SetSize(size, size)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
			local copy = {}
			for k, v in pairs(it) do copy[k] = v end
			copy.count = copy.count or 1
			ns.UpdateItemButton(b, copy)
		end

		-- 1) Beispiel-Icons
		local y0 = 62
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", 10, -(y0 - 18))
		header:SetText(L.PREVIEW_ICONS)
		local rows = 0
		for i, it in ipairs(SAMPLE) do
			local col = (i - 1) % perRow
			local row = math.floor((i - 1) / perRow)
			rows = row + 1
			Put(it, 10 + col * cell, y0 + row * cell)
		end

		-- Legende für die Punkte
		local dot = "|TInterface\\Buttons\\WHITE8x8:8:8:0:0:8:8:0:8:0:8:%d:%d:%d|t"
		self.legend:ClearAllPoints()
		self.legend:SetPoint("TOPLEFT", 10, -(y0 + rows * cell + 4))
		local usesDot = false
		for _, pos in ipairs({ "TL", "TR", "MR", "BL", "BR" }) do
			if ns.s["corner" .. pos] == "bind" then usesDot = true end
		end
		self.legend:SetText(usesDot and (dot:format(77, 217, 255) .. " BoE    " .. dot:format(191, 115, 255) .. " " .. L.TAB_WARBAND) or "")

		-- 2) Beispiel-Kategorie (Erweiterungs-Trennung)
		local y1 = y0 + rows * cell + 46
		header2:ClearAllPoints()
		header2:SetPoint("TOPLEFT", 10, -(y1 - 18))
		header2:SetText(ns.CategoryName("TRADE") .. " |cff888888" .. #SAMPLE_CAT .. "|r")
		local split = ns.ShouldSplitExpansion("TRADE")
		if not split then
			for i, it in ipairs(SAMPLE_CAT) do Put(it, 10 + (i - 1) * cell, y1) end
		else
			local groups, order = {}, {}
			for _, it in ipairs(SAMPLE_CAT) do
				local g = groups[it.expac]
				if not g then g = {}; groups[it.expac] = g; order[#order + 1] = it.expac end
				g[#g + 1] = it
			end
			local x, y, li = 10, y1, 0
			for _, xp in ipairs(order) do
				local g = groups[xp]
				local gw = #g * cell - gap
				if x > 10 and x + gw > PREVIEW_W - 10 then x = 10; y = y + 13 + cell + 4 end
				li = li + 1
				local e = Lab(li)
				local t, r, gg, bb = ns.ExpacLabel(xp)
				e:ClearAllPoints()
				e:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
				e:SetWidth(gw)
				e.text:SetText(t)
				e.text:SetTextColor(r, gg, bb)
				e.line:SetColorTexture(r, gg, bb, 0.5)
				e:Show()
				for i, it in ipairs(g) do Put(it, x + (i - 1) * cell, y + 13) end
				x = x + gw + 8
			end
		end
	end
	return p
end

---------------------------------------------------------------------------
-- Kategorie-Manager
---------------------------------------------------------------------------
local function BuildCategoryPage(page)
	Button(page, L.OPT_NEWCAT, function() ns.NewCategoryDialog() end, 0)
	Button(page, L.OPT_RESETCATS_SHORT, function() ns.ResetCategories() end, 170)
	page.y = page.y - ROW

	local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 0, page.y)
	scroll:SetPoint("BOTTOMRIGHT", -24, 0)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(300, 10)
	scroll:SetScrollChild(child)
	page.rows = {}

	local function IconBtn(parent, tex, tip, onClick)
		local b = CreateFrame("Button", nil, parent)
		b:SetSize(16, 16)
		b:SetNormalTexture(tex)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b:SetScript("OnClick", onClick)
		b:SetScript("OnEnter", function(btn)
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:SetText(tip)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", GameTooltip_Hide)
		return b
	end

	local function Row(i)
		local r = page.rows[i]
		if r then return r end
		r = CreateFrame("Frame", nil, child)
		r:SetSize(300, 22)
		r.cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
		r.cb:SetSize(22, 22)
		r.cb:SetPoint("LEFT", 0, 0)
		r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		r.text:SetPoint("LEFT", 26, 0)
		r.text:SetWidth(180)
		r.text:SetJustifyH("LEFT")
		r.text:SetWordWrap(false)
		r.up = IconBtn(r, "Interface\\Buttons\\Arrow-Up-Up", L.CM_UP, function() ns.MoveCategory(r.key, -1) end)
		r.up:SetPoint("LEFT", 212, 0)
		r.down = IconBtn(r, "Interface\\Buttons\\Arrow-Down-Up", L.CM_DOWN, function() ns.MoveCategory(r.key, 1) end)
		r.down:SetPoint("LEFT", r.up, "RIGHT", 2, 0)
		r.edit = IconBtn(r, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", L.CM_QUERY, function()
			local c = ns.db.custom[r.key]
			if c then StaticPopup_Show("BAGCOMPASS_EDIT_QUERY", L.POP_QUERY:format(c.name), nil, { key = r.key, text = c.query }) end
		end)
		r.edit:SetPoint("LEFT", r.down, "RIGHT", 6, 0)
		r.del = IconBtn(r, "Interface\\Buttons\\UI-StopButton", L.CM_DELETE, function() ns.DeleteCustom(r.key) end)
		r.del:SetPoint("LEFT", r.edit, "RIGHT", 2, 0)
		r.cb:SetScript("OnClick", function(btn) ns.SetHidden(r.key, not btn:GetChecked()) end)
		page.rows[i] = r
		return r
	end

	page.refresh[#page.refresh + 1] = function()
		for _, r in ipairs(page.rows) do r:Hide() end
		local i = 0
		for _, e in ipairs(ns.LayoutOrder()) do
			local key = e.key
			local canToggle = ns.CanHide(key) or key == "FAV"
			if e.isSection or canToggle or key == "MISC" or key == "NEW" then
				i = i + 1
				local r = Row(i)
				r.key = key
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", e.parent and 16 or 0, -(i - 1) * 24)
				local name = ns.CategoryName(key)
				if e.isSection then
					local col = ns.skin.headerColor
					r.text:SetText(name)
					r.text:SetTextColor(col[1], col[2], col[3])
				elseif ns.db.custom[key] then
					r.text:SetText(name)
					r.text:SetTextColor(0.55, 1, 0.55)
				else
					r.text:SetText(name)
					r.text:SetTextColor(1, 1, 1)
				end
				r.cb:SetShown(not e.isSection and canToggle)
				r.cb:SetChecked(not ns.db.hidden[key])
				local custom = ns.db.custom[key] ~= nil
				r.edit:SetShown(custom)
				r.del:SetShown(custom)
				r:Show()
			end
		end
		child:SetHeight(math.max(10, i * 24))
	end
end

---------------------------------------------------------------------------
-- Fenster
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Charakter- und Gildenliste (scrollbar)
---------------------------------------------------------------------------
local function SmallIcon(parent, tex, tip, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(18, 18)
	b:SetNormalTexture(tex)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(tip)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

local function Date(t) return t and date("%d.%m.%Y", t) or "–" end

local function BuildListPage(page, kind)
	local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 0, page.y)
	scroll:SetPoint("BOTTOMRIGHT", -24, 0)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(400, 10)
	scroll:SetScrollChild(child)
	scroll:SetScript("OnSizeChanged", function(_, w) child:SetWidth(w) end)
	page.rows = {}

	local function Row(i)
		local r = page.rows[i]
		if r then return r end
		r = CreateFrame("Frame", nil, child)
		r:SetHeight(24)
		r:SetPoint("TOPLEFT", 0, -(i - 1) * 26)
		r:SetPoint("RIGHT", child, "RIGHT", 0, 0)
		local bg = r:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
		r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		r.name:SetPoint("LEFT", 4, 0)
		r.name:SetWidth(170)
		r.name:SetJustifyH("LEFT")
		r.name:SetWordWrap(false)
		r.info = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.info:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
		r.info:SetJustifyH("LEFT")
		r.info:SetWordWrap(false)
		r.del = SmallIcon(r, "Interface\\Buttons\\UI-StopButton", L.CM_DELETE_CHAR, function()
			if kind == "chars" then
				StaticPopup_Show("BAGCOMPASS_DELETE_CHAR", ns.ClassColored(r.data, true), nil, r.key)
			else
				StaticPopup_Show("BAGCOMPASS_DELETE_GUILD", r.data.name or r.key, nil, r.key)
			end
		end)
		r.del:SetPoint("RIGHT", -4, 0)
		if kind == "chars" then
			r.bank = SmallIcon(r, "Interface\\Icons\\INV_Misc_Coin_02", L.CM_SHOW_BANK, function() ns.bank:Open(r.key, "bank") end)
			r.bank:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
			r.bags = SmallIcon(r, "Interface\\Icons\\INV_Misc_Bag_10", L.CM_SHOW_BAGS, function() ns.bags:Open(r.key) end)
			r.bags:SetPoint("RIGHT", r.bank, "LEFT", -4, 0)
			r.info:SetPoint("RIGHT", r.bags, "LEFT", -6, 0)
		else
			r.show = SmallIcon(r, "Interface\\Icons\\INV_Misc_Bag_10", L.CM_SHOW_GUILD, function() ns.guild:Open(r.key) end)
			r.show:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
			r.info:SetPoint("RIGHT", r.show, "LEFT", -6, 0)
		end
		page.rows[i] = r
		return r
	end

	page.refresh[#page.refresh + 1] = function()
		for _, r in ipairs(page.rows) do r:Hide() end
		local list = (kind == "chars") and ns.GetCharacters() or ns.GetGuilds()
		for i, e in ipairs(list) do
			local r = Row(i)
			r.key = e.key
			if kind == "chars" then
				local c = e.c
				r.data = c
				r.name:SetText((e.key == ns.charKey and "> " or "") .. ns.ClassColored(c, true))
				r.info:SetText(GetMoneyString(c.money or 0, true) .. "   |cff888888" .. Date(c.updated) .. "|r")
				r.del:SetShown(e.key ~= ns.charKey)
				r.bank:SetAlpha((c.bank and next(c.bank)) and 1 or 0.35)
			else
				local g = e.g
				r.data = g
				local name = "|cff40ff40<" .. (g.name or e.key) .. ">|r"
				if g.realm and g.realm ~= ns.MyChar().realm then name = name .. "|cff888888-" .. g.realm .. "|r" end
				r.name:SetText(name)
				r.info:SetText(GetMoneyString(g.money or 0, true) .. "   |cff888888" .. L.GUILD_TABS:format(g.numTabs or 0) .. " · " .. Date(g.updated) .. "|r")
			end
			r:Show()
		end
		child:SetHeight(math.max(10, #list * 26))
		if page.empty then page.empty:SetShown(#list == 0) end
	end
end

local function ShowPage(p)
	for _, other in ipairs(pages) do other:Hide() end
	current = p
	for _, fn in ipairs(p.refresh) do fn() end
	p:Show()
	for _, t in ipairs(win.tabs) do
		if t.page == p then t:LockHighlight() t.text:SetTextColor(1, 1, 1) else t:UnlockHighlight() t.text:SetTextColor(1, 0.82, 0) end
	end
end

-- nur Kategorie-Liste + Vorschau (Regler nicht anfassen, sonst stört es beim Ziehen)
local catPage
local function RefreshAll()
	if not win or not win:IsShown() then return end
	if current and (current == catPage or current.isList) then for _, fn in ipairs(current.refresh) do fn() end end
	if preview then preview:Refresh() end
end

local function CreateWindow()
	local skin = ns.skin
	win = CreateFrame("Frame", "BagCompassOptions", UIParent, "BackdropTemplate")
	win.topH = skin.top
	win:SetSize(ns.s.optW or W, ns.s.optH or H)
	win:SetPoint("CENTER")
	win:SetResizable(true)
	if win.SetResizeBounds then win:SetResizeBounds(W, H, 1600, 1100) end
	win:SetFrameStrata("DIALOG")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	win:Hide()
	tinsert(UISpecialFrames, "BagCompassOptions")
	ns.SkinCall("Frame", win)

	local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", skin.pad, -(skin.top - 12) / 2)
	title:SetText("|cff4fc3f7BagCompass|r  " .. L.OPTIONS)
	ns.SkinCall("Font", title)

	local close = CreateFrame("Button", nil, win, "UIPanelCloseButtonNoScripts")
	close:SetPoint("TOPRIGHT", 2, 1)
	close:SetScript("OnClick", function() win:Hide() end)
	ns.SkinCall("CloseButton", close)

	local reload = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
	reload:SetHeight(20)
	reload:SetText(L.BTN_RELOAD)
	reload:SetWidth(reload:GetTextWidth() + 24)
	reload:SetPoint("RIGHT", close, "LEFT", -8, 0)
	reload:SetScript("OnClick", function() ReloadUI() end)
	ns.SkinCall("Button", reload)
	reload:Hide()
	win.reload = reload

	-- Seitenleiste
	local side = CreateFrame("Frame", nil, win)
	side:SetPoint("TOPLEFT", skin.pad, -skin.top - 8)
	side:SetSize(SIDE_W - 10, H - skin.top - 20)
	win.tabs = {}

	-- Inhalt
	local body = CreateFrame("Frame", nil, win)
	body:SetPoint("TOPLEFT", skin.pad + SIDE_W + 10, -skin.top - 10)
	body:SetPoint("BOTTOMRIGHT", -(skin.pad + PREVIEW_W + 16), skin.pad + 6)
	win.body = body

	preview = CreatePreview(win)
	preview:SetPoint("TOPRIGHT", -skin.pad, -skin.top - 8)
	preview:SetPoint("BOTTOMRIGHT", -skin.pad, skin.pad + 6)
	preview:SetWidth(PREVIEW_W)

	pages = {}

	-- Aussehen
	local p = NewPage(L.HDR_LOOK)
	Header(p, L.HDR_LOOK)
	Dropdown(p, "skin", L.OPT_SKIN, ns.SKIN_CHOICES, L.OPT_SKIN_TIP)
	Slider(p, "scale", L.OPT_SCALE, 0.5, 1.5, 0.05, function(v) return string.format("%d%%", v * 100 + 0.5) end)
	Slider(p, "menuScale", L.OPT_MENUSCALE, 70, 140, 5, function(v) return string.format("%d%%", v + 0.5) end)
	Slider(p, "iconSize", L.OPT_ICONSIZE, 26, 48, 1, function(v) return string.format("%dpx", v + 0.5) end)
	Slider(p, "bgAlpha", L.OPT_BGALPHA, 30, 100, 5, function(v) return string.format("%d%%", v + 0.5) end)
	Checkbox(p, "greyJunk", L.OPT_GREYJUNK)
	Checkbox(p, "qualityText", L.OPT_QUALITYTEXT, L.OPT_QUALITYTEXT_TIP)

	-- Icons
	p = NewPage(L.PAGE_ICONS)
	Header(p, L.HDR_FONT)
	Dropdown(p, "fontFace", L.OPT_FONTFACE, function()
		local list = {
			{ "default", L.FONT_DEFAULT },
			{ "friz", "Friz Quadrata", "Fonts\\FRIZQT__.TTF" },
			{ "arial", "Arial Narrow", "Fonts\\ARIALN.TTF" },
			{ "skurri", "Skurri", "Fonts\\SKURRI.TTF" },
			{ "morpheus", "Morpheus", "Fonts\\MORPHEUS.TTF" },
		}
		local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
		if LSM then
			for _, name in ipairs(LSM:List("font")) do
				list[#list + 1] = { "lsm:" .. name, name, LSM:Fetch("font", name, true) }
			end
		end
		return list
	end, L.OPT_FONTFACE_TIP)
	Slider(p, "fontSize", L.OPT_FONTSIZE, 8, 18, 1, function(v) return string.format("%dpx", v + 0.5) end)
	Dropdown(p, "fontOutline", L.OPT_OUTLINE,
		{ { "OUTLINE", L.OUTLINE_THIN }, { "THICKOUTLINE", L.OUTLINE_THICK }, { "NONE", L.OUTLINE_NONE } })
	Header(p, L.HDR_CORNERS)
	local function corners()
		local list = {
			{ "none", L.CORNER_NONE }, { "count", L.CORNER_COUNT }, { "level", L.CORNER_LEVEL }, { "bind", L.CORNER_BIND }, { "bindtext", L.CORNER_BINDTEXT },
			{ "fav", L.CORNER_FAV }, { "expac", L.CORNER_EXPAC }, { "set", L.CORNER_SET }, { "junk", L.CORNER_JUNK },
			{ "metacompass", L.CORNER_METACOMPASS },
		}
		for id, w in pairs(ns.cornerWidgets) do
			if id ~= "metacompass" then list[#list + 1] = { "w:" .. id, w.label } end
		end
		return list
	end
	Dropdown(p, "cornerTL", L.OPT_CORNER_TL, corners)
	Dropdown(p, "cornerTR", L.OPT_CORNER_TR, corners)
	Dropdown(p, "cornerMR", L.OPT_CORNER_MR, corners)
	Dropdown(p, "cornerBL", L.OPT_CORNER_BL, corners)
	Dropdown(p, "cornerBR", L.OPT_CORNER_BR, corners)

	-- Darstellung
	p = NewPage(L.HDR_VIEW)
	Header(p, L.HDR_VIEW)
	local views = { { "category", L.VIEW_CATEGORY }, { "grid", L.VIEW_GRID } }
	Dropdown(p, "view", L.OPT_VIEW_BAGS, views)
	Dropdown(p, "bankView", L.OPT_VIEW_BANK, views)
	Slider(p, "columns", L.OPT_COLUMNS_BAGS, 6, 40, 1, function(v) return tostring(math.floor(v + 0.5)) end)
	Slider(p, "bankColumns", L.OPT_COLUMNS_BANK, 6, 40, 1, function(v) return tostring(math.floor(v + 0.5)) end)
	Slider(p, "guildColumns", L.OPT_COLUMNS_GUILD, 6, 40, 1, function(v) return tostring(math.floor(v + 0.5)) end)
	Slider(p, "spacing", L.OPT_SPACING, 0, 100, 5, function(v) return string.format("%d%%", v + 0.5) end)
	Dropdown(p, "splitExpansion", L.OPT_SPLITEXP,
		{ { "off", L.SPLIT_OFF }, { "crafting", L.SPLIT_CRAFTING }, { "all", L.SPLIT_ALL } }, L.OPT_SPLITEXP_TIP)
	Dropdown(p, "gearGroup", L.OPT_GEARGROUP, { { "none", L.GG_NONE }, { "slot", L.GG_SLOT }, { "type", L.GG_TYPE } })
	Checkbox(p, "groupSame", L.OPT_GROUPSAME)
	Checkbox(p, "showSections", L.OPT_SECTIONS)
	Checkbox(p, "showBagBar", L.BTN_BAGBAR)
	Checkbox(p, "showBankBar", L.BTN_TABBAR)
	Checkbox(p, "gridPerBag", L.OPT_GRIDPERBAG, L.OPT_GRIDPERBAG_TIP)

	-- Kategorien
	p = NewPage(L.OPT_CATEGORIES)
	Header(p, L.OPT_CATEGORIES)
	local hint = Label(p, L.CATS_HINT, 0, p.y, "GameFontDisableSmall")
	hint:SetWidth(W - SIDE_W - PREVIEW_W - 50)
	p.y = p.y - 30
	BuildCategoryPage(p)
	catPage = p

	-- Charaktere
	p = NewPage(L.TT_CHARS)
	p.key, p.isList = "chars", true
	Header(p, L.TT_CHARS)
	local ch = Label(p, L.CHARS_HINT, 0, p.y, "GameFontDisableSmall")
	ch:SetWidth(W - SIDE_W - PREVIEW_W - 50)
	p.y = p.y - 26
	BuildListPage(p, "chars")

	-- Gilden
	p = NewPage(L.GUILDS)
	p.key, p.isList = "guilds", true
	Header(p, L.GUILDS)
	local gh = Label(p, L.GUILDS_HINT, 0, p.y, "GameFontDisableSmall")
	gh:SetWidth(W - SIDE_W - PREVIEW_W - 50)
	p.y = p.y - 26
	p.empty = Label(p, L.MISSING_GUILD, 0, p.y - 6, "GameFontDisable")
	BuildListPage(p, "guilds")

	-- Verhalten
	p = NewPage(L.HDR_BEHAVIOR)
	Header(p, L.HDR_BEHAVIOR)
	Checkbox(p, "replaceBank", L.OPT_REPLACEBANK, L.OPT_REPLACEBANK_TIP)
	Checkbox(p, "combatFreeze", L.OPT_COMBAT)
	Checkbox(p, "sellJunk", L.OPT_SELL)
	SellDropdown(p)
	Checkbox(p, "autoRepair", L.OPT_REPAIR)
	Checkbox(p, "guildRepair", L.OPT_GREPAIR)
	Checkbox(p, "tooltipCounts", L.OPT_TOOLTIP)
	Checkbox(p, "replaceGuild", L.OPT_REPLACEGUILD, L.OPT_REPLACEGUILD_TIP)
	p.y = p.y - 10
	Button(p, L.OPT_RESET, function() ns.ResetPositions() end)
	local help = Label(p, L.MSG_HELP, 0, p.y - 6, "GameFontDisableSmall")
	help:SetWidth(W - SIDE_W - PREVIEW_W - 50)

	-- Seitenknöpfe
	for i, page in ipairs(pages) do
		local t = CreateFrame("Button", nil, side)
		t:SetSize(SIDE_W - 10, 26)
		t:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
		t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		t.text:SetPoint("LEFT", 8, 0)
		t.text:SetText(page.name)
		ns.SkinCall("Font", t.text)
		t:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
		t:GetHighlightTexture():SetVertexColor(0.31, 0.76, 0.97, 0.5)
		t.page = page
		t:SetScript("OnClick", function() ShowPage(page) end)
		win.tabs[i] = t
	end

	win:SetScript("OnShow", function()
		ShowPage(current or pages[1])
		preview:Refresh()
	end)

	-- Größe ziehen
	local grip = CreateFrame("Button", nil, win)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
	grip:SetScript("OnMouseUp", function()
		win:StopMovingOrSizing()
		ns.s.optW, ns.s.optH = math.floor(win:GetWidth() + 0.5), math.floor(win:GetHeight() + 0.5)
	end)

	ns.On("DATA_CHANGED", RefreshAll)

	-- Liste/Vorschau aktuell halten, wenn sich Kategorien o. Ä. ändern
	local orig = ns.RequestUpdate
	ns.RequestUpdate = function(...)
		orig(...)
		RefreshAll()
	end
end

function ns.OpenOptions(pageKey)
	if not win then CreateWindow() end
	if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
	if type(pageKey) == "string" then
		for _, pg in ipairs(pages) do
			if pg.key == pageKey then current = pg end
		end
	end
	if win:IsShown() then
		win:Raise()
		if current then ShowPage(current) end
	else
		win:Show()
	end
end
ns.OpenSettings = ns.OpenOptions

---------------------------------------------------------------------------
-- Eintrag unter Esc > Optionen > AddOns (nur Knopf)
---------------------------------------------------------------------------
function ns.InitSettings()
	if not Settings or not Settings.RegisterCanvasLayoutCategory then return end
	local panel = CreateFrame("Frame")
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("BagCompass")
	local icon = panel:CreateTexture(nil, "ARTWORK")
	icon:SetSize(48, 48)
	icon:SetPoint("LEFT", title, "RIGHT", 12, 0)
	icon:SetTexture("Interface\\AddOns\\BagCompass\\Media\\icon")
	local desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -16)
	desc:SetWidth(560)
	desc:SetJustifyH("LEFT")
	desc:SetText(L.OPT_DESC)
	local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	open:SetSize(200, 26)
	open:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
	open:SetText(L.OPT_OPEN)
	open:SetScript("OnClick", ns.OpenOptions)
	local category = Settings.RegisterCanvasLayoutCategory(panel, "BagCompass")
	Settings.RegisterAddOnCategory(category)
end
