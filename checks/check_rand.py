#!/usr/bin/env python3
"""Determinism guard for Gods LoI SE Remake (P4.6).

Правило (docs/TESTING.md, раздел Determinism): в геймплейных скриптах
запрещены глобальные источники случайности randf()/randf_range()/randi()/
randi_range()/randomize() — только Game.rng.*.

Допустимые места:
  - scripts/autoload/Game.gd (_apply_rng_seed / _cli_seed — точка входа RNG);
  - tests/*.gd (тесты сами создают детерминированные последовательности).

Запуск: python3 check_rand.py  (exit 1 — найдены нарушения).
"""
import re
import sys
from pathlib import Path

_here = Path(__file__).resolve().parent
PROJECT = _here.parent if (_here.parent / "project.godot").is_file() else Path("/home/z/my-project/gods-loi-remake")
# (?<![.\w]) — не ловим методы Game.rng.randf()/.randomize() (P5: Animal гуляет
# через Game.rng — это РАЗРЕШЁННЫЙ путь детерминизма); ловим только глобальные
# randf()/randi_range()/randomize().
PATTERN = re.compile(r"(?<![.\w])(randf|randf_range|randi|randi_range|randomize)\s*\(")
ALLOWED_PARTS = ("scripts/autoload/Game.gd",)
ALLOWED_DIRS = ("tests",)

violations = []
checked = 0
for gd in sorted(PROJECT.rglob("*.gd")):
    rel = gd.relative_to(PROJECT).as_posix()
    checked += 1
    allowed = rel in ALLOWED_PARTS or rel.startswith(ALLOWED_DIRS)
    if allowed:
        continue
    for lineno, line in enumerate(gd.read_text(encoding="utf-8").splitlines(), 1):
        # Комментарии не нарушают детерминизм — упоминаем randf() в тексте правил.
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        if PATTERN.search(line):
            violations.append(f"{rel}:{lineno}: {line.strip()}")

print(f"  проверено .gd файлов: {checked}")
if violations:
    for v in violations:
        print(f"  FAIL {v}")
    print(f"  ИТОГ: {len(violations)} нарушений правила детерминизма")
    sys.exit(1)
print("  OK   randf/randi_range/randomize встречаются только в Game.gd и tests/")
sys.exit(0)
