# YellowZone v0.2 — Building + Inventory + Spear

Rust-style building and gathering for Roblox.

## v0.2 Changelog
- Stable build ghost (no shake), grid snap
- **Q / E** — rotate piece 90°, angle remembered
- **Server place** — pieces actually appear for everyone
- **Hammer**: LMB upgrade tier, **F** demolish (50% refund)
- **Inventory** on **I**, hotbar **1–6** (default Roblox backpack disabled)
- Starter kit: building_plan, hammer, spear, rock + wood/stone/metal_frag
- **Spear** melee damages BuildingPiece HP (Billboard shows HP)
- Remotes: PlacePiece, UpgradePiece, DemolishPiece, MeleeAttack, InventorySync, EquipHotbar

## Controls
| Key | Action |
|-----|--------|
| **B** | Toggle build mode |
| **R** | Cycle piece type |
| **Q / E** | Rotate -90° / +90° |
| **LMB** | Place (build mode) / Upgrade (hammer) / Attack (spear) |
| **F** | Demolish looked-at piece |
| **I** | Open/close inventory bag |
| **1–6** | Equip hotbar slot |

## Run
```bash
rojo serve
```
Studio → Rojo plugin → Connect → Play

## Structure
```
src/
  ReplicatedStorage/Shared/Config|Types
  ServerScriptService/Services/  (Building, Resource, Inventory, Combat, init.server)
  StarterPlayer/.../Controllers/ (BuildingController.client, InventoryController.client)
```
