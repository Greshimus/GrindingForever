# Grinding Forever for WoW Forever

Grinding Forever is an adaptive leveling guide with Recipe Sources, Farming Routes, and a Dungeon Journal. It targets WoW Forever 1.60, interface 16001, and Lua 5.1.

Copy the `GrindingForever` folder into the Forever client’s `Interface/AddOns` directory. Restart the game when updating from an earlier version with a different TOC. For an update to Lua files already listed in the TOC, `/reload` is sufficient. Open the addon with `/gfg` or `/grindingforever`.

Natural is the default appearance. Choose Natural or Forever in Settings. The equivalent commands are `/gfp look natural` and `/gfp look forever`, followed by `/reload` when prompted.

Farming Routes uses Walking for exact selections of one to four materials. Open a recommended zone to load its full route preview. **Start Route** uses that loop on the zone map. The route details flag water and provisional source approaches.

- [Project handoff and November revision history](docs/PROJECT-HANDOFF.md)
- [Development, package verification, and route maintenance](docs/DEVELOPMENT.md)
- [Agent instructions](AGENTS.md)
- [Addon manifest](GrindingForever/PACKAGE-MANIFEST.json)

For a fresh clone, run `python tools/verify_addon.py` to check the installable package and compiled route registry. Optional Lua 5.1 verification is documented in the development guide.
