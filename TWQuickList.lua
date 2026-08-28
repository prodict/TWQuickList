-- TWQuickList
-- Knoepfe fuer wiederkehrende LFG-Gruppen:
--   "Gruppe listen"  - listet die gespeicherte Gruppe mit einem Klick
--   "Einladen (N)"   - laedt alle offenen Bewerbungen ein, auch gegnerische Fraktion
--   drei Warnzeilen  - sagen je einen vorgefertigten Text als Schlachtzugswarnung an
--
-- Ablauf:
--   1. Gruppe einmal normal im Gruppenfinder auflisten, Beschreibung tippen.
--   2. /tw save
--   3. Ab dann reichen die Knoepfe.

local ADDON = ...

local db

local DEFAULTS = {
    pos    = { "CENTER", "CENTER", 0, 0 },
    hidden = false,
    -- Standardmaessig AUS: das Addon verschickt nichts in deinem Namen,
    -- solange du es nicht ausdruecklich einschaltest.
    thanks     = false,
    thanksText = "Thank you [name]!",
}

-- Schluessel, die in den SavedVariables bleiben duerfen. Alles andere wird beim
-- Laden verworfen, damit Einstellungen alter Versionen nicht ewig mitschleifen.
local VALID = {
    preset = true, pos = true, hidden = true,
    instances = true, gold = true,
    thanks = true, thanksText = true,
    warns = true, warnText = true,   -- warnText nur noch fuer die Uebernahme
}

local function Msg(text, ...)
    if select("#", ...) > 0 then text = text:format(...) end
    print("|cff33ff99TWQuickList|r: " .. text)
end

local function IsLeaderOrSolo()
    return not IsInGroup() or UnitIsGroupLeader("player")
end

--------------------------------------------------------------------------------
-- Instanzenzaehler
--------------------------------------------------------------------------------

-- Blizzard liefert den echten Zaehlerstand ueber keine API. Hier werden deshalb
-- eigene Betretungen mitgeschrieben und daraus rekonstruiert. Zwei Dinge kann
-- das prinzipbedingt nicht sehen: Betretungen von vor der Installation, und
-- Mitspieler, die selbst am Limit sind - die blockieren die Gruppe trotzdem.

local INSTANCE_LIMIT  = 10     -- ueblich genannte Grenze pro Stunde
local INSTANCE_WINDOW = 3600

local wasInInstance   -- nil = Zustand nach dem Login noch unbekannt

