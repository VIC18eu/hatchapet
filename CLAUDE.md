# Hatch a Pet! — project guide for Claude

Roblox simulator (Luau, Studio Script Sync). Spin a DNA machine → incubate DNA → hatch pets (rarity,
weight, modifiers) → pets earn money in a pen. Late game: the Fusion Machine in the hub.
Design doc: `GDD.md` (Portuguese). Player-facing text is **English**; talk to the user in
**Portuguese (PT-PT)**.

## Two places, one codebase
- **Main** (the zoo, 6 players) and **Trade** (the Trade Plaza, ~24 players) run the same
  code (`HatchAPet/src`) and the same Pet Gallery package. `Config/Worlds.luau` holds both
  place ids; `Worlds.isTradeWorld()` decides which services (`Main.server.luau`) and client
  modules (`Main.local.luau`) start. After a code or pet change, publish **both** places.
- Studio preview of the plaza: set workspace attribute `PreviewTradeWorld = true` in the
  main place before Play (remove it afterwards). Teleports don't work in Studio.
- Player data uses **session locking** (`DataService`): a server only loads a profile once
  the previous server released it, so pets can't be duplicated between places.

## Workflow

- Code lives in `HatchAPet/src` and is synced **both ways** with Studio by **Script Sync**
  (no Rojo): `Shared`, `Server` and `Client` are each synced to `HatchAPet/src` (Windows
  maps them to the lowercase folders). Editing a file updates Studio and editing a script in
  Studio updates the file, so either side is fine; the user edits in Studio. Script Sync
  names files by class: `.server.luau` (Script, RunContext Server), `.local.luau`
  (LocalScript), `.luau` (ModuleScript), `init.luau` for a module with children. Keep the
  server `Main` on RunContext Server (Legacy would rename it `Main.legacy.luau`).
  New places/sessions: right-click the folder → Script Sync → Sync with... → `HatchAPet\src`.
  `default.project.json` is kept only for tooling (sourcemaps), Rojo is not used.
- Pet species models live in the place as the **Pet Gallery** (`Workspace.PetGallery`, a
  package shared by both places, see `PetModelLibrary` below).
- Studio is reachable through the **Roblox Studio MCP** (`mcp__Roblox_Studio__*`): use it to
  play-test, read console output and run Luau in Edit/Server/Client.
- The map (`Workspace.World`, `Workspace.Plots`) is saved in the place. Code only builds
  pieces that are missing (see `WorldBuilder.build`, `PlotService.getOrBuildPlot`).
- `hatchapet.rbxl` in the root is a place file, not source.
- Commit after every change with the `commit` skill (Conventional Commits, English).

## Layout (disk → Roblox)

| Folder | Roblox | Contents |
|---|---|---|
| `src/shared` | `ReplicatedStorage.Shared` | Config, pure math, PetFactory, Remotes, utils |
| `src/server` | `ServerScriptService.Server` | `Main.server.luau`, `Services/`, `World/`, `Admin/` |
| `src/client` | `StarterPlayerScripts.Client` | `Main.local.luau`, `Controllers/`, `UI/` |

### Shared
- `Config/` — **all tuning**: `Pets` (species + `categoryId`), `Categories`, `Traits`
  (pet abilities), `Rarities` (10 tiers Common..GOD, each with its colour; the top three
  also a `gradient`; rules use `Rarities.getOrder`), `Modifiers`, `Economy`
  (prices/curves/caps), `Products` (Robux), `Rewards` (quests, achievements, codes),
  `Crystals` (premium currency), `Potions` (mutation potions), `Events`, `Audio`, `Admin`, `Fusion`, `Spin` (DNA
  machine: skip protection, auto spin group id, default spin settings).
- `PetMath` — income, weight/modifier rolls, DNA price. Pure, used by server and UI.
- `PetInfo` — display helpers that work for **any pet record** (species or fusion):
  name, rarity-like object, tier. Use it instead of `Pets.get(pet.petId)` for owned pets.
