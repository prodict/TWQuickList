# TWQuickList

Ein paar Knöpfe für Leute, die immer wieder dieselbe Gruppe im Gruppenfinder aufmachen.

- **Gruppe listen** – erstellt das gespeicherte Listing mit einem Klick, inklusive
  Aktivität, Mindest-Itemlevel, Beschreibung und allen übrigen Einstellungen.
- **Einladen (N)** – lädt alle offenen Bewerbungen auf einen Schlag ein. Läuft über
  das LFG-System und funktioniert deshalb auch fraktionsübergreifend und bei
  Bewerbungen von mehreren Spielern.
- **Drei Warnzeilen** – jede sagt einen vorgefertigten Text als Schlachtzugswarnung
  an, damit man denselben Satz nicht jedes Mal neu tippt. Beschriftung, Text und
  Taste stehen im Fenster hinter dem schmalen **...**-Knopf daneben.

## Installation

Den Ordner `TWQuickList` nach

```
World of Warcraft\_retail_\Interface\AddOns\
```

kopieren, sodass die Dateien unter `...\AddOns\TWQuickList\TWQuickList.lua` liegen.
Danach WoW **komplett neu starten** – ein `/reload` erkennt neue Addons nicht.

## Einrichten (einmalig)

1. Die gewünschte Gruppe **einmal ganz normal** im Gruppenfinder auflisten,
   Beschreibung wie gewohnt eintippen.
2. `/tw save` eingeben. Das Addon merkt sich die Aktivität und sämtliche
   Einstellungen. Eine Aktivitäts-ID muss man nirgends heraussuchen.
3. Fertig. Ab jetzt genügt der Knopf.

Der Knopf lässt sich mit gedrückter Maustaste verschieben, die Position wird
gespeichert. „Einladen (N)" erscheint nur, wenn tatsächlich Bewerbungen offen sind.

## Befehle

| Befehl | Wirkung |
|---|---|
| `/tw save` | aktuelles Listing als Vorlage merken |
| `/tw gold` | Handelsregister, oder `/tw gold <Name>` für einen Spieler |
| `/tw note <Name> <Text>` | Notiz setzen, `-` als Text löscht sie |
| `/tw goldforget <Name>` | Eintrag komplett löschen |
| `/tw warn <1-3>` | Warnung ansagen, `/tw warn <Text>` sagt einmalig etwas anderes |
| `/tw warntext <1-3> <Text>` | Wortlaut setzen, `\|\|` trennt Zeilen |
| `/tw warnedit <1-3>` | Fenster zum Tippen öffnen |
| `/tw warnkey <1-3>` | zeigt, welche Taste belegt ist |
| `/tw inst` | Instanzen der letzten Stunde anzeigen |
| `/tw instreset` | Instanzenzähler leeren |
| `/tw show` / `/tw hide` | Knopf ein- und ausblenden |
| `/tw reset` | Knopf zurück in die Bildschirmmitte |

## Handelsregister

Das Addon zeichnet auf, wie viel Gold dir jemand gehandelt hat, und meldet sich
von selbst, sobald diese Person wieder auftaucht — beim Öffnen des
Handelsfensters und wenn sie sich erneut bei deiner Gruppe bewirbt.

Zusätzlich kannst du zu jedem Spieler eine freie Notiz hinterlegen:

```
/tw note Arthhass-Hyjal zahlt zuverlässig, will immer Platz 1
```

Notizen gehen auch für Leute, mit denen du noch nie gehandelt hast. Aufgezeichnet
wird ausschließlich, was über das Handelsfenster läuft — Gold per Post oder
Auktionshaus sieht das Addon nicht.

## Schlachtzugswarnungen

Über „Gruppe listen" liegen drei Zeilen, jede mit einem eigenen gespeicherten
Text. Der breite Knopf sagt ihn an, der schmale **...** daneben öffnet das
Fenster dazu:

- **Beschriftung** – was auf dem Knopf steht. Leer gelassen heißt er
  „Warnung 1", „Warnung 2", „Warnung 3".
- **Text** – eine Zeile pro Ansage. Jede Zeile geht als eigene Warnung raus,
  mehrzeilige Ansagen brauchen also nichts weiter als Enter.

„Uebernehmen" speichert, Escape schließt. Noch leere Plätze bleiben sichtbar,
nur ausgegraut.

Wer lieber tippt, kann dasselbe über die Befehle machen – die Zahl ist der Platz:

```
/tw warnedit 2                                   Fenster fuer Platz 2
/tw warntext 2 Bitte anstellen!||Reihum handeln  Text fuer Platz 2
/tw warn 2                                       Platz 2 ansagen
/tw warn Kurz warten, gleich geht es weiter.     einmalig etwas anderes
```

Im Befehl trennt `||` die Zeilen. Ohne Zahl ist immer Platz 1 gemeint.

### Tasten

Im selben Fenster steht rechts oben **Taste**. Einmal draufklicken, dann die
gewünschte Taste drücken – fertig, sie gilt sofort und überlebt den Neustart.
Umschalt, Strg und Alt zählen mit, `SHIFT-F5` geht also. Rechtsklick löscht die
Belegung wieder, Escape bricht ab. War die Taste vorher woanders belegt, sagt das
Addon das im Chat.

Dieselben drei Aktionen stehen auch in den Tastenbelegungen des Spiels
(ESC → Tastenbelegung → TWQuickList), mit der Beschriftung, die du dem Knopf
gegeben hast. `/tw warnkey 2` zeigt, was gerade belegt ist.

Im Kampf sperrt WoW das Ändern von Tastenbelegungen – dann sagt das Addon
Bescheid und du machst es danach.

Eine echte Schlachtzugswarnung nimmt das Spiel nur vom Anführer oder einem
Assistenten einer Schlachtgruppe an. In einer normalen Gruppe geht der Text
deshalb in den Gruppenchat – das Addon sagt dir jedes Mal, welcher Kanal es
geworden ist. Ein Doppelklick löst nichts doppelt aus, drei Sekunden lang
passiert nichts Neues.

## Instanzenzähler

Wer viele Runs hintereinander macht, läuft irgendwann in „Ihr oder jemand in Eurer
Gruppe hat in letzter Zeit zu viele Instanzen betreten". Das Addon schreibt deine
Betretungen mit und zeigt im Tooltip des Knopfes, wie viele davon in der letzten
Stunde liegen und wann der nächste Platz wieder frei wird.

Zwei ehrliche Einschränkungen: Blizzard gibt den echten Zählerstand über keine
Schnittstelle heraus, gezählt wird also erst ab Installation des Addons. Und die
Sperre kann genauso gut von einem **Mitspieler** ausgelöst werden, der selbst am
Limit ist — davon sieht dein Spiel nichts.

Schlachtfelder und Arenen werden nicht mitgezählt, Dungeons, Raids und Szenarien
schon.

## Gut zu wissen

Einladungen gehen ausschließlich raus, wenn du den Knopf drückst – das Addon lädt
niemanden von sich aus ein.

Blizzard schützt die Gruppenfinder-Funktionen: sie dürfen nur aus einem echten
Klick heraus aufgerufen werden. Deshalb gibt es hier bewusst keine Automatik.

Addons, die global in das Erstellfenster des Gruppenfinders eingreifen, können das
Auflisten blockieren. Wenn der Knopf `Listing hat nicht funktioniert` meldet, ist
das die erste Stelle zum Nachsehen.

## Voraussetzungen

WoW Retail. Keine Bibliotheken, keine Abhängigkeiten.
