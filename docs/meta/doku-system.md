# Wie unsere Doku funktioniert (einfach erklärt)

Diese Seite erklärt das Doku-System des Repos in normalem Deutsch – ohne
Vorkenntnisse. Details und Begründungen stehen im Entscheidungstagebuch:
[ADR-0003](../adr/0003-doku-als-build-artefakt.md).

## Das Problem früher

Die Doku war handgeschrieben und wurde immer schlechter: Es wurden Seiten
versprochen, die nie jemand schrieb. Links zeigten ins Leere. Niemand wusste
mehr, was aktuell gilt. Und weil niemand der Doku traute, las sie auch niemand.

## Die Idee in einem Satz

> Der Mensch schreibt nur noch den eigentlichen Text. Welches Kapitel überhaupt
> existieren muss und wo es liegt, entscheidet eine Maschine.

Wie ein Regal, das ein Schreiner schon aufbaut: Du musst nur noch deine Sachen
hineinstellen, nicht erst das Regal bauen – und es fehlt nie ein Fach.

## Die vier Regeln

1. **Jeder Ordner bekommt ein Fach.** Ein Ordner im Repo hat immer genau eine
   Doku-Seite mit demselben Namen:
   `metal/10_ansible/` (Code) → `docs/metal/10_ansible.md` (Doku).
   Kein Rätselraten, keine Suche – die Adresse ergibt sich aus dem Pfad.
2. **Fehlt ein Fach, baut es die Maschine.** `scripts/docs.sh scaffold` legt
   fehlende Seiten als leere Vorlage („Stub") an. Bereits geschriebene Seiten
   werden dabei nie angefasst – deine Arbeit geht nicht verloren.
3. **Ein Fach gilt erst als gefüllt, wenn der Baustein weg ist.** Jeder Stub
   enthält eine Zeile `TODO(doku)`. Wer die Seite ausfüllt, löscht diese Zeile.
   Erst dann zählt die Seite als dokumentiert.
4. **Ein Kontrolleur schaut regelmäßig nach.** Ein Rechner prüft: Fehlt eine
   Seite? Ist sie noch leer? Stimmen die Links? Er erinnert uns und blockiert
   uns nicht bei dringenden Reparaturen.

## Was du konkret tun musst

Du hast neuen Code geschrieben und die Doku fehlt? Das ist alles:

```bash
scripts/docs.sh scaffold          # leere Seite erzeugen lassen
$EDITOR docs/<ordnerpfad>.md     # Text schreiben, TODO(doku)-Zeile löschen
scripts/docs.sh check            # Kontrolleur fragen, ob alles passt
```

## Die Bausteine im Überblick

| Baustein | Aufgabe |
|---|---|
| `scripts/docs.sh` | Werkzeug: Seiten anlegen (`scaffold`), Zustand prüfen (`check`) |
| `.docsignore` | Liste: was keine eigene Seite braucht (wie `.gitignore`) |
| `.docs-baseline` | Zähler: so viele leere Seiten sind erlaubt – Tendenz nur fallend |
| `.github/workflows/docs.yml` | Der Kontrolleur: erinnert bei jedem Push, prüft hart am Montag |

## Warum dieser Aufwand?

Damit die Doku nie wieder verfällt. Das System sorgt dafür, dass **nichts
undokumentiert bleiben kann**, ohne dass ein Mensch daran denken muss –
und dass trotzdem **kein Zwang** im Weg steht, wenn mal ein Hotfix ins
Repo muss.
