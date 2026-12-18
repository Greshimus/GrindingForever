# Development and verification

## Start from a clean package

Run the basic package check with Python 3.11 or later.

```text
python tools/verify_addon.py
```

Install `lupa` in a project virtual environment to compile the Lua 5.1 TOC and resolve exact routes in the actual packed runtime. Example zone IDs are 1422 for Western Plaguelands, 1446 for Tanaris, and 1444 for Feralas. The Runecloth and Mageweave item IDs are 14047 and 4338.

```text
python -m pip install lupa
python tools/verify_addon.py --lua --route 1422:14047 --route 1446:4338 --route 1444:4338
```

After changing a package member, update its `Bytes` and `SHA256` in `GrindingForever/PACKAGE-MANIFEST.json`. Register additions and removals in both the manifest and the TOC when they are runtime Lua. The Git attributes preserve generated route bytes. Check the manifest after committing and again from a fresh checkout.

## APIs the Forever client blocks

The Forever client shows a "GrindingForever has been blocked" popup when an addon uses any of these, and the addon can't tell which call did it. No `.lua` file in the package may name them; read the same facts from unit events instead. When the client blocks another API, add its name to this list, which the offline tests read.

- `COMBAT_LOG_EVENT`
- `COMBAT_LOG_EVENT_UNFILTERED`
- `CombatLogGetCurrentEventInfo`

## Where to work

| Area | Primary files and entry points |
|---|---|
| Steps, guide refresh, and eligibility | `Main.lua`, `GroupedSteps.lua`, `QuestData.lua`, `QuestLocationEvidence.lua`, `QuestProcedureData.lua`, `QuestProcedures.lua`, and `StepObjectiveEvidence.lua` in `GrindingForever/`. |
| Recipe Sources and profession steps | `FieldPreview.lua`, `RecipeCatalog.lua`, `RecipeSourceFacts.lua`, `ProfessionOnboarding.lua`, `ProfessionKnowledge.lua`, `ProfessionProgression.lua`, `ProfessionLevelingData.lua`, and `ForeverCatalog.lua`. |
| Farming and navigation | `CompiledRoutes.lua`, `CompiledNavigation.lua`, the Farming Browser and World Map adapters in `Main.lua`, and `Data/RouteIndex.lua`, `Data/Routes/`, and `Data/RouteSkills.lua`. |
| Dungeon Journal and client art | `DungeonBrowser.lua`, `DungeonWorldMap.lua`, `DungeonData.lua`, `DungeonReference.lua`, `ClientDungeonMaps.lua`, `Data/ClientDungeonMapArt.lua`, and `Data/ClientMapArt.lua`. Presentation and fallback assets live in `Media/`. |
| Contributor provenance | Attribution files beside the addon and the pinned source notes in `tools/fishing-pools/` and `tools/resource-locations/`. |

Remembered gathering nodes change only through `GatheringObserver.Remember` in `GatheringMemory.lua`, which moves `memoryRevision`. The map-source version (`FarmingPlanner.CoverageVersion`) is kept until that revision, the personal observations or the resource catalog change, so code that edits a remembered node in another place must move the revision as well.

GF's heavy work shares one slot per frame (`FrameSlot.lua`): a snapshot of the character, a step-list redraw, a slice of a plan (`PlanSlices.lua`) and a slice of the recipe-vendor check. A job run from a timer asks `FrameSlot.Take` first and waits for the next frame when another has the frame. A redraw that can wait goes through `Forever.RedrawLater`. Long work that can stop between steps runs through `FrameSlot.Slice` and pauses at `Forever.PlanPause`, which must never be reached inside a `pcall`, a sort or a metamethod. The navigation tick runs only when the character moves or turns, or the step or its destination changes, and otherwise once a second.

## Route maintenance

The TOC loads the index before the zone packs. Each zone pack uses the GF2 format with geometry records and exact `(material set, route profile)` aliases. Materials are ordered by item ID and keys contain up to four items. Coordinates are percentages of the matching UI map. Walking is the live selector profile. The historical aliases remain in the data format for compatibility.

To replace a loop, start with the exact source and zone IDs and its existing geometry ID. Verify legitimate source cells and their approach paths against a terrain grid for the target client. Preserve exact stops during smoothing, keep a closed non-retracing loop, and verify water and skill metadata. Maintain the distinction between evidence of a possible spawn, a physical route model, and observed gameplay. A broad route should earn its distance with useful source coverage.

A geometry ID can be shared across multiple selections. Keep existing aliases and source-skill entries valid when updating or splitting a route. After packing, compare the affected aliases and unrelated route records, decode the new path with the shipped Lua runtime, and test the normal **Find routes**, focus, and **Start Route** flow. Verify that it disappears on the continent map and reappears when the zone map returns. The recent WPL and Mageweave checks use this flow.

The offline workbench can build or verify a dry closed loop from matching terrain arrays and metadata. The commands below use `grid.npz` and `grid.json` as example filenames. Install `numpy` in the same environment. A review JSON holds `stops` as ordered `[x, y]` percentages for a build. Include a closed `points` list for verification. The tool prints a proposal for review and leaves addon files untouched. The terrain check uses qualified spawn evidence and checks modeled access.

```text
python -m pip install numpy
python tools/route_workbench/review_cycle.py build grid.npz grid.json stops.json
python tools/route_workbench/review_cycle.py verify grid.npz grid.json cycle.json
```

Client art descriptors reference texture files inside the supported game client. Their positions, art IDs, full-reveal layers, and floor projection are tied to client builds. Keep bundled fallback art and custom floors when no validated client equivalent exists. Verify landmarks and pins against the native zone or dungeon map before replacing art.

## Inputs for deeper data work

The shipped source works without a database. New source and terrain compilation uses an authorized Forever client, canonical quest and spawn snapshots, observed loot samples where available, and the separately retained project database and terrain grids. Source notes and packaged copyright/provenance files identify the source evidence. Obtain raw inputs through the project owner or their authorized upstream sources.

Keep personal activity, character state, private diagnostics, raw database content, materialized route caches, client archives, and credentials outside Git. No current verification command controls the game. The owner runs native render, navigation, quest-credit, and farming checks.