- `FusionGenetics` — pure, deterministic fusion maths (result, cost, duration, look, name).
- `PetFactory/` — builds pet models. `PetAppearances` (archetype + palette + features per
  species), `PetArchetypes` (body plans, set anchors), `PetFeatures` (parts attached to
  anchors), `FeatureCatalog` (feature slots, and `sculptSlot`: the fusion slot of each
  feature's parts), `VoxelBuilder` (assembles a voxel pet), `VoxelSculpt` (a voxel species
  as a sculpt: feature parts grouped by `sculptSlot`, sockets on the archetype anchors,
  wing/fin/tail anim hinges),
  `ModifierEffects` (Shiny/Gold/Rainbow/Aura visuals), `ArchetypeProportions` (default sizes
  + safe ranges per body plan), `LookCodec` (appearance <-> DataStore-safe "look").
  **Every species is a sculpt** (one fusion system for all rarities). Model priority per
  species: the saved model in the place (`PetModelLibrary`) > its code sculpt, built by
  `SculptBuilder`: hand-sculpted (`Sculpts/<Tier>.luau`, Epic and above, built with the
  `Sculpt` toolkit + `Sculpts/Anatomy` legs/ears/wings/tails) or, Super Rare and below,
  its `PetAppearances` voxel model as a sculpt (`VoxelSculpt`). Hand-sculpted species still
  need a `PetAppearances` entry (palette). When adding a PetFeature, register it in
  `FeatureCatalog` with a `sculptSlot` if fusions should pass its parts on. Sculpt rules: keep the cute chunky style (one block
  where one block reads fine; `roundBox` only bevels shapes >= 1 stud), grow size with the
  tier (Epic ~5-6 studs ... GOD ~10-12), and **no floating parts** - every part must
  touch the body (check by touching-part flood fill from the largest part in Studio and
  screenshot new models). `PetFactory.build(petId)` for species, `buildPet(record)` for
  owned pets.
  Fusion slots: every sculpt wraps its parts in `s:group(slot, ...)` (Headgear, Wings, Tail,
  Back, Aura; `s:piece` splits a group into pieces that settle separately) and declares a
  `s:socket(slot, position, size, surfaces?)` for every slot it can receive, even without
  own parts (`getTemplate` asserts grouped slots have one). Size = head width (Headgear),
  body height (Tail), body length (Wings/Back/Aura); the Wings socket is the right wing
  root. `s:setCoat(color)` when the body colour is not a `Body`/`Mantle` part.
  `PetModelLibrary` — species models saved in the place: `Workspace.PetGallery/<RarityId>/
  <petId>` in Edit (plus a `Display` folder with floors/signs/labels), moved to
  `ReplicatedStorage.PetModels/<RarityId>/<petId>` by `publishGallery()` when the server
  starts. Attribute `PetModelKind` = "Sculpt" (every species; "Voxel" = old voxel model
  saved before voxel species became sculpts, not grafted until
  `PetGalleryExporter.upgradeVoxels()` converts it keeping its edits; none = hand-made
  "Custom" model);
  sculpts keep slot sub-models (`Base`, Headgear, Wings, Tail, Back, Aura) and sockets as
  `Socket<Slot>` attachments on `Root` (`SocketSize`, `SocketSurfaces`), so edited sculpts
  still graft in fusions. `server/World/PetGalleryExporter` (Edit command bar): `generate()` adds missing
  species (new pets), `resetPet(id)` restores one code look, `generate(true)` rebuilds all.
  After changing the gallery: save, then publish the package (right-click → Publish to
  package) so the Trade Plaza copy (AutoUpdate) follows.
- `Remotes` — every RemoteFunction/RemoteEvent name is declared here (server creates them).
- `Util/` — `NumberFormat`, `Signal`, `WeightedRandom`.

