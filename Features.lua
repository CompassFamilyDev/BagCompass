local ADDON, ns = ...
local L = ns.L
local Print = ns.Print

---------------------------------------------------------------------------
-- Händler: Plunder verkaufen + Reparieren
---------------------------------------------------------------------------
function ns.SellJunk()
	if not ns.merchantOpen or InCombatLockdown() then return end
	local value, list = ns.JunkInfo()
	if #list == 0 then return end
	-- in Paketen verkaufen, damit der Server nicht drosselt
	local i, sold = 1, 0
	local function Step()
		if not ns.merchantOpen then return end
		for _ = 1, 10 do
			local e = list[i]
			if not e then
				Print(L.MSG_SOLD:format(sold, GetMoneyString(value, true)))
				C_Timer.After(0.3, ns.UpdateFooter)
				return
			end
			local info = C_Container.GetContainerItemInfo(e.bag, e.slot)
			if info and info.quality == 0 and not info.hasNoValue and not info.isLocked then
				C_Container.UseContainerItem(e.bag, e.slot)
				sold = sold + 1
			end
			i = i + 1
		end
		C_Timer.After(0.2, Step)
	end
	Step()
end

---------------------------------------------------------------------------
-- Rechtsklick auf ein Erweiterungs-Label: 6 Items verschieben, Shift = alles
--   Taschen @ Händler      -> verkaufen
--   Taschen @ Bank/Kriegsmeute -> in die gewählte Bankseite einlagern
--   Taschen @ Gildenbank   -> ins aktuelle Gildenbank-Fach einlegen
--   Bank/Kriegsmeute-Ansicht -> in die Taschen holen
--   Gildenbank-Ansicht     -> in die Taschen holen
---------------------------------------------------------------------------
local BATCH = 6
local busy = false

function ns.LabelAction(view)
	if not view or busy or InCombatLockdown() then return nil end
	local kind = view.kind
	if kind == "bags" then
		if not view.live then return nil end
		if ns.merchantOpen then return "sell" end
		if ns.bankOpen and ns.bank and ns.bank.frame and ns.bank.frame:IsShown() then return "bank_in" end
		if ns.guildBankOpen then return "guild_in" end
	elseif kind == "bank" then
		if view.live and ns.bankOpen then return "bank_out" end
	elseif kind == "guild" then
		if ns.guildBankOpen and (view.charKey == nil or view.charKey == ns.MyGuildKey()) then return "guild_out" end
	end
	return nil
end

local function LiveInfo(e)
	local info = C_Container.GetContainerItemInfo(e.bag, e.slot)
	if not info or info.itemID ~= e.itemID or info.isLocked then return nil end
	return info
end

-- Prüfung je Aktion; gibt true zurück, wenn das Item jetzt bewegt werden darf
local CHECK = {
	sell = function(e)
		if e.noValue or e.inSet then return false end
		if ns.db.favorites and ns.db.favorites[e.itemID] then return false end
		local info = LiveInfo(e)
		return info and not info.hasNoValue
	end,
	bank_in = function(e) return LiveInfo(e) ~= nil end,
	bank_out = function(e) return LiveInfo(e) ~= nil end,
	guild_in = function(e) return not e.isBound and LiveInfo(e) ~= nil end,
	guild_out = function(e) return true end,
}

local DO = {
	sell = function(e) C_Container.UseContainerItem(e.bag, e.slot) end,
	bank_in = function(e) C_Container.UseContainerItem(e.bag, e.slot, nil, ns.bank:BankType()) end,
	bank_out = function(e) C_Container.UseContainerItem(e.bag, e.slot) end,
	guild_in = function(e) C_Container.UseContainerItem(e.bag, e.slot) end,
	guild_out = function(e)
		local tab = e.bag - ns.GUILD_BAG_BASE
		if tab >= 1 then AutoStoreGuildBankItem(tab, e.slot) end
	end,
}

-- erlaubt, solange die Aktion zu dem Zeitpunkt noch gilt (Händler/Bank wurde nicht geschlossen)
local STILL = {
	sell = function() return ns.merchantOpen end,
	bank_in = function() return ns.bankOpen and ns.bank end,
	bank_out = function() return ns.bankOpen end,
	guild_in = function() return ns.guildBankOpen end,
	guild_out = function() return ns.guildBankOpen end,
}

