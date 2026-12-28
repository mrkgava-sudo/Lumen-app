# Lumen

Личный минималистичный инструмент для iPhone на iOS 27.0–27.2.1 (Terminus).
Форк [Ping-2o/lara-f2](https://github.com/Ping-2o/lara-f2) (AGPL-3.0), вычищенный до трёх вещей:

1. **Гравитация** (Gravity Lite) — физика иконок на домашнем экране (через RemoteCall в SpringBoard).
2. **Циферблат** — шрифт часов на экране блокировки (`/System/Library/Fonts/Core/ADTNumeric.ttc`).
3. **Шрифты** — системный / курсив / моно (`SFUI.ttf`, `SFUIItalic.ttf`, `SFUIMono.ttf`).

Свой интерфейс (тёмный, янтарный акцент) и свой слой безопасности.

## Поддержка

- iOS/iPadOS **27.0–27.2.1** — весь диапазон, который допускает Terminus: от iPhone 11 до iPhone Duo и iPad.
- Профиль под пару «устройство + сборка» берётся из подписанной базы lara-f2 (кеш, сеть) — офлайн работает кеш; для основной пары `iPhone15,2` / `24B119` (iPhone 14 Pro Max, 27.2) профиль вшит в приложение.
- Пары без профиля и iOS 27.3+ — честное «не поддерживается», кнопки неактивны.

## Безопасность — что важно знать

- **На диске меняются только 4 файла шрифтов** (и только по кнопке «Применить»). Всё остальное (гравитация, RemoteCall, VFS/SBX) живёт в памяти: респринг или перезагрузка возвращают сток.
- Запись шрифта — транзакционная: проверка исходника → адаптация под оси системного шрифта → проверка адаптированного CoreText → бэкап оригинала в `Documents/Fonts/Originals` → журнал (`writing`) → запись → сверка чтением → журнал (`applied`) → респринг.
- Если запись прервалась (приложение убили, телефон перезагрузился), при следующем запуске с активной сессией оригинал возвращается из бэкапа автоматически.
- **Перед удалением приложения верни оригиналы шрифтов** (кнопка «Вернуть оригинал» у каждой цели или «Вернуть всё»). Бэкапы живут в Documents приложения; после удаления приложения вернуть их будет нечем.
- «Аварийный респринг» и «Вернуть всё» всегда на главном экране.

## Сборка

CI: GitHub Actions (`.github/workflows/build.yml` → `scripts/build_ipa.sh`) собирает неподписанный IPA. Подписать и установить — любым сайдлоад-инструментом (как lara-f2/Terminus).

Локально (нужен Mac с Xcode 27):

```
xcodebuild -project lara.xcodeproj -scheme lara -sdk iphoneos -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

## Статус чистки

Удалено из lara-f2: старые экраны (`lara/views/{app,fm,other,tweaks}`), PartyUI, TweakLoader-Swift, darkboard/passcode, zipmgr, VarCleanBridge, локализации zh-*.
Ещё не вычищено (следующий проход): каталоги `TweakLoader/`, `tweaks/`, `OverwriteFiles/` и их таргеты в `lara.xcodeproj`; лишние модули `cyanide_status`/`cyanide_home`; лишние методы `laramgr`.

## Лицензии и кредиты

- Форк основан на **lara-f2** (Ping-2o) и **lara** (rooootdev) — AGPL-3.0.
- **Terminus** (Revealer team: 0xjohnny, ecc521, forcequit, htrowii, weezerOSINT) — GPL-3.0; компоновка с AGPL-3.0 допустима (§13).
- **Cyanide** (kolbicz, zeroxjf) — AGPL-3.0: Gravity Lite (порт Gravity by Julio Verne), font_patcher, RemoteCall-подход.
- Прочее: opa334 (ChOma/XPF/Dopamine), AlfieCG (libgrabkernel2), wh1te4ever, Siguza (libkrw), jailbreak.party (веб-респринг: @neonmodder123, @skadz108) и все, кто указан в `lara/licenses/` и `docs/README_LARA_F2.md`.

Документы: `docs/superpowers/specs/2026-12-28-lumen-design.md` (дизайн), `docs/superpowers/plans/2026-12-28-lumen-plan.md` (план).
