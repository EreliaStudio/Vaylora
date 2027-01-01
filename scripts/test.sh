#!/usr/bin/env bash
# Full Vaylora headless validation: import, content tests, creator tests, starter pack validation,
# and addon-generic check (no Vaylora imports inside addons/voxel_framework).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
LOG_DIR="${LOG_DIR:-/tmp/opencode}"
mkdir -p "$LOG_DIR"

if [[ ! -x "$GODOT" ]] && ! command -v "$GODOT" >/dev/null 2>&1; then
  echo "Godot binary not found. Set GODOT=/path/to/godot." >&2
  exit 2
fi

echo "== Addon generic check (Vaylora must not be imported by addons/voxel_framework)"
if grep -rnE "res://game/|VayloraContent|VayloraDefs|VayloraPages|VayloraFormPage|VayloraPreviews|VayloraCreator" "$ROOT/addons/voxel_framework" --include='*.gd' > "$LOG_DIR/vaylora_addon_generic.log" 2>&1; then
  cat "$LOG_DIR/vaylora_addon_generic.log" >&2
  echo "Vaylora references found inside the generic framework addon." >&2
  exit 1
fi
echo "ok"

echo "== Import project resources"
if ! "$GODOT" --headless --path "$ROOT" --import > "$LOG_DIR/vaylora_import.log" 2>&1; then
  timeout 90 "$GODOT" --headless --path "$ROOT" --import > "$LOG_DIR/vaylora_import.log" 2>&1 || true
fi
grep -nE "SCRIPT ERROR|Parse Error" "$LOG_DIR/vaylora_import.log" && { echo "Import reported script errors." >&2; exit 1; } || true

echo "== Vaylora content tests (types, seeds, validators, builders, persistence)"
"$GODOT" --headless --path "$ROOT" -s tests/content_test.gd > "$LOG_DIR/vaylora_content.log" 2>&1 || {
  grep -nE "FAIL|SCRIPT ERROR|ERROR:" -A3 "$LOG_DIR/vaylora_content.log" | head -80 >&2
  exit 1
}
grep -E "\[content\] (RESULT|PASS|FAIL)" "$LOG_DIR/vaylora_content.log"

echo "== Vaylora creator tests (hub, grouped navigation, content browser, forms, Feat Board graph, 9-team editor, prefab picker, CRUD)"
"$GODOT" --headless --path "$ROOT" -s tests/creator_test.gd > "$LOG_DIR/vaylora_creator.log" 2>&1 || {
  grep -nE "FAIL|SCRIPT ERROR|ERROR:" -A3 "$LOG_DIR/vaylora_creator.log" | head -80 >&2
  exit 1
}
grep -E "\[creator\] (RESULT|PASS|FAIL)" "$LOG_DIR/vaylora_creator.log"

echo "== Starter pack validation"
"$GODOT" --headless --path "$ROOT" -s tools/validate.gd > "$LOG_DIR/vaylora_validate.log" 2>&1 || {
  cat "$LOG_DIR/vaylora_validate.log" >&2
  exit 1
}
sed -n '/^{/,$p' "$LOG_DIR/vaylora_validate.log"

echo "== Main scene smoke (headless, few frames)"
timeout 30 "$GODOT" --headless --path "$ROOT" --quit-after 6 > "$LOG_DIR/vaylora_main.log" 2>&1 || true
if grep -nE "SCRIPT ERROR|Parse Error" "$LOG_DIR/vaylora_main.log"; then
  echo "Main scene reported script errors." >&2
  exit 1
fi
echo "ok"

echo "All checks passed."
