local ADDON, ns = ...

-- Öffentliche Schnittstelle für andere Addons (z. B. MetaCompass)
--
--   BagCompassAPI.RegisterCornerWidget(id, label, func)
--     func(item) wird für jedes Item aufgerufen und liefert entweder
--       text, r, g, b          -> Text in der Ecke
--       nil, texture/atlas      -> Textur in der Ecke
--       nil                     -> nichts
--     item enthält u. a.: link, itemID, quality, ilvl, equip, bag, slot, live (true = eigene Taschen)
--     Die id "metacompass" belegt die eingebaute Auswahl „MetaCompass (Upgrade-Pfeil)“.
--
--   BagCompassAPI.RequestRefresh()  -> Taschen neu zeichnen (z. B. nach Spec-Wechsel)

BagCompassAPI = BagCompassAPI or {}

function BagCompassAPI.RegisterCornerWidget(id, label, func)
	assert(type(id) == "string" and type(func) == "function", "BagCompassAPI.RegisterCornerWidget(id, label, func)")
	ns.cornerWidgets[id] = { label = label or id, fn = func }
	if ns.views and #ns.views > 0 then ns.RequestUpdate(true) end
end

function BagCompassAPI.RequestRefresh()
	if ns.RequestUpdate then ns.RequestUpdate(true) end
end

function BagCompassAPI.GetCornerWidgets()
	return ns.cornerWidgets
end