### Server (`Main.server.luau`)
Services are plain modules with optional hooks `init(services)`, `start()`,
`loadPlayer(player)`, `unloadPlayer(player)`, called in `SERVICE_ORDER`. Services reach each
other through the `services` registry passed to `init`.

**Remotes (security):** every client remote is bound through `Network/RemoteGuard`
(`onInvoke(name, handler, options?)` / `onEvent(...)`): per-player rate limit (default 10/s,
burst 15; `cooldownSeconds` for one-at-a-time actions), handler errors caught and logged
(the client gets "Something went wrong"). Check arguments with `Network/Validate`
(`isWholeNumber(value, min, max)`, `isUid`, `isText`, `isFiniteNumber`, `isOneOf`) before
touching data. Never bind `OnServerInvoke` / `OnServerEvent` directly.

- `DataService` — DataStore profile (`createDefaultData` is the schema; new keys are added
  by `reconcile`). DataStores drop nil keys, so "empty" optional values use `false`.
  Raising `PROGRESS_RESET_VERSION` wipes everyone's progress on their next load (keeps
  `KEPT_ON_RESET`: receipts, Crystal Mine, tutorial, spin settings; game passes live on
  Roblox). Pair it with a new `LeaderboardService` store name.
  Never store Vector3/Color3 in data (use arrays / hex strings).
- `StateService` — sends a batched state snapshot to the client (`markDirty`); extra fields
  via `registerProvider`. Money-like numbers go through player attributes instead.
- `EconomyService` (money, collect pad, offline, `trySpend`), `PenService` (pen pets and
  their models), `IncubatorService`, `DnaService`, `RewardService`, `QuestService`,
  `EventService`, `LeaderboardService` (stores log10-encoded values), `MonetizationService`,
  `PlotService` (plots, owner, spawn), `AdminService`, `FusionService`, `TraitService`,
  `MeteorService`, `SellService`
  (zoo only: pets/DNA sell for `Economy.SELL_RATE` of `PetMath.getPetValue` / DNA price),
  `CrystalService` (see Crystals below), `PotionService` (see Mutation potions), `FriendService` (zoo only: +`Economy.FRIEND_INCOME_BONUS`
  pen income while a Roblox friend is in the server; attribute `FriendsInServer`, shown on
  the HUD income line).
- Incubator help: visitors use `HelpPrompt` on another plot's incubating DNA to cut
  `Economy.INCUBATOR_HELP_TIME_REDUCTION` of its total time, once per DNA (`slot.helpedBy`).
  The incubator model's `State`/`Helped` attributes drive the prompt (`WorldController`).
  The owner's prompt on an incubating DNA fires `OpenSpeedUp` (client `SpeedUpDialog`:
  crystals via `SpeedUpIncubator`, or the Robux `SkipIncubator` product).
- Game pass perks live as fields on `Products.GamePasses` (`incomeMultiplier`,
  `luckBonus`, `spinOffers`, `autoCollect`, `walkSpeedMultiplier`) and are read through
  `MonetizationService` (`getSpinOfferCount`, `hasAutoCollect`, `getWalkSpeed`).
  Walking speed = `Economy.CHARACTER_WALK_SPEED` x pass multiplier, set on spawn by
  `PlotService` / `TradeWorldService`.
- DNA machine: `RequestSpin` returns a list of offers (1, or 2/3 with the 2x/3x Spin
  passes); `RespondToOffer(index | false)` buys one or skips all. `data.spinSettings`
  (`UpdateSpinSettings`, state `spin`) holds the skip protection (confirm before
  skipping Legendary+) and the rarities that stop auto spin. Auto spin is client-side
  (`SpinPanel`) and unlocked by joining the group `Spin.GROUP_ID` (0 = locked).
