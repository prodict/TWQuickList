# TWQuickList

Zwei Knöpfe für Leute, die immer wieder dieselbe Gruppe im Gruppenfinder aufmachen.

- **Gruppe listen** – erstellt das gespeicherte Listing mit einem Klick, inklusive
  Aktivität, Mindest-Itemlevel, Beschreibung und allen übrigen Einstellungen.
- **Einladen (N)** – lädt alle offenen Bewerbungen auf einen Schlag ein. Läuft über
  das LFG-System und funktioniert deshalb auch fraktionsübergreifend und bei
  Bewerbungen von mehreren Spielern.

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
| `/tw inst` | Instanzen der letzten Stunde anzeigen |
| `/tw instreset` | Instanzenzähler leeren |
| `/tw show` / `/tw hide` | Knopf ein- und ausblenden |
| `/tw reset` | Knopf zurück in die Bildschirmmitte |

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