local function PruneInstances()
    local now, kept = time(), {}
    for _, e in ipairs(db.instances) do
        if now - e.t < INSTANCE_WINDOW then kept[#kept + 1] = e end
    end
    db.instances = kept
    return kept
end

local function FormatMMSS(sec)
    if not sec or sec < 0 then sec = 0 end
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

-- Ob das Limit pro Figur oder pro Account greift, ist nicht eindeutig
-- dokumentiert, deshalb werden beide Zahlen gefuehrt und angezeigt.
local function InstanceStatus()
    local list = PruneInstances()
    local me = UnitName("player")
    local mine = 0
    for _, e in ipairs(list) do
        if e.c == me then mine = mine + 1 end
    end
    local freeIn = list[1] and (INSTANCE_WINDOW - (time() - list[1].t)) or nil
    return mine, #list, freeIn
end

local function ReportInstances()
    local mine, total, freeIn = InstanceStatus()
    local worst = math.max(mine, total)
    local color = worst >= INSTANCE_LIMIT and "ffff5555"
               or worst >= INSTANCE_LIMIT - 2 and "ffff9955"
               or "ff55ff55"

    local line = ("Instanzen letzte Stunde: |c%s%d von %d|r"):format(color, mine, INSTANCE_LIMIT)
    if total > mine then
        line = line .. (" (Account gesamt: %d)"):format(total)
    end
    if freeIn then
        line = line .. (", naechster Platz frei in %s"):format(FormatMMSS(freeIn))
    end
    Msg(line)
end

local function OnZoneChange()
    local inInstance, instType = IsInInstance()
    -- Schlachtfelder und Arenen zaehlen nicht auf das Limit.
    local counts = inInstance and
        (instType == "party" or instType == "raid" or instType == "scenario")

    if wasInInstance == nil then
        wasInInstance = counts       -- Login oder Reload: nur Zustand merken
        return
    end

    if counts and not wasInInstance then
        db.instances[#db.instances + 1] = { t = time(), c = UnitName("player") }
        ReportInstances()
    end
    wasInInstance = counts
end

--------------------------------------------------------------------------------
-- Handelsregister und Notizen
--------------------------------------------------------------------------------

-- Namen werden immer als "Name-Realm" abgelegt. UnitName liefert den Realm nur
-- bei Fremdrealm-Spielern mit, Bewerberlisten liefern ihn mal so mal so - ohne
-- Vereinheitlichung findet man denselben Spieler spaeter nicht wieder.
local function NormalizeName(name, realm)
    if not name or name == "" then return nil end
    if not realm or realm == "" then
        local n, r = strsplit("-", name)
        name, realm = n, r
    end
    if not realm or realm == "" then
        realm = GetNormalizedRealmName() or ""
    end
    return name .. "-" .. realm
end

local function FormatGold(copper)
    local gold = math.floor((copper or 0) / 10000)
    local s = tostring(gold)
    while true do
        local new, n = s:gsub("^(%d+)(%d%d%d)", "%1.%2")
        s = new
        if n == 0 then break end
    end
    return s .. "g"
end

local function GetLedger(key, create)
    local e = db.gold[key]
    if not e and create then
        e = { received = 0, given = 0, count = 0, last = 0, note = nil }
        db.gold[key] = e
    end
    return e
end

-- Sucht auch dann, wenn der Realm nicht mitgetippt wurde.
local function FindLedger(input)
    if not input or input == "" then return nil end
    local exact = NormalizeName(input)
    if db.gold[exact] then return exact, db.gold[exact] end

    local needle = strsplit("-", input):lower()
    for key, e in pairs(db.gold) do
        if strsplit("-", key):lower() == needle then return key, e end
    end
    return nil
end

local function DescribeLedger(key, e)
    local line = ("|cffffff00%s|r: %s erhalten in %d Handel/n"):format(
        key, FormatGold(e.received), e.count)
    if e.given > 0 then
        line = line .. (", %s gegeben"):format(FormatGold(e.given))
    end
    return line
end

local function ReportLedger(key, e)
    Msg(DescribeLedger(key, e))
    if e.note then
        Msg("Notiz: |cff88ccff%s|r", e.note)
    end
end

-- Laufender Handel. Die Betraege muessen waehrend des offenen Fensters
-- mitgeschrieben werden - beim Abschluss sind sie bereits zurueckgesetzt.
local pendingTrade
local tradeDebug = false

local function TradeLog(fmt, ...)
    if tradeDebug then Msg("|cff888888[trade]|r " .. fmt, ...) end
end

local function SnapshotTrade()
    if not pendingTrade then return end
    pendingTrade.got  = GetTargetTradeMoney() or 0
    pendingTrade.gave = GetPlayerTradeMoney() or 0
    TradeLog("Stand: bekomme %s, gebe %s",
        FormatGold(pendingTrade.got), FormatGold(pendingTrade.gave))
end

local function OnTradeShow()
    local name, realm = UnitName("NPC")
    local key = NormalizeName(name, realm)
    pendingTrade = { key = key, got = 0, gave = 0, accepted = false }
    SnapshotTrade()
    TradeLog("Fenster offen mit %s", tostring(key))

    if key then
        local e = GetLedger(key)
        if e then ReportLedger(key, e) end
    end
end

-- Fluestern ist nicht an ein Hardware-Ereignis gebunden - anders als SAY, YELL
-- und CHANNEL - laeuft also direkt aus dem Handelsabschluss heraus.
local function SendThanks(key)
    if not db.thanks or not key then return end
    if key == NormalizeName(UnitName("player")) then return end

    local short = strsplit("-", key)
    local text = (db.thanksText or ""):gsub("%[name%]", short)
    if text == "" then return end

    SendChatMessage(text, "WHISPER", nil, key)
    Msg("Gefluestert an %s: |cff88ccff%s|r", short, text)
end

-- Beide Seiten auf "angenommen" ist das verlaessliche Signal. Die frueher
-- benutzte Systemmeldung ERR_TRADE_COMPLETE liess sich nicht bestaetigen und
-- haengt ausserdem an einer Textkonstante - dieser Weg tut das nicht.
local function OnTradeAcceptUpdate(playerAccepted, targetAccepted)
    SnapshotTrade()
    if not pendingTrade then return end
    if playerAccepted == 1 and targetAccepted == 1 then
        pendingTrade.accepted = true
    end
    TradeLog("angenommen: du=%s partner=%s",
        tostring(playerAccepted), tostring(targetAccepted))
end

local function CommitTrade()
    if not pendingTrade then return end
    if not pendingTrade.key then
        TradeLog("kein Partnername ermittelt, nichts gespeichert")
        pendingTrade = nil
        return
    end
    if (pendingTrade.got or 0) == 0 and (pendingTrade.gave or 0) == 0 then
        TradeLog("kein Gold im Handel, nichts gespeichert")
        pendingTrade = nil
        return
    end

    local key = pendingTrade.key
    local e = GetLedger(key, true)
    e.received = e.received + (pendingTrade.got or 0)
    e.given    = e.given + (pendingTrade.gave or 0)
    e.count    = e.count + 1
    e.last     = time()

    if (pendingTrade.got or 0) > 0 then
        Msg("|cff55ff55+%s|r von %s. Gesamt: %s",
            FormatGold(pendingTrade.got), key, FormatGold(e.received))
        SendThanks(key)
    else
        Msg("|cffff9955-%s|r an %s.", FormatGold(pendingTrade.gave), key)
    end
    if e.note then
        Msg("Notiz: |cff88ccff%s|r", e.note)
    end

    pendingTrade = nil
end

local function ListLedger()
    local rows = {}
    for key, e in pairs(db.gold) do
        rows[#rows + 1] = { key = key, e = e }
    end
    if #rows == 0 then
        Msg("Noch keine Handel aufgezeichnet.")
        return
    end
    table.sort(rows, function(a, b) return a.e.received > b.e.received end)

    local total = 0
    for _, r in ipairs(rows) do total = total + r.e.received end

    Msg("Handelsregister - %d Spieler, |cff55ff55%s|r gesamt erhalten:",
        #rows, FormatGold(total))
    for i = 1, math.min(#rows, 20) do
        local r = rows[i]
        local line = ("  %2d. %s"):format(i, DescribeLedger(r.key, r.e))
        if r.e.note then line = line .. " |cff88ccff[" .. r.e.note .. "]|r" end
        print(line)
    end
    if #rows > 20 then
        print(("  ... und %d weitere. /tw gold <name> fuer einzelne."):format(#rows - 20))
    end
end

--------------------------------------------------------------------------------
-- Preset speichern und auflisten
--------------------------------------------------------------------------------

-- GetActiveEntryInfo und CreateListing benutzen unterschiedliche Feldnamen,
-- deshalb wird hier explizit umgebaut statt die Tabelle durchzureichen.
local function SavePreset()
    local entry = C_LFGList.GetActiveEntryInfo()
    if not entry then
        Msg("|cffff5555Keine aktive Gruppe.|r Erst im Gruppenfinder auflisten, dann /tw save.")
        return
    end

    db.preset = {
        activityIDs           = entry.activityIDs,
        questID               = entry.questID,
        isAutoAccept          = entry.autoAccept,
        isPrivateGroup        = entry.privateGroup,
        isCrossFactionListing = entry.isCrossFactionListing,
        newPlayerFriendly     = entry.newPlayerFriendly,
        playstyle             = entry.playstyle,
        generalPlaystyle      = entry.generalPlaystyle,
        requiredItemLevel     = entry.requiredItemLevel or 0,
        requiredDungeonScore  = entry.requiredDungeonScore,
        requiredPvpRating     = entry.requiredPvpRating,
    }

    Msg("Gespeichert: |cffffff00%s|r (activityID %s)",
        entry.name or "?", table.concat(entry.activityIDs or {}, ", "))
end

-- CreateListing ist restricted/hwevent und darf nur direkt aus einem echten
-- Klick heraus laufen. Deshalb steht der Aufruf im OnClick, nie in einem Timer.
local function ListGroup()
    if not db.preset then
        Msg("|cffff5555Kein Preset.|r Gruppe einmal manuell auflisten, dann /tw save.")
        return
    end
    if C_LFGList.GetActiveEntryInfo() then
        Msg("Es laeuft bereits ein Listing.")
        return
    end

    local ok, err = pcall(C_LFGList.CreateListing, db.preset)
    if not ok then
        Msg("|cffff5555Fehler:|r %s", tostring(err))
        return
    end

    -- Blizzard laesst blockierte Aufrufe still fehlschlagen, also nachsehen.
    C_Timer.After(1.5, function()
        if C_LFGList.GetActiveEntryInfo() then
            Msg("Gruppe ist online.")
        else
            Msg("|cffff5555Listing hat nicht funktioniert|r - vermutlich blockiert.")
        end
    end)
end

--------------------------------------------------------------------------------
-- Bewerber einladen
--------------------------------------------------------------------------------

-- Bewusst nur dieser eine Weg: C_LFGList.InviteApplicant laeuft ueber das
-- LFG-System und schafft damit auch Gegenfraktion und Gruppenbewerbungen.
-- Sie ist hwevent-gesperrt, muss also aus einem Klick kommen.

local pendingCount = 0

local announced = {}   -- applicantID -> true, damit die Meldung nur einmal kommt

local function RefreshApplicants()
    local n, seen = 0, {}
    if C_LFGList.GetActiveEntryInfo() and IsLeaderOrSolo() then
        for _, applicantID in ipairs(C_LFGList.GetApplicants() or {}) do
            seen[applicantID] = true
            local info = C_LFGList.GetApplicantInfo(applicantID)
            if info and info.applicationStatus == "applied" then
                n = n + 1

                -- Bewirbt sich jemand, mit dem schon gehandelt wurde, direkt melden.
                if not announced[applicantID] then
                    announced[applicantID] = true
                    local key = NormalizeName(C_LFGList.GetApplicantMemberInfo(applicantID, 1))
                    local e = key and db.gold[key]
                    if e then
                        Msg("Bekannt - " .. DescribeLedger(key, e))
                        if e.note then Msg("Notiz: |cff88ccff%s|r", e.note) end
                    end
                end
            end
        end
    end

    for id in pairs(announced) do
        if not seen[id] then announced[id] = nil end
    end

    pendingCount = n
    TWQuickList_UpdateInviteButton()
end

function TWQuickList_InviteAll()
    if not C_LFGList.GetActiveEntryInfo() then
        Msg("Kein aktives Listing.")
        return
    end
    if not IsLeaderOrSolo() then
        Msg("Nur der Anfuehrer kann einladen.")
        return
    end

    local count = 0
    for _, applicantID in ipairs(C_LFGList.GetApplicants() or {}) do
        local info = C_LFGList.GetApplicantInfo(applicantID)
        if info and info.applicationStatus == "applied" then
            if pcall(C_LFGList.InviteApplicant, applicantID) then
                count = count + 1
            end
        end
    end

    if count > 0 then
        Msg("%d Bewerbung(en) eingeladen.", count)
    else
        Msg("Keine offenen Bewerbungen.")
    end
    RefreshApplicants()
end

--------------------------------------------------------------------------------
-- Schlachtzugswarnungen
--------------------------------------------------------------------------------

-- Drei Textbausteine, jeder mit eigener Beschriftung. Pro Platz wird ein Text
-- gespeichert; die Zeilen darin sind mit || getrennt, damit eine Ansage aus
-- mehreren Nachrichten bestehen kann.
--
-- SendChatMessage in RAID_WARNING haengt nicht an einem Hardware-Ereignis, der
-- Text koennte also auch aus einem Timer rausgehen. Bleibt trotzdem beim
-- direkten Aufruf: was verschickt wird, verschickst du per Knopfdruck.

local WARN_SLOTS    = 3
local WARN_THROTTLE = 3      -- Sekunden, damit ein Doppelklick nicht doppelt ansagt
local lastWarn = 0

local function WarnSlot(i)
    db.warns[i] = db.warns[i] or { label = "", text = "" }
    return db.warns[i]
end

local function WarnLabel(i)
    local label = (WarnSlot(i).label or ""):match("^%s*(.-)%s*$")
    if label == "" then label = "Warnung " .. i end
    return label
end

-- Mehrzeilige Ansage: die Zeilen im Text mit || trennen.
local function WarnLines(text)
    local lines = {}
    for part in ((text or "") .. "||"):gmatch("(.-)||") do
        local line = part:match("^%s*(.-)%s*$")
        if line ~= "" then lines[#lines + 1] = line end
    end
    return lines
end

-- RAID_WARNING nimmt das Spiel nur vom Anfuehrer oder einem Assistenten einer
-- Schlachtgruppe an. Sonst waere die Ansage stillschweigend weg, deshalb wird
-- auf den naechstbesten Kanal ausgewichen - und das auch gesagt.
local function WarnChannel()
    if IsInRaid() then
        if UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") then
            return "RAID_WARNING"
        end
        return "RAID"
    elseif IsInGroup() then
        return "PARTY"
    end
    return nil
end

local function SendRaidWarning(i, override)
    local lines = WarnLines(override or WarnSlot(i).text)
    if #lines == 0 then
        Msg("|cffff5555%s hat noch keinen Text.|r  Knopf mit den drei Punkten daneben.",
            WarnLabel(i))
        return
    end

    local channel = WarnChannel()
    if not channel then
        Msg("|cffff5555Du bist in keiner Gruppe|r - es gibt niemanden zu warnen.")
        return
    end

    local now = GetTime()
    if now - lastWarn < WARN_THROTTLE then
        Msg("Gerade eben schon angesagt - kurz warten.")
        return
    end
    lastWarn = now

    for _, line in ipairs(lines) do
        -- Der Chat nimmt 255 Zeichen pro Nachricht, laengeres wirft einen Fehler.
        SendChatMessage(line:sub(1, 255), channel)
    end

    if channel ~= "RAID_WARNING" then
        Msg("Als |cffffff00%s|r geschickt - eine Schlachtzugswarnung geht nur als " ..
            "Anfuehrer oder Assistent einer Schlachtgruppe.", channel)
    end
end

-- Von Bindings.xml aufgerufen - der Tastendruck selbst ist das Hardware-
-- Ereignis, mehr braucht SendChatMessage nicht.
function TWQuickList_Warn(i)
    if db then SendRaidWarning(i) end
end

-- Tastenbelegung. Die Aktionen stehen in Bindings.xml und tauchen damit auch in
-- den Tastenbelegungen des Spiels auf (ESC - Tastenbelegung - TWQuickList).
-- Das Fenster unten setzt dieselben Belegungen, damit man nicht suchen muss.
BINDING_HEADER_TWQUICKLIST     = "TWQuickList"
BINDING_NAME_TWQUICKLIST_WARN1 = "Warnung 1 ansagen"
BINDING_NAME_TWQUICKLIST_WARN2 = "Warnung 2 ansagen"
BINDING_NAME_TWQUICKLIST_WARN3 = "Warnung 3 ansagen"

local function BindingAction(i)
    return "TWQUICKLIST_WARN" .. i
end

local function WarnKey(i)
    return GetBindingKey(BindingAction(i))
end

local function KeyText(key)
    if not key then return "keine" end
    return (GetBindingText and GetBindingText(key, "KEY_")) or key
end

-- Belegt die Taste und schreibt sie sofort fest, damit sie einen Neustart
-- ueberlebt. Im Kampf sperrt das Spiel SetBinding, deshalb die Abfrage.
local function SetWarnKey(i, key)
    if InCombatLockdown() then
        Msg("|cffff5555Im Kampf laesst sich keine Taste belegen.|r")
        return false
    end

    local old = WarnKey(i)
    if old then SetBinding(old, nil) end

    if key then
        local prev = GetBindingAction(key)
        SetBinding(key, BindingAction(i))
        if prev and prev ~= "" and prev ~= BindingAction(i) then
            Msg("|cffff9955%s war auf \"%s\" belegt - das ist jetzt weg.|r",
                KeyText(key), prev)
        end
        Msg("%s liegt jetzt auf |cffffff00%s|r.", WarnLabel(i), KeyText(key))
    elseif old then
        Msg("Taste von %s geloescht.", WarnLabel(i))
    end

    SaveBindings(GetCurrentBindingSet())
    return true
end

-- Gemeinsame Ausgabe fuer Slash-Befehl und Editor.
local function ReportWarnText(i, headline)
    local lines = WarnLines(WarnSlot(i).text)
    if #lines == 0 then
        Msg("|cffffff00%s|r hat keinen Text.  /tw warnedit %d zum Tippen.", WarnLabel(i), i)
        return
    end
    Msg("|cffffff00%s|r %s", WarnLabel(i), headline)
    for _, line in ipairs(lines) do
        print("  |cff88ccff" .. line .. "|r")
    end
end

-- Kleines Fenster zum Tippen. Eine Zeile im Feld = eine Ansage; gespeichert
-- wird weiterhin ein Text mit || dazwischen, damit Editor und /tw warntext
-- dieselbe Einstellung bearbeiten.
local editor

local function ApplyEditor()
    local i = editor.slot
    local lines = {}
    for raw in ((editor.box:GetText() or "") .. "\n"):gmatch("(.-)\n") do
        local line = raw:match("^%s*(.-)%s*$")
        if line ~= "" then lines[#lines + 1] = line end
    end

    local slot = WarnSlot(i)
    slot.text  = table.concat(lines, "||")
    slot.label = (editor.label:GetText() or ""):match("^%s*(.-)%s*$")
    editor:Hide()
    TWQuickList_UpdateWarnButtons()

    if #lines == 0 then
        Msg("|cffffff00%s|r ist jetzt leer.", WarnLabel(i))
    else
        ReportWarnText(i, "gesetzt:")
    end
end

local function CreateEditor()
    editor = CreateFrame("Frame", "TWQuickListWarnEditor", UIParent, "BasicFrameTemplateWithInset")
    editor:SetSize(360, 280)
    editor:SetPoint("CENTER")
    editor:SetFrameStrata("DIALOG")
    editor:SetMovable(true)
    editor:EnableMouse(true)
    editor:RegisterForDrag("LeftButton")
    editor:SetScript("OnDragStart", editor.StartMoving)
    editor:SetScript("OnDragStop", editor.StopMovingOrSizing)

    -- Je nach Version heisst der Titel mal so, mal so.
    editor.title = editor.TitleText
        or (editor.TitleContainer and editor.TitleContainer.TitleText)

    local labelHead = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    labelHead:SetPoint("TOPLEFT", 16, -32)
    labelHead:SetText("Beschriftung des Knopfes")

    local labelBox = CreateFrame("EditBox", "TWQuickListWarnEditorLabel", editor, "InputBoxTemplate")
    labelBox:SetSize(200, 20)
    labelBox:SetPoint("TOPLEFT", 20, -48)
    labelBox:SetAutoFocus(false)
    labelBox:SetMaxLetters(18)
    labelBox:SetScript("OnEscapePressed", function() editor:Hide() end)
    editor.label = labelBox

    local keyHead = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    keyHead:SetPoint("TOPRIGHT", -16, -32)
    keyHead:SetText("Taste")

    local keyButton = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    keyButton:SetSize(120, 20)
    keyButton:SetPoint("TOPRIGHT", -14, -46)
    keyButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    editor.keyButton = keyButton

    function editor:UpdateKeyButton()
        keyButton.listening = false
        keyButton:EnableKeyboard(false)
        keyButton:SetPropagateKeyboardInput(true)
        keyButton:SetText("Taste: " .. KeyText(self.slot and WarnKey(self.slot)))
    end

    keyButton:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            SetWarnKey(editor.slot, nil)
            editor:UpdateKeyButton()
            return
        end
        -- Auf den naechsten Tastendruck warten. Solange faengt der Knopf die
        -- Tastatur ab, damit die Taste nicht nebenbei etwas anderes ausloest.
        self.listening = true
        self:SetText("Taste druecken")
        self:EnableKeyboard(true)
        self:SetPropagateKeyboardInput(false)
    end)
    keyButton:SetScript("OnKeyDown", function(self, key)
        if not self.listening then return end
        if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL"
            or key == "LALT" or key == "RALT" or key == "UNKNOWN" then
            return   -- reine Zusatztaste, weiter warten
        end

        self.listening = false
        if key ~= "ESCAPE" then
            local mod = ""
            if IsAltKeyDown()     then mod = mod .. "ALT-"   end
            if IsControlKeyDown() then mod = mod .. "CTRL-"  end
            if IsShiftKeyDown()   then mod = mod .. "SHIFT-" end
            SetWarnKey(editor.slot, mod .. key)
        end
        editor:UpdateKeyButton()
    end)
    keyButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Taste fuer diese Warnung")
        GameTooltip:AddLine("Linksklick, dann Taste druecken.", 1, 1, 1)
        GameTooltip:AddLine("Rechtsklick loescht die Belegung.", 1, 1, 1)
        GameTooltip:AddLine("Escape bricht ab.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    keyButton:SetScript("OnLeave", GameTooltip_Hide)

    local hint = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 16, -80)
    hint:SetText("Text - eine Zeile pro Ansage, jede geht einzeln raus")

    local scroll = CreateFrame("ScrollFrame", "TWQuickListWarnEditorScroll", editor,
        "InputScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -98)
    scroll:SetSize(316, 132)
    if scroll.CharCount then scroll.CharCount:Hide() end

    local box = scroll.EditBox
    box:SetWidth(310)
    box:SetFontObject(ChatFontNormal)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function() editor:Hide() end)
    editor.box = box

    local ok = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    ok:SetSize(110, 22)
    ok:SetPoint("BOTTOMRIGHT", -14, 12)
    ok:SetText("Uebernehmen")
    ok:SetScript("OnClick", ApplyEditor)

    local cancel = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
    cancel:SetSize(110, 22)
    cancel:SetPoint("RIGHT", ok, "LEFT", -4, 0)
    cancel:SetText("Abbrechen")
    cancel:SetScript("OnClick", function() editor:Hide() end)

    tinsert(UISpecialFrames, "TWQuickListWarnEditor")   -- Escape schliesst
    return editor
end

local function ToggleWarnEditor(i)
    if not editor then CreateEditor() end
    -- Derselbe Knopf nochmal schliesst, ein anderer schaltet um.
    if editor:IsShown() and editor.slot == i then
        editor:Hide()
        return
    end

    editor.slot = i
    if editor.title then editor.title:SetText(("Warnung %d von %d"):format(i, WARN_SLOTS)) end
    editor.label:SetText(WarnSlot(i).label or "")
    editor.label:SetCursorPosition(0)
    editor.box:SetText(table.concat(WarnLines(WarnSlot(i).text), "\n"))
    editor:UpdateKeyButton()
    editor:Show()
    editor.box:SetFocus()
    editor.box:SetCursorPosition(editor.box:GetNumLetters())
end

--------------------------------------------------------------------------------
-- Buttons
--------------------------------------------------------------------------------

-- Alle Knoepfe haengen in einem unsichtbaren Rahmen. Verschoben und am
-- Bildschirmrand gestoppt wird dieser Rahmen - deshalb rutschen auch die
-- Warnzeilen darueber nicht mehr aus dem Bild. Angefasst wird wie bisher
-- "Gruppe listen".

local ROW_H, ROW_GAP = 22, 2
local WARN_BLOCK = WARN_SLOTS * (ROW_H + ROW_GAP)

local root = CreateFrame("Frame", "TWQuickListFrame", UIParent)
root:SetSize(150, WARN_BLOCK + 26 + ROW_H + ROW_GAP)
root:SetMovable(true)
root:SetClampedToScreen(true)
root:Hide()

local button = CreateFrame("Button", "TWQuickListButton", root, "UIPanelButtonTemplate")
button:SetSize(150, 26)
button:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -WARN_BLOCK)
button:SetText("Gruppe listen")
button:EnableMouse(true)
button:RegisterForDrag("LeftButton")
button:SetScript("OnDragStart", function() root:StartMoving() end)
button:SetScript("OnDragStop", function()
    root:StopMovingOrSizing()
    local point, _, relPoint, x, y = root:GetPoint()
    db.pos = { point, relPoint, x, y }
end)
button:SetScript("OnClick", ListGroup)
button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("TWQuickList")
    GameTooltip:AddLine("Klick: gespeicherte Gruppe auflisten", 1, 1, 1)
    GameTooltip:AddLine("Ziehen: alle Knoepfe verschieben", 1, 1, 1)
    local mine, total, freeIn = InstanceStatus()
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Instanzen letzte Stunde",
        ("%d / %d"):format(mine, INSTANCE_LIMIT), 1, 1, 1,
        mine >= INSTANCE_LIMIT and 1 or 0.4, mine >= INSTANCE_LIMIT and 0.3 or 1, 0.4)
    if total > mine then
        GameTooltip:AddDoubleLine("Account gesamt", total, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6)
    end
    if freeIn then
        GameTooltip:AddDoubleLine("Naechster Platz frei in", FormatMMSS(freeIn),
            0.6, 0.6, 0.6, 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("/tw fuer alle Befehle", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", GameTooltip_Hide)

-- Taucht nur auf, wenn wirklich Bewerbungen offen sind.
local inviteButton = CreateFrame("Button", "TWQuickListInviteButton", root, "UIPanelButtonTemplate")
inviteButton:SetSize(150, ROW_H)
inviteButton:SetPoint("TOP", button, "BOTTOM", 0, -ROW_GAP)
inviteButton:SetScript("OnClick", TWQuickList_InviteAll)
inviteButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Alle offenen Bewerbungen einladen")
    GameTooltip:AddLine("Auch Gegenfraktion und Gruppenbewerbungen.", 1, 1, 1)
    GameTooltip:Show()
end)
inviteButton:SetScript("OnLeave", GameTooltip_Hide)
inviteButton:Hide()

-- Drei Warnzeilen ueber "Gruppe listen": je ein breiter Knopf zum Ansagen und
-- ein schmaler zum Bearbeiten. Zusammen so breit wie der Knopf darunter.
local warnButtons = {}

for i = 1, WARN_SLOTS do
    local warnButton = CreateFrame("Button", "TWQuickListWarnButton" .. i, root,
        "UIPanelButtonTemplate")
    warnButton:SetSize(150 - ROW_H - ROW_GAP, ROW_H)
    warnButton:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -(i - 1) * (ROW_H + ROW_GAP))
    warnButton:SetScript("OnClick", function() SendRaidWarning(i) end)
    warnButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(WarnLabel(i))
        local key = WarnKey(i)
        if key then
            GameTooltip:AddDoubleLine("Taste", KeyText(key), 1, 1, 1, 1, 0.82, 0)
        end
        local lines = WarnLines(WarnSlot(i).text)
        if #lines == 0 then
            GameTooltip:AddLine("Noch kein Text - Knopf mit den drei Punkten daneben.",
                1, 0.6, 0.3, true)
        else
            for _, line in ipairs(lines) do
                GameTooltip:AddLine(line, 0.53, 0.8, 1, true)
            end
            local channel = WarnChannel()
            GameTooltip:AddLine(" ")
            if not channel then
                GameTooltip:AddLine("Du bist in keiner Gruppe.", 1, 0.4, 0.4)
            elseif channel ~= "RAID_WARNING" then
                GameTooltip:AddDoubleLine("Geht raus als", channel, 1, 1, 1, 1, 0.6, 0.3)
                GameTooltip:AddLine("Warnung nur als Anfuehrer oder Assistent im Raid.",
                    0.6, 0.6, 0.6)
            else
                GameTooltip:AddDoubleLine("Geht raus als", "Schlachtzugswarnung",
                    1, 1, 1, 0.4, 1, 0.4)
            end
        end
        GameTooltip:Show()
    end)
    warnButton:SetScript("OnLeave", GameTooltip_Hide)
    warnButtons[i] = warnButton

    local editButton = CreateFrame("Button", "TWQuickListWarnEditButton" .. i, root,
        "UIPanelButtonTemplate")
    editButton:SetSize(ROW_H, ROW_H)
    editButton:SetPoint("LEFT", warnButton, "RIGHT", ROW_GAP, 0)
    editButton:SetText("...")
    editButton:SetScript("OnClick", function() ToggleWarnEditor(i) end)
    editButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(WarnLabel(i) .. " bearbeiten")
        GameTooltip:AddLine("Beschriftung und Text, eine Zeile pro Ansage.", 1, 1, 1)
        GameTooltip:Show()
    end)
    editButton:SetScript("OnLeave", GameTooltip_Hide)
end

-- Leere Plaetze bleiben sichtbar, nur ausgegraut - so sieht man, dass da noch
-- etwas hinkann, und kommt weiterhin an den Bearbeiten-Knopf.
function TWQuickList_UpdateWarnButtons()
    for i = 1, WARN_SLOTS do
        local hasText = #WarnLines(WarnSlot(i).text) > 0
        warnButtons[i]:SetText(WarnLabel(i))
        warnButtons[i]:SetNormalFontObject(hasText and GameFontNormalSmall or GameFontDisableSmall)
        -- Damit in den Tastenbelegungen des Spiels der eigene Name steht.
        _G["BINDING_NAME_" .. BindingAction(i)] = WarnLabel(i) .. " ansagen"
    end
end

function TWQuickList_UpdateInviteButton()
    if pendingCount > 0 then
        inviteButton:SetText(("Einladen (%d)"):format(pendingCount))
        inviteButton:Show()
    else
        inviteButton:Hide()
    end
end

--------------------------------------------------------------------------------
-- Slash-Befehle
--------------------------------------------------------------------------------

SLASH_TWQUICKLIST1 = "/tw"
SLASH_TWQUICKLIST2 = "/twq"
SlashCmdList["TWQUICKLIST"] = function(msg)
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()

    if cmd == "save" then
        SavePreset()
    elseif cmd == "gold" then
        if rest == "" then
            ListLedger()
        else
            local key, e = FindLedger(rest)
            if e then ReportLedger(key, e) else Msg("Kein Eintrag zu \"%s\".", rest) end
        end
    elseif cmd == "note" then
        local who, text = rest:match("^(%S*)%s*(.-)$")
        if who == "" then
            Msg("So geht es: /tw note <Name> <Text>, /tw note <Name> - zum Loeschen.")
        else
            local key, e = FindLedger(who)
            if not e then
                -- Auch ohne bisherigen Handel notierbar.
                key = NormalizeName(who)
                e = GetLedger(key, true)
            end
            if text == "" then
                if e.note then Msg("%s: |cff88ccff%s|r", key, e.note)
                else Msg("Keine Notiz zu %s.", key) end
            elseif text == "-" then
                e.note = nil
                Msg("Notiz zu %s geloescht.", key)
            else
                e.note = text
                Msg("Notiz zu |cffffff00%s|r: |cff88ccff%s|r", key, text)
            end
        end
    elseif cmd == "thanks" then
        db.thanks = not db.thanks
        Msg("Danke-Flüstern ist jetzt %s", db.thanks and "|cff55ff55AN|r" or "|cffff5555AUS|r")
        if db.thanks then Msg("Text: |cff88ccff%s|r", db.thanksText) end
    elseif cmd == "thankstext" then
        if rest == "" then
            Msg("Aktueller Text: |cff88ccff%s|r  ([name] wird ersetzt)", db.thanksText)
        else
            db.thanksText = rest
            local demo = rest:gsub("%[name%]", "Beispiel")
            Msg("Text gesetzt. Sieht so aus: |cff88ccff%s|r", demo)
        end
    elseif cmd == "warnkey" then
        local i = tonumber(rest) or 1
        if i < 1 or i > WARN_SLOTS then
            Msg("Es gibt Platz 1 bis %d.", WARN_SLOTS)
        else
            Msg("%s: Taste |cffffff00%s|r  (belegen im Fenster: /tw warnedit %d)",
                WarnLabel(i), KeyText(WarnKey(i)), i)
        end
    elseif cmd == "warn" or cmd == "warntext" or cmd == "warnedit" then
        -- Fuehrende Zahl ist der Platz, alles danach der Text.
        local n, text = rest:match("^(%d*)%s*(.-)$")
        local i = tonumber(n) or 1
        if i < 1 or i > WARN_SLOTS then
            Msg("Es gibt Platz 1 bis %d.", WARN_SLOTS)
        elseif cmd == "warnedit" then
            ToggleWarnEditor(i)
        elseif cmd == "warn" then
            -- Mit Text dahinter: einmalige Ansage, der gespeicherte bleibt.
            SendRaidWarning(i, text ~= "" and text or nil)
        else
            if text ~= "" then
                WarnSlot(i).text = text
                TWQuickList_UpdateWarnButtons()
            end
            ReportWarnText(i, text ~= "" and "gesetzt:" or "sagt:")
        end
    elseif cmd == "tradedebug" then
        tradeDebug = not tradeDebug
        Msg("Handels-Diagnose ist jetzt %s", tradeDebug and "|cff55ff55AN|r" or "|cffff5555AUS|r")
    elseif cmd == "goldforget" then
        local key, e = FindLedger(rest)
        if e then
            db.gold[key] = nil
            Msg("Eintrag zu %s geloescht.", key)
        else
            Msg("Kein Eintrag zu \"%s\".", rest)
        end
    elseif cmd == "inst" or cmd == "instanzen" then
        ReportInstances()
    elseif cmd == "instreset" then
        db.instances = {}
        Msg("Instanzenzaehler geleert.")
    elseif cmd == "show" then
        db.hidden = false; root:Show()
    elseif cmd == "hide" then
        db.hidden = true; root:Hide()
    elseif cmd == "reset" then
        db.pos = { "CENTER", "CENTER", 0, 0 }
        root:ClearAllPoints()
        root:SetPoint("CENTER")
        Msg("Buttonposition zurueckgesetzt.")
    else
        Msg("Befehle:")
        print("  |cffffff00/tw save|r - aktuelle Gruppe als Vorlage merken")
        print("  |cffffff00/tw gold|r - Handelsregister, oder /tw gold <Name>")
        print("  |cffffff00/tw note|r <Name> <Text> - Notiz setzen ('-' loescht sie)")
        print("  |cffffff00/tw goldforget|r <Name> - Eintrag komplett loeschen")
        print("  |cffffff00/tw thanks|r - Danke-Fluestern nach Handel (aktuell: " ..
              (db.thanks and "AN" or "AUS") .. ")")
        print("  |cffffff00/tw thankstext|r <Text> - Wortlaut, [name] wird ersetzt")
        print("  |cffffff00/tw warn|r <1-3> - Warnung ansagen, /tw warn <Text> einmalig")
        print("  |cffffff00/tw warntext|r <1-3> <Text> - Wortlaut, || trennt Zeilen")
        print("  |cffffff00/tw warnedit|r <1-3> - Fenster zum Tippen der Warnung")
        print("  |cffffff00/tw warnkey|r <1-3> - zeigt die belegte Taste")
        print("  |cffffff00/tw inst|r - Instanzen der letzten Stunde")
        print("  |cffffff00/tw instreset|r - Instanzenzaehler leeren")
        print("  |cffffff00/tw show|r / |cffffff00/tw hide|r / |cffffff00/tw reset|r")
    end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("LFG_LIST_APPLICANT_LIST_UPDATED")
f:RegisterEvent("LFG_LIST_APPLICANT_UPDATED")
f:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("TRADE_SHOW")
f:RegisterEvent("TRADE_CLOSED")
f:RegisterEvent("TRADE_MONEY_CHANGED")
f:RegisterEvent("TRADE_ACCEPT_UPDATE")
f:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
f:RegisterEvent("TRADE_TARGET_ITEM_CHANGED")
f:RegisterEvent("UI_INFO_MESSAGE")

f:SetScript("OnEvent", function(self, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")

        TWQuickListDB = TWQuickListDB or {}
        db = TWQuickListDB
        -- Reste alter Versionen (autoInvite, maxSize, desc, quiet ...) verwerfen.
        for k in pairs(db) do
            if not VALID[k] then db[k] = nil end
        end
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        db.instances = db.instances or {}
        db.gold = db.gold or {}
        db.warns = db.warns or {}

        -- Aus der Fassung mit nur einer Warnung: Text auf Platz 1 uebernehmen.
        if db.warnText then
            if db.warnText ~= "" and not db.warns[1] then
                db.warns[1] = { label = "", text = db.warnText }
            end
            db.warnText = nil
        end
        for i = 1, WARN_SLOTS do WarnSlot(i) end
        TWQuickList_UpdateWarnButtons()

        root:ClearAllPoints()
        root:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
        if not db.hidden then root:Show() end

        Msg("geladen." .. (db.preset and "" or " |cffff9955Noch kein Preset - /tw save.|r"))

    elseif db then
        if event == "PLAYER_ENTERING_WORLD" then
            OnZoneChange()
            RefreshApplicants()

        elseif event == "TRADE_SHOW" then
            OnTradeShow()
        elseif event == "TRADE_ACCEPT_UPDATE" then
            OnTradeAcceptUpdate(arg1, arg2)
        elseif event == "TRADE_CLOSED" then
            -- Beim Schliessen sind die Betraege bereits zurueckgesetzt, deshalb
            -- wird der waehrend des Handels mitgeschriebene Stand verbucht.
            if pendingTrade and pendingTrade.accepted then
                CommitTrade()
            else
                TradeLog("Fenster zu ohne beidseitige Annahme")
                pendingTrade = nil
            end
        elseif event == "UI_INFO_MESSAGE" then
            if ERR_TRADE_COMPLETE and arg2 == ERR_TRADE_COMPLETE then
                CommitTrade()   -- setzt pendingTrade auf nil, kein Doppelzaehlen
            end
        elseif event:sub(1, 6) == "TRADE_" then
            SnapshotTrade()

        else
            RefreshApplicants()
        end
    end
end)