- Events: `hatchSpeedMultiplier` (Hatch Rush) pulls every incubating `readyAt` in each
  second in `IncubatorService`, so incubators run that many times faster. The scheduler
  picks events by `weight` (Eclipse is rare). Events with a `weather` change the sky on
  clients (`WeatherController` profiles: tint, `Atmosphere` haze - Fog properties do
  nothing in this place -, ClockTime, camera particles, extras) and unlock their weather
  mutation (`Modifiers` entry with `eventId`) on hatches and fusion collects
  (`Modifiers.isAvailable`, `EventService.getActiveEventId`): Storm → Electrified,
  StarryNight → Astral, Heatwave → Molten, Blizzard → Frozen, Eclipse → Shadow.
  A DNA / fusion remembers the last weather event that ran while it was incubating or
  fusing (`slot.eventId`, set on start and by `noteWeatherEvent`), so its mutation can
  still roll when collected after the event (`EventService.getRollEventId`; an event
  running at collect time wins). Offline players don't catch events.
  `modifierBoosts` multiply single modifiers (StarryNight Shiny x3, `Modifiers.getChance`).
  MeteorShower: `MeteorService` drops meteors on the hub floor that anyone mines
  (prompt `MeteorPrompt`, tuning `Events.METEORS`).
- `World/` — geometry built in code (`WorldParts` helpers, `PlotBuilder`, `PlotLayout`,
  `WorldBuilder` hub, `FusionMachineBuilder`, `PotionStallBuilder`, `MapExporter` for saving the map in Edit mode).
- `Admin/` — admin actions/commands; catalog in `shared/Admin/AdminCatalog.luau`.
  `AdminActions` is the registry; handlers live per panel category in `Admin/Actions/`
  (`Moderation`, `Character`, `Economy`, `Pets`, `Progress`, `Account`, `Server`, shared
  helpers in `ActionHelpers`). A new catalog action needs a handler there (validated).

### Client (`Main.local.luau` starts modules in order, each has `start()`)
- `Controllers/StateController` — mirror of the snapshot (`get`, `observe`, `changed`).
- `Controllers/WorldController` — cosmetic world animation (pets wander/animate, helixes,
  capsules), hides prompts on other plots.
- `Controllers/FusionController` — per-player visuals on the shared fusion machine (one
  orb ring per fusion slot, coloured by slot).
- `UI/Layout` — responsive layout: safe-area size, reference scale (1280x720 design),
  `isCompact` (touch / small screens), `fitScale`, and Top/Left reserves windows avoid.
  `Components.adaptiveScale` uses it, so every scaled element always fits the screen.
  The HUD has a wide (PC) and a compact (phone/tablet) arrangement that keeps the touch
  thumbstick and jump button free; landscape is enforced in the client `Main`. Money and
  crystals (the wallet) sit bottom-right, left of the touch jump button on touch screens.
- `UI/UIManager` — one panel open at a time (`createWindow`, `open`, `close`, `changed`).
  Windows fit the screen, centre beside the compact menu / below the tutorial card, and
  hide touch controls while open.
