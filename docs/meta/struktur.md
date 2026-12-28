# Struktur & Regeln der Dokumentation

## Wo steht was

- **Volltext-Doku nur in `docs/`** – hier ist die Source of Truth für die Zensical-/MkDocs-Site.
- **READMEs sind Stubs** – `metal/README.md`, `gitops/README.md`, `terraform_opentofu/README.md` verlinken nur auf die passende Seite in `docs/`. Kein Inhalt dort.
- **Keine Symlinks** – alles echte Dateien, funktioniert auf GitHub, Linux, macOS und Windows.
- **Bilder & Anhänge** nach `docs/assets/`, in Markdown relativ verlinken.

## Seiten-Mapping

| Repo                        | Doku-Seite          |
| --------------------------- | ------------------- |
| `metal/`                    | `docs/metal/`       |
| `terraform_opentofu/`       | `docs/kubernetes/`  |
| `gitops/`                   | `docs/gitops/`      |
| übergreifende Runbooks      | `docs/runbooks/`    |
| Entscheidungen              | `docs/adr/`         |

## Schreib-Regeln

- Eine Seite = ein Thema; `<h1>` nur einmal pro Seite.
- Befehle immer kopierbar (Code-Fences), niemals als Screenshot.
- Ist-Zustand dokumentieren, nicht Wunsch-Zustand; Ungeprüftes als `TODO` markieren.
- Neue Nav-Einträge direkt in `mkdocs.yml` pflegen; Build läuft mit `--strict`.
