---
title: Dokumentationsstruktur
description: Konzept – welche Doku gehört wohin, wie die Site funktioniert, welche Regeln gelten
---

# Dokumentationsstruktur

Konzept für die Dokumentation dieses Repos: **was gehört wo hin**, **wie wird es
gerendert** und **welche Regeln gelten bei Änderungen**.

## Ziel & Publikum

Primäres Publikum ist der Admin selbst – konkret: zukünftige Sessions (auch
LLM-Assistenten), die ohne Gesprächs-Kontext arbeiten müssen. Doku ist hier
Wiederverwendungs-Investition: alles, was einmal verifiziert wurde (Runbook,
Entscheidung, Falle), wird so abgelegt, dass es beim nächsten Mal in Minuten
wieder auffindbar ist.

Sekundäres Publikum: die Öffentlichkeit – das Repo ist öffentlich auf GitHub
(`widepatch/Homelab-IaC`).

## Zwei Oberflächen, eine Quelle

| Oberfläche | Werkzeug | Zweck |
|---|---|---|
| **GitHub** | READMEs direkt am Code | Code-naher Einstieg: Zweck/Struktur/Nutzung eines Verzeichnisses |
| **Site** | Zensical (`uv run zensical serve`) | Gesamtdoku als lesbares Handbuch mit Navigation & Suche |

**Single Source of Truth:** Es gibt keine kopierten Inhalte. Die Site rendert
die READMEs des Repos über Symlinks (siehe unten) plus echte Site-only-Doku
(`docs/adr/`). Alles was im Repo an `.md` existiert und gefüllt ist, erscheint
automatisch auch auf der Site.

## Dokumentarten – was gehört wohin

| Art | Ort | Zweck | Lebenszyklus |
|---|---|---|---|
| **README** | jedes Verzeichnis am Code | Einstieg in genau diesen Bereich: Zweck, Struktur, Benutzung | lebt mit dem Code, im selben PR ändern |
| **ADR** (Architecture Decision Record) | `docs/adr/NNNN-*.md` | *Warum*-Entscheidungen: Kontext, Alternativen, Konsequenzen | append-only; neue ADR superseded alte |
| **Runbook** | am Objekt (z. B. `envs/prod/README.md`, `platform/README.md`-Abschnitte) | Betrieb: Voraussetzungen, Day-2, Troubleshooting | lebt mit dem Code |
| **Übersicht** | Root-`README.md`, `docs/index.md` | Big Picture, Status, Einstieg | stabil, selten ändern |
| **Arbeitsstand/TODO** | `TODO.md` pro Bereich | Session-Kontext, offene Schritte, verifizierte Fallen | flüchtig; wird zu ADR/Runbook destilliert, wenn gereift |
| **Notizen/Rohdaten** | z. B. `2026-12-27-PERSONAL-BARE-METAL-KAI.md` | live verifizierte Ist-Daten als Quelle | Referenz; nicht fürs Handbuch poliert |

Faustregel für die Zuordnung:

- **Wie benutze ich das hier?** → README/Runbook am Code.
- **Warum ist es so entschieden – und was wären die Alternativen?** → ADR.
- **Was ist gerade offen / wo stand ich zuletzt?** → TODO.md.

## Regeln

1. **Doku im selben PR** wie die Änderung, die sie betrifft (Checkliste im
   PR-Template). Kein „dokumentiere ich später".
2. **Gereifte Entscheidung → ADR**, im selben PR. Die TODO.md-Dateien werden
   dadurch über Zeit entlastet (sie sind Kontext, kein Archiv).
3. **Keine Duplizierung**: Eine Information hat einen kanonischen Ort; andere
   Stellen verlinken. Insbesondere kopiert die Site nichts aus READMEs – sie
   rendert sie.
4. **Platzhalter-READMEs** (erkennbar am `<!-- TODO -->`-Stub): werden gefüllt,
   bevor der Bereich in die Site-Nav aufgenommen wird. Bis dahin erscheinen sie
   nicht auf der Site.
5. **Sprache: Deutsch.** Ausnahmen: Bezeichner, Befehle, Konventionen der
   Tools (Branch-Namen, Commit-Types).
6. **Geheimnisse haben in Doku nichts verloren** – auch nicht in Beispielen.
   Kingfisher prüft jeden Commit (siehe
   [Entwicklung & Git-Workflow](DEVELOPMENT.md)).

## Wie die Site funktioniert

- **Toolchain:** Zensical – der gepflegte Nachfolger von Material for MkDocs
  (EOL 2027-05-05; gleiches Team, liest dieselbe `mkdocs.yml`, identische
  Projektstruktur – Umstieg später also trivial). Gepinnt in
  `pyproject.toml`/`uv.lock`, Python via uv (wie kingfisher). Kein Node,
  keine globale Installation.

  ```bash
  uv run zensical serve          # Live-Vorschau: http://127.0.0.1:8000
  uv run zensical build --strict # Build-Prüfung (schlägt bei Warnungen fehl)
  ```

- **Spiegel per Symlink:** `docs/` enthält Symlinks auf die echten READMEs des
  Repos, in gespiegelter Verzeichnisstruktur (z. B.
  `docs/metal/README.md → ../../metal/README.md`). Effekte:
  - Relative Links zwischen READMEs (z. B. `[TODO.md](../../TODO.md)`)
    funktionieren auch auf der Site, weil die Struktur gespiegelt ist.
  - Das vorhandene YAML-Frontmatter (`title`, `description`) wird von MkDocs
    als Seiten-Metadaten gelesen und nicht als Inhalt gerendert.
  - Neue Doku: README am Code schreiben/ändern, ggf. Symlink anlegen und in
    die `nav` in `mkdocs.yml` aufnehmen – fertig.
- **Site-only-Doku:** `docs/adr/` (Entscheidungen) und `docs/index.md`
  (Startseite) sind echte Dateien in `docs/` – sie haben bewusst keinen
  Zwilling am Code.
- **Konfiguration:** `mkdocs.yml` im Repo-Root (Nav, Theme, Link-Validation).

### Bekannte Grenzen (bewusst akzeptiert)

| Grenze | Deal |
|---|---|
| Links auf Nicht-MD-Dateien (Skripte, `.sops.yaml`, …) zeigen auf der Site ins Leere | akzeptiert; `validation.links.not_found: ignore`. Auf GitHub sind sie korrekt. |
| Symlinks funktionieren auf Windows-Checkouts nur mit `core.symlink=true` | akzeptiert (Arbeitsgeräte sind Linux; CI ist Linux) |
| `TODO.md` erscheint auf der Site („Arbeitsstand") | bewusst: dichter verifizierter Kontext ist auch im Handbuch nützlich; klar als Arbeitsstand gelabelt |
| Build-Output `site/` und `.venv/` | gitignored |

## Offene Punkte

- [ ] Platzhalter-READMEs füllen (gitops/apps, clusters/dev|demo,
      metal/ansible, metal/installer, envs/dev|demo, modules) und nach und
      nach in die Nav aufnehmen
- [ ] ADR-Rückdokumentation der bereits gereiften Entscheidungen aus
      `terraform_opentofu/TODO.md` (CNI none+Cilium, 3 CP + 2 Worker,
      SOPS+age statt OpenBao, Env-Root-Modul-Layout, Full-IaC-Bootstrap)
- [ ] Optional: Site via GitHub Pages deployen (Workflow `docs-deploy.yml`,
      `uv sync && zensical build` → `actions/deploy-pages`)
