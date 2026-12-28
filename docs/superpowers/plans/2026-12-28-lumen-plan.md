# Lumen — план реализации

Дизайн: `docs/superpowers/specs/2026-12-28-lumen-design.md`.
Проект: форк `Ping-2o/lara-f2` (папка Lumen). Проверка сборки: `xcodebuild -project lara.xcodeproj -scheme lara -sdk iphoneos -configuration Debug CODE_SIGNING_ALLOWED=NO build` (на билд-маке Xcode 27.2, iphoneos; проходит).

## Этап 0. Порядок в репозитории — сделано
- [x] Проект создан (клон lara-f2), дизайн и план в `docs/superpowers/`.
- [x] README (RU) написан; старый README lara-f2 перенесён в `docs/README_LARA_F2.md`.

## Этап 1. Свой каркас приложения — сделано
- [x] `lara/views/lumen/LumenTheme.swift`, `LumenComponents.swift`.
- [x] `lara/views/lumen/LumenApp.swift` — новая точка входа (инициализация профиля/offsets, lifecycle: inactive/background → suspendForBackground под bg-task, active → handleSceneBecameActive, willTerminate → terminateForLifecycle, фикс пикера, String: Error, глобалы).
- [x] Удалён `lara/lara.swift`.

## Этап 2. Сервисы — сделано
- [x] `ProfileService.swift`: `hw.machine`/`kern.osversion`/`kern.version`; вшитый профиль `iPhone15,2/24B119` (ресурс `Resources/profile-iphone15.2-24b119.signed.json`) кладётся в кеш `lara_profile_cached_path`; `lara_profile_supported`, `lara_profile_init`, `lara_profile_ready`, `lara_profile_selected_source`; отказ для 27.3+ и пар без профиля.
- [x] `TweakJournal.swift`: `Documents/lumen_journal.json`, стадии `writing`/`applied`.
- [x] `FontTweak.swift`: 4 цели, адаптация `cy_fontpatch_adapt_file`, проверка CoreText адаптированного, бэкап (один раз), запись `lara_overwritefile`, сверка чтением, откат, `restoreAll`, превью через CoreText.
- [x] `GravityTweak.swift`: `ch_gravity_apply_ex/stop/explosion` через `LumenRuntime.runSpringBoard`; параметры в UserDefaults.
- [x] `LumenModel.swift`: поддержка, `startOrContinue` (run → vfsinit → sbxescape → rcinit), `afterSessionReady` (getpid, подтверждение/откат журнала), `emergencyRespring`, `restoreEverything`, `onForeground`.

## Этап 3. Экран — сделано (первая версия)
- [x] `LumenHomeView.swift` (шапка, сессия, три карточки, полоса безопасности, подтверждения, импорт файлов), `LumenJournalView.swift`.
- [x] Превью часов выбранным шрифтом (TimelineView + CoreText family).
- [x] Своя заставка респринга (`LumenRespringOverlay` поверх `respringview`).
- [x] Плашки риска (циферблат «безопасно», шрифты «повышенный риск»).

## Этап 4. Чистка — частично
Сделано:
- [x] Перенесено в `lumen/`: `LumenRuntime.swift` (свой runSpringBoard, без PartyUI), `LumenCBindings.swift` (silgen для fontpatch), `LumenRespring.swift`.
- [x] Удалены каталоги: `lara/views/app`, `lara/views/fm`, `lara/views/other`, `lara/views/tweaks`, `lara/PartyUI`, `lara/classes/tweaks`, `lara/zh-Hans.lproj`, `lara/zh-Hant.lproj`.
- [x] Удалены файлы: `lara/classes/zipmgr.swift`, `VarCleanBridge.m`, `TweakLoader.m/.h`; почищен `lara-Bridging-Header.h`.
- [x] `Info.plist`: имя `Lumen`, локализации ru/en; bundle id `com.lumen.toolbox`; version 1.0; иконка сгенерирована.

Осталось (следующий проход):
- [ ] Удалить `TweakLoader/`, `tweaks/`, `OverwriteFiles/` и их таргеты/ресурсы в `lara.xcodeproj/project.pbxproj` (TweakCore, TweakUI, SnowTweak, IconBounceTweak, CylinderTweak, materialrecipe-ресурсы, зависимости).
- [ ] Вычистить `cyanide_status` (оставить font_patcher, CYRemoteCompat, themer, файл с `cy_stop_all_status_overlays`/`cy_fontpatch_adapt_file`; остальное удалить) и `cyanide_home` (оставить CHGravityLite, CHRemote, CHInternal, CHViewWalk, CHome).
- [ ] Удалить `lara/classes/cylinder`, `fluidity`, `cyanide_tools`; урезать `laramgr` и строки локализации.

## Этап 5. Сборка и устройство — ждёт
- [ ] Создать репозиторий на GitHub пользователя (приватный), запушить → GitHub Actions соберёт IPA.
- [ ] Привести `build.yml`/`ipabuild.sh` к артефакту `lumen.ipa`.
- [ ] Проверить на устройстве по чек-листу дизайна (эксплойт, гравитация, циферблат, шрифты, откат, «вернуть всё»).

## Этап 6. Документация — сделано частично
- [x] README (RU) с правилом «верни оригиналы перед удалением приложения».
- [ ] После чистки — обновить раздел «Статус чистки» и кредиты.
