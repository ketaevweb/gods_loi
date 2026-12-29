# Gods: Lands of Infinity SE — Remake (fan project)

Фан-ремейк RPG **Gods: Lands of Infinity Special Edition (2006–2007)** на
Godot 4.7.2. Не для коммерции: название, лор и внешность оригинала защищены
авторским правом — в проекте используются плейсхолдеры и тексты «по мотивам»
официального мануала. P10: интерфейс на русском (переключатель EN/RU в
Options, по умолчанию «Русский»).

## Запуск из редактора

1. Открыть `project.godot` в Godot 4.7.2 → дождаться импорта → F5.
2. New Game → интро → замок. Управление: WASD/мышь/E-интеракция,
   Esc — меню, I — инвентарь, Alt+I/Q/J/W/M/C/F — окна, F1 — справка.

## Экспорт (собранные билды)

```bash
godot --headless --export-release "Linux" dist/gods_loi_linux.x86_64
godot --headless --export-release "Windows Desktop" dist/gods_loi_windows.exe
```

Готовые бинарники: `dist/gods_loi_linux.x86_64` (74 МБ, embedded pck) и
`dist/gods_loi_windows.exe`; архивы `dist/gods_loi_linux.zip` /
`dist/gods_loi_windows.zip`.

## Тесты

```bash
godot --headless res://tests/TestRunner.tscn                      # 202/202
godot --headless res://tests/TestRunner.tscn -- --seed=777        # 203/203 (CLI-seed)
godot --headless res://tests/PlaytestRunner.tscn -- --scenario=p5 # ...p9
```

## Документация

`docs/STATUS.md` — состояние этапов P1–P10; `docs/LOCALIZATION.md` — как
устроена локализация; `docs/BALANCE.md` — калибровка и баланс; `docs/TESTING.md` —
как гонять тесты; `docs/ACCEPTANCE.md` — чеклисты ручной приёмки.
