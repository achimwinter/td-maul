# ADR-0010: Trunk-based Entwicklung mit PRs und Squash-Merge

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Kleines Team, Deploy bei jedem Merge, hoher Anspruch an einen stabilen `main`.

## Entscheidung
Kurzlebige Branches, PRs mit mind. 1 Review, CI-Gate, Squash-Merge, Conventional Commits. Details in docs/PROZESS.md.

## Konsequenzen
+ Einfache Historie, ständig deploybar, kleine Reviews.
- Disziplin bei kleinen PRs nötig; ohne Feature-Flags müssen große Features in Scheiben geschnitten werden.

## Alternativen
Git-Flow/Release-Branches: Overhead ohne Nutzen.
