#!/usr/bin/env bash
# Does quorum-models hand adapters the right model, and does --check notice a dead one?
#
# On 2026-12-25 the OpenRouter adapter's default model had been withdrawn -- HTTP 404 on every
# call -- while all 16 suites here were green, because nothing in the repo looked at a model
# id. This is that missing test. The vendors are stubbed: no network, credentials or quota.
#
#   ./tests/test-models.sh

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
QM="$REPO/scripts/quorum-models"
TABLE="$REPO/reference/models.tsv"
pass=0; fail=0

check() { # check <description> <condition-result>
  if [ "$2" = 0 ]; then printf '  ok    %s\n' "$1"; pass=$((pass+1))
  else printf '  FAIL  %s\n' "$1"; fail=$((fail+1)); fi
}
is() { [ "$1" = "$2" ] && echo 0 || echo 1; }
has() { printf '%s' "$1" | grep -qE -- "$2" && echo 0 || echo 1; }

command -v jq >/dev/null 2>&1 || { echo "SKIP: jq not installed"; exit 0; }

echo "quorum-models resolves and checks model pins"

# Stop if mktemp fails. An empty $WORK makes $STUB "/bin", and the stubs below would be aimed
# at the real one -- measured in a sandbox that denies the default temp dir. The explicit
# template is what makes macOS mktemp honour $TMPDIR at all.
WORK=$(mktemp -d "${TMPDIR:-/tmp}/quorum-models.XXXXXX") || { echo "  FAIL  no temp dir"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
STUB="$WORK/bin"; mkdir -p "$STUB"
ln -s "$(command -v jq)" "$STUB/jq"
# env -i: a contributor's own QUORUM_*_MODEL override must not decide this test.
run() { env -i HOME="$WORK" TMPDIR="$WORK" PATH="$STUB:/usr/bin:/bin" "$@"; }

row() { awk -F'\t' -v p="$1" -v t="$2" -v c="$3" '$1==p && $2==t {print $c}' "$TABLE"; }

# --- get --------------------------------------------------------------------------------
got=$(run "$QM" get codex consult model)
check "get returns the table's model ($got)" "$([ -n "$got" ] && is "$got" "$(row codex consult 3)" || echo 1)"
got=$(run "$QM" get codex delegate effort)
check "get returns the table's effort ($got)" "$([ -n "$got" ] && is "$got" "$(row codex delegate 4)" || echo 1)"

got=$(run env QUORUM_CLAUDE_ALT_MODEL=some-model "$QM" get claude-alt delegate model)
check "QUORUM_CLAUDE_ALT_MODEL overrides, hyphen mapped to underscore" "$(is "$got" some-model)"

out=$(run env QUORUM_CODEX_MODEL=mine "$QM" 2>&1)
check "the table says when an override is in effect" "$(has "$out" 'codex .*mine .*QUORUM_CODEX_MODEL')"

# Z.AI answers HTTP 200 to effort "bogus", so a typo has to be caught before it is sent.
out=$(run env QUORUM_GLM_EFFORT=hgih "$QM" get glm consult effort 2>/dev/null); rc=$?
check "a misspelled effort is refused, with nothing on stdout" "$([ "$rc" -eq 2 ] && [ -z "$out" ] && echo 0 || echo 1)"

out=$(run "$QM" get nosuch consult model 2>/dev/null); rc=$?
check "an unknown provider fails with nothing on stdout" "$([ "$rc" -eq 2 ] && [ -z "$out" ] && echo 0 || echo 1)"

# A blank cell must not reach a vendor as `--model ""` with a clean exit status.
mkdir -p "$WORK/alt/scripts" "$WORK/alt/reference"; cp "$QM" "$WORK/alt/scripts/"
printf 'codex\tconsult\t\thigh\n' > "$WORK/alt/reference/models.tsv"
out=$(run "$WORK/alt/scripts/quorum-models" get codex consult model 2>/dev/null); rc=$?
check "a blank model cell is refused" "$([ "$rc" -eq 2 ] && [ -z "$out" ] && echo 0 || echo 1)"
out=$(run env QUORUM_CODEX_EFFORT=high "$WORK/alt/scripts/quorum-models" get codex consult model 2>/dev/null); rc=$?
check "...and an effort override does not hide it" "$([ "$rc" -eq 2 ] && [ -z "$out" ] && echo 0 || echo 1)"

ln -s "$QM" "$WORK/linked"
got=$(run "$WORK/linked" get codex consult model)
check "works through a symlink, which is how install.sh deploys it" "$([ -n "$got" ] && is "$got" "$(row codex consult 3)" || echo 1)"

# --- the owner's decision: high to consult and verify, medium to delegate ------------------
bad=$(awk -F'\t' '/^#/||NF<4{next} {w=($2=="delegate")?"medium":"high"; if($4!=w) print $1"/"$2"="$4}' "$TABLE")
check "every tier follows the high/medium split ${bad:+(off: $bad)}" "$(is "$bad" "")"

# --- adapters and table agree, in both directions ------------------------------------------
# Comment lines are dropped first: a commented-out lookup is not a lookup.
asked=$(cat "$REPO"/agents/*.md "$REPO"/skills/*/SKILL.md | grep -v '^[[:space:]]*#' \
        | grep -oE 'quorum-models get [a-z-]+ [a-z]+ (model|effort)' | sort -u)
missing=""
while read -r _ _ p t f; do
  run "$QM" get "$p" "$t" "$f" >/dev/null 2>&1 || missing="$missing $p/$t/$f"
done <<< "$asked"
check "every pin an adapter asks for exists ${missing:+(missing:$missing)}" "$([ -n "$asked" ] && is "$missing" "" || echo 1)"
unused=""
while IFS=$'\t' read -r p t _; do
  case "$p" in ''|'#'*) continue ;; esac
  grep -v '^[[:space:]]*#' "$REPO/agents/$p-agent.md" | grep "quorum-models get $p $t model" >/dev/null || unused="$unused $p/$t"
