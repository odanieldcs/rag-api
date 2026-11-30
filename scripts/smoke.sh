#!/usr/bin/env bash
# Manual smoke test. It starts its own API on a dedicated port with
# QDRANT_COLLECTION_NAME=smoke, runs every endpoint and stops the API at the end.
#
#   docker compose up -d
#   npm run -s smoke > smoke-branch.txt
#   npm run -s smoke:diff smoke-main.txt smoke-branch.txt
#
# stdout: normalized output (uuids replaced, texts reduced to their length,
#         LLM answers replaced, decimals rounded to 4 places), meant to be
#         compared between branches.
# stderr: LLM answers, which vary between runs and are checked by eye.
#
# SMOKE_OFFLINE=1 runs only /health and the validation and upload rejection
# cases: no OpenAI calls, and the script itself never touches Qdrant. The API
# still needs Qdrant running to start.
#
# SMOKE_PORT (default 3999) is the port of the API started by the script.

set -euo pipefail

cd "$(dirname "$0")/.."

for cmd in curl jq node; do
	command -v "$cmd" >/dev/null || { echo "smoke: $cmd is required" >&2; exit 1; }
done

COLLECTION="smoke"
PORT="${SMOKE_PORT:-3999}"
API_URL="http://localhost:$PORT"
QUESTION_BODY="$(jq -nc '{question: "What was Nike'"'"'s total revenue in fiscal 2023?"}')"
PDF="sample/NIKE10K2023.pdf"

WORK_DIR="$(mktemp -d)"
API_LOG="$WORK_DIR/api.log"
API_PID=""

cleanup() {
	if [ -n "$API_PID" ]; then
		kill "$API_PID" 2>/dev/null || true
		wait "$API_PID" 2>/dev/null || true
	fi
	rm -rf "$WORK_DIR"
}
trap cleanup EXIT

fail() {
	echo "smoke: $1" >&2
	[ -n "${BODY:-}" ] && printf 'smoke: response body: %s\n' "$BODY" >&2
	# the API log holds the real cause, and cleanup deletes it on exit
	if [ -s "$API_LOG" ]; then
		echo "smoke: last lines of the API log:" >&2
		tail -n 20 "$API_LOG" >&2
	fi
	exit 1
}

# The end marker tells a complete run apart from one that stopped early,
# so two runs that failed at the same point never compare as equivalent.
finish() {
	section "end"
	exit 0
}

# ---------------------------------------------------------------- start the API

if curl -s -o /dev/null "$API_URL/health"; then
	fail "port $PORT is already in use; stop that process or set SMOKE_PORT"
fi

QDRANT_COLLECTION_NAME="$COLLECTION" SERVER_PORT="$PORT" \
	node_modules/.bin/tsx src/index.ts >"$API_LOG" 2>&1 &
API_PID=$!

for attempt in $(seq 1 60); do
	curl -s -o /dev/null "$API_URL/health" && break
	kill -0 "$API_PID" 2>/dev/null || fail "the API exited during startup (is Qdrant running?)"
	[ "$attempt" = 60 ] && fail "the API did not start in 30s"
	sleep 0.5
done

# --------------------------------------------------------------------- helpers

# One normalization for every response, independent of its shape.
JQ_DEFS='
def normalize: walk(
	if type == "string" and test("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$") then "<uuid>"
	elif type == "number" and . != floor then (. * 10000 | round) / 10000
	elif type == "object" then
		(if has("text") then .textLength = (.text | length) | del(.text) else . end)
		| (if (.answer | type) == "string" and .answer != "" then .answer = "<non-empty string>" else . end)
	else . end);
'

section() { printf '\n== %s\n' "$1"; }

# Sets STATUS, CONTENT_TYPE and BODY. The curl result is assigned to a
# variable, so set -e aborts when curl itself fails (for instance, API down).
request() {
	local meta
	meta="$(curl -sS -o "$WORK_DIR/body" -w '%{http_code} %{content_type}' "$@")"
	STATUS="${meta%% *}"
	CONTENT_TYPE="${meta#* }"
	BODY="$(<"$WORK_DIR/body")"
}

post_json() {
	local path="$1" body="$2"
	shift 2
	request -X POST "$API_URL$path" -H 'Content-Type: application/json' -d "$body" "$@"
}

expect_ok() {
	[ "$STATUS" = 200 ] || fail "expected status 200, got $STATUS"
	echo "status: $STATUS"
}

