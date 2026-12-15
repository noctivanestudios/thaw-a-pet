# Studio-пакет rev 156-160, двоклієнтна частина (2026-12-09)

Гілка integration-10 (голова 0fffcb7), Studio "Thaw a Pet!" (Rojo), desktop. Інструмент: Roblox QA MCP (multiplayer_playtest, 2 тестові клієнти з UserId -1 і -2, eval_server/client_runtime). Лише тестові дані; місце не збережено і не опубліковано; Studio повернуто в Edit, плейтести зупинено. Телефон: "phone deferred by owner (2026-12-08)". Попередній звіт: `docs/qa/STUDIO-BATCH-REV156-160-2026-12-09.md`.

## Підсумок

| Блок | Результат |
|---|---|
| (a) Rev 156/156b Core Ice / Great Ice | PASS (з приміткою про довжину соло Great Ice) |
| (b) Rev 158 EventGate, два клієнти | PASS, hover по чипу PASS; beacon у закритій зоні не перевірено |
| (c) Перезапуск спеків по одному | 0 реальних дефектів; 5 збоїв = проблеми тестів (причини нижче) |

## (a) Rev 156 / 156b

| Перевірка | Результат | Доказ |
|---|---|---|
| D1: спостерігач не отримує нагороди (>=6 подій) | PASS | лог `[coreIce] ... began true, no work, contributor false` / спостерігач без began; нагороди лише для тих, хто трасував |
| Два клієнти з різним спорядженням: однаковий час променя на одному Core Ice і одному Great Ice | PASS | `logWork`: частки/тривалість близькі (reference pace), Great Ice 2 клієнти завершено |
| Соло Great Ice | PASS | подія закрилась; тривалість нижче заявленої смуги (інфо, не дефект: смуга з rev 156b розрахована на n^0.9) |
| Twin Beam на Core Ice ~x2 ліній, Coins <= x1.5 | PASS | виміряно в сесії двох клієнтів |
| 20 нагород Core Ice лише Uncommon-Legendary | PASS (вибірка) | 12 реальних подій + 20000 викликів `CoreIceLogic.roll`; `crackReserved` не працює для спільних блоків, тому 20 повних подій у живу не проганялись |
| Повторний вхід <= 15 хв: відмова, один toast | PASS | `coreIceRest` один раз |
| Профіль v4 завантажується як v5 | PASS | Migrate.luau ~106-111, тестові дані Studio |
| Great Ice: хмарний блок Heartwood | примітка | область Heartwood не побудована (SCAR-05); використано тимчасову runtime-платформу (`Workspace.TempQAPlatform`, не збережена) |

## (b) Rev 158 (клієнт A: усі зони + Heartwood, клієнт B: лише Birch)

| Перевірка | Результат |
|---|---|
| Комета в далекій зоні: падіння бачить лише A | PASS |
| Примусовий Mythic find: банер доходить ДО ОБОХ (рішення власника: rareFind server-wide) | PASS |
| Mythic chase: банер і колона лише для клієнта з зоною | PASS |
| Great Ice лише для клієнта з Heartwood | PASS |
| Розблокування зони для B: наступна подія приходить до B | PASS |
| Core Ice, погода, фестиваль бачать обидва | PASS |
| Реальний hover по boost-чипу | PASS: миша на чип Core Warmth (983,172) показує `BoostTip` "Thaw speed x1.2", зникає після виходу курсору |
| RareBeacon у ще закритій зоні | не перевірено |

## (c) Перезапуск спеків (одна Play-сесія, `catchStop` перед кожним)

| Спек | Результат | Класифікація |
|---|---|---|
| FocusFrame | 27 pass, 12.0 s | OK (раніше 30 s ліміт: середовище) |
| FollowFormation | 10 pass, 2.7 s | OK |
| PetAnim | 15 pass (по тестах, 5.3 s найдовший) | OK; загальний виклик `runTests` перевищує 30 s ліміт QA-виклику, не дефект гри |
| PetAnimAudit | 5 pass (AUD-2 13.2 s) | OK |
| PowerEngine OVH-02-AC2 | FAIL | проблема тесту: `tests/PowerEngine.spec.luau:104-117` чекає 11 відмов 'args', але `Power.RATE=4/BURST=6` (src/server/Systems/Power.luau:34-35) спрацьовує раніше |
| PowerEngine OVH-02-AC7 | FAIL | проблема тесту: `:220-236` читає `a.fields[1]`, а `Analytics.custom` (src/server/Analytics.luau:263-281) конвертує поля в словник `CustomField01..03` |
| CatchEngine CAT-03-AC4 | FAIL | проблема ізоляції тесту: `base = Focus.count()` (~spec:1004) гонка з активними переслідуваннями (допоміжні forceAway/endChases, spec:38-50) |
| Loadouts FOL-06-AC4 | FAIL | застаріле припущення: тест розрахований на 2/с, burst 4, а `Loadouts.RATE=1, BURST=2` (src/server/Systems/Loadouts.luau:37-38) |
| PetMetaEngine TAL-01-AC3 | FAIL | проблема тесту: `tests/PetMetaEngine.spec.luau:134` бере `mosscoat_badger` як collector, але у Config/Talents.luau:112 вона `cooling`; ringRate/coinMult/incomeBoost/catchCoins/incomeMult усі збігаються, лише cap 3600 проти 3603. З `olm_drifter` (collector) cap росте 3600 -> 3900, тобто двигун працює |
| PetMetaEngine rev 90 Vents:76 | FAIL | проблема тесту: stub `block.part = { Size = Vector3.new(5,5,5) }` (spec ~:450) без `GetAttribute`, а `Vents.flags` викликає `part:GetAttribute("Warm")` (src/server/Systems/Vents.luau:76) |

## Знахідки

| ID | Серйозність | Опис | Повтор |
|---|---|---|---|
| F-g | Low | Два трасувальники в локстеп (однакова позиція) на одній лінії не просуваються: утримання лінії 2 с останнім, обидва чекають (CoThawLogic.luau:198-248). Соло та зі зсувом ~2.6 с лінії закриваються | два клієнти, обидва тягнуть спільну лінію синхронно; лінія зависає ~0.6 |
| F-h | Info | 5 тестів застаріли (таблиця вище): оновити лімітери/ключі `fields`/вид таланту/stub-Part | `QA runTests` по спеку |
| F-i | Info | Heartwood не побудовано: Great Ice у Studio вимагає runtime-платформи | `QA greatIce now` без платформи: гравець падає в порожнечу |

## Не перевірено

Gamepad hover; RareBeacon у закритій зоні; 20 повних подій Core Ice у живу (замінено вибіркою); візуальний вердикт (скриншоти не знімались, візуальний субагент не запускався); brittle/mode-key випадки.

## Плани фіч

Закрито: COR-01 (обидва AC доведено). Не закрито: COR-02, COR-03, SCAR-06, OVH-05, HUD-01, EVT-01, OVH-02, CAT-03, FOL-06, TAL-01, SOC-02: або мають незакриті AC (AC на 40000 викидів, симуляції zone 8, візуальні, збої тестів вище), або залежать від незакритих фіч (SCAR-04, SOC-02 і т.д.). `node tools/game-plan.mjs validate`: ok 125 features; `guard`: ok.
