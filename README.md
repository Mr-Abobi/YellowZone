# YellowZone v0.4

Building + inventory + deployables for Roblox.

## Fixes

- **I** opens inventory (ContextActionService priority bind + ScreenGui DisplayOrder/IgnoreGuiInset)
- Walls sit on **foundation top** (not half-floating); thickness shifted inward from the edge
- **Wall ladder** snaps to **both faces** of a wall (inside / outside)
- **Stairs** = 45° ramp (`WedgePart`) filling the cell
- **Doorway** = П-frame (two posts + lintel, walkable opening)
- **Window** = wall with open rectangle
- **Door** places **into** doorway (one door per frame); looks like a door; **E / LMB** opens
- Spear damage **2** (Twig 10 HP ≈ 5 hits)
- Starter resources: **15000 wood / 5000 stone / 2000 metal_frag** + doors in bag

## Build pieces (cycle R)

foundation, triangle foundation, wall, half wall, doorway, window, wall frame, floor, triangle floor, stairs (ramp), floor hatch, wall ladder

Deploy from bag (ПКМ): furnace, workbench, crate, doors, TC, ladders, hatches

## Controls

| Key | Action |
|-----|--------|
| **B** | Build mode |
| **R** | Cycle piece |
| **Q / E** | Rotate (build/deploy) |
| **E** | Interact / open door |
| **LMB** | Place / upgrade (hammer) / spear / toggle door |
| **F** | Demolish (hammer only) |
| **I** | Inventory |
| **1–6** | Equip hotbar |
| **ПКМ** | Deploy item from bag |
| **Esc** | Cancel / close |

## Run

```bash
rojo serve
```

Studio → Rojo Connect → Play
