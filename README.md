# YellowZone v0.3 — Edge-snap + Inventory DnD + Deployables

Rust-style building for Roblox.

## Fixes (from v0.2 bugs)

| Bug | Fix |
|-----|-----|
| **F** demolish without hammer | Client + server require **hammer** equipped |
| Spear does not damage HP | Hotbar **1–6** now sync equip to server (`EquipHotbar`); melee uses server-side equipped item |
| Walls place in cell center | **Edge-snap**: walls / doorway / window snap to nearest cell edge (like Rust) |
| Stairs = cube | Stairs built as **4 steps** |
| **I** inventory empty / broken | Bag slots live under `Grid`; refresh finds them; DisplayOrder fixed |

## New in v0.3

- **Печь / Верстак 1 / Ящик / Лестница на стену / Люк** — в **сумке** (starter kit)
- **E** на объект → модалка: «Это печь / Это верстак 1 lvl» + **X**
- Ящик и печь: **storage** + drag-and-drop с инвентарём
- **ПКМ** по deployable в сумке → режим постановки (ghost), LMB поставить, Esc отмена
- `wall_ladder` snap к грани стены; `floor_hatch` — плита в центре клетки
- Inventory **drag-and-drop** bag ↔ hotbar

## Controls

| Key | Action |
|-----|--------|
| **B** | Build mode (plan pieces) |
| **R** | Cycle piece |
| **Q / E** | Rotate (in build/deploy) |
| **E** | Interact with furnace / workbench / crate (when looking at it) |
| **LMB** | Place / Upgrade (hammer) / Spear attack |
| **F** | Demolish (**only with hammer**) |
| **I** | Inventory bag |
| **1–6** | Equip hotbar (synced to server) |
| **ПКМ** | On bag deployable → deploy mode |
| **Esc** | Close modal / cancel deploy / close bag |

## After Play — Output

```
[BuildingService] Ready v0.3 ...
[InventoryService] Ready v0.3
[CombatService] Ready (spear)
[YellowZone] Server v0.3 started ...
[BuildingController] v0.3 — ...
[InventoryController] Ready v0.3 — ...
[Inventory] Starter kit given to ...
```

## Starter kit

Hotbar: plan, hammer, spear, rock  
Bag: wood 2000, stone 1000, metal_frag 500, **furnace**, **workbench_1**, **crate x2**, **wall_ladder x4**, **floor_hatch x2**

## Run

```bash
rojo serve
```

Studio → Rojo → Connect → Play
