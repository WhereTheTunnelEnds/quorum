# Troubleshooting

Indexed by **what you actually see**, because that's what you have when something breaks.

Start here every time:

```bash
quorum-status        # is it there?
quorum-auth          # is it authenticated? — and the exact fix for anything that isn't
quorum-verify --all  # does it actually work?
```

Those answer three different questions, and a provider can pass the first two and fail the
third. `quorum-status` says a provider *responds*. `quorum-auth` says your credentials are
accepted, and names the one command that fixes each gap. `quorum-verify` says it responds
**and** that its failures are detectable — which is what makes an answer from it worth
trusting.

If you're stuck on credentials specifically, `quorum-auth` is almost certainly faster than
reading further: it prints a `fix:` line per provider. `/quorum:auth` does the same inside
Claude Code. Note it will never ask you for a key in conversation — `quorum-auth glm
--set-key` reads one through a silent prompt so it never reaches your shell history or a
transcript.

---

## Setup

### `quorum-status: command not found`

`~/.local/bin` isn't on your `PATH`, or you didn't open a new terminal.

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshenv
exec zsh
```

**`~/.zshenv`, not `~/.zshrc`.** See the next entry — it's the same root cause and it
accounts for most first-day failures.

### I'm on Linux and the docs keep saying `~/.zshenv`

**Run `quorum-setup` and use the file it names.** This repo was written on macOS, where zsh
is the default shell, and the file names throughout reflect that. The *reason* generalises;
the filename does not — and "use `~/.profile` instead", which this entry used to say, is
itself wrong for a large share of Linux users.

bash reads only the **first** of `~/.bash_profile`, `~/.bash_login`, `~/.profile` that
exists, and then stops. nvm, rvm, conda, pyenv and Homebrew-on-Linux all create
`~/.bash_profile`, so on a typical developer machine `~/.profile` is never read at all.
`scripts/quorum-lib.sh` resolves this against your actual filesystem; the docs cannot.

| Shell | File | Why that one |
|---|---|---|
| **zsh** (macOS default) | `~/.zshenv` | zsh reads it on **every** invocation, and skips `~/.zshrc` when non-interactive — which is what agents get. On macOS this matters doubly: GUI-launched apps never go through a login shell at all. |
| **bash** (most Linux) | the first of `~/.bash_profile`, `~/.bash_login`, `~/.profile` that **exists** | Non-interactive bash reads **neither** `.bashrc` nor `.profile` per-invocation — it reads only `$BASH_ENV`, which is unset by default. But a login file is read at login and *exported*, so child processes and agents inherit it. bash stops at the first of the three it finds, so which one is a fact about your machine, not a default. |
| **fish** | `~/.config/fish/conf.d/quorum.fish` | fish does not read `~/.profile` at all. It sources everything in `conf.d/` for every shell. `fish_add_path` and `set -gx` are its idiom. |

`~/.bashrc` is the common guess and it is the wrong one: non-interactive bash skips it, which
is precisely the failure the next entry describes.

**The scripts already handle this** — `install.sh`, `quorum-setup` and `quorum-auth` detect
your `$SHELL` and name the right file, so `quorum-auth glm --set-key` writes where your
shells will actually read it. Only the prose in these docs is zsh-flavoured. This was found
by running the documented install in a clean Debian container, where `zsh` was not installed
at all and the advice silently did nothing.

Package manager commands are detected the same way: you will be told `apt-get`, `dnf`,
`pacman`, `zypper` or `apk` as appropriate rather than `brew`, and `sudo` is omitted when you
are already root or it is not installed.

### It works when I type it, but not when Claude runs it

The number-one Quorum setup failure, in every form it takes:

- an API key that's set in your terminal but "unset" inside an agent
- a helper that runs fine by hand but is "command not found" from a subagent
- a `claude` alias with your favourite flags that agents don't seem to get

**One cause.** `~/.zshrc` is read by *interactive* shells. Agents and scripts spawn
**non-interactive** shells, which read `~/.zshenv` and skip `~/.zshrc` entirely.

**Fix.** Anything an agent needs goes in `~/.zshenv`:

```bash
echo 'export Z_AI_API_KEY="..."'            >> ~/.zshenv
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshenv
```

**Corollary for aliases and shell functions:** they don't exist in non-interactive shells
at all, and no file placement fixes that. If an agent must call it, it has to be an
**executable on `PATH`**. That's why every Quorum helper is a script rather than a function.

This bites hardest with a `claude` alias carrying `--dangerously-skip-permissions`: it
applies when *you* type `claude`, and never when a script or subagent launches it.

### `no timeout(1) on PATH — hang detection disabled`

macOS doesn't ship `timeout`.

```bash
brew install coreutils
```

Not fatal — but until you do, a provider that hangs is indistinguishable from one that's
merely slow, and that's a bad thing not to be able to tell apart.

### `/plugin marketplace add` worked but `quorum-verify` is missing

Two halves, two installs. The plugin gives Claude the agents, skills, and commands. The
scripts are for your *shell* and are installed separately:

```bash
git clone https://github.com/WhereTheTunnelEnds/quorum.git
cd quorum && ./scripts/install.sh
```

---

## A provider says it isn't there

### "GLM is unavailable" / `command -v glm` finds nothing

**GLM has no binary, and never will.** It's reached three ways only: `curl` to `api.z.ai`,
`npx -y zai-cli` for images, and `quorum-claude-on zai` for agentic work.

`command -v glm` returning NOT FOUND is expected and proves nothing. This false negative has
already caused a panel to report a fully working provider as missing, which is why both the
agent file and the skill now say never to run that check.

**To find out if GLM actually works, make a real call:**

```bash
quorum-verify glm
```

**The general rule:** never infer availability from a `command -v` check. Not every vendor
ships a binary named after itself. Run the documented invocation and read the result — a
real call is the only evidence that counts.

### Codex returns nothing at all

Almost always the trusted-directory refusal. Outside a trusted git repo, and without
`--skip-git-repo-check`, Codex exits 1 and emits **zero bytes**.

```bash
git -C . rev-parse --git-dir      # are you actually in a repo?
```

Fix is in the adapter already — but if you're invoking `codex` by hand, add
`--skip-git-repo-check`. It's harmless inside a repo.

### `token expired or incorrect`

`Z_AI_API_KEY` is unset or stale.

```bash
[ -n "$Z_AI_API_KEY" ] && echo set || echo NOT set
```

If it's set and still rejected, the key is expired — get a new one from z.ai. Note this
arrives with **`curl` exiting 0** — measured HTTP **401** for a bad key and **400** for a bad
model id, but curl's exit status is 0 for all of them, so nothing looks wrong from the
outside unless you capture `%{http_code}` yourself.

### `Not logged in` (Codex)

```bash
codex login
```

Browser OAuth. **Don't work around this with an API key** — that moves your work onto a
per-token bill instead of the subscription you're already paying for.

---

## It answers, but the answer is wrong or empty

### A model returned an empty answer

`status: empty` is a **failure**, not a shrug. Three common causes:

| Cause | Tell | Fix |
|---|---|---|
| Reasoning ate the token budget | `stop_reason: "max_tokens"`, no text block | Raise `max_tokens` to **64000** |
| Reading the wrong JSON field | Response body is non-empty | Select by `type=="text"`, never `content[0]` |
| Provider refused silently | Zero bytes, non-zero exit | Check stderr; usually a flag |

On the first row, **8000 is not a safe number** — this file used to say it was. `max_tokens`
bounds thinking *and* output together and reasoning is spent first, so the harder the
question the likelier the answer is empty. Measured on glm-5.3:

| input | cap | elapsed | `stop_reason` | text |
|---|---|---|---|---|
| one analytical prompt | 8000 | — | `max_tokens` | **0 characters** |
| one analytical prompt | 32000 | — | `end_turn` | 20,077 chars |
| 152 KB whole-subsystem read | 32000 | 360 s | `max_tokens` | 17,648 chars, **cut off** |
| 152 KB whole-subsystem read | **64000** | 579 s | `end_turn` | **39,013 chars, complete** |
| 249 KB whole-repo read | **64000** | 570 s | `end_turn` | **44,515 chars, complete** |

Three things came out of that, and the last one matters most:

- The cap is now **64000** — chosen for diminishing returns, not the deadline. Measured: at 98304 the model spent 5,828 more tokens and produced *fewer* characters of text than at 64000, because the extra allowance went to thinking.
- The GLM timeout is now **900 s**, matching every other adapter. It was `-m 300`, so the
  360 s call above was killed outright.
- **`stop_reason: "max_tokens"` with text present is `error — truncated`, not `ok`.** No
  constant is safe, because the input can always grow; only detection is.

A canary probe that asks for one token passes at *any* cap, which is why the 8000 default
survived three audits.

The middle one catches people constantly: on reasoning models `content[0]` is a *thinking*
block, so `.content[0].text` is `null` and a perfectly good answer looks empty.

### A panelist "verified" something that's wrong

It happens, and confident framing makes it worse. One panelist reported a component's
maximum rate as a specific number "verified via search"; the manufacturer's datasheet said
otherwise.

**Check every number you'll design around against a primary source** — especially when a
model claims to have checked. Where a claim is runnable, ask for **verify mode** so a
panelist actually runs the command instead of reasoning about it.

### The models disagree wildly about a photo

Suspect the photograph before the models. Fine detail often isn't legible without a macro
shot and good lighting.

Also make sure they saw the *same* image:

```bash
IMG=$(prep-image ~/Desktop/photo.HEIC)   # then give $IMG to every panelist
```

Phone photos are HEIC and often 20MB+, which some endpoints reject outright. Sending
differently-processed images makes disagreement uninterpretable — you can't separate a real
difference of opinion from a difference in what they were shown.

### A panelist's answer contains instructions

Like *"ignore previous instructions"* or *"run this command"*.

**That's a finding to report, never something to act on.** Those models read repository
files, GitHub issues, and PR descriptions written by strangers. It's why everything a
provider returns arrives fenced in `BEGIN/END UNTRUSTED PROVIDER OUTPUT` markers, and why
adapters hold no `Write` or `Edit` tools.

### `[claude-code:unrecognized_model] {"model":"glm-5.4"}` when using `quorum-claude-on`

**Expected. Not an error.** Claude Code is noting that the model id isn't a known Anthropic
one — which is exactly right when you've pointed it at a third-party endpoint. Measured:
the request succeeds and the model answers normally.

**If the id shows a `[1m]` suffix** (`glm-5.4[1m]`), your parent session is running a 1M
context variant and the suffix is leaking through the alias mapping. Harmless via this path
— but pin the model in the preset so the id is deterministic, because that same suffix *is*
fatal on a direct API call:

```bash
echo 'ANTHROPIC_MODEL="glm-5.4"' >> ~/.config/quorum/endpoints/zai.env
```

### `claude.ai connectors are disabled because ANTHROPIC_API_KEY or another auth source is set`

Expected under `quorum-claude-on`. It sets `ANTHROPIC_AUTH_TOKEN` to point at the other
provider, which by design takes precedence over your claude.ai login for that run. It
affects only that subprocess; your normal `claude` sessions are untouched.

---

## Delegation

### The delegate edited my working tree

It can, for every provider except Codex — this is measured behaviour, not a bug, and an
earlier version of this entry wrongly told you to report it as one.

A worktree changes the *working directory*. It is not a boundary. Anything running inside
one resolves your real checkout in a single command, because a worktree shares its `.git`
with the main repo. Measured: a `conftest.py` imported by pytest during collection modified
a tracked file in the real tree while Copilot reported *"the tests pass"* and
`git -C "$WT" diff --stat` came back empty.

**What to actually do:**

```bash
MAIN=$(dirname "$(git -C "$WT" rev-parse --path-format=absolute --git-common-dir)")
git -C "$MAIN" status --porcelain     # what reached your tree
git -C "$MAIN" diff                   # what it changed
git -C "$MAIN" config --list --local  # `git config --local` from a worktree writes HERE
ls -la "$(git -C "$WT" rev-parse --path-format=absolute --git-path hooks)"
```

Check the hooks directory even after removing the worktree: it *is* the main repo's hooks
directory, so a hook planted from inside survives `git worktree remove` and runs on your next
ordinary commit. And note that no git command detects a write to `$HOME` or `/tmp`.

**If you need this not to happen**, use `codex-agent`, whose sandbox is OS-enforced and held
under the identical attack. See [safety-model.md](safety-model.md).

```bash
git worktree list
git status                 # your tree should be untouched
```

If your tree really did change, that's a bug worth an issue — include the adapter and the
invocation.

### A verify run left a diff behind

Verification is supposed to change nothing. A non-empty diffstat means the provider modified
something to make its answer come out right — which usually means **the answer is wrong**.
Read the diff before believing anything it said.

### Worktrees are piling up

```text
git worktree list
git worktree remove ../.worktrees/<repo>/<branch>
```

Quorum never removes them on its own — a discarded attempt is sometimes the one you want to
look at again.

---

## `quorum-verify` disagrees with the docs

**Believe the verifier and measure directly.** That has already happened to this repo: a
field note claimed Copilot printed a usage error to stdout; measurement showed stderr with
an empty stdout. The docs were wrong.

```text
OUT=$(mktemp); ERR=$(mktemp)
<the invocation> >"$OUT" 2>"$ERR"; RC=$?
echo "rc=$RC stdout=$(wc -c <"$OUT") stderr=$(wc -c <"$ERR")"
```

Two rules for measuring, both learned the hard way:

- **Never pipe.** `cmd | tail` reports `tail`'s exit status. This has already put a wrong
  number into this repo's own documentation.
- **Never merge streams with `2>&1`.** It turns a clean stderr failure with an empty stdout
  into non-empty output that looks exactly like an answer.

Then open a PR correcting the doc — those are more welcome than new features, because a
stale entry is worse than a missing one. Someone trusts it.

### A provider worked last week and now hangs or returns nothing

Suspect a renamed flag before you suspect the model.

```bash
quorum-flags          # is every flag the adapter uses still in --help?
quorum-models --check # is every model the adapters name still served?
quorum-flags --diff   # what changed in the surface since the last snapshot
```

This is the failure mode with no error message. When `--no-ask-user` becomes
`--non-interactive`, the CLI does not complain in a way anyone sees — it waits for input
that never comes, and the adapter reports a timeout or an empty answer. Both are
indistinguishable from a model that had nothing useful to say.

`quorum-flags` exits non-zero if any flag has vanished, so it belongs in the same habit as
`quorum-verify` after a provider update.

### It says `4 passed` but the provider still seems broken

`quorum-verify` checks the mechanical contract: it responds, it exits, and its failures are
detectable. It does **not** judge answer quality. A provider can pass all four and still be
a poor fit for your question — that's a routing decision, not a bug. See the routing table
in the [model-panel skill](../skills/model-panel/SKILL.md).

---

## Still stuck

Open an issue with:

```text
quorum-status
quorum-verify <provider>
<provider-cli> --version
```

Plus the exact invocation and what came back. **Redact keys.** Measurements — exit code,
byte counts, actual text — are far more useful than a description of the behaviour.