- `UI/Components`, `UI/PanelWidgets`, `UI/Theme` — UI building blocks (chunky style, navy
  outlines, `adaptiveScale` for mobile). Panels: Hud, SpinPanel, InventoryPanel, IndexPanel,
  ShopPanel, RewardsPanels, FusionPanel, PotionPanel, SpeedUpDialog, HatchReveal, Notifications,
  Tutorial, AdminPanel. `ShopPanel.openTab(key)` / `openCrystals(missing)` open the shop
  from anywhere (e.g. "not enough crystals"). The shop's parts live in `UI/Shop/`
  (`ShopTabs`, `RobuxOffers`, `CrystalOffers`, `OfferCards`, `ShopValues`, `ShopSession`).
  Big panels follow the same pattern: the entry module keeps the window and the flow, its
  parts live in a sibling folder, with a `*Session` module for the state they share.
  - `UI/Admin/`: one page per tab (`PlayersPage`, `ServerPage`, `BansPage`, `LogsPage`,
    `AccountsPage`, each `build(page)` + `refresh()`), `ActionForm` (catalog buttons and
    forms), `AdminSession` (permissions, `request`, `runAction`), `AdminWidgets`, `AdminText`.
  - `UI/Spin/`: `SpinLayout` (controls per panel state), `SpinHelix`, `SpinOdds`,
    `SpinOfferCards`, `SpinSettings` (overlay + group unlock), `SkipConfirm`, `SpinSession`.
  - `UI/Fusion/`: `SlotBar`, `PickView`, `FusingView`, `LockedView`, `FusionCards`,
    `FusionText`, `FusionSession` (selected slot/pets, two-tap confirmations, `invoke`).
  - `UI/HudParts/`: `HudMenu` (menu per world + badges), `HudWallet` (money, income,
    crystals), `HudSideColumn` (event timer + tooltip, gift, music, fusion timer), `HudSession`.
  - `UI/Trade/`: `TradePlayersList`, `TradeRequests`, `TradeWindow`, `TradeInventory`,
    `TradeComplete`, `TradeSession` (current trade view, two-tap cancel, `invoke`).
  - `UI/TutorialParts/`: `TutorialSteps` (step from state), `TutorialCard` (card + pointer),
    `TutorialRecap`, `WorldGuide` (trail, arrow, highlight).
- `Controllers/TraitEffects/`: `AbilityEffects`, `MutationEffects`, `HubEventEffects`
  (meteors, piñatas), `EffectParts` (parts, popups, bursts, lookups), `EffectColors`;
  `TraitEffectsController` only routes each effect `kind` to its handler.

## Key data shapes

```lua
PetRecord = { uid, petId, weight, modifiers = { [modifierId] = true }, isInPen, hatchedAt,
              fusion = FusionData? }   -- petId == "Fusion" for fused pets
```
`data.pets[uid]` holds every owned pet (in pen or inventory). Income of a pet:
`PetMath.getPetIncome(pet)`; player-wide multipliers are applied in `EconomyService`.

## Fusion system (late game, endless)
- Hub centre: `Workspace.World.Hub.FusionMachine` (built by `FusionMachineBuilder`, added at
  runtime to saved maps that lack it; streams as Persistent). The client shows each
  player's own fusion in it (`FusionController`); the panel is `FusionPanel`.
- Parents: Super Rare or better (`Fusion.MIN_RARITY_ORDER`) or fused pets.
- Rules/tuning in `Config/Fusion.luau`; maths in `FusionGenetics` (deterministic, seeded
  by both uids, so the client preview equals the server result). Only mutations are
  random (rolled on collect). Tier = max(parent tiers) + 1, forever.
- Fused pets: `petId = "Fusion"` + `fusion = { name, tier, baseIncome, weightKg, look,
  parentNames, lineage }`. They store their own look, never their ancestry.
