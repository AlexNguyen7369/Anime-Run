#!/usr/bin/env bash
# Runs the headless Blender checks; exits non-zero if any fails. Prints SKIP and exits 0 when no blender binary is
# found (Blender is not always present, so this is not part of tools/lune/offline_suite). See tools/blender/README.md.
#   tools/blender/run_checks.sh            (BLENDER=/path/to/blender to pick the binary)
set -u
BLENDER_SET="${BLENDER:+1}"
if [ -n "$BLENDER_SET" ] && [ "${BLENDER#/}" = "$BLENDER" ] && [ -e "$BLENDER" ]; then
	BLENDER="$PWD/$BLENDER" # a relative path is the caller's, before the cd below
fi
cd "$(dirname "$0")/../.." || exit 1
BLENDER="${BLENDER:-$(command -v blender || command -v Blender || true)}"
if [ -z "$BLENDER" ] || [ ! -f "$BLENDER" ] || [ ! -x "$BLENDER" ]; then
	if [ -n "${BLENDER_SET:-}" ]; then
		echo "[BLENDER_CHECKS] SKIP BLENDER=$BLENDER is not an executable file (a typo?)"
	else
		echo "[BLENDER_CHECKS] SKIP no blender binary found"
	fi
	exit 0
fi
failed=0
run() { # name, then the script and its arguments
	local name="$1"
	shift
	local log code
	log="$(mktemp)"
	"$BLENDER" -b --factory-startup --python-exit-code 1 --python "$@" > "$log" 2>&1
	code=$?
	if [ "$code" -eq 0 ]; then
		echo "[BLENDER_CHECKS] PASS $name"
	else
		failed=$((failed + 1))
		echo "[BLENDER_CHECKS] FAIL $name (exit $code), last lines:"
		tail -n 15 "$log"
	fi
	rm -f "$log"
}
run portrait_outline tools/blender/portrait/test_outline.py
run boss_event_normals tools/blender/build_boss_event.py -- check
run w2_vertex_colours tools/blender/world2/color_test.py
echo "[BLENDER_CHECKS] failed=$failed"
[ "$failed" -eq 0 ]
