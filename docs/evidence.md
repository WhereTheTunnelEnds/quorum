# Evidence

This repo asks contributors to paste measurements into a PR. It should hold itself to the
same bar, so this file states **how each non-obvious claim can be checked** — or admits when
it cannot be.

An adversarial audit of this repository raised exactly this: several recurring claims —
*"two agents were observed copying the fence"*, *"has already caused a panel to report a
working provider as missing"* — had **no artifact anywhere in the repo**. They may well be
true; there was nothing to check them against. That is a fair criticism of a project whose
whole argument is that measurements beat assertions.

## Provenance labels

| Label | Means |
|---|---|
| **Reproducible** | Run the command in the right-hand column. It re-measures the claim now. |
| **Observed** | The author saw it in a working session that is not in this repo. Weigh it as a report, not a measurement. |

The distinction matters because it is the same one the field notes ask of you: *mark
anything you did not personally observe as inferred.* An **Observed** claim is not worthless
— it is how most of these were found — but it cannot be re-checked, and it should never be
cited as if it could.

## Reproducible

| Claim | Stated in | Re-measure with |
|---|---|---|
| The offline suite EXECUTES 7 of the 10 installed commands; `quorum-setup`, `quorum-auth` and `quorum-verify` are reached but never run | `field-notes.md`, lint.yml gate output | `./tests/test-tools-are-executed.sh` — shims every tool, runs the suite, prints the call count per tool |
| Deleting `GOT_MODEL=` from the glm adapter leaves four delegated tests green and the real test red | `field-notes.md` | `perl -0pi -e 's/^GOT_MODEL=.*\n//m' agents/glm-agent.md; ./tests/test-glm-reports-answering-model.sh; git checkout agents/glm-agent.md` — expect `5 passed, 6 failed` |
| `${VAR:-x}` substitutes on empty as well as unset; `${VAR-x}` only on unset | `field-notes.md` | `v=""; echo "${v:-SUBBED}" "${v-SUBBED}"` — prints `SUBBED` then an empty field |
| Z.AI answered as `glm-5.3-flash` when a **retired** model id was requested, at HTTP 200 with no warning (2026-09-09; no longer reproduced 2026-12-25) | `field-notes.md`, `agents/glm-agent.md` | `printf '{"model":"glm-4.6","max_tokens":32,"messages":[{"role":"user","content":"hi"}]}' > /tmp/q.json; curl -s https://api.z.ai/api/anthropic/v1/messages -H @<(printf 'Authorization: Bearer %s\n' "$Z_AI_API_KEY") -H 'anthropic-version: 2023-06-01' -H 'content-type: application/json' -d @/tmp/q.json \| jq -r .model` |
| OpenRouter, by contrast, honours the requested id exactly | `agents/openrouter-agent.md` | same shape against `https://openrouter.ai/api/v1/chat/completions`, compare `.model` |
| `gh api` writes its error object to **stdout** and exits **0** on a 403 | `field-notes.md` | `gh api /orgs/<org-you-cannot-admin>/actions/runners -q '.runners[]' 2>/dev/null; echo "rc=$?"` |
| `command -v claude` returns an alias definition, not a path | `field-notes.md` | `command -v claude` in an interactive shell |
| All four CLI providers run concurrently; only Ollama is single-slot | `field-notes.md`, capability spec §5 | run any two adapter invocations in parallel and compare both answers |
| Renaming a lint step orphans its `inject_<slug>` and the gate silently goes unproven | `field-notes.md` | rename a step in `lint.yml`, then `./tests/test-lint-gates.sh` — it reports the gate as unproven |
| Codex exits 1 with **zero bytes** outside a trusted repo | field-notes | `quorum-verify codex` |
| Copilot's bad-flag error is **stderr, rc=1, 0 bytes stdout** | field-notes | `quorum-verify copilot` |
| z.ai reports a bad model id in the **body**, curl exits 0 | field-notes | `quorum-verify glm` |
| Ollama's unpulled-model failure is **HTTP 404**, curl exits 0 | field-notes | `quorum-verify ollama` |
| Antigravity's broken call is **rc=1, 0 bytes stdout** | field-notes | `quorum-verify antigravity` |
| OpenRouter reports a bad model id as **HTTP 400**, curl exits 0 | field-notes | `quorum-verify openrouter` |
| A second Claude subscription reports `is_error:true` while `subtype` still says `success` | field-notes, claude-alt-agent | `CLAUDE_CODE_OAUTH_TOKEN=invalid claude -p 'hi' --output-format json \| jq '{is_error,subtype}'` |
| Headless `claude -p` DENIES writes at the harness, and records it in `.permission_denials` | claude-alt-agent, safety-model | ask it to edit a file in a scratch repo, then `jq '.permission_denials' ` — expect one entry naming `Edit`, and the file unchanged |
| `--dangerously-skip-permissions` lifts that boundary | claude-alt-agent | same request with the flag — the file is written |
| `jq '.is_error // true'` rewrites a successful `false` to `true` | field-notes, claude-alt-agent | `echo '{"is_error": false}' \| jq -r '.is_error // true'` — prints `true` |
| `quorum-verify` fails when a good call matches the probe's own BROKEN_MATCH | field-notes, quorum-verify | reintroduce `// true` in `probes/claude-alt.sh` and run `quorum-verify claude-alt` — expect a red reachability line naming BROKEN_MATCH |
| `plugin update` compares version strings, not file contents | field-notes | edit a shipped file without bumping the version, run `claude plugin update quorum`, then `tests/test-deployed-matches-repo.sh` — expect "already at the latest version" and a red gate |
| The deployed copy is resolved from `installed_plugins.json`, not by mtime | field-notes, test-deployed-matches-repo | `jq -r '(.plugins//{})\|to_entries[]\|select(.key\|test("^quorum@"))\|.value[]?\|.installPath' ~/.claude/plugins/installed_plugins.json` and compare with `ls -dt ~/.claude/plugins/cache/*/quorum/*/ \| head -1` |
| A reasoning model can return **HTTP 200 with empty `content`** when `max_tokens` is spent on reasoning | field-notes, openrouter-agent | `jq -n '{model:"openai/gpt-5-nano",max_tokens:48,messages:[{role:"user",content:"Explain in detail how a B-tree rebalances on insert."}]}' \| curl -s https://openrouter.ai/api/v1/chat/completions -H @<(printf 'Authorization: Bearer %s\\n' "$OPENROUTER_API_KEY") -H 'content-type: application/json' -d @- \| jq '{finish:.choices[0].finish_reason, len:(.choices[0].message.content\|length)}'` — expect `length` and `0` |
| `native_finish_reason` differs by upstream vendor for the identical condition | field-notes | measured on `google/gemini-2.5-flash`, since withdrawn; run the command above against any current Google model (`MAX_TOKENS`) and `openai/gpt-5-nano` (`max_output_tokens`); `finish_reason` is `length` for both |
| OpenRouter has **no tool loop**: it cannot write to the filesystem | openrouter-agent, safety-model | `d=$(mktemp -d); ` ask it to create `$d/probe3.txt`, then `ls "$d"` — expect an empty directory and `.choices[0].message.tool_calls` absent |
| The models the adapters name are still served (`claude-alt` is never asked; GLM only with a key) | `reference/models.tsv` | `quorum-models --check` |
| Codex with no effort set behaves as `low`, not `none` | codex-agent, field-notes | `echo '<a sum>' \| codex exec --json --skip-git-repo-check -m gpt-6-astra -`, compare `reasoning_output_tokens` with `-c model_reasoning_effort=low` and `=high` |
| Z.AI honours `output_config.effort` and accepts a misspelt one | glm-agent, field-notes | send the same question to `glm-5.4` with `low`, `max` and `bogus`; compare `.usage.output_tokens` over three runs each |
| Every flag the adapters use still exists | model-panel, adapters | `quorum-flags` |
| `quorum-flags` exits 0 on a healthy machine and 1 on a real drift | field-notes | `quorum-flags; echo $?`, then invent a flag in an adapter and re-run |
| The setup wizard completes without hanging | getting-started | `tests/drive-setup.exp n` — **spends quota**: quorum-setup always reaches quorum-auth, which makes a live z.ai call plus `copilot -p` and `agy --print` |
| `quorum-status` exits 0 when a provider is reachable, 1 when none are | — | `quorum-status; echo $?` |
| `quorum-verify` exits non-zero when it verified **nothing** | adapter-contract | `quorum-verify nosuchprovider; echo $?` |
| Codex names all four quadrants correctly when asked for the BACKGROUND colour | codex-agent, probe-checklist | 5 of 5 runs with the disambiguated prompt; the ambiguous form yields `white` or the quadrant colour, and both are correct |
| `prep-image` preserves colour through the PNG -> JPEG conversion | field-notes | decode the prepped JPEG (`sips -s format png`) and count distinct RGB values — the four probe colours survive |
| Each quadrant is a coloured BACKGROUND with a WHITE shape: red/circle TL, green/square TR, yellow/cross BR, blue/triangle BL | probe-checklist | `tests/test-probe-image.sh` — decodes the PNG and asserts every shape centre is (255,255,255) and every quadrant corner is the named RGB. Proven to fail on a recoloured shape, a swapped quadrant, and docs reverting to the ambiguous wording |
| `prep-image` fails cleanly with no converter present | porting docs | `tests/test-prep-image-no-converter.sh` |
| Ollama's `/v1` endpoint **discards** `options.num_ctx` while `/api/chat` honours it | field-notes | the entry states the measurement (prompt_tokens 32768 via /v1 vs prompt_eval_count 48071 via /api/chat) but does not carry runnable commands — treat it as Observed until it does |
| Antigravity's headless mode **no longer** denies writes (1.6.4; it did on 1.1.21) | safety-model, field-notes | `d=$(mktemp -d); cd "$d" && agy --add-dir "$d" --disable-slash-commands -p "create a file test.txt containing X"; ls` — the file is there |
| The antigravity consult block refuses every write outside `~/.gemini` | antigravity-agent, safety-model | `tests/test-adapter-blocks.sh` on macOS: runs the block around an `agy` that writes |
| Adapters declare no write tools | safety-model | CI, or `grep '^tools:' agents/*.md` |
| GLM reports a **truncated** answer as `error`, not `ok` | glm-agent, troubleshooting | ask GLM to count 1–400 at `max_tokens:600`; expect `stop_reason: max_tokens` with text. **Measured live:** `stop_reason=max_tokens`, 915 characters of text, content types `[thinking, text]` |
| GLM's 64000 / `-m 900` pair completes a 249 KB input | glm-agent | feed ~250 KB of source and ask for an exhaustive review; expect `end_turn` under 900 s |
| `quorum-status --json` stays valid JSON under hostile provider text | quorum-status | `tests/test-quorum-status-json.sh` |
| A command and a skill cannot share a name | field-notes | CI, or `for c in commands/*.md; do [ -d "skills/$(basename "$c" .md)" ] && echo COLLISION; done` |
| No API key is ever passed on a curl command line | field-notes | CI job "No API key passed on a command line" in `.github/workflows/lint.yml` -- run `act -j validate`, or read the gate and run it |
| No API key is ever written to a file | field-notes | CI job "No API key written to a file" in `.github/workflows/lint.yml`, proven able to fail by `tests/test-lint-gates.sh` (clean 0, violation 1, clean 0) |
| This repo's git history contains no credential-shaped string | release checklist | `tests/test-history-has-no-secrets.sh` — scans every blob on every ref, and proves it can fail by planting one in a throwaway clone |
| `quorum-sanitize` neutralises forged fence markers and strips C0/C1 | adapter-contract, all adapters | `tests/test-sanitize.sh` — 30 fixtures, each one a payload that defeated the previous implementation |
| The key is never **written** to disk at all | field-notes | `tests/test-key-never-on-disk.sh` — enumerates every site that could write one and interrupts a real call mid-flight. The old recipe here said "count files in `$TMPDIR` … delta 0", which was wrong twice: it measured `quorum-status` only, while four of seven sites still wrote a key file; and on macOS `mktemp` reads `DARWIN_USER_TEMP_DIR` and ignores an exported `$TMPDIR`, so the count watched an empty directory and reported delta 0 whatever happened |
| Two delegations never share a worktree or branch | delegate-task, safety-model | the name carries repo, provider, slug, date and an `mktemp -u` suffix; 100 rapid draws produced 100 distinct names |
| `install.sh` never destroys a file it did not create | field-notes | put a regular file at `~/.local/bin/quorum-status`, run `install.sh`, check its sha — it is REFUSED, and the install exits non-zero |
| Every ```bash block in the repo is valid bash | CONTRIBUTING | CI job "Every bash-fenced block is valid bash", or `tests/test-lint-gates.sh` |
| The plugin installs and every component is discovered | README | `claude plugin marketplace add <clone> && claude plugin install quorum@quorum && claude plugin details quorum@quorum` — expect Agents (5) and Skills (9) |
| Commands and skills share one namespace: 9 = 3 skills + 6 commands | field-notes | same command — Claude Code lists them together under "Skills" |
| The plugin route does NOT put Quorum's commands on PATH | field-notes | after installing the plugin only, `command -v quorum-sanitize` finds nothing; the adapters then refuse rather than returning empty |
| Quorum costs ~1,510 tokens of always-on context | README | `claude plugin details quorum@quorum` |
| GLM's live response shapes match what the adapters classify on | glm-agent | measured against api.z.ai: success `content:[thinking,text]` + `end_turn`; bad model -> HTTP 400 with `.error.message`; `max_tokens:600` -> `stop_reason=max_tokens` with 915 chars of text |
| `codex exec review -c sandbox_mode="read-only"` is accepted and takes effect | codex-agent | run it: codex's own banner prints `sandbox: read-only`, exit 0 |
| An adapter refuses rather than reporting `empty` when `quorum-sanitize` is missing | field-notes | `tests/test-adapter-blocks.sh` — all five, run with a PATH that lacks it |
| verify and delegate never write to the user's checkout, and surface it if the provider does | safety-model | `tests/test-worktree-tiers.sh` — all six blocks, with a shim that deliberately escapes the worktree |
| A failed `git worktree add` stops a delegation before the provider runs | safety-model, delegate-task | same test — the worktree's parent is made a regular file so the add genuinely fails |
| Each adapter's runnable block reaches the status its own table requires | adapter-contract, all adapters | `tests/test-adapter-blocks.sh` — extracts the real block from the adapter, runs it against a local mock across six outcomes, and applies the documented table |
| A hostile provider response cannot forge a status line through any adapter | field-notes, safety-model | same test — the fence marker and C1 controls must be gone from `$TEXT` in all five pipelines |
| Every CI gate fires on the violation it claims to catch | field-notes, CONTRIBUTING | `tests/test-lint-gates.sh` — every gate but two, three-phase (clean / injected / reverted); the two it cannot exercise are named in its own output |
| Provider-controlled stderr can forge the envelope's `status:` line unless sanitised | adapter-contract §4, all five adapters, quorum-verify | `tests/test-diagnostics-sanitized.sh` — renders a C1 CSI payload through an ECMA-48 interpreter and asserts it forges `status: ok` when raw and cannot when sanitised |

## Observed — reported, not reproducible from this repo

| Claim | Stated in | Why it cannot be re-run |
|---|---|---|
| Four independently-written implementations of one brief normalise to four DIFFERENT hashes — structurally divergent, yet unanimous in the flaw that mattered | capability spec §7, `field-notes.md` | The four files lived in throwaway worktrees that have been deleted, and model outputs are not deterministic, so the exact four cannot be regenerated. The *method* is repeatable: dispatch one brief to four providers, then hash each result with `sed 's/[[:space:]]\+/ /g' FILE \| grep -v '^#' \| sort \| md5`. |
| Seven providers returned **7/7 PARTIAL** on the N-version analogy, unanimously naming shared architecture and overlapping training data | `field-notes.md`, capability spec §6 | Model outputs are not deterministic; a re-run may split. The retraction in §6 rests on the *argument* — that the claim was asserted with no measurement of decorrelation — not on the tally, which is why the tally being unreproducible does not reopen it. The prompt used is in the PR description if you want to re-run it and see what you get. |
| A session reported GLM missing after `command -v glm` returned nothing | glm-agent, model-panel, getting-started | Happened in a separate session; no transcript is kept here. The *underlying fact* — that no `glm` binary exists — **is** reproducible: `command -v glm` returns nothing while `quorum-verify glm` passes. |
| Two adapters wrapped their envelope in a code fence | adapter-contract, all adapters | Agent transcripts are not artifacts of this repo. CI now enforces the resulting rule, which is the part that matters. |
| A panel run was terminated at the 600s background ceiling | model-panel | Depends on the caller's harness settings, not on this repo. |
| A panelist claimed "verified via search" and was wrong about a datasheet figure | model-panel, field-notes | A one-off observation about model behaviour; no fixture exists. |
| A vision model described items not present in an image | model-panel, field-notes | Same. |
| `agy --output-format json` was once rejected by `jq` | field-notes | **Did not reproduce.** Three later runs of the identical command produced valid single-line JSON. Demoted from Reproducible after this table's own spot-check caught it. Cause unknown. |

**None of these are load-bearing for safety.** Each motivates a rule that is enforced by
something checkable — the `command -v` anecdote motivates "run the documented invocation,"
which `quorum-verify` does; the code-fence anecdote motivates a rule CI now tests. If an
Observed claim were ever the *only* thing standing behind a safety guarantee, that would be
a defect, and it should be reported as one.

## Adding a claim

If you can make it reproducible, put the command in the first table. If you cannot, put it
in the second and say why. **Do not write an unlabelled anecdote** — a claim that sounds
measured but isn't is worse than no claim, because it spends credibility the repo earned
elsewhere.
