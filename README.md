# Jumpstyle Party

Roblox place "Project VV": a DJ booth (two decks, AutoDJ, crates, lighting desk) and a juice bar (juicer and blender minigames, drinks you sip).

## Setup

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then in this folder run `rokit trust` (first time only) and `rokit install`.
2. Run `rojo serve` and click **Connect** in Studio's Rojo plugin.

Rojo owns the scripts only. GUIs, input contexts, tools, models and the map are authored in Studio and saved with the place.

## Layout

| Path | In Studio | What |
| --- | --- | --- |
| `src/ReplicatedStorage/Config` | ReplicatedStorage.Config | Tunables: `DJ`, `JuiceBar`, `Debug` |
| `src/ReplicatedStorage/Remotes.project.json` | ReplicatedStorage.Remotes | Every RemoteEvent |
| `src/ReplicatedStorage/Lighting` | ReplicatedStorage.Lighting | Shared lighting types, palettes, laser patterns |
| `src/ReplicatedStorage/JuiceBar` | ReplicatedStorage.JuiceBar | Drink building, the drink tool's sip script |
| `src/ServerScriptService/DJ` | ServerScriptService.DJ | Decks, AutoDJ, crates (DataStore `CustomCrates_v1`), booth remotes |
| `src/ServerScriptService/Lighting` | ServerScriptService.Lighting | Lighting desk state, validation, broadcast |
| `src/ServerScriptService/JuiceBar` | ServerScriptService.JuiceBar | Stations, prompts, minigame results, drinks |
| `src/StarterPlayerScripts/Lighting` | StarterPlayerScripts.Lighting | Renders fixtures, lasers and effects |
| `src/StarterGui/*` | StarterGui.DJGui / DJBanner / JuiceBarGui | Controllers for the authored GUIs |

Set `Config.Debug.Logging = true` to see `[DJ]` logs.

## Tools

`stylua src` formats, `selene src` lints. Both are pinned in `rokit.toml`.