compact() { jq -cS "$JQ_DEFS normalize" <<<"$BODY" 2>/dev/null || printf '%s' "$BODY"; }
pretty() { jq -S "$JQ_DEFS normalize" <<<"$BODY"; }

# ------------------------------------------------------------------ offline part

section "GET /health"
request "$API_URL/health"
echo "status: $STATUS"
echo "body: $BODY"

LONG_QUESTION="$(printf '%*s' 501 '' | tr ' ' a)"
# pairs of: name, request body
CASES=(
	"missing question" '{}'
	"question is not a string" '{"question":123}'
	"question is only spaces" '{"question":"   "}'
	"question with 501 characters" "{\"question\":\"$LONG_QUESTION\"}"
	"topK 0" '{"question":"x","topK":0}'
	"topK 2.5" '{"question":"x","topK":2.5}'
)
for route in /query /rag /rag/stream; do
	section "POST $route validation"
	for ((i = 0; i < ${#CASES[@]}; i += 2)); do
		post_json "$route" "${CASES[i + 1]}"
		echo "$((i / 2 + 1)). ${CASES[i]}: $STATUS $(compact)"
	done
done

section "POST /documents/upload rejections"
request -X POST "$API_URL/documents/upload" -F "note=no file"
echo "no file: $STATUS $(compact)"

printf 'not a pdf\n' >"$WORK_DIR/sample.txt"
request -X POST "$API_URL/documents/upload" -F "file=@$WORK_DIR/sample.txt;type=text/plain"
echo "txt file: $STATUS $(compact)"

if [ "${SMOKE_OFFLINE:-}" = "1" ]; then
	finish
fi

# ------------------------------------------------------------------- online part

# Read Qdrant settings the way the API does: .env, unless already in the environment.
QDRANT_SETTINGS="$(node --env-file-if-exists=.env -p \
	'(process.env.QDRANT_URL || "http://localhost:6333") + "\n" + (process.env.QDRANT_API_KEY || "")' 2>/dev/null)"
QDRANT_URL="${QDRANT_SETTINGS%%$'\n'*}"
QDRANT_API_KEY="${QDRANT_SETTINGS#*$'\n'}"

qdrant() {
	curl -sS -f -X POST "$QDRANT_URL/collections/$COLLECTION/points/$1" \
		-H "api-key: $QDRANT_API_KEY" -H 'Content-Type: application/json' -d "$2"
}

count_points() { qdrant count '{"exact":true}' | jq '.result.count'; }

section "clear collection '$COLLECTION'"
qdrant 'delete?wait=true' '{"filter":{}}' >/dev/null
POINTS="$(count_points)"
echo "points: $POINTS"

section "POST /documents/upload"
request -X POST "$API_URL/documents/upload" -F "file=@$PDF;type=application/pdf"
expect_ok
pretty

CHUNKS="$(jq '.chunksCount' <<<"$BODY")"
POINTS="$(count_points)"
[ "$POINTS" = "$CHUNKS" ] || fail "collection '$COLLECTION' has $POINTS points, but the upload reported $CHUNKS chunks"
echo "points in '$COLLECTION': $POINTS"

section "POST /query"
post_json /query "$QUESTION_BODY"
expect_ok
pretty

section "POST /rag"
post_json /rag "$QUESTION_BODY"
expect_ok
pretty
{ printf '\n[/rag answer]\n'; jq -r '.data.answer' <<<"$BODY"; } >&2

section "POST /rag/stream"
post_json /rag/stream "$QUESTION_BODY" -N
expect_ok
echo "content-type: $CONTENT_TYPE"

BODY="$(jq -Rn '[inputs | select(startswith("data: ")) | .[6:] | fromjson]' <<<"$BODY")"
# event sequence, with consecutive tokens collapsed into a single "token..."
jq -r '
	[.[] | .type // "(no type)" | if . == "token" then "token..." else . end]
	| reduce .[] as $t ([]; if $t == "token..." and .[-1] == $t then . else . + [$t] end)
	| "events: " + join(" -> ")' <<<"$BODY"
jq -S "$JQ_DEFS"' [.[] | select(.type != "token")] | normalize' <<<"$BODY"
{ printf '\n[/rag/stream answer]\n'; jq -r '[.[] | select(.type == "token") | .content] | join("")' <<<"$BODY"; } >&2

finish
