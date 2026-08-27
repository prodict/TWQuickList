-- TWQuickList
-- Zwei Knoepfe fuer wiederkehrende LFG-Gruppen:
--   "Gruppe listen"  - listet die gespeicherte Gruppe mit einem Klick
--   "Einladen (N)"   - laedt alle offenen Bewerbungen ein, auch gegnerische Fraktion
--
-- Ablauf:
--   1. Gruppe einmal normal im Gruppenfinder auflisten, Beschreibung tippen.
--   2. /tw save
--   3. Ab dann reichen die beiden Knoepfe.

local ADDON = ...

local db

local DEFAULTS = {
    pos    = { "CENTER", "CENTER", 0, 0 },
    hidden = false,
}

-- Schluessel, die in den SavedVariables bleiben duerfen. Alles andere wird beim
-- Laden verworfen, damit Einstellungen alter Versionen nicht ewig mitschleifen.
local VALID = { preset = true, pos = true, hidden = true, instances = true }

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

local function RefreshApplicants()
    local n = 0
    if C_LFGList.GetActiveEntryInfo() and IsLeaderOrSolo() then
        for _, applicantID in ipairs(C_LFGList.GetApplicants() or {}) do
            local info = C_LFGList.GetApplicantInfo(applicantID)
            if info and info.applicationStatus == "applied" then
                n = n + 1
            end
        end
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
-- Buttons
--------------------------------------------------------------------------------

local button = CreateFrame("Button", "TWQuickListButton", UIParent, "UIPanelButtonTemplate")
button:SetSize(150, 26)
button:SetText("Gruppe listen")
button:SetMovable(true)
button:EnableMouse(true)
button:RegisterForDrag("LeftButton")
button:SetClampedToScreen(true)
button:SetScript("OnDragStart", button.StartMoving)
button:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    db.pos = { point, relPoint, x, y }
end)
button:SetScript("OnClick", ListGroup)
button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("TWQuickList")
    GameTooltip:AddLine("Klick: gespeicherte Gruppe auflisten", 1, 1, 1)
    GameTooltip:AddLine("Ziehen: verschieben", 1, 1, 1)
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
button:Hide()

-- Taucht nur auf, wenn wirklich Bewerbungen offen sind.
local inviteButton = CreateFrame("Button", "TWQuickListInviteButton", button, "UIPanelButtonTemplate")
inviteButton:SetSize(150, 22)
inviteButton:SetPoint("TOP", button, "BOTTOM", 0, -2)
inviteButton:SetScript("OnClick", TWQuickList_InviteAll)
inviteButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Alle offenen Bewerbungen einladen")
    GameTooltip:AddLine("Auch Gegenfraktion und Gruppenbewerbungen.", 1, 1, 1)
    GameTooltip:Show()
end)
inviteButton:SetScript("OnLeave", GameTooltip_Hide)
inviteButton:Hide()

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
    local cmd = (msg:match("^(%S*)") or ""):lower()

    if cmd == "save" then
        SavePreset()
    elseif cmd == "inst" or cmd == "instanzen" then
        ReportInstances()
    elseif cmd == "instreset" then
        db.instances = {}
        Msg("Instanzenzaehler geleert.")
    elseif cmd == "show" then
        db.hidden = false; button:Show()
    elseif cmd == "hide" then
        db.hidden = true; button:Hide()
    elseif cmd == "reset" then
        db.pos = { "CENTER", "CENTER", 0, 0 }
        button:ClearAllPoints()
        button:SetPoint("CENTER")
        Msg("Buttonposition zurueckgesetzt.")
    else
        Msg("Befehle:")
        print("  |cffffff00/tw save|r - aktuelle Gruppe als Vorlage merken")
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

f:SetScript("OnEvent", function(self, event, arg1)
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

        button:ClearAllPoints()
        button:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
        if not db.hidden then button:Show() end

        Msg("geladen." .. (db.preset and "" or " |cffff9955Noch kein Preset - /tw save.|r"))

    elseif db then
        if event == "PLAYER_ENTERING_WORLD" then
            OnZoneChange()
        end
        RefreshApplicants()
    end
end)
