# Grinding Forever agent instructions

- Start with `docs/PROJECT-HANDOFF.md` for release history and open work. Use `docs/DEVELOPMENT.md` for module ownership, route and map invariants, and verification.
- Work from the current public Git branch and keep public changes scoped to their intended feature. Update `GrindingForever/PACKAGE-MANIFEST.json` whenever a packaged file changes, then verify the complete installable tree.
- Treat source provenance, modeled terrain, and live gameplay observations as separate evidence. Save Lua 5.1 replay results and ask the owner for any necessary in-game checks. The owner performs live game input and captures.
- Keep public releases free of character saves, private activity and performance capture, manual-import internals, credentials, local databases, and machine-specific paths. Work with authorized private inputs locally. Use an isolated browser for external research.
- Before changing behavior or artwork materially, describe the intended player experience and get the owner’s confirmation. Keep routine choices within the approved scope.
- Do not force-push, rewrite history, publicly transfer private files, or purge local project resources without explicit authorization for the exact scope.
