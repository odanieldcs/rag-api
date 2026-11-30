#!/usr/bin/env bash
# Compares two smoke outputs line by line.
#
#   npm run -s smoke:diff smoke-main.txt smoke-branch.txt
#
# Text must be identical. Numbers may differ by less than SMOKE_TOLERANCE
# (default 0.001): OpenAI embeddings are not bit-for-bit identical between
# calls, so scores drift slightly. Integers (counts, pages, chunk indexes)
# differ by at least 1, so the tolerance never hides a change to them.
# Lines that differ only within the tolerance are listed as noise.
#
# Two chunks with near-tied scores can still swap places in the top results.
# That shows up as a difference in chunkIndex and page, to be checked by eye.
#
# Both outputs must end with the "== end" marker written by smoke.sh, so two
# runs that stopped at the same point never compare as equivalent.

set -euo pipefail

[ $# -eq 2 ] || { echo "usage: smoke-diff.sh <expected> <actual>" >&2; exit 2; }

for f in "$1" "$2"; do
	[ -f "$f" ] || { echo "smoke-diff: $f not found" >&2; exit 2; }
	[ "$(tail -n 1 "$f")" = "== end" ] || { echo "smoke-diff: $f is incomplete (the smoke run stopped early)" >&2; exit 1; }
done

if [ "$(wc -l <"$1")" != "$(wc -l <"$2")" ]; then
	echo "smoke-diff: line counts differ" >&2
	diff "$1" "$2" || true
	exit 1
fi

awk -v tolerance="${SMOKE_TOLERANCE:-0.001}" '
	# Splits a line into its numbers (nums[1..n]) and the text around them,
	# with every number replaced by "#". Returns the text.
	function split_numbers(line, nums,    text, n) {
		text = ""; n = 0
		while (match(line, /-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?/)) {
			nums[++n] = substr(line, RSTART, RLENGTH)
			text = text substr(line, 1, RSTART - 1) "#"
			line = substr(line, RSTART + RLENGTH)
		}
		nums[0] = n
		return text line
	}
	function within_tolerance(a, b,    ta, tb, na, nb, i, delta) {
		ta = split_numbers(a, na); tb = split_numbers(b, nb)
		if (ta != tb) return 0
		for (i = 1; i <= na[0]; i++) {
			delta = na[i] - nb[i]; if (delta < 0) delta = -delta
			if (delta >= tolerance) return 0
		}
		return 1
	}
	NR == FNR { expected[FNR] = $0; next }
	$0 == expected[FNR] { next }
	within_tolerance(expected[FNR], $0) { printf "noise  line %d: %s\n", FNR, $0; next }
	{ printf "DIFF   line %d:\n  - %s\n  + %s\n", FNR, expected[FNR], $0; failed = 1 }
	END {
		if (failed) exit 1
		print "smoke-diff: equivalent"
	}
' "$1" "$2"