done < "$TABLE"
check "every pin in the table is read by its adapter ${unused:+(unread:$unused)}" "$(is "$unused" "")"

# --- --check ----------------------------------------------------------------------------
stubs() { # stubs <codex slug> <agy id> <openrouter id> <glm answering model>
  printf '#!/bin/sh\necho '\''{"models":[{"slug":"%s"}]}'\''\n' "$1" > "$STUB/codex"
  printf '#!/bin/sh\nprintf "Fetching available models...\\n%s\\tLabel\\n"\n' "$2" > "$STUB/agy"
  cat > "$STUB/curl" <<STUBEOF
#!/bin/sh
case "\$*" in
  *openrouter*) echo '{"data":[{"id":"$3","expiration_date":null}]}' ;;
  *) echo '{"model":"$4","content":[]}' ;;
esac
STUBEOF
  chmod +x "$STUB/codex" "$STUB/agy" "$STUB/curl"
}
C=$(row codex consult 3); A="$(row antigravity consult 3)-$(row antigravity consult 4)"
O=$(row openrouter consult 3); G=$(row glm consult 3)

# Unreachable FIRST, with curl stubbed to fail, so no case here can touch the network.
printf '#!/bin/sh\nexit 6\n' > "$STUB/curl"; chmod +x "$STUB/curl"
out=$(run env Z_AI_API_KEY=stub "$QM" --check 2>&1); rc=$?
check "nothing reachable -> non-zero: checking nothing is not a pass" \
  "$([ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'no pins were checked' && echo 0 || echo 1)"

stubs "$C" "$A" "$O" "$G"
out=$(run env Z_AI_API_KEY=stub "$QM" --check 2>&1); rc=$?
check "all pins served -> exit 0" "$(is "$rc" 0)"
check "all pins served -> nothing GONE or SWAPPED" "$([ "$(has "$out" 'GONE|SWAPPED')" = 1 ] && echo 0 || echo 1)"
check "an unchecked provider is named, not dropped" "$(has "$out" 'NOT CHECKED.*claude-alt')"

gone() { # gone <provider>
  out=$(run env Z_AI_API_KEY=stub "$QM" --check 2>&1); rc=$?
  check "$1 pin withdrawn -> non-zero and named GONE" \
    "$([ "$rc" -ne 0 ] && printf '%s' "$out" | grep -qE "GONE.*$1" && echo 0 || echo 1)"
}
stubs other "$A" "$O" "$G";      gone codex
stubs "$C" other "$O" "$G";      gone antigravity
stubs "$C" "$A" other/x "$G";    gone openrouter
# A prefix is not a match: `gpt-6-astra-mini` is no evidence that `gpt-6-astra` is served.
stubs "$C-mini" "$A" "$O" "$G";  gone codex

# Z.AI has answered a retired id with a different model at HTTP 200. A listing cannot show it.
stubs "$C" "$A" "$O" "$G-flash"
out=$(run env Z_AI_API_KEY=stub "$QM" --check 2>&1); rc=$?
check "a different model answering -> non-zero and SWAPPED" \
  "$([ "$rc" -ne 0 ] && printf '%s' "$out" | grep -qE "SWAPPED.*glm.*$G-flash" && echo 0 || echo 1)"

# Z.AI has put its code in .error.code and in the message. Either way the pin is dead.
for body in '{"error":{"code":"1214","message":"modelCode: does not exist"}}' \
            '{"error":{"message":"[1211][Unknown Model, please check the model code.]"}}'; do
  stubs "$C" "$A" "$O" "$G"
  printf '#!/bin/sh\ncase "$*" in *openrouter*) echo '\''{"data":[{"id":"%s"}]}'\'' ;; *) echo '\''%s'\'' ;; esac\n' "$O" "$body" > "$STUB/curl"
  gone glm
done

# A match early in a long list: the shape that SIGPIPE under pipefail once turned into GONE.
stubs "$C" "$A" "$O" "$G"
{ printf '#!/bin/sh\necho "%s"\n' "$A"; printf 'i=0; while [ $i -lt 9000 ]; do echo "some-other-model-id-$i"; i=$((i+1)); done\n'; } > "$STUB/agy"
out=$(run env Z_AI_API_KEY=stub "$QM" --check 2>&1)
check "a match at the top of a 9,000-line list still counts" "$(has "$out" "OK.*antigravity")"

# A failed listing prints words. They are not a list the pin is missing from.
stubs "$C" "$A" "$O" "$G"; printf '#!/bin/sh\necho Unauthorized; exit 1\n' > "$STUB/agy"
out=$(run env Z_AI_API_KEY=stub "$QM" --check 2>&1)
check "a listing that failed is NOT CHECKED, never GONE" \
  "$([ "$(has "$out" 'GONE')" = 1 ] && [ "$(has "$out" 'NOT CHECKED.*antigravity')" = 0 ] && echo 0 || echo 1)"

# An outage is not a withdrawal. Reporting it as GONE sends someone to edit a correct pin.
stubs "$C" "$A" "$O" "$G"; printf '#!/bin/sh\nexit 6\n' > "$STUB/curl"
out=$(run env Z_AI_API_KEY=stub "$QM" --check 2>&1)
check "an unreachable vendor is NOT CHECKED, never GONE" \
  "$([ "$(has "$out" 'GONE')" = 1 ] && [ "$(has "$out" 'NOT CHECKED.*openrouter')" = 0 ] && echo 0 || echo 1)"

echo
printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
