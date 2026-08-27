# Vorlage für die CurseForge-Projektseite

CurseForge erwartet die Beschreibung auf Englisch. Text unten einfach kopieren.

**Name:** TWQuickList
**Summary (max. ~250 Zeichen):**
One-click group listing for the Premade Group Finder, bulk-invite all applicants
(cross-faction included), and an instance-per-hour tracker.

**Main category:** Chat & Communication
(Es gibt keine Kategorie "Group Finder". Premade Groups Filter, das
nächstverwandte Addon, steht ebenfalls unter Chat & Communication.)
**Additional categories:** leer lassen, oder Guild / Miscellaneous falls angeboten
**License:** All Rights Reserved (oder MIT, wenn du erlauben willst, dass andere
den Code weiterverwenden)

---

## Description

**TWQuickList** is for players who repeatedly open the same group in the Premade
Group Finder — weekly runs, Timewalking raids, farm groups.

### What it does

**One-click listing.** Set your group up once the normal way, type `/tw save`, and
the addon remembers the activity, required item level, description and every other
setting. From then on a single button recreates the exact same listing.

**Bulk invite.** The *Invite (N)* button invites every pending applicant at once.
It goes through the Group Finder system, so it also works **cross-faction** and for
applications from multiple players — something a plain name-based invite cannot do.

**Instance tracker.** Doing many runs in a row eventually triggers *"You or someone
in your party has entered too many instances recently."* The addon counts your own
instance entries and shows in the button tooltip how many happened in the last hour
and when the next slot frees up.

### Setup

1. List your group once the normal way, including the description.
2. Type `/tw save`.
3. Done — the button handles it from then on.

### Commands

| Command | Effect |
|---|---|
| `/tw save` | remember the current listing as a template |
| `/tw inst` | show instances entered in the last hour |
| `/tw instreset` | clear the instance counter |
| `/tw show` / `/tw hide` | toggle the button |
| `/tw reset` | move the button back to screen centre |

### Notes

Invites are only ever sent when you press the button — the addon never invites
anyone on its own.

Blizzard protects the Group Finder functions so they can only run from a real
mouse click. That is why there is deliberately no automation here.

The instance counter can only see your own entries, starting from installation.
The lockout can also be caused by a **party member** who is at the limit, and no
addon can see that.

Addons that globally override the Group Finder creation frame can block listing.
If the button reports that listing failed, that is the first thing to check.

### Requirements

WoW Retail. No libraries, no dependencies.
