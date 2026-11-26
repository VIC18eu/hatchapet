# Hatch a Pet!

Roblox simulator: spin a DNA machine, incubate DNA, hatch pets with rarities,
weights and modifiers, and grow a pen that earns money (also offline, at 25%).
Design decisions live in `../GDD.md`.

## Project layout (Studio Script Sync)

| Path | Roblox location | What it is |
|---|---|---|
| `src/shared/Config` | ReplicatedStorage.Shared.Config | All tuning: pets, rarities, modifiers, economy, products, rewards, events |
| `src/shared/PetMath.luau` | ReplicatedStorage.Shared | Income, prices, weight and modifier rolls (shared by server and UI) |
| `src/shared/PetFactory` | ReplicatedStorage.Shared | Builds pet models from the Pet Gallery saved in the place (or the code looks) |
| `src/server/World` | ServerScriptService.Server | World, hub and plot geometry built in code |
| `src/server/Services` | ServerScriptService.Server | Data, economy, pen, incubators, DNA, rewards, quests, events, leaderboards, Robux |
| `src/client` | StarterPlayerScripts.Client | HUD, panels, spin machine, hatch reveal, world animation |

## Trade Plaza place (one-time setup)

The Trade Plaza is a second place in the same experience, running this same code.

1. In Studio with the game open: **View → Asset Manager → Places**, right-click →
   **Add New Place**, then open it (or create it from the Creator Dashboard).
2. In that place, Script Sync `Shared`, `Server` and `Client` to this `src` folder (see
   below), insert the `PetGallery` package from the Toolbox (My Packages) into Workspace with
   AutoUpdate on, and publish. The plaza map is built from code on start (or save an
   editable copy with `MapExporter.generateTradeWorld()` in the command bar).
3. Put its place id in `src/shared/Config/Worlds.luau` → `TRADE_PLACE_ID`, then publish
   BOTH places again so they know about each other.
4. Game Settings → Places → Trade Plaza → Max players ≈ 24.

To preview the plaza in the main place in Studio: set the workspace attribute
`PreviewTradeWorld` to true, press Play, and remove the attribute afterwards.

## Loading into Roblox Studio

The scripts are saved in the place and kept in sync with `src` by Studio's **Script Sync**
(two-way: edit in Studio or in the files). In a place that is not synced yet, right-click
`ReplicatedStorage.Shared`, `ServerScriptService.Server` and
`StarterPlayer.StarterPlayerScripts.Client` → **Script Sync → Sync with...** and pick this
`src` folder each time. Rojo is no longer used (`default.project.json` only helps editor
tooling). A guide in Portuguese is in `../COMO-EDITAR.md`.

## Editing the map in Studio

The map (hub, paths, trees, the six plots) is saved in the place as `Workspace.World` and
`Workspace.Plots`, so you can see it, move it and decorate it in Studio. At runtime the game
uses that saved map; it only builds one from code when it is missing.

- The Fusion Machine lives in `World.Hub.FusionMachine`; keep its part names (Core,
  Ring1..3, PodAAnchor, PodBAnchor, ResultAnchor, StatusAnchor, PromptAnchor). Maps saved
  before it existed get it at runtime (and the hub spawn moves out of its way).
- Keep the names the game looks for inside each `PlotN` (Ground, Incubators/IncubatorN,
  DnaMachine/Body, CollectPad, ExpandSign/Board, OwnerSign/Board, PenPets). A plot missing one
  of them is rebuilt from code at runtime (a warning names the missing piece).
- The pen fence/floor are rebuilt at runtime (they grow with the pen), so edit them in
  `PlotBuilder.rebuildPen`, not in Studio.
- To regenerate the map from code (e.g. after changing `PlotLayout`), in the Studio command bar:
  `require(game.ServerScriptService.Server.World.MapExporter).generate(true)` and save.

## Admin panel

Admins see a red **ADMIN** button (top-right) and can use chat commands (`;cmds` lists them).

- Roles (Moderator < Admin < Owner) are set in `src/shared/Config/Admin.luau`: by UserId,
  by group rank, and the experience creator is always Owner. Owners can also give a
  temporary role in one server from the panel.
- Every action is defined once in `src/shared/Admin/AdminCatalog.luau` (panel buttons, forms
  and chat commands are generated from it) and implemented in `src/server/Admin/AdminActions.luau`.
- Tabs: Players (details + moderation, character, economy, pets & DNA, progress, data),
  Server (announcements, events & boosts, everyone, shutdown), Bans (bans + mutes),
  Logs (audit log of every admin action, shared by all servers), Accounts (look up and
  edit any account, even offline).
- The server checks the role, the arguments and the rank of the target on every request;
  nobody can act on a player whose role is equal to or above theirs.

Then in Game Settings:
1. **Security → Enable Studio Access to API Services** (saving + leaderboards in Studio).
2. **Places → Max players = 6** (one plot per player).

## Content you can swap without code

- **Pet models**: edit (or replace) a pet in `Workspace.PetGallery/<Rarity>/<petId>`; it
  changes that pet everywhere. Then publish the PetGallery package so the Trade Plaza gets it.
- **Icons**: set `image = "rbxassetid://..."` in `src/client/UI/Theme.luau` → `ICONS`.
- **Robux products**: create the game passes / developer products on the Creator Dashboard and
  put their ids in `src/shared/Config/Products.luau` (id 0 = "Coming soon").
- **Codes**: `src/shared/Config/Rewards.luau` → `CODES`.

## ForgeGUI assets already generated (not yet published to Roblox)

| Icon | Artifact ref |
|---|---|
| Shop | `mcp-artifact:94dede39-5b19-44d6-aeca-5e4de326a8f2:0` |
| Index | `mcp-artifact:755bf416-9493-43a3-aba4-14004fd18a8d:0` |
| Pets | `mcp-artifact:5b5c4bd4-5a45-4fe3-959c-6e2324c73450:0` |
| Luck | `mcp-artifact:d39cb2e6-8fb8-4f54-a3ba-b52bb7b0c0fb:0` |
| Daily | `mcp-artifact:b9627219-8f95-4552-a058-4545bdcb0b7f:0` |

Publishing them needs a Roblox connection in ForgeGUI (forgegui.com → /forge-mcp);
the resulting asset ids go into `Theme.ICONS`.