- Every fusion: look = host sculpt (dominant parent's)
  + grafted slots from the other parent + optional coat colour, stored as
  `{ kind = "sculpt", host, grafts = { [slot] = petId }, coat? }` (`LookCodec.encodeSculpt`).
  `SculptBuilder.buildFusion` moves each graft from the donor socket to the host socket
  (scaled by socket sizes): Headgear/Back pieces are squeezed over and settle onto the
  socket surfaces (fallback: still host parts nearby), Wings/Tail are rigid (lifted off the
  ground, slid in until they touch the body), coat shades are recoloured in HSV.
  Genetics only pick grafts `SculptBuilder.canGraft` accepts (every piece fits) and always
  show a body part of the other parent when possible (else its aura + coat).
- Old fusions of two voxel pets (made before every species became a sculpt) keep a voxel
  look (archetype + palette + features, built by `VoxelBuilder`); as parents,
  `FusionGenetics.describeVoxelFusion` reads them as the sculpt of a lineage species with
  their body plan, grafted with the lineage species whose features they wear.
- **3 fusion slots** on the same machine (`Crystals.FUSION_SLOTS`): slot 1 free, slots 2
  and 3 bought in order with crystals or Robux (`FusionSlot2/3` products). Each slot has
  a colour; its orb ring (slot 1 = Ring2 middle, 2 = Ring1 bottom, 3 = Ring3 top) is grey
  when free, slot-coloured and bigger while fusing, blinking when ready. The billboard
  lists every fusion with a coloured dot.
- Saved state: `data.fusion = { slots = { false | { parents, result, cost, startedAt,
  readyAt } x3 }, unlockedSlots, bestTier }`; parents live inside the slot while fusing.
  The old single `active` field is migrated into slot 1 on load.
- Remotes take a slot index: `StartFusion(uidA, uidB, slot?)`, `CancelFusion(slot)`,
  `ClaimFusion(slot)`, `SpeedUpFusion(slot)` (crystals), `UnlockFusionSlot(slot)`; event
  `FusionCompleted`. Admin actions `finishFusion` (all slots), `unlockFusionSlots`.

## Categories & abilities (anti "only Omega Rex")
- Every species has a category (`Config/Categories`: Primordial, Ocean, Sky, Mystic, Wild,
  Chaos). Same-category fusion → that category's trait (`Config/Traits`) at best parent
  level + 1 (max 5). Mixed categories → Hybrid (`fusion.category = false`): keeps up to
  `MAX_PER_PET` parent traits, never levels them. Rules in `FusionGenetics.combineTraits`;
  old fusions without `category` derive it from their lineage (`PetInfo.getCategoryId`).
- Fused pets store `fusion.category` and `fusion.traits = { [traitId] = level }`. Show them
  with `PetInfo.getCategory` / `getTraits` / `describeTraits`.
- `TraitService` (zoo only, folder `Services/TraitService/`: `init` = tick loop and
  activator tables, `PetAbilities`, `Pinatas`, `MutationPowers`, `FrozenBanks`, `PlotDrops`
  = props/pickups per plot, `TraitContext` = shared helpers) rolls each pen pet every
  second (1 / interval per level):
  - Pickups sit in the pen until the owner walks into them (`Traits.PICKUP` lifetime/cap):
    Digger fossils (money), Ocean Bottle (money, crystals or a random DNA), Mystic
    Wishing Star (random wish: Lucky/Rich = `CrystalService.grantBoost`, Time =
    `IncubatorService.advanceAll`, or crystals).
  - Stork cuts incubator time (`IncubatorService.cutRandomIncubator`).
  - Pinata hangs a piñata anyone can hit (prompt `PinataPrompt`, public in `WorldController`).
  - Wild Stampede pays income seconds per different kind of pet in the pen; the Wild pets
    run on clients (model attribute `RushUntil`, honoured by `WorldController`).
  - Weather mutation powers (`Traits.MUTATIONS`, `EVENT_MULTIPLIER` x more often during
    their event): Electrified lightning, Astral stardust (capped crystals), Molten lava
    that cools into a gold nugget, Shadow clone of another pen pet that pays its income
    after `SECONDS`. Frozen keeps one ice block per pet in the pen that banks a share of
    its income (`Traits.FROZEN`, in memory) until the owner walks into it.
  Bonus crystals (abilities, mutations, meteors) go through `CrystalService.grantCapped`
  (`Traits.DAILY_CRYSTAL_CAP` per UTC day, `data.traitRewards`).
  Props live in the plot's `TraitDrops` folder (`TraitPropBuilder`); visuals come from the
  `TraitEffect` event (`TraitEffectsController`; pet looks in `ModifierEffects`). Admin
  action `triggerTraits` fires every ability and mutation power once and fills ice
  blocks. New traits/mutations need an activator in `TraitService.ACTIVATORS` /
  `MUTATION_ACTIVATORS` (asserted), and a new weather a `WeatherController` profile.

## Crystals 💎 (premium currency)
- `data.crystals`, mirrored to the `Crystals` player attribute
  (`StateController.getCrystals()`). Earned from quests, achievements, daily/playtime
  rewards, the shop gift and codes; bought with Robux packs (first buy of each pack is
  doubled) or the Crystal Mine (instant + daily claim for 30 days).
- Spent on: speed-ups (`Crystals.getIncubatorSpeedUpCost` cheap,
  `getFusionSpeedUpCost` expensive; both sublinear in minutes), fusion slots (1500 /
  4000), timed boosts (Money Rush x2 income, Lucky Hour +luck) and DNA crates, plus one
  discounted Deal of the Day (UTC day, once per player).
- Value scale: ~5 💎 per Robux in the smallest pack (bigger packs give more), and an
  active free player earns ~100 💎 a day. Crystal prices of crate-like items match the
  Robux crates at the smallest pack's rate. Keep new prices on this scale.
- `CrystalService`: `add`, `trySpend`, boosts (`getIncomeMultiplier` used by
  `EconomyService`, `getLuckBonus` used by `DnaService`), remotes `BuyCrystalItem`,
  `BuyDailyDeal`, `ClaimCrystalMine`, state provider `crystalShop`. Paid random items and
  luck boosts bought with crystals obey the same PolicyService rules as Robux crates.
- Tuning: `Config/Crystals.luau`; Robux products in `Config/Products.luau` (`id = 0`
  shows "SOON" until the product exists).

## Mutation potions (money sink, zoo only)
- Sold for money at the **Potion Stall** in the hub, mirroring the Trade Plaza portal
  (`PotionStallBuilder`; the alchemist is an R15 Roblox rig from `PotionStallNpc`
  dressed in avatar catalog items, `Potions.NPC_OUTFIT`,
  prompt `PotionShopPrompt` opens the client `PotionPanel` in "Shop" mode; added at runtime
  to saved maps that lack it). Price = minutes of the buyer's income
  (`Potions.getPrice`: `BASE_MINUTES` per mutation x tier `priceFactor`, floor `MIN_PRICE_PER_MINUTE` x minutes).
- One potion per modifier (weather ones included) in 3 tiers (`Config/Potions` `TIERS`,
  chance x3 / x6 / x12). Owned: `data.potions["<modifierId>:<tier>"] = count`.
- Used on an **incubating DNA** from its speed-up dialog (`SpeedUpDialog` →
  `PotionPanel.openForIncubator`, remote `UsePotion`): `slot.potions[modifierId] = tier`
  (best tier kept). On hatch `PetMath.rollModifiers` multiplies that mutation's chance and
  a potion unlocks a weather mutation without its event (`PetMath.getHatchModifierChance`).
- `PotionService`: remotes `BuyPotion(modifierId, tier)`, `UsePotion(number, modifierId,
  tier)`, state provider `potions` ({ owned, isRestricted }). Probability boosts bought
  with Robux-buyable money: refused where PolicyService restricts paid random items; the
  panel shows each tier's chance per hatch with the player's luck.

## Quests
- `QuestService`: daily quests (`Rewards.QUEST_POOL`, `QUESTS_PER_DAY`) and weekly quests
  (`WEEKLY_POOL`, week starts Monday UTC), each set with a bonus chest once all are
  claimed, plus tiered achievements (`ACHIEVEMENTS`). Progress = stat now - baseline
  saved when the quest was assigned (`data.stats` or derived stats such as
  `SpeciesDiscovered`, `TotalEarned`, `BestFusionTier`); quests with `requires` only show
  once the player reached that feature. Remotes `ClaimQuest(index, "Daily"|"Weekly")`,
  `ClaimQuestBonus`, `ClaimAchievement`; state provider `quests`.

## Trading (trades in both places, booths in the Trade Plaza only)
- `TradeService` (zoo + plaza): requests, trade sessions (pets + money, ready, 5 s countdown,
  any change un-readies both), atomic swap without yielding, immediate save of both players,
  `data.tradeHistory`. Pets move with `server/Trade/PetTransfer` (always to inventory); in
  the zoo `PenService.syncModels` then removes the giver's pen models, and
  `PenService.takePet` withdraws a pet from any open offer.
- `BoothService`: 14 booths (`BoothBuilder`), claim / list (price parsed with
  `NumberFormat.parse`) / setPrice / unlist / setTitle (TextService filtered) / release;
  `buy` re-checks the exact uid and price the buyer saw. Owner view in `state.booth`.
- A pet can't be both offered in a trade and listed in a booth.
- `TravelService` + `TravelPortalBuilder` (prompt "TravelPrompt" with attribute
  `Destination`); the hub portal is added by `WorldBuilder`, the plaza by
  `TradeWorldBuilder` (`TradeWorldService` builds it at runtime if not saved).
- Plaza matchmaking: plaza servers publish {players, capacity, median income level} to a
  MemoryStore sorted map (`PlazaDirectoryService`); zoo → plaza trips target the best
  server (`server/Trade/PlazaMatchmaking`: occupancy + income similarity in log10 $/s,
  tuning `PLAZA_*` in `Config/Trade`), falling back to a normal teleport. Off in Studio.
- Client: `TradeWorldController` (Trade prompt on players in both places; plaza only: hides
  other owners' Manage prompt), `TradePanel` (both; in the zoo its players list also has a
  "Go to Trade Plaza" button), `BoothPanel`, `PetCards`, `TravelDialog`; `Hud` menu per world.

## Testing tips
- The place uses StreamingEnabled: client code must not assume distant parts exist.
- `require` in Studio's Edit command bar caches modules; to test fresh code, clone
  `ReplicatedStorage.Shared` into ServerStorage and require the clone.
- Server modules required from an MCP/command script are separate instances from the
  running game; drive the game through remotes (e.g. `AdminRequest` "run") instead.
- Injected key/mouse input does not trigger ProximityPrompts or GUI buttons in MCP
  play-tests; verify those by hand.
- Refactors: prove "no behaviour change" with a fingerprint (hash of part positions of many
  built fusions, or of a panel's GUI tree per tab) taken before and after. Client modules
  required from MCP are fresh copies too: start them in the same script run (their remote
  connections end with the run) and trigger a state snapshot with an action that marks
  data dirty (e.g. `givePet`; `giveMoney` only changes attributes).
  Best: add the old version as a temporary `<Panel>Old.luau` (other `PANEL_NAME`) and diff
  both GUI trees in the same run. To press buttons, clone the `Client` folder into a
  temporary `ReplicatedStorage` folder in Edit and patch the clone's `Components` source to
  record each `onClick` (Components and Remotes are frozen, so they can't be patched live);
  patch `Remotes.getFunction(` the same way for fake server answers. Never keep weak-keyed
  tables of Instances (the keys get collected). Delete the clone and the Old file after.
- Script Sync: never turn an existing `X.luau` into a folder `X/init.luau` (it stops new
  scripts syncing until the root is relinked). Split a module by keeping `X.luau` as the
  entry point with its parts in a sibling folder (`UI/ShopPanel.luau` + `UI/Shop/`).
  The folder must not have the module's name (`UI/Hud.luau` + `UI/Hud/` breaks sync of
  the whole root, even edits): use `UI/HudParts/`. Required modules stay cached between
  MCP runs in one play session, so restart Play before re-running a test.

## Conventions
- Professional, readable Luau: typed where useful, `local` helpers, descriptive names,
  header comment per module explaining its role, `table.freeze` on config/pure modules.
- Server is authoritative: validate every remote argument (type, ownership, state),
  through `RemoteGuard` + `Validate`.
- Readable first: small functions named after what they do (a long function becomes a
  short list of named steps), early returns, comments that explain why, constants for
  magic numbers, files split by responsibility (aim for < ~400 lines).
- Tuning goes in `Config/`, not in gameplay code.
- Pet models are anchored, non-colliding parts built from anchors so nothing floats.
