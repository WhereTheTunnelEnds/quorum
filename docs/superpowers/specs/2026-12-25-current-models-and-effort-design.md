# One place to say which model, and how hard it thinks

**Status:** implemented in 0.7.0. 2026-12-25.

## Why

Every adapter either hardcoded a model id or named none. Measured 2026-12-25:

| provider | what the adapter ran | what was wrong |
|---|---|---|
| openrouter | `google/gemini-2.5-flash` | HTTP 404 -- no provider serves it any more |
| glm | `glm-5.3` | `glm-5.4` is served on the same plan |
| codex | nothing named | vendor default, which behaves as effort `low` |
| antigravity | nothing named | vendor default, and the adapter advertised models `agy` no longer lists |

All 16 test suites were green throughout. Nothing in the repo looked at a model id.

## Decisions

- **Split effort by tier.** `high` for consult and verify, `medium` for delegate. The
  owner's choice, 2026-12-25.
- **Pin ids, and check the pins.** `reference/models.tsv` is the only list. Adapters read it
  through `quorum-models get`; `quorum-models --check` asks each vendor whether the pin
  still answers.
- **Overrides are environment variables**, extending the existing `QUORUM_OPENROUTER_MODEL`
  shape to every provider: `QUORUM_<PROVIDER>_MODEL`, `QUORUM_<PROVIDER>_EFFORT`.
- **OpenRouter's default is a lab nothing else here reaches.** A second Google or OpenAI
  model adds a vote, not information (capability spec, section 8).

## Approaches considered

1. **Update the ids where they are.** Smallest diff; stale again at the next release, with
   the same green suite. Rejected.
2. **Resolve "newest" at run time.** Never stale, but nobody chooses the model: a vendor
   publishing a cheap flash variant would become the panelist, and two runs of one panel
   could use different models. Rejected.
3. **Pinned list plus a live check.** Chosen. An upgrade stays a deliberate one-line edit.

## Not covered

- **Copilot** is not pinned. Its calls failed here with *"Access denied by policy settings"*,
  so no model id or effort value could be measured.
- **claude-alt** pins were measured on the primary account with the same binary. No second
  token was available.
- **Ollama** keeps using whichever model is pulled. No server was running here.