function ns.RunLabelAction(action, entries, all)
	if busy or InCombatLockdown() or not STILL[action]() then return end
	local check, run = CHECK[action], DO[action]
	local todo = {}
	for _, e in ipairs(entries or {}) do
		if not e.empty and e.itemID and e.bag ~= nil and e.slot ~= nil and check(e) then todo[#todo + 1] = e end
	end
	if #todo == 0 then
		UIErrorsFrame:AddMessage(action == "sell" and L.MSG_NOTHING_TO_SELL or L.MSG_NOTHING_TO_MOVE, 1.0, 0.1, 0.1, 1.0)
		return
	end
	local i = 1
	local function Step()
		if not STILL[action]() or InCombatLockdown() then busy = false return end
		local n = 0
		while todo[i] and n < BATCH do
			local e = todo[i]
			i = i + 1
			if check(e) then
				run(e)
				n = n + 1
			end
		end
		if all and todo[i] then
			C_Timer.After(0.4, Step)   -- nächstes Paket, damit der Server nicht drosselt
		else
			busy = false
			C_Timer.After(0.3, ns.UpdateFooter)
		end
	end
	busy = true
	Step()
end

local function AutoRepair()
	if not CanMerchantRepair() then return end
	local cost, canRepair = GetRepairAllCost()
	if not canRepair or not cost or cost <= 0 then return end
	if ns.s.guildRepair and IsInGuild() and CanGuildBankRepair and CanGuildBankRepair() then
		local limit = GetGuildBankWithdrawMoney and GetGuildBankWithdrawMoney() or 0
		if limit == -1 or limit >= cost then
			RepairAllItems(true)
			Print(L.MSG_GREPAIR:format(GetMoneyString(cost, true)))
			return
		end
	end
	if GetMoney() >= cost then
		RepairAllItems()
		Print(L.MSG_REPAIR:format(GetMoneyString(cost, true)))
	else
		Print(L.MSG_NOMONEY)
	end
end

ns.On("MERCHANT_SHOW", function()
	ns.merchantOpen = true
	if ns.s.autoRepair then AutoRepair() end
	if ns.s.sellJunk then C_Timer.After(0.2, ns.SellJunk) end
	ns.UpdateFooter()
end)
ns.On("MERCHANT_CLOSED", function()
	ns.merchantOpen = false
	ns.UpdateFooter()
end)

---------------------------------------------------------------------------
-- Tooltip: Anzahl über alle Charaktere + Kriegsmeute
---------------------------------------------------------------------------
local function OnItemTooltip(tt, data)
	if not ns.s or not ns.s.tooltipCounts then return end
	if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
	local id = data and data.id
	if not id then return end
	if issecretvalue and issecretvalue(id) then return end

	local sum, warbandKey = ns.GetItemSummary(id)
	if not sum then return end
	local lines, total = {}, 0
	for key, e in pairs(sum) do
		if key ~= warbandKey and not (type(key) == "string" and key:sub(1, 6) == "guild:") then
			local c = ns.db.chars[key]
			if c then
				local n = e.bags + e.bank + e.equip
				local parts = {}
				if e.bags > 0 then parts[#parts + 1] = L.TT_BAGS .. " " .. e.bags end
				if e.bank > 0 then parts[#parts + 1] = L.TT_BANK .. " " .. e.bank end
				if e.equip > 0 then parts[#parts + 1] = L.TT_EQUIP .. " " .. e.equip end
				lines[#lines + 1] = { ns.ClassColored(c, true), n .. " |cff999999(" .. table.concat(parts, ", ") .. ")|r", key == ns.charKey }
				total = total + n
			end
		end
	end
	for key, e in pairs(sum) do
		if type(key) == "string" and key:sub(1, 6) == "guild:" and e.guild > 0 then
			local g = ns.db.guilds[key:sub(7)]
			lines[#lines + 1] = { "|cff40ff40<" .. ((g and g.name) or "?") .. ">|r", tostring(e.guild) }
			total = total + e.guild
		end
	end
	local w = sum[warbandKey]
	if w and w.warband > 0 then
		lines[#lines + 1] = { "|cff4fc3f7" .. L.WARBAND_BANK .. "|r", tostring(w.warband) }
		total = total + w.warband
	end
	if #lines == 0 then return end
	table.sort(lines, function(a, b)
		if (a[3] and true or false) ~= (b[3] and true or false) then return a[3] and true or false end
		return a[1] < b[1]
	end)
	tt:AddLine(" ")
	for _, l in ipairs(lines) do tt:AddDoubleLine(l[1], l[2], 1, 1, 1, 1, 1, 1) end
	if #lines > 1 then tt:AddDoubleLine(L.TT_TOTAL, tostring(total), 1, 0.82, 0, 1, 0.82, 0) end
end

---------------------------------------------------------------------------
-- Eingabedialoge
---------------------------------------------------------------------------
local function PopupEditBox(dialog)
	return (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox or dialog.EditBox
end

local function MakeInputPopup(name, onAccept)
	StaticPopupDialogs[name] = {
		text = "%s",
		button1 = ACCEPT,
		button2 = CANCEL,
		hasEditBox = true,
		editBoxWidth = 260,
		maxLetters = 120,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
		OnShow = function(self, data)
			local eb = PopupEditBox(self)
			if eb then
				eb:SetText((data and data.text) or "")
				eb:HighlightText()
				eb:SetFocus()
			end
		end,
		OnAccept = function(self, data)
			local eb = PopupEditBox(self)
			onAccept(eb and eb:GetText() or "", data)
		end,
		EditBoxOnEnterPressed = function(eb, data)
			local dialog = eb:GetParent()
			data = data or (dialog and dialog.data)
			local text = eb:GetText() or ""
			StaticPopup_Hide(name)
			onAccept(text, data)
		end,
		EditBoxOnEscapePressed = function() StaticPopup_Hide(name) end,
	}
end

local function Ask(name, prompt, data)
	StaticPopup_Show(name, prompt, nil, data or {})
end

MakeInputPopup("BAGCOMPASS_NEWCAT_NAME", function(text)
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" then return end
	C_Timer.After(0, function()
		Ask("BAGCOMPASS_NEWCAT_QUERY", L.POP_QUERY:format(text), { name = text, text = "" })
	end)
end)
MakeInputPopup("BAGCOMPASS_NEWCAT_QUERY", function(text, data)
	if data and data.name then ns.CreateCustom(data.name, text) end
end)
MakeInputPopup("BAGCOMPASS_EDIT_QUERY", function(text, data)
	if data and data.key then ns.SetCustomQuery(data.key, text) end
end)
MakeInputPopup("BAGCOMPASS_RENAME", function(text, data)
	if data and data.key then ns.RenameCustom(data.key, text) end
end)

StaticPopupDialogs["BAGCOMPASS_DELETE_CHAR"] = {
	text = L.POP_DELETE_CHAR,
	button1 = DELETE or YES,
	button2 = CANCEL,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	showAlert = true,
	preferredIndex = 3,
	OnAccept = function(self, data)
		ns.DeleteCharacter(data)
		for _, v in ipairs(ns.views) do
			if v.charKey == data then v:SetCharacter(ns.charKey) end
		end
	end,
}

function ns.NewCategoryDialog()
	Ask("BAGCOMPASS_NEWCAT_NAME", L.POP_NAME)
end

---------------------------------------------------------------------------
-- Charakter-Menü (Kopfzeile)
---------------------------------------------------------------------------
local MENU_ROWS = 10   -- danach scrollt die Liste

-- Kontextmenüs an die Fenstergröße anpassen (Blizzard-Standard wirkt neben dem kompakten Fenster zu groß)
local MENU_BASE = 0.75
local function ContextMenu(owner, gen)
	local menu = MenuUtil.CreateContextMenu(owner, gen)
	if menu and menu.SetScale then
		-- 100 % = kompakte Grundgröße (75 % des Blizzard-Menüs), unabhängig vom Elternrahmen
		local want = MENU_BASE * (ns.s.menuScale or 100) / 100 * (ns.s.scale or 1)
		want = math.max(0.45, math.min(1.1, want))
		local parent = menu:GetParent()
		local pe = parent and parent:GetEffectiveScale() or UIParent:GetEffectiveScale()
		menu:SetScale(want * UIParent:GetEffectiveScale() / pe)
	end
	-- direkt am Knopf andocken statt am Mauszeiger (rechte Fensterhälfte: rechtsbündig)
	if menu and owner and owner.GetCenter then
		local ox = owner:GetCenter()
		local w = owner:GetParent() and owner:GetParent():GetCenter()
		menu:ClearAllPoints()
		if ox and w and ox > w then
			menu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
		else
			menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
		end
		if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
	end
	return menu
end

function ns.OpenCharacterMenu(owner, view)
	if not MenuUtil or not MenuUtil.CreateContextMenu then return end
	if view and view.kind == "guild" then return ns.OpenGuildMenu(owner) end
	ContextMenu(owner, function(_, root)
		if root.SetScrollMode then root:SetScrollMode(20 * (MENU_ROWS + 6)) end
		root:CreateTitle(L.TT_CHARS)
		if ns.HAS_WARBAND then
			root:CreateButton("|cff4fc3f7" .. L.WARBAND_BANK .. "|r", function() ns.bank:Open(ns.charKey, "warband") end)
		end
		local guilds = ns.GetGuilds()
		if #guilds > 0 then
			local gm = root:CreateButton("|cff40ff40" .. L.GUILD_BANK .. "|r")
			for _, e in ipairs(guilds) do
				gm:CreateButton("<" .. (e.g.name or e.key) .. ">", function() ns.guild:Open(e.key) end)
			end
		end
		root:CreateDivider()
		for _, e in ipairs(ns.GetCharacters()) do
			local key, c = e.key, e.c
			local label = ns.ClassColored(c, true)
			if c.money then label = label .. "  |cffbbbbbb" .. GetMoneyString(c.money, true) .. "|r" end
			if key == (view and view.charKey) then label = "> " .. label end
			local sub = root:CreateButton(label, function()
				if view and view.kind == "bank" then
					ns.bank:Open(key, "bank")
				else
					ns.bags:Open(key)
				end
			end)
			sub:CreateButton(L.CM_SHOW_BAGS, function() ns.bags:Open(key) end)
			sub:CreateButton(L.CM_SHOW_BANK, function() ns.bank:Open(key, "bank") end)
			if key ~= ns.charKey then
				sub:CreateDivider()
				sub:CreateButton("|cffff5555" .. L.CM_DELETE_CHAR .. "|r", function()
					StaticPopup_Show("BAGCOMPASS_DELETE_CHAR", ns.ClassColored(c, true), nil, key)
				end)
			end
		end
		root:CreateDivider()
		root:CreateButton(L.CM_MANAGE, function() ns.OpenOptions("chars") end)
		root:CreateTitle("|cff888888" .. L.TT_TOTAL_GOLD:format(GetMoneyString(ns.TotalGold(), true)) .. "|r")
	end)
end

function ns.OpenGuildMenu(owner)
	ContextMenu(owner, function(_, root)
		if root.SetScrollMode then root:SetScrollMode(20 * (MENU_ROWS + 4)) end
		root:CreateTitle(L.GUILDS)
		for _, e in ipairs(ns.GetGuilds()) do
			local key, g = e.key, e.g
			local label = "<" .. (g.name or key) .. ">"
			if g.realm and g.realm ~= ns.MyChar().realm then label = label .. "|cff888888-" .. g.realm .. "|r" end
			if g.money then label = label .. "  |cffbbbbbb" .. GetMoneyString(g.money, true) .. "|r" end
			if key == ns.guild.charKey then label = "> " .. label end
			local sub = root:CreateButton(label, function() ns.guild:Open(key) end)
			sub:CreateButton(L.CM_SHOW_GUILD, function() ns.guild:Open(key) end)
			sub:CreateDivider()
			sub:CreateButton("|cffff5555" .. L.CM_DELETE_GUILD .. "|r", function()
				StaticPopup_Show("BAGCOMPASS_DELETE_GUILD", g.name or key, nil, key)
			end)
		end
		root:CreateDivider()
		root:CreateButton(L.CM_MANAGE, function() ns.OpenOptions("guilds") end)
	end)
end

StaticPopupDialogs["BAGCOMPASS_DELETE_GUILD"] = {
	text = L.POP_DELETE_GUILD,
	button1 = DELETE or YES,
	button2 = CANCEL,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	showAlert = true,
	preferredIndex = 3,
	OnAccept = function(self, data)
		ns.DeleteGuild(data)
		if ns.guild.charKey == data then
			ns.guild.charKey = nil
			ns.guild:Hide()
		end
	end,
}

---------------------------------------------------------------------------
-- Rechtsklick auf Kategorie- / Abschnitts-Überschrift
---------------------------------------------------------------------------
function ns.OpenCategoryMenu(owner, key)
	if not MenuUtil or not MenuUtil.CreateContextMenu then return end
	ContextMenu(owner, function(_, root)
		root:CreateTitle(ns.CategoryName(key))
		root:CreateButton(L.CM_UP, function() ns.MoveCategory(key, -1) end)
		root:CreateButton(L.CM_DOWN, function() ns.MoveCategory(key, 1) end)
		if ns.CanHide(key) or key == "NEW" or key == "FAV" then
			root:CreateButton(L.CM_HIDE, function() ns.SetHidden(key, true) end)
		end
		local n = ns.AssignedCount(key)
		if n > 0 then
			root:CreateButton(L.CM_CLEAR:format(n), function() ns.ClearAssigned(key) end)
		end
		local c = ns.db.custom[key]
		if c then
			root:CreateDivider()
			root:CreateButton(L.CM_QUERY, function()
				Ask("BAGCOMPASS_EDIT_QUERY", L.POP_QUERY:format(c.name), { key = key, text = c.query })
			end)
			root:CreateButton(L.CM_RENAME, function()
				Ask("BAGCOMPASS_RENAME", L.POP_RENAME, { key = key, text = c.name })
			end)
			root:CreateButton("|cffff5555" .. L.CM_DELETE .. "|r", function() ns.DeleteCustom(key) end)
		end
		root:CreateDivider()
		root:CreateButton(L.OPT_NEWCAT, ns.NewCategoryDialog)
	end)
end

function ns.OpenSectionMenu(owner, key)
	if not MenuUtil or not MenuUtil.CreateContextMenu then return end
	ContextMenu(owner, function(_, root)
		root:CreateTitle(ns.CategoryName(key))
		root:CreateButton(L.CM_UP, function() ns.MoveCategory(key, -1) end)
		root:CreateButton(L.CM_DOWN, function() ns.MoveCategory(key, 1) end)
		root:CreateCheckbox(L.OPT_SECTIONS,
			function() return ns.s.showSections end,
			function() ns.s.showSections = not ns.s.showSections; ns.RequestUpdate(true) end)
	end)
end

---------------------------------------------------------------------------
-- Zahnrad: Schnellmenü (alles Weitere im Optionsfenster)
---------------------------------------------------------------------------
local function BuildCategoryList(menu)
	for _, e in ipairs(ns.LayoutOrder()) do
		local key = e.key
		if e.isSection then
			menu:CreateTitle(ns.CategoryName(key))
		elseif ns.CanHide(key) or key == "NEW" or key == "FAV" then
			local label = ns.CategoryName(key)
			if e.parent then label = "   " .. label end
			if ns.db.custom[key] then label = "|cff8cff8c" .. label .. "|r" end
			menu:CreateCheckbox(label,
				function() return not ns.db.hidden[key] end,
				function() ns.SetHidden(key, not ns.db.hidden[key]) end)
		end
	end
end

function ns.OpenMenu(owner, view)
	if not MenuUtil or not MenuUtil.CreateContextMenu then
		ns.OpenOptions()
		return
	end
	local s = ns.s
	ContextMenu(owner, function(_, root)
		root:CreateTitle(ns.TITLE)
		local vkey = view and view:SettingKey("view") or "view"
		root:CreateRadio(L.VIEW_CATEGORY,
			function() return s[vkey] ~= "grid" end,
			function() s[vkey] = "category"; ns.RequestUpdate(true) end)
		root:CreateRadio(L.VIEW_GRID,
			function() return s[vkey] == "grid" end,
			function() s[vkey] = "grid"; ns.RequestUpdate(true) end)
		root:CreateDivider()

		local cat = root:CreateButton(L.OPT_CATEGORIES)
		cat:CreateButton(L.OPT_NEWCAT, ns.NewCategoryDialog)
		cat:CreateDivider()
		BuildCategoryList(cat)
		cat:CreateDivider()
		cat:CreateButton(L.OPT_RESETCATS, ns.ResetCategories)

		local xp = root:CreateButton(L.OPT_SPLITEXP)
		for _, v in ipairs({ { "off", L.SPLIT_OFF }, { "crafting", L.SPLIT_CRAFTING }, { "all", L.SPLIT_ALL } }) do
			xp:CreateRadio(v[2],
				function() return s.splitExpansion == v[1] end,
				function() s.splitExpansion = v[1]; ns.RequestUpdate(true) end)
		end

		root:CreateButton(L.TT_CHARS .. " / " .. L.GUILDS .. "…", function() ns.OpenOptions("chars") end)

		root:CreateDivider()
		root:CreateButton(L.OPT_ALL, function() ns.OpenOptions() end)
	end)
end

---------------------------------------------------------------------------
-- Blizzard-Taschen und -Bank ersetzen
---------------------------------------------------------------------------
local hidden = CreateFrame("Frame")
hidden:Hide()

local function HideBlizzardBank()
	if not BankFrame then return end
	BankFrame:SetScript("OnHide", nil)
	BankFrame:SetScript("OnEvent", nil)
	BankFrame:SetScript("OnShow", nil)
	BankFrame:Hide()
	BankFrame:SetParent(hidden)
	local panel = BankFrame.BankPanel
	if panel and panel.MoneyDisplay then
		panel.MoneyDisplay:UnregisterAllEvents()
		panel.MoneyDisplay:SetScript("OnEvent", nil)
		panel.MoneyDisplay:SetScript("OnShow", nil)
		panel.MoneyDisplay:SetScript("OnHide", nil)
	end
end

function ns.HookBlizzard()
	if ContainerFrameCombinedBags then ContainerFrameCombinedBags:SetParent(hidden) end
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do
		local cf = _G["ContainerFrame" .. i]
		if cf then cf:SetParent(hidden) end
	end

	local function Sync()
		if ns.syncing then return end
		ns.syncing = true
		if IsAnyBagOpen() then ns.bags:Show() else ns.bags:Hide() end
		ns.syncing = false
	end
	for _, fn in ipairs({
		"ToggleAllBags", "OpenAllBags", "CloseAllBags",
		"ToggleBackpack", "OpenBackpack", "CloseBackpack",
		"ToggleBag", "OpenBag", "CloseBag",
	}) do
		if _G[fn] then hooksecurefunc(fn, Sync) end
	end

	if ns.s.replaceBank then HideBlizzardBank() end

	-- Blizzard-Gildenbank (lädt erst bei Bedarf): bleibt aktiv und "sichtbar", damit
	-- Blizzard die Gildenbank-Sitzung normal führt – wird nur unsichtbar und unklickbar gemacht
	local function Vanish(frame)
		frame:SetAlpha(0)
		frame:SetScale(0.001)
		frame:EnableMouse(false)
	end
	local function HideGuildBank()
		if not ns.s.replaceGuild or not GuildBankFrame or GuildBankFrame.BCHidden then return end
		GuildBankFrame.BCHidden = true
		GuildBankFrame:HookScript("OnShow", Vanish)
		if GuildBankFrame:IsShown() then Vanish(GuildBankFrame) end
	end
	if EventUtil and EventUtil.ContinueOnAddOnLoaded then
		EventUtil.ContinueOnAddOnLoaded("Blizzard_GuildBankUI", HideGuildBank)
	else
		HideGuildBank()
	end
end

ns.On("BANKFRAME_OPENED", function()
	if not ns.s.replaceBank then return end
	local src = ns.s.bankSource
	if src == "warband" and not ns.HAS_WARBAND then src = "bank" end
	ns.bank:Open(ns.charKey, src == "warband" and "warband" or "bank")
	ns.bank:SyncBankPanel()
	ns.bags:Show()
end)
ns.On("BC_GUILDBANK_OPENED", function()
	if not ns.s.replaceGuild then return end
	local key = ns.MyGuildKey()
	if key then ns.guild.tabFilter = nil; ns.guild:Open(key) end
	ns.bags:Show()
end)
ns.On("BC_GUILDBANK_CLOSED", function()
	if ns.guild.frame:IsShown() and ns.guild.charKey == ns.MyGuildKey() then
		ns.guildClosing = true
		ns.guild:Hide()
		ns.guildClosing = nil
	end
end)

-- Die versteckte Blizzard-Bank muss nach dem Schließen auch wirklich "zu" sein:
-- Blizzards Rechtsklick-Code fragt BankFrame:IsShown() und liest sonst den (von uns
-- gesetzten) Banktyp – das macht später jede geschützte Item-Benutzung kaputt
-- (ADDON_ACTION_FORBIDDEN bei UseContainerItem).
local function CloseHiddenBank()
	if ns.s.replaceBank and BankFrame and BankFrame:IsShown() then BankFrame:Hide() end
end

ns.On("BANKFRAME_CLOSED", function()
	CloseHiddenBank()
	C_Timer.After(0, function() if ns.SyncBagClicks then ns.SyncBagClicks() end end)
	if ns.bank.frame:IsShown() and (ns.bank.charKey == ns.charKey or ns.bank.source == "warband") then
		ns.bank:Hide()
	end
end)
local BANKER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(t)
	if BANKER and t == BANKER then CloseHiddenBank() end
end)
ns.On("PLAYER_ENTERING_WORLD", CloseHiddenBank)

---------------------------------------------------------------------------
-- Slash-Befehle
---------------------------------------------------------------------------
SLASH_BAGCOMPASS1 = "/bagc"
SLASH_BAGCOMPASS2 = "/bagcompass"
SlashCmdList.BAGCOMPASS = function(msg)
	local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
	if cmd == "" then
		ns.Toggle()
	elseif cmd == "bank" then
		ns.bank:Open(ns.charKey, "bank")
	elseif cmd == "gdebug" then
		Print(("guildBankOpen=%s key=%s view=%s shown=%s curTab=%s filter=%s"):format(
			tostring(ns.guildBankOpen), tostring(ns.MyGuildKey()), tostring(ns.guild.charKey),
			tostring(ns.guild.frame:IsShown()), tostring(GetCurrentGuildBankTab and GetCurrentGuildBankTab()),
			tostring(ns.guild.tabFilter)))
	elseif cmd == "guild" or cmd == "gilde" then
		local key = ns.MyGuildKey() or (ns.GetGuilds()[1] and ns.GetGuilds()[1].key)
		if key then ns.guild:Open(key) else Print(L.MISSING_GUILD) end
	elseif cmd == "warband" or cmd == "kriegsmeute" then
		ns.bank:Open(ns.charKey, "warband")
	elseif cmd == "options" or cmd == "optionen" or cmd == "config" then
		ns.OpenOptions()
	elseif cmd == "reset" then
		ns.s.scale = 1
		ns.ApplyScaleAll()
		ns.ResetPositions()
	elseif cmd == "cols" and tonumber(arg) then
		ns.s.columns = math.max(6, math.min(40, math.floor(tonumber(arg))))
		ns.RequestUpdate(true)
	elseif cmd == "scale" and tonumber(arg) then
		ns.s.scale = math.max(0.5, math.min(2, tonumber(arg)))
		ns.ApplyScaleAll()
	else
		Print(L.MSG_HELP)
	end
end

-- Addon-Fach (Minimap-Kompartiment)
function BagCompass_OnAddonCompartmentClick(_, button)
	if button == "RightButton" then ns.OpenOptions() else ns.Toggle() end
end

function ns.InitFeatures()
	if TooltipDataProcessor and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
	end
end
