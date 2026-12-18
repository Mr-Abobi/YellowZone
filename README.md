# YellowZone — Phase 1 Building & Gathering (Rust-style)

## Что реализовано

### Стройка (как в Rust)
- Тиры: **Twig → Wood → Stone → Metal → Armored** с HP 10 / 250 / 500 / 1000 / 2000
- Ставится всегда Twig (или дверь сразу своего тира), апгрейд молотком
- Куски: foundation, wall, wall_doorway, wall_window, floor, stairs, door_wood, door_metal, tool_cupboard
- Двери **только** в doorway
- Замки: Key (wood) и Code (metal_frag), авторизация по коду
- **Tool Cupboard** — privilege в радиусе, без auth в чужом TC строить нельзя
- Soft side flag (атрибут SoftSideOutward)

### Добыча (как в Rust)
- Ноды: Tree, StoneNode, MetalNode, SulfurNode
- Инструменты: rock, stone_hatchet, hatchet, salvaged_axe, stone_pickaxe, pickaxe, salvaged_icepick
- yieldMult: rock 0.5 → metal tools 1.0
- Finish bonus +20% при полном выбивании
- Hotspot ×1.5 урон по HP ноды
- Respawn по таймеру

## Структура (Rojo)

```
YellowZone_src/
  default.project.json
  src/
    ReplicatedStorage/
      Shared/
        Config/
          BuildingConfig.luau
          ResourceConfig.luau
          ItemsConfig.luau
        Types/
          BuildingTypes.luau
          ResourceTypes.luau
    ServerScriptService/
      Services/
        BuildingService.luau
        ResourceService.luau
        init.server.luau
    StarterPlayer/
      StarterPlayerScripts/
        Controllers/
          BuildingController.luau
```

## Как запустить

1. Установить [Rojo](https://rojo.space/)
2. В папке `YellowZone_src`: `rojo serve`
3. В Roblox Studio: плагин Rojo → Connect
4. Play

## Управление (клиент, черновое)

| Клавиша | Действие |
|---------|----------|
| B | Вкл/выкл режим стройки |
| R | Следующий тип куска |
| LMB | Поставить (пока только intent в Output) |

## Что подключить дальше

1. **InventoryService** — заменить заглушки `getInventoryStub` / `giveResource`
2. **RemoteEvents** — Place, Upgrade, HitNode, ToggleDoor, AuthorizeCode
3. **Модели** — заменить Part-заглушки на Mesh из Toolbox (оставить PrimaryPart + атрибуты)
4. **Knit** — обернуть сервисы в Knit.CreateService
5. **ProfileStore** — сохранение построек / инвентаря

## Важные атрибуты на моделях

**BuildingPiece:** PieceId, PieceType, Grade, HP, MaxHP, OwnerUserId, SoftSideOutward, IsOpen (двери)

**ResourceNode:** NodeId, NodeKind, HP, MaxHP, Depleted

Теги CollectionService: `BuildingPiece`, `BuildingDoor`, `ToolCupboard`, `ResourceNode`
