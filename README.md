# passiveclone

Prompt-only, fail-closed, full-history git cloner. One file, no flags, no timer.
URL → clone/update → materialize real bytes → prove → report. Per-host routing,
self-healing layout, and safe concurrent instances.

> **Status:** every version in the [changelog](#changelog) below is **gated and
> published** unless its own entry says otherwise. Nothing is "verified" until it
> has actually run; each release records the gate suite it passed.

<a id="toc"></a>
## Table of contents

- [Get it](#get-it)
- [Changelog jump list](#changelog-jump)
- [What you will be asked (prompt preview)](#prompt-preview)
- [Supported platforms](#platforms)
- [Versioning](#versioning)
- [Feature table](#features)
- [Issue tracker](#issues)
- [The contract](#contract)
- [Usage](#usage)
- [Prompt 1 — Download routing](#prompt-routing)
- [Prompt 2 — Run options](#prompt-options)
- [Prompt 3 — Input](#prompt-input)
- [Prompt 4 — Category and pre-flight](#prompt-category)
- [Prompt 5 — Review before download](#prompt-review)
- [Startup dashboard](#dashboard)
- [Tools](#tools)
- [Directories](#directories)
- [Configuration](#configuration)
- [Guards](#guards)
- [Worktree warning](#worktree)
- [When a directory is refused](#refused)
- [Inferred-directory guidance](#inferred)
- [The husk menu](#husk)
- [Concurrency lock](#lock)
- [Layout](#layout)
- [List format and categories](#lists)
- [Authentication and private repos](#auth)
- [Creator expansion](#creators)
- [Pre-flight](#preflight)
- [Supported hosts](#hosts)
- [Verification](#verification)
- [Repair guidance](#repair)
- [Verdicts, retries, exit codes](#verdicts)
- [Summary report](#summary)
- [Design rules](#design-rules)
- [Parked / next / never](#parked)
- [Planned features](#planned)
- [Known limits](#known-limits)
- [The gate harness, in depth](#gate-harness)
- [Development](#development)
- [Lessons](#lessons)
- [Changelog](#changelog)
  - [v0.1.2](#v012) · [v0.1.1](#v011) · [v0.1.0](#v010) · [v0.0.4](#v004) · [v0.0.3](#v003) · [v0.0.2](#v002) · [v0.0.1](#v001)
- [LEGACY — alpha (srcdl monolith)](#legacy-alpha)
- [LEGACY — beta (cancelled rewrite)](#legacy-beta)

<a id="get-it"></a>
## Get it

Download `passiveclone.sh` — the raw file, or the zip/tar.gz from a tag — then:

```bash
chmod +x passiveclone.sh
./passiveclone.sh
```

That is the whole installation. The script reads nothing from its own directory:
config lives in `~/.config/passiveclone/`, lists come from a path you type, logs
start in a temp directory and move to the download directory you choose. Put the
file anywhere — `~/bin`, a USB stick, `/tmp` — and it behaves identically. You do
not need to clone this repository to use it.

<a id="changelog-jump"></a>
## Changelog jump list

Each version links to its full entry at the bottom of this page.

- [v0.1.2](#v012) — the config you can see: state markers, config view, failure diagnosis, save-or-discard on quit
- [v0.1.1](#v011) — bugfix: `/run/media` mount-point derivation (external drives usable again)
- [v0.1.0](#v010) — layout self-healing, host routing, log routing, safe concurrency, husk menu, repair guidance
- [v0.0.4](#v004) — standalone script, worktree warning
- [v0.0.3](#v003) — actionable overlap refusal, drive labels
- [v0.0.2](#v002) — interaction overhaul, log-placement fix
- [v0.0.1](#v001) — first gated downloader core

<a id="prompt-preview"></a>
## What you will be asked (prompt preview)

A condensed transcript of the prompts, in order. Each heading links to its full
explanation in [Usage](#usage). Every prompt accepts `[q]` to quit gracefully and
shows `[Enter]` explicitly.

```
📁 DOWNLOAD ROUTING — which directory each host downloads into
  default (all unassigned hosts): /home/you/Downloads/passiveclone   [saved]
  slot 1: [huggingface.co] -> /mnt/hdd/hf                            [NOT SAVED]
  log mode: default                                                  [saved]
  saved in: /home/you/.config/passiveclone/config
  ⚠️ UNSAVED CHANGES: written ONLY when you press [Enter] and every check passes.
     pressing [q] now asks whether to save first; nothing is saved silently.

[Enter] use this routing (check, build, lock, place logs, SAVE if changed)
[1] all hosts -> ONE path (saved when you press [Enter])
[2] separate path per host (saved when you press [Enter])
[3] custom host slots (up to 10, mix and match)
[4] use a different default for THIS RUN ONLY (never saved)
[5] log location
[6] reset to the built-in default
[7] show the saved config file (path + contents)
[8] why did the last attempt fail?
[q] quit
>
```

→ explained in [Prompt 1 — Download routing](#prompt-routing)

```
⚠️ YOU HAVE UNSAVED ROUTING CHANGES        (only when something is unsaved)
[Enter] quit WITHOUT saving   [1] save first, then quit
[2] go back                   [q] quit WITHOUT saving
>
```

→ explained in [Prompt 1 — Download routing](#prompt-routing)

```
🔎 VERIFICATION DEPTH      [Enter] full   [1] full   [2] quick   [q] quit
🧩 SUBMODULES              [Enter] yes    [1] yes    [2] no      [q] quit
🤗 HUGGING FACE PR REFS    [Enter] yes    [1] yes    [2] no      [q] quit
🐙 GITHUB PULL REFS        [Enter] yes    [1] yes    [2] no      [q] quit
🦊 GITLAB MR REFS          [Enter] yes    [1] yes    [2] no      [q] quit
```

→ explained in [Prompt 2 — Run options](#prompt-options)

```
📥 INPUT — what should passiveclone download?
[1] single repository or profile URL   [2] paste several URLs
[3] path to a .txt list file           [4] quit   [q] quit
>
```

→ explained in [Prompt 3 — Input](#prompt-input)

```
🏷️ CATEGORY   [Enter] no category   [type a name]   [q] quit
🔎 PRE-FLIGHT  (parse -> expand creators -> dedupe -> probe)
```

→ explained in [Prompt 4 — Category and pre-flight](#prompt-category)

```
🚦 REVIEW BEFORE DOWNLOAD — nothing has been downloaded yet
  1 download routing   2 verification   3 submodules   4 HF pr refs
  5 GitHub pull refs   6 GitLab MR refs 7 category     8 input source
  9 log location
📂 EXPECTED LOCATIONS AFTER DOWNLOAD (per-host routing)
[Enter] start   [1]-[9] change a setting   [q] quit without downloading
>
```

→ explained in [Prompt 5 — Review before download](#prompt-review)

<a id="platforms"></a>
## Supported platforms

Only Linux is gated. Everything else is not tested — it may work, but it has
never been run, so it is not claimed as supported.

| OS | Status | Notes |
| --- | --- | --- |
| Linux | supported, gated | the reference platform; every real run |
| macOS | not tested | system bash is 3.2 → refused by the Bash-4 gate; needs Homebrew bash. BSD `stat`/`df` → drive labels / free space read `unknown` (already graceful) |
| Windows | not tested | native cmd/PowerShell: no bash, unsupported. WSL2 / Git Bash: plausible, untested |
| BSD | not tested | bash + GNU coreutils via ports/pkg; `git-xet` availability varies |
| Android | not tested | Termux has bash/git; `git-xet` likely absent → the mandatory tool gate would refuse |
| iOS | not tested | no native toolchain; iSH emulation only, `git-xet` absent → tool gate would refuse |

The common non-Linux blocker is that `git-xet` is mandatory for every run,
even GitHub-only runs that never touch Xet. Making it conditional is a planned
enhancement (see [Planned features](#planned)).

<a id="versioning"></a>
## Versioning

Releases are git tags only — there is no version string inside `passiveclone.sh`.
The banner identity comes from `git describe --tags --always --dirty`. A
standalone copy has no `.git`, so it reports `build: unknown`: the honest answer,
not a guess. The release filename carries the version.

| Lineage | Label | Status |
| --- | --- | --- |
| Legacy srcdl monolith (~7000 lines) | `0.1.0-alpha` (legacy) | superseded; mechanics reference only |
| Cancelled clean rewrite | `0.1.0-beta` (cancelled) | cancelled before shipping; mechanics reference only |
| **passiveclone** | `v0.0.1` onward | active, this repository's tags |

Alpha and beta are semver pre-releases of the `0.1.0` passiveclone delivers.
Neither predecessor's tags are reused or retagged. `v0.1.0` is the complete,
gated v0 scope — full cloner, auth, dashboard, per-run options, creator
expansion, self-healing layout, per-host routing and safe concurrency. `v0.1.1`
and `v0.1.2` are corrective releases on that scope: a mount-point bugfix, then
the configuration/routing correctness and visibility work. No new download
capability is claimed by either. `v1.0.0` is reserved for when the parked
features land and stability is proven.

<a id="features"></a>
## Feature table

Every capability, the version that introduced it, and whether it is active,
planned or parked.

| Feature | What it does | Introduced | Status |
| --- | --- | --- | --- |
| Full-history clone | smudge-off first clone, all branches and tags, never shallow | v0.0.1 | active |
| Update path | fetch + reset; HF `--mixed`, generic `--hard`; hash-compared | v0.0.1 | active |
| Unshallow repair | detects a shallow repo and fetches full history | v0.0.1 | active |
| Discovered default branch | never hardcoded; symbolic-ref → set-head → on-disk fallback | v0.0.1 | active |
| Local branch mirroring | local branches created for offline browsing | v0.0.1 | active |
| Extra refs (HF pr / GitHub pull / GitLab MR) | hidden PR/MR refs fetched in the same fetch as heads | v0.0.1 | active |
| Submodule integration | recursive update, isolated so it cannot sink the main repo | v0.0.1 | active |
| Materialization | lfs pull → forced re-smudge → pinned HF snapshot fallback | v0.0.1 | active |
| Pointer truth detector | pure bash, fail-closed `-1`, ≤64 bytes read per file | v0.0.1 | active |
| Verification quick/full | pointer proof always; fsck + lfs fsck + submodule fsck + metadata | v0.0.1 | active |
| Fake-root repair | local history with no upstream merge-base is reset to upstream | v0.0.1 | active |
| Auth chain | env + saved HF login; whoami; redaction; origin scrub | v0.0.1 | active |
| Creator expansion | per-host APIs, private-inclusive, paging caps, dedupe | v0.0.1 | active |
| Pre-flight probe | `git ls-remote` transfers nothing; dead-link gate | v0.0.1 | active |
| URL pipeline | normalization, browser stripping, separate git/folder builders | v0.0.1 | active |
| Category lists | `[category]` headers, `#` comments, read-only list files | v0.0.1 | active |
| Summary + exit codes | per-item report, creator aggregates, honest exit codes | v0.0.1 | active |
| Interrupt safety | partial left on disk, announced, exit 130 | v0.0.1 | active |
| Verbose logging | from line one; temp start, moved on selection | v0.0.1 | active |
| Startup dashboard | hosts / tools / directories, local-only | v0.0.1 | active |
| Mandatory tool gate | missing tools → warn + install hints + refuse | v0.0.1 | active |
| Review-before-download | every setting + expected path on one screen | v0.0.2 | active |
| Saved default directory | whitelist config, atomic write | v0.0.2 | active |
| Per-run option explanations | each prompt states meaning and cost | v0.0.2 | active |
| Per-target banner/footer | elapsed time, verdict, full path | v0.0.2 | active |
| `q` quits everywhere | log + summary always saved | v0.0.2 | active |
| ASCII tables | emoji never inside cells | v0.0.2 | active |
| Shared recognition rule | one function used by validator and suggestions | v0.0.3 | active |
| Alternative directories | path-anchored suggestions + drive labels + mkdir advice | v0.0.3 | active |
| Standalone script | code-folder concept removed; script location is informational | v0.0.4 | active |
| Worktree warning | names the worktree, states the cost, proceeds | v0.0.4 | active |
| Layout self-healing | root marker + `ensure_layout` rebuild any deleted part | v0.1.0 | active |
| Dual markers | root marker authoritative; repo marker rescues a deleted root marker | v0.1.0 | active |
| Mount-point-scoped creation | missing mount point refused; mounted subfolder created; `/run/media/<user>/<label>` derived correctly as of v0.1.1 | v0.1.0 | active |
| Recognition tiers | ready / legacy / empty / missing / inferred / unrecognised | v0.1.0 | active |
| Inferred guidance | no auto-adopt; deep warning + deliberate remedies | v0.1.0 | active |
| Ownership guard | `-O` AND `-w` before any heal/create | v0.1.0 | active |
| Host routing | up to 10 mix-and-match slots; unassigned → default | v0.1.0 | active |
| Log routing | default / single / perslot; mirrored to every destination | v0.1.0 | active |
| Concurrency lock | per-root `flock`; second instance waits / switches / quits | v0.1.0 | active |
| Review input-source jump | `[8]` re-select single / paste / file | v0.1.0 | active |
| Review log-location jump | `[9]` change log routing before download | v0.1.0 | active |
| PR/MR refs on by default | GitHub pull + GitLab MR default on; toggles stay | v0.1.0 | active |
| Husk menu | rename-aside / delete-folder / re-attach for crash husks | v0.1.0 | active |
| Repair guidance | fsck BAD → named objects + exact commands + irreparable advice | v0.1.0 | active |
| Multi-key config | routing + log keys, whitelist-parsed, never sourced | v0.1.0 | active |
| Gate harness | optional scratch-only auto-runner for the automatable gate cells | v0.1.0 | active |
| Routing state markers | `[saved]` / `[NOT SAVED]` / `[this run only]` / `[built-in default]` per line | v0.1.2 | active |
| Config file view | `[7]` prints the path, numbered contents and a plain-language key legend | v0.1.2 | active |
| Failure diagnosis | `[8]` names the failing stage/root and re-runs the read-only check live | v0.1.2 | active |
| Save-or-discard on quit | `q` asks first, but only when routing changes are unsaved | v0.1.2 | active |
| Discard notice | every exit path and the summary state that unsaved changes were discarded | v0.1.2 | active |
| Path canonicalization | one directory is one root, however it was spelled | v0.1.2 | active |
| Idempotent log placement | re-confirming an unchanged routing no longer fails | v0.1.2 | active |
| Config provenance header | build, timestamp, key legend, machine-local notice written into the file | v0.1.2 | active |
| Mountedness proof + label requirement | prove a filesystem is mounted, not just that the directory exists; refuse `/run/media/<user>` with no label | — | planned (0.1.3) |
| Permanent derivation cells in the harness | fold the v0.1.2 targeted checks into `passiveclone-gate.sh` | — | planned (0.1.3) |
| Legacy changelog expansion | verbose, precise per-update legacy history | — | planned (0.1.3) |
| Clone progress bar | rendered bar during clone (must not touch redaction) | — | planned (0.1.3) |
| Worktree hash tier | hash checkout files to catch worktree bit-rot | — | planned |
| HF crucial-file completeness | verify config/tokenizer presence | — | planned |
| Historical LFS revisions | opt-in download of past binary versions | — | planned |
| commit-graph / MIDX deep verify | deeper pack verification | — | planned |
| HF mirror / enterprise override | alternate HF endpoints | — | planned |
| Conditional git-xet gate | require git-xet only when an Xet repo is in the list | — | planned |
| Self-hosted GitLab MR refs | fetch MR refs on self-hosted GitLab | — | planned |
| Save a routing that fails validation | explicit "force-save" escape hatch | — | **won't do** (see #34) |
| npm / PyPI routes | package registries | — | parked |
| api_fetch stdin header | auth header never touches disk | — | parked |
| log_line redaction | route direct log lines through the filter | — | parked |
| Category auto-relocation | moving a URL between categories without re-download | — | parked |
| Report rotation | prune old logs/summaries | — | parked |
| Timer / supervisor | scheduling and process supervision | — | parked |

<a id="issues"></a>
## Issue tracker

Found-in is the version where the issue existed; status is where it landed.

| # | Issue | Found in | Status |
| --- | --- | --- | --- |
| 1 | README said v0.0.4 `gate pending` while the tag was pushed | v0.0.4 | fixed in v0.1.0 (assume-published convention) |
| 2 | Marker lived inside deletable `repo/`; wiping `repo/` was refused | v0.0.1 | fixed in v0.1.0 (root marker + healing) |
| 3 | Missing path under a mount root refused even when the drive was mounted | v0.0.1 | fixed in v0.1.0 (mount-point scoping) |
| 4 | Layout creation split across two functions; healed by accident | v0.0.1 | fixed in v0.1.0 (`ensure_layout`) |
| 5 | Reset cleared the config before validating the new directory | v0.0.2 | fixed in v0.1.0 (finalize order) |
| 6 | One saved default → concurrent instances overwrote each other | v0.0.2 | fixed in v0.1.0 (host routing) |
| 7 | No guard against two instances writing the same directory | v0.0.1 | fixed in v0.1.0 (per-root lock) |
| 8 | Review screen could not jump back to input mode | v0.0.2 | fixed in v0.1.0 (`[8]`) |
| 9 | fsck detected corruption but gave no repair advice | v0.0.1 | fixed in v0.1.0 (repair guidance) |
| 10 | Power-loss husk was a dead-end refusal | v0.0.1 | fixed in v0.1.0 (husk menu) |
| 11 | Creator-table host names were not clickable | v0.0.4 | fixed in v0.1.0 (bracket links) |
| 12 | Full-token leak grep had never been run on any version | v0.0.1 | open — standing gate item, tests delivered |
| 13 | Without `flock` the lock menu misreports contention | v0.1.0 | known limit — install util-linux |
| 14 | Deleting `.log/` mid-run loses that run's log (unlinked inode) | v0.0.2 | known limit — never delete mid-run |
| 15 | SIGKILL can leave the api-header temp file in `$TMPDIR` | v0.0.1 | known limit — stdin fix parked |
| 16 | Direct `log_line` output bypasses the redaction filter | v0.0.1 | known limit — parked |
| 17 | Worktree-only bit-rot is invisible to current checks | v0.0.1 | known limit — hash tier planned |
| 18 | Self-hosted GitLab does not fetch MR refs (gitlab.com only) | v0.0.1 | known limit — planned |
| 19 | `git-xet` mandatory even for runs that never touch Xet | v0.1.0 | planned — conditional gate |
| 20 | A category literally named `q` cannot be typed | v0.0.2 | known limit — by design |
| 21 | No rendered progress bar during clone | v0.1.0 | planned (0.1.3) |
| 22 | Legacy changelog is terse | v0.1.0 | planned (0.1.3) |
| 23 | `/run/media` mount point derived as `/run/media/run/media`, so every path on a udisks-mounted drive was refused as "unmounted" — including directories that already existed | v0.1.0 | fixed in v0.1.1 (correct indices + field-count guard) |
| 24 | No gate cell asserted the `/run/media/<user>/<label>` derivation, so #23 shipped | v0.1.0 | targeted checks delivered in v0.1.2; permanent harness cells planned (0.1.3) |
| 25 | Saved paths kept a trailing slash, so one directory spelled two ways became two roots and the run contended with its own lock | v0.1.0 | fixed in v0.1.2 (`canonical_path` + `normalize_routing`) |
| 26 | The mount check proves the directory exists, not that a filesystem is mounted on it; `/run/media/<user>` with no label passes and sits on tmpfs | v0.1.1 | open — mountedness proof + label requirement planned (0.1.3) |
| 27 | Routing state was invisible and `[1]` said "saved path" while nothing was written until `[Enter]` | v0.0.2 | fixed in v0.1.2 (markers + truthful labels) |
| 28 | `place_log` moved the log onto itself on re-entry, so review `[1]` looped forever and review `[9]` always reported "not applied" | v0.1.0 | fixed in v0.1.2 (same-path guard) |
| 29 | Review `[9]` wrote the config even when applying the log routing had failed — an accidental force-save | v0.1.0 | fixed in v0.1.2 (persist only on success, roll back memory) |
| 30 | The config had no header or provenance, and a save silently destroyed user comments and unknown keys | v0.0.2 | fixed in v0.1.2 (header + drop warnings); preservation deliberately not implemented |
| 31 | No way to see the config file, or learn it existed, from inside the tool | v0.0.2 | fixed in v0.1.2 (`[7]`) |
| 32 | No way to re-read why the last routing attempt failed | v0.1.0 | fixed in v0.1.2 (`[8]`) |
| 33 | `q` discarded unsaved routing changes silently | v0.0.2 | fixed in v0.1.2 (save-or-discard prompt + discard notice) |
| 34 | Save a routing that fails validation ("force-save") | v0.1.2 | **won't do, by design** — it would put an asterisk on "never persist what could not be built", and an advanced escape hatch contradicts treating the user as knowing nothing. `[6]` reset, `[7]` view and `[8]` diagnosis cover the real need |

<a id="contract"></a>
## The contract — what "downloaded" is allowed to mean

1. **All history**: every commit, branch and tag reachable from the remote.
   Never shallow, never blob-filtered, never a locally invented root commit.
2. **All real bytes for the current checkout**: no 130-byte LFS/Xet pointer stubs
   masquerading as files. Historical binaries are parked (opt-in later).
3. **Zero local commits**: HEAD is always a commit that exists upstream.
4. **Zero modified tracked files**: no rewriting `.gitattributes`, no adding
   ignore entries, no "helpful" fixups.
5. **Fail closed**: if success cannot be proven, report failure or unknown.
   Unknown is never 0. A skipped check is SKIPPED, never verified. This applies
   to persistence too: a routing that could not be built is never written.

<a id="usage"></a>
## Usage

```bash
./passiveclone.sh
```

No arguments, no flags (any argument → exit 3). Requires an interactive terminal;
cron and pipes are refused with exit 3 and never block on `read`. Every prompt is
numbered, shows `[Enter]` explicitly, and accepts `[q]` to quit gracefully — the
log and summary are always saved.

<a id="prompt-routing"></a>
## Prompt 1 — Download routing

A routing table maps each host to a download root. By default every host uses one
root (`~/Downloads/passiveclone`). Every line carries its **state**, so you can
always tell what is on disk and what is only in memory:

| Marker | Meaning |
| --- | --- |
| `[saved]` | this exact value is in the config file |
| `[NOT SAVED]` | changed in memory; written only when you press `[Enter]` and every check passes |
| `[this run only]` | chosen with `[4]`; never written, by design |
| `[built-in default]` | no config file exists yet and nothing was changed |

- `[Enter]` use this routing — checks every root, heals anything missing,
  acquires the per-root lock, places the logs, **then saves if changed**.
- `[1]` all hosts → one path (saved when you press `[Enter]`).
- `[2]` separate path per host (guided; Enter keeps the default for a host).
- `[3]` custom host slots — up to 10, each a path plus a comma-separated host
  list; mix and match (e.g. `huggingface.co,modelscope.cn` → the HDD).
- `[4]` a different default for **this run only** — never saved; good for testing.
- `[5]` log location (see below).
- `[6]` reset to the built-in default. This is the complete escape hatch: no file
  editing and no file deleting is ever required.
- `[7]` **show the saved config file** — its path, its numbered contents, and a
  plain-language legend for every key. If it does not exist yet, it says so and
  names the exact path it will be created at.
- `[8]` **why did the last attempt fail?** — names the failing stage
  (check / layout / lock / log placement / config write) and the root, then
  re-runs the *same read-only checks* live. It creates nothing. If you fixed the
  cause in the meantime (mounted the drive, freed space), it tells you it passes
  now and to press `[Enter]`.

Unassigned hosts fall back to the default root. Two concurrent instances reading
the same table naturally split by host — GitHub to the laptop, HF to the HDD —
with no per-instance state.

**Quitting with unsaved changes.** `q` still means quit everywhere. When, and only
when, routing changes are unsaved, it asks first:

```
[Enter] quit WITHOUT saving   [1] save first, then quit
[2] go back                   [q] quit WITHOUT saving
```

`[1]` runs the full check-and-build sequence before writing. If that fails, the
reason is announced and you are asked again: `[1]` return to the routing menu and
fix it, or `[Enter]`/`[q]` quit anyway without saving. Every exit path — quit,
EOF, Ctrl+C, refusal — states in the log and the summary whether unsaved changes
were discarded. Ctrl+C and EOF are never delayed by a prompt.

**Log location (`[5]`)**: three modes mirroring the download slots —
`default` (`.log/` + `.summary/` inside each root), `single` (one custom log
directory for the whole run), `perslot` (each slot may name its own log dir).
The full log and summary are mirrored identically to every destination, so
verbose-from-line-one is preserved in each and every root stays self-describing.

<a id="prompt-options"></a>
## Prompt 2 — Run options

Each asked every run; `[Enter]` keeps the current value. These are per-run
choices and are **never** written to the config file, so `q` here never asks
about saving.

| Option | Default | Alternative |
| --- | --- | --- |
| Verification | `full` (git fsck + lfs fsck) | `quick` (pointer proof only) |
| Submodules | yes | skip this run |
| HF pr refs (`refs/pr/*`) | yes | skip |
| GitHub pull refs (`refs/pull/*/head`) | **on** | skip (can be enormous) |
| GitLab MR refs (`refs/merge-requests/*/head`) | **on** | skip (can be enormous) |

Each prompt explains what the option means and what it costs. GitHub and GitLab
extra refs are on by default as of v0.1.0; the cost warning is kept because
popular projects have tens of thousands of PRs and fork PRs carry unique objects.
Note: only gitlab.com fetches MR refs; self-hosted GitLab does not (yet).

<a id="prompt-input"></a>
## Prompt 3 — Input

`[1]` single URL · `[2]` paste (empty line ends) · `[3]` path to a `.txt` list ·
`[4]` quit.

<a id="prompt-category"></a>
## Prompt 4 — Category and pre-flight

Category (where applicable), then pre-flight: parse → expand creators → dedupe →
probe each unique explicit repo with `git ls-remote` (transfers nothing) → report
→ if problems were found, one gate: continue with the viable links, or quit.

<a id="prompt-review"></a>
## Prompt 5 — Review before download

Every setting and every expected archive path (per-host routing) on one screen.
`[Enter]` starts; `[q]` quits without downloading.

- `[1]` download routing · `[2]` verification · `[3]` submodules
- `[4]` HF pr refs · `[5]` GitHub pull refs · `[6]` GitLab MR refs
- `[7]` category for header-less lines
- `[8]` **input source** — re-select single / paste / file (re-runs pre-flight)
- `[9]` **log location** — change log routing right before download

Row 1 shows `[NOT SAVED]` when routing changes are still pending. Re-confirming an
unchanged routing is a no-op, not a failure (v0.1.2). `[9]` writes the config only
if the new log routing actually applied; on failure the previous values are
restored in memory and nothing reaches disk.

Chosen options are printed in the run plan, the log and the summary footer, so an
old log always explains itself.

<a id="dashboard"></a>
## Startup dashboard

Printed before any input prompt, all local-only (zero network calls):

- **Hosts** — supported hosts, creator-listing support (ModelScope = UNSUPPORTED,
  shown honestly), npm/PyPI shown as PLANNED.
- **Tool check** — per tool: version or MISSING, what it unlocks, and the exact
  install command for anything missing.
- **Directories** — script location, built-in and default roots, every host slot,
  log mode, config path, **config status** (exists / not created yet),
  archive/log/summary paths, free space, marker status.

Tables use ASCII `+ - |` so they survive SSH and every log viewer. Emoji appear
in titles, prompts and verdicts only — never inside a table cell.

<a id="tools"></a>
## Tools

Mandatory for the cloner. Missing tools mean **warn + install hints + refuse**
**(exit 3) before any download**, never a wasted partial run.

| Tool | Unlocks |
| --- | --- |
| `git` | everything |
| `git-lfs` | LFS bytes + `lfs fsck` |
| `git-xet` | Hugging Face Xet repos |
| one of `hf` / `huggingface-cli` / `uvx` / `python3+huggingface_hub` | HF snapshot fallback + saved-login token |
| `curl` **or** `python3` | creator listing, API calls, JSON |

Verification needs **zero extra installs**: `fsck` ships inside git, `lfs fsck`
inside git-lfs. `realpath`, `df`, `du`, `stat`, `flock` are optional; overview
cells say `unknown` when unreadable, drive labels need GNU `stat`, and the
concurrency lock needs `flock` (util-linux). Filter registration runs once per
run; `git xet install --skip-repo` is tried first, falling back to `git xet install`,
and the log states which path worked.

<a id="directories"></a>
## Directories

```
<root>/                              download root (default or a host slot)
├── .passiveclone-archive            ROOT marker — authoritative identity (v0.1.0)
├── .passiveclone.lock               per-root concurrency lock (v0.1.0)
├── .log/passiveclone-<runid>.log    verbose per-run log
├── .summary/summary-<runid>.txt     per-run summary
└── repo/                            archives
    └── .passiveclone-archive        repo marker — legacy recognition + rescue
```

`runid` = `YYYYmmdd-HHMMSS-<pid>`, shared by log and summary so they correlate.

The root marker lives outside the deletable `repo/`, so wiping `repo/` (or
`.log/`, or `.summary/`, or the whole root) is healed at the identical path on the
next run. The repo marker is still written for legacy recognition and to rescue a
deleted root marker. Both are existence-only proofs; contents are informational
and never parsed or sourced.

Nothing is created until routing is confirmed. The log starts in the run's temp
directory and is moved (and mirrored) on confirmation, with every earlier line
preserved. Confirming the same routing again re-attaches the log where it already
is; if the primary root genuinely changes, the log moves and says where it came
from. Nothing is ever written next to the script. A run that ends before a choice
keeps its log and summary in `~/.local/state/passiveclone/` (`$XDG_STATE_HOME`
honoured) and announces the path. Both files are written on **every** exit —
success, failure, quit, refusal, Ctrl+C — and kept forever.

<a id="configuration"></a>
## Configuration

`~/.config/passiveclone/config` (or `$XDG_CONFIG_HOME/passiveclone/config`) holds
the routing table. It is parsed against a whitelist and **never sourced**, so a
typo or a hostile line cannot execute. Unknown keys are reported and ignored.
Written atomically (temp file + rename) **only** when routing is confirmed with
`[Enter]`, every check passed, and something actually changed.

```
# passiveclone configuration (machine-local state, not part of the script)
# written by passiveclone build <build> at <timestamp>
# you never need to edit this file by hand: every key is set from the routing menu
# a save regenerates the whole file; comments and unknown keys are not preserved
# download_dir : root for every host not assigned to a slot
# slotN_dir    : root for slot N (1-10)
# slotN_hosts  : comma-separated hosts assigned to slot N
# slotN_logdir : optional log directory for slot N (perslot mode)
# log_mode     : default | single | perslot
# log_dir      : custom log directory when log_mode=single
download_dir=/absolute/path
slot1_dir=/absolute/path
slot1_hosts=huggingface.co,modelscope.cn
log_mode=default
```

Up to 10 slots (`slot1`…`slot10`). A slot needs both `_dir` and `_hosts` to load.
Paths are canonicalized on load and before every save, so `/x` and `/x/` are one
root, never two.

**You never need to touch this file.** `[7]` shows it, `[6]` resets it, `[8]`
explains why a save was refused. It is **machine-local state**: it is not part of
the script, it is never tracked in git, and nobody who downloads passiveclone
ever sees your paths. Do not sync it between machines — a path that exists on one
machine may not exist on another.

<a id="guards"></a>
## Guards (all fail-closed, all before any path is built)

- Absolute paths only; `..` and `.` components refused; `/`, `$HOME` and system
  paths refused (`/run/media/*` allowed); depth ≥ 3 components required.
- **Mount-point-scoped never-create**: under `/media`, `/mnt`, `/run/media` the
  mount point is derived and tested — `/run/media/<user>/<label>`,
  `/media/<label>`, `/mnt/<label>` (corrected for `/run/media` in v0.1.1).
  Missing mount point → refuse (that is an unmounted drive). Mount point present
  but subfolder missing → create. The download dir is the mount point and missing
  → refuse. The check proves the directory *exists*, not that a filesystem is
  mounted on it ([Known limits](#known-limits)).
- **Ownership + writability**: the target (or its nearest existing parent) must
  be owned by you (`-O`) and writable (`-w`) before any heal or create. Running
  as root over a user-owned directory is refused.
- **Recognition tiers**: root marker → ours, heal; repo marker → ours, re-stamp
  root; empty → adopt + stamp; missing → create if the mount check passes;
  passiveclone-named logs but no marker → inferred, refuse with guidance;
  non-empty with none of the above → refuse.
- A directory inside a git worktree produces a **warning**, not a refusal.
- Target exists but is not a directory → refused. Repo path containing `..` or a
  leading `/` → refused before joining. Resolved target outside its root → refused.
- A non-empty repo folder with no readable git history opens the husk menu.
- **Persistence is guarded too**: a routing that fails any check is never written
  to the config, and a log routing that fails to apply is rolled back in memory.
  There is no override.
- Interrupt: the partial is left on disk, announced, exit 130. Nothing is ever
  auto-deleted — deletion happens only when you explicitly elect it at the husk menu.

<a id="worktree"></a>
## When the directory sits inside a git worktree

passiveclone does not care where the script lives. What it cares about is a git
worktree: archives inside one make `git status` walk terabytes and risk
`git add -A` staging your model collection. `git rev-parse --show-toplevel` is
asked at the nearest existing directory. If it answers, the worktree is named,
the cost is stated, and the run proceeds — an allowlist `.gitignore` in that repo
is your second defence. If it does not answer, nothing is printed.

<a id="refused"></a>
## When a directory is refused

A non-empty unrecognised directory (no marker, no passiveclone logs) is refused
with up to three alternative directories derived from the path you tried — a
sibling `<path>-archive`, a child `<path>/passiveclone`, a parent-level
`passiveclone-archive`, and the built-in default — each re-checked against the
same guards. Each carries a drive label (`same drive` / `DIFFERENT drive`) from
comparing device numbers, so a path under `/run/media/<user>` that actually sits
on the internal disk is labelled different. For a missing path on removable media
whose mount point exists, the exact `mkdir -p -- '<path>'` command is printed as
advice. Guard, alternatives and advice all share one mount-point derivation, so
they agree by construction. `[8]` at the routing menu re-prints the whole refusal
on demand.

<a id="inferred"></a>
## Inferred-directory guidance

If a directory is non-empty, carries no marker, but holds passiveclone-named
log/summary files, that is strong evidence it was yours — yet not proof.
passiveclone refuses to auto-adopt (fail-closed) and prints a deep explanation
plus two deliberate remedies: (a) if it really is yours,
`touch '<dir>/.passiveclone-archive'` and rerun — healing rebuilds the rest;
(b) if unsure, move the contents aside or empty it yourself — an empty dir is
adopted fresh. A marker is existence-only, so a fresh marker at the same path is
fully equivalent to a deleted one; nothing needs recovering.

<a id="husk"></a>
## The husk menu

A crash can leave a repo folder with files but no readable git history. Instead
of a dead-end refusal, passiveclone offers:

- `[1]` rename it aside to `<name>.broken-<timestamp>`, then fresh clone (nothing destroyed)
- `[2]` DELETE this whole repo folder (files + `.git`), then fresh clone (you elect this; announced)
- `[3]` keep the files and re-attach (`git init` + fetch + force-reset; reuses existing bytes)
- `[Enter]` skip this repo (report BAD, touch nothing)

This is the one controlled exception to "never auto-delete": deletion only happens
when you explicitly choose `[2]`, for that one repo, announced in the log.

<a id="lock"></a>
## Concurrency lock

Each download root carries a kernel advisory lock (`.passiveclone.lock`, held via
`flock`). The first instance owns it; a second instance on the same root is
notified (owner PID) and offered: `[Enter]` wait / take turns (poll until the
kernel releases it, `q` stops waiting), `[1]` choose another directory, `[2]` quit
now. The first instance is **never interrupted**. The kernel releases the lock
automatically on exit, Ctrl+C, SIGKILL or power loss — there are no stale locks.
Disjoint roots (your two-disk workflow) never contend, and since v0.1.2 one
directory typed two ways is still one root, so a run can no longer contend with
itself. Needs `flock` (util-linux).

<a id="layout"></a>
## Layout

```
<root>/repo/[<category>/]<host>/<owner>/<repo>/
```

No category → that level is skipped entirely. Host folders: lowercase, leading
`www.` stripped, port mapped to `_` (`localhost_3000`), `modelscope.ai` →
`modelscope.cn`, `hf.co` → `huggingface.co`. HF `datasets/`/`spaces/` and
ModelScope `models/`/`datasets/` keep their prefix so same-named repos never
collide. Clone-URL building and folder building are separate functions —
ModelScope proves why: `models/O/N` clones from
`https://www.modelscope.cn/O/N.git` but is filed under `modelscope.cn/models/O/N`.
The git URL keeps the real authority (including any port); only the folder uses
the underscore form. Each item's root is chosen by its host via the routing table.

<a id="lists"></a>
## List format and categories

One parser for paste mode and `.txt` files:

```
[models]
https://huggingface.co/<owner>/<model>
[engines]
https://github.com/<owner>/<repo>
# comment, dead link, do-not-download — pure comment, ignored
```

`[category]` applies until the next header; duplicate headers merge. `#` lines
are pure comments, never folders. Blank lines ignored in files; an empty line
ends paste mode. Category rules: 1–64 chars, `A–Z a–z 0–9 _ -` only; spaces
become `_` (logged). An invalid header in a file refuses the whole file before
any download, listing every offending line number. List files are read-only;
dead links are reported with line numbers so you can comment them out yourself.

<a id="auth"></a>
## Authentication and private repos

Log in **outside** passiveclone first (e.g. `uvx hf auth login`), or export tokens:
`HF_TOKEN`, `GH_TOKEN`, `GITLAB_TOKEN`, `CODEBERG_TOKEN`, `BITBUCKET_TOKEN`;
self-hosted via `SELF_HOSTED_DOMAIN` / `SELF_HOSTED_TYPE` (gitea|forgejo|gitlab) /
`SELF_HOSTED_TOKEN`. The saved HF login is discovered automatically:
env → library `get_token()` → token files → `stored_tokens`.

- URLs with embedded `user:pass@` credentials are **rejected**.
- Tokens travel via the environment, never argv. Every captured command stream
  passes the redaction filter before it reaches the terminal or the log.
- `origin` is scrubbed back to the clean URL after each repo, so no token rests
  in `.git/config`.
- A token is verified once at startup (whoami) and only its 3-char prefix and
  length are printed.
- Gated / approval-pending / 401 / 404 get a specific diagnosis, the exact fix
  hint, and **zero retries** — retrying cannot fix a permission.

<a id="creators"></a>
## Creator expansion

One path segment after a known host = a profile. Expanded **before** any download,
with per-creator counts shown on the review screen — a 900-repo org never starts
unseen. Includes every repo your token can access (public + private), forks and
archived repos included. Site names are plain; bracketed numbers link to the
homepage(s).

| Host | Listing |
| --- | --- |
| GitHub [[1]](https://github.com) | users → orgs API, paginated; the token owner's own private repos via the authenticated user endpoint |
| Hugging Face [[1]](https://huggingface.co) | bare profile = models + datasets + spaces; `datasets/<o>` / `spaces/<o>` = that type only; cursor paging |
| GitLab [[1]](https://gitlab.com) | user projects → groups incl. subgroups; token owner via membership listing |
| Codeberg / Gitea / Forgejo [[1]](https://codeberg.org) [[2]](https://gitea.io) [[3]](https://forgejo.org) | users → orgs API |
| Bitbucket [[1]](https://bitbucket.org) | repositories API, follows `next` pages |
| ModelScope [[1]](https://modelscope.ai) [[2]](https://modelscope.cn) | UNSUPPORTED — honest note, never a guess. `.ai` is the international edition, `.cn` the main site; the script normalizes both to `.cn` |
| Custom hosts | Gitea shape, then GitLab shape, else UNSUPPORTED |

Hard page cap (~200); order-preserving dedupe; an empty listing is classified
(network → SKIP) before being believed, and an HTTP 200 empty list is reported as
a proven empty listing. Children inherit the line's category and pass through the
same per-target wrapper. Duplicate coverage collapses to one download. Known
limit: collaborator repos on other accounts are not swept in.

<a id="preflight"></a>
## Pre-flight

Parse everything → expand creators → dedupe → probe each unique explicit repo
with `git ls-remote` (transfers nothing) → print a report (invalid URLs,
duplicates, dead links with line numbers, creator counts) → if problems were
found, one gate: continue with the viable links, or quit. Proven not-found =
DEAD, skipped. GitHub and GitLab answer 401/403 for repos that do not exist as
well, so a refusal is reported as **DEAD or NO ACCESS** rather than pretending to
know which. A probe network error is UNKNOWN and the clone is still attempted.

<a id="hosts"></a>
## Supported hosts

GitHub, Hugging Face (LFS + Xet + pinned snapshot fallback), GitLab, Codeberg,
Bitbucket, ModelScope, self-hosted (Gitea/Forgejo/GitLab), and any other git
service over http(s). `ssh://` and `git://` are refused; `http://` is preserved
for self-hosted. Default branches are always discovered, never hardcoded.
npm/PyPI: parked.

<a id="verification"></a>
## Verification

| Mode | Runs | Proves |
| --- | --- | --- |
| `quick` | pointer truth scan only | bytes arrived; fsck checks reported SKIPPED (user) |
| `full` (default) | + `git fsck --no-dangling --full` + `git lfs fsck` + recursive submodule fsck + metadata | history, payloads, gitlinks |

Invariants: the pointer scan is never toggleable; up-to-date repos are still
verified on a full run; metadata compares HEAD against a live `ls-remote` (a
mismatch is UNKNOWN + rerun-to-refresh, not corruption; verification never
fetches); `git status` is not a verifier; `--connectivity-only` is never used;
Xet-managed `lfs fsck` complaints are a skipped proof, not proven corruption and
not a pass; skipped is never "verified". Typical workflow: quick on the first run
to download everything, full on a later run to prove it.

<a id="repair"></a>
## Repair guidance

fsck detects; it does not repair. When the object database or an LFS payload
is proven corrupt, passiveclone names the corrupt objects (from the fsck output)
and prints exact, safest-first options: rerun to re-fetch missing objects; move
the corrupt object store aside and re-fetch; delete a single corrupt LFS object
and rerun (lfs pull re-downloads only the missing OID). If upstream is gone or the
object is irreparable, keep what verifies OK — the archive is PARTIAL. Nothing is
changed automatically; deletion only happens when you elect it.

<a id="verdicts"></a>
## Verdicts, retries, exit codes

Per layer: `0 OK / 1 BAD / 2 NETWORK-SKIP / 3 UNKNOWN`, combined by severity
BAD > UNKNOWN > NETWORK > OK. Timeout (124) and SIGKILL (137) are always UNKNOWN.
Access failures: zero retries. Network: a SKIP, retried next run. Everything
else: up to 3 attempts with a sleep, and the previous failure's phase, exit code
and redacted tail re-printed before each retry.

| Exit | Meaning |
| --- | --- |
| 0 | everything archived and verified per the enabled checks |
| 1 | anything BAD or PARTIAL |
| 2 | anything UNKNOWN or NETWORK-SKIP (retry those) |
| 3 | environment/usage refusal (tools, non-TTY, arguments, bad directory) |
| 130 | interrupted — partial left on disk and announced; rerun to repair |

<a id="summary"></a>
## Summary report

Every item: STATUS, ACTION (new / updated / current / skipped / failed /
not-attempted), category, URL, commit count, size, full path, reason, and any
SKIPPED proofs. Creator children are tagged with their source line and rolled up
into per-creator aggregates. Footer: totals, run settings, active roots, log
mode, whether unsaved routing changes were discarded, exit code, timestamps, log
path, and proven-dead links with line numbers. The summary is mirrored to every
configured log destination.

<a id="design-rules"></a>
## Design rules (non-negotiable)

- No code comments except the shebang; the verbose logging is the documentation.
- No personal identifiers, accounts or personal directories in tracked files.
- No version constant; versions live in git tags and this file.
- The script is standalone: it reads nothing from its own directory and writes
  nothing beside itself.
- Prompts are numbered; `q` always means quit. Emoji never appear inside table cells.
- **Treat the user as if they know nothing.** No answer may be "edit the file" or
  "delete the file". Every state must be reachable, explainable and reversible
  from the prompts alone.
- **State you cannot see is state you cannot trust.** A deferred write needs a
  visible pending marker, a truthful label, and a notice when it is discarded.
- **A label is a promise.** If a menu says "saved", the code must have saved it at
  that moment — or the label must name the moment it will.
- **Anything a review jump can re-enter must be idempotent.** Re-confirming an
  unchanged choice is a no-op, never a failure.
- Fail closed: an unreadable inventory is `-1` (UNKNOWN), never 0. An empty
  variable in a guard means "unknown, refuse", never "match everything".
- **Fail closed applies to persistence too**: never write a routing that could
  not be validated and built, and provide no override.
- Never lie: pointer stubs = INCOMPLETE; skipped = SKIPPED; no local commits.
- Never leak a token: redaction on captured streams, env-only tokens, scrubbed
  `.git/config`, credential URLs rejected, `GIT_TERMINAL_PROMPT=0`, never `set -x`.
- Smudge-off first clone on every host; HF updates `reset --mixed`, generic
  updates `reset --hard`; updated-vs-current decided by comparing commit hashes.
- Extra refs ride in the same fetch as heads, so `--prune` cannot delete and
  re-add them every run.
- Truth detector: pure bash, `git ls-files -s -z` into a temp file with the exit
  code checked; gitlinks and symlinks skipped; missing/unreadable count as
  pending; at most 64 bytes read per file.
- One source of truth per rule: the recognition rule lives in one function used
  by both the validator and the suggestion list; path canonicalization lives in
  one function used by every entry into the routing table.
- One function owns the layout invariant (`ensure_layout`); creation and
  relocation are separate jobs.
- Name every guard after the resource it protects, and assert the value it
  derives — a correct rule with wrong arithmetic is still a broken guard.
- No Python heredocs; single-line `python3 -c` with argv only.
- Logging via `exec > >(tee ...)` with saved fds; TTY checks test the saved fd;
  one temp dir + EXIT trap; wait for tee at teardown.
- Never auto-delete an archive. Deletion happens only when you explicitly
  elect it at the husk menu, for one repo, announced.
- Gate every change: `bash -n`, a targeted check, one real run into a scratch
  directory; tag only gated milestones.

<a id="parked"></a>
## Parked / next / never

- **Next tiers:** mountedness proof + `/run/media` label requirement, permanent
  derivation cells in the harness, worktree size/hash checks, HF crucial-file
  completeness, commit-graph/MIDX and deep pack verify, historical LFS revisions
  (opt-in), HF mirror/enterprise host override, conditional git-xet gate,
  self-hosted GitLab MR refs.
- **Parked:** timer/supervisor, internal VCS commands, npm/PyPI routes,
  per-list destination config, category auto-relocation, report rotation,
  api_fetch stdin header, log_line redaction. (The minimal per-root concurrency
  lock is no longer parked — it shipped in v0.1.0.)
- **Never:** local commits in an archive; `git lfs track` + commit;
  `git xet checkout` (no such subcommand); `fsck --connectivity-only` as a
  verifier; `git status` as a verifier; editing your list files; auto-deleting a
  partial archive; saving a routing that failed validation.

<a id="planned"></a>
## Planned features

| Feature | Target | Notes |
| --- | --- | --- |
| Mountedness proof + label requirement | 0.1.3 | prove a filesystem is mounted (`findmnt`), not just that the directory exists; refuse `/run/media/<user>` without a label. Needs a fallback decision for systems without `findmnt` |
| Permanent derivation cells in the harness | 0.1.3 | fold the v0.1.2 targeted checks (`mount_point_of` per prefix, canonicalization, log re-entry) into `passiveclone-gate.sh` |
| Legacy changelog expansion | 0.1.3 | verbose, precise per-update history for the alpha monolith and beta rewrite |
| Clone progress bar | 0.1.3 | a rendered bar during clone; git's native % progress already streams. A custom bar must not touch the redaction pipeline — fail-closed wins, so it waits for a safe renderer |
| Worktree hash tier | next | catch worktree-only bit-rot |
| HF crucial-file completeness | next | verify config/tokenizer presence |
| Historical LFS revisions | next | opt-in past binary versions |
| commit-graph / MIDX deep verify | next | deeper pack verification |
| HF mirror / enterprise override | next | alternate endpoints |
| Conditional git-xet gate | next | require git-xet only when an Xet repo is present |
| Self-hosted GitLab MR refs | next | extend extra refs beyond gitlab.com |
| npm / PyPI routes | parked | package registries |
| api_fetch stdin header | parked | auth header never touches disk |
| log_line redaction | parked | route direct log lines through the filter |

<a id="known-limits"></a>
## Known limits (stated, not hidden)

- Redaction covers captured command output (git, curl, python). Direct log lines
  are not passed through the filter; tokens are never typed at a prompt, so this
  is a defence-in-depth gap rather than a live leak.
- `api_fetch` writes an auth header into a mode-0600 file inside the run temp
  directory, removed by the EXIT trap. A SIGKILL can leave it in `$TMPDIR`.
- A category literally named `q` cannot be typed, because `q` means quit.
- Drive labels come from `stat -c %d`. Without GNU `stat` the label reads
  `drive unknown` rather than guessing.
- A standalone copy reports `build: unknown`; the release filename is the only
  version marker it carries.
- The concurrency lock needs `flock` (util-linux). On a system without it the
  lock menu would misreport contention; install util-linux there.
- Deleting `.log/` mid-run loses that run's log. `tee` holds the file open;
  deleting it removes the name but keeps writing to an unlinked inode that vanishes
  at exit. Healing recreates `.log/` for the next run, not the current one. Never
  delete `.log/` while a run is active.
- Worktree-only bit-rot is invisible today. `git fsck` hashes the object
  database, `lfs fsck` the LFS store, and the pointer scan reads only 64 bytes per
  checkout file. A checkout file that silently rots while `.git` stays healthy
  passes all three; catching it needs the parked hash tier.
- Self-hosted GitLab does not fetch MR refs (only gitlab.com does).
- **The mount check proves existence, not mountedness.** A leftover mount-point
  directory on the root filesystem would pass, and `/run/media/<user>` with no
  drive label derives itself, exists while a drive is mounted, and sits on tmpfs
  (RAM). Always name the label and a subfolder. A `findmnt`-style proof and a
  label requirement are planned (0.1.3).
- **A save regenerates the config file.** Comments and unknown keys you added by
  hand are not preserved; `load_config` counts them and warns. The header says so
  too. Nothing in the tool requires you to edit that file.
- **The config is machine-local.** Syncing `~/.config` between machines carries
  paths that may not exist on the other machine; the guards will refuse them, but
  the routing will look wrong there.
<a id="gate-harness"></a>
## The gate harness, in depth

`passiveclone-gate.sh` is an optional development tool that automates the
automatable parts of the release gate, so the comprehensive gate is less tedious
to run. It is not needed to use passiveclone.

**What it is.** A scratch-only test runner. It sources `passiveclone.sh` to load
the *real* functions — the script's `if [[ ${BASH_SOURCE[0]} == "$0" ]]` guard
means sourcing does *not* run `main`, so no download, no prompts, no network.
The harness then calls those functions directly against throwaway directories it
creates, and prints `PASS`/`FAIL` per cell with a final summary and exit code.

**Why scratch-only is safe.** Every directory it touches is created under a
single throwaway base inside your own cache (`~/.cache/passiveclone-gate-<pid>`),
and the whole base is deleted by an EXIT trap. It never reads, writes, or deletes
any real archive, your `~/Downloads`, or any configured root. The destructive
gate steps (deleting `repo/`, deleting markers) happen only to these scratch
dirs. Your real archive is never touched by the harness.

**How to run it.**

```bash
bash passiveclone-gate.sh
```

It expects `passiveclone.sh` beside it (or set `PC=/path/to/passiveclone.sh`).
It needs `git`, `flock`, and GNU `stat`/`id` for the ownership and lock cells.

**What it covers (automatable cells).**

- Static: `bash -n`; exactly one shebang `^#` line; exactly one `main "$@"`;
  no `set -x`.
- Deletion matrix, internal disk: intact layout idempotent; `repo/` deleted;
  `.log/` deleted; `.summary/` deleted; any two deleted; all three deleted (empty
  dir adopted); whole dir missing (created); root marker deleted but repo marker
  present (legacy re-stamp); both markers deleted with a full repo (refused);
  both markers deleted but passiveclone logs present (inferred, refused);
  foreign non-empty dir (refused).
- Guards: relative / traversal / `/` / `$HOME` / shallow / system paths refused;
  read-only dir refused by the ownership guard; `mount_point_of` derivation;
  unmounted-drive path refused and nothing created.
- Routing: `root_for_host` returns the slot root for an assigned host and the
  default for an unassigned one; `logdir_for_root` for default / single / perslot.
- Lock: a held lock makes `lock_root` report busy; after release it acquires.

**Added by the v0.1.2 gate** (run as targeted checks; folding them into the
harness permanently is planned for 0.1.3):

- `mount_point_of` asserted for **every** prefix — `/run/media/<user>/<label>/<sub>`,
  `/run/media/<user>/<label>`, `/media/<label>/<sub>`, `/mnt/<label>/<sub>/<deep>`
  and a non-mount path. The missing `/run/media` assertion is how issue #23 shipped.
- `canonical_path` on trailing slashes, duplicate slashes, `/`, traversal and
  relative input; `normalize_routing` + `unique_roots` proving one directory
  spelled two ways yields exactly one root.
- `place_log` called twice with the same primary, then with a mirror, then with a
  different primary — all must succeed and preserve earlier log lines.

**What it does NOT cover (stay manual).**

- Mounted-drive subfolder creation (needs a real mounted drive).
- Adopting your real multi-TB archive with zero bytes re-downloaded.
- Real network clones / updates and the full verification path.
- The three leak greps (delivered separately; run them after an authenticated run).
- Ownership refusal for a dir owned by another user (needs root to set up).
- Interactive flows: the save-or-discard quit prompt, the post-failure ask, review
  `[1]`/`[9]` re-entry, and "Ctrl+C must never prompt".

These are listed as `MANUAL` in the harness output so you know exactly what is
left. The harness exit code is 0 only if every automatable cell passed.

**How to read the output.** Each cell prints `PASS <name>` or `FAIL <name>`; on
FAIL the captured function output is shown indented so you see the reason. The
final line is `RESULT: pass=<n> fail=<n> manual=<n>`. A non-zero exit means at
least one automatable cell failed — fix it and re-run before tagging.

<a id="development"></a>
## Development

For working on passiveclone itself (not needed to use it): a checkout holds
`passiveclone.sh`, `README.md`, `passiveclone-gate.sh`, `.gitignore`, `.git`.
Plain git only; internal VCS commands are parked. Tracked files: the four above,
excluded by an allowlist `.gitignore`. Explicit pathspecs only — never
`git add -A`. One commit per change set, gate every change, tag only gated
milestones, then `git push --atomic origin main <tag>`.

Keep the checkout out of any directory you also use as a download directory —
not because the tool refuses it (it warns and proceeds), but because `git status`
should not walk your archives.

<a id="lessons"></a>
## Lessons (inherited, keep alongside the changelog)

- A Python verifier lost indentation, printed nothing, `""` became 0, and the
  script claimed success over a tree of stubs → pure bash + fail-closed `-1`.
- Process substitution swallows exit status → inventory to a temp file, exit
  checked. Same for `lfs ls-files | grep -c` → capture listing and exit separately.
- Inverting clone/materialize order invents fake local root commits.
- `xargs` parses quotes: an apostrophe in a URL killed it → parameter expansion only.
- Verdict functions are called `fn || v=$?`, never `v=$(fn)`.
- A variable assigned inside `$( )` cannot reach the parent — derive such flags
  in the main shell.
- In bash arithmetic an empty string equals 0 — validate before `-eq`.
- An empty variable in a `"$ROOT"/*` guard degenerates to `/*` — refuse when
  unbound. An unchecked marker write is a fail-open hole — check it.
- Name every guard after the resource it protects; re-check every expression
  built from a variable when its lifecycle changes.
- A guard placed before a branch can make that branch unreachable: filtering
  candidates through the full validator silently removed every missing removable
  path, so the advice meant for exactly those paths could never print.
- A concept can outlive its reason. "Code folder" was real when the archive lived
  beside the script; once the script became standalone it was only a constraint
  on the user. Ask what the guard actually protects before keeping it.
- Identity must live outside the thing the user is expected to delete. A
  marker inside `repo/` cannot prove ownership of a directory whose `repo/` was
  wiped. Put the authoritative marker at the root; heal the payload by construction.
- A PID is not a persistent identity. It dies with the process and is
  recycled. Persistent handles are names and paths; per-run uniqueness is the
  runid. Concurrency is solved by host routing plus a kernel lock, not by PID.
- **A hardcoded prefix plus copied indices is a silent off-by-N.**
  `IFS='/' read -r -a` keeps the leading empty field, so in
  `/run/media/<user>/<label>` the user and label are `c[3]` and `c[4]`. The
  `/media` branch looked identical and was right only because its format string
  consumed the `media` component. Derive indices from the array you actually
  built, and assert the derivation once per prefix — including the modern one.
- **A fail-closed guard can disguise its own bug as an environment problem.** The
  refusal said "unmounted drive" while the arithmetic was wrong, so the message
  blamed the machine. When a guard refuses, check the derived value it printed
  before believing its diagnosis.
- **A correct write order is not enough if the state is invisible.** Persistence
  was deferred to `[Enter]` for good reason, but nothing showed that a commit step
  existed, the label said "saved", and quitting discarded silently. The user read
  it as data loss. Show the pending state, name the moment, announce the discard.
- **Idempotence is part of the contract for anything a review jump can re-enter.**
  `ensure_layout` was built idempotent and survived re-entry; `place_log` was not,
  and two menu options quietly depended on it — `mv` onto itself returned 1 and
  turned "confirm" into an infinite loop.
- **A guard on downloads does not automatically guard the config.** Review `[9]`
  wrote the config even when applying the change had failed: an accidental
  force-save. Fail-closed has to be stated for persistence explicitly, and an
  override that nobody asked for is a bug, not a feature.
- **Two spellings of one path are two identities to a string comparison.**
  Canonicalize at every entry point into a table, or dedupe and locking will
  disagree with the filesystem — a run can end up contending with its own lock.

<!-- CHANGELOG:BEGIN -->
<a id="changelog"></a>
## Changelog

<a id="v012"></a>
### v0.1.2 — 2026-12-16 · the config you can see

v0.1.1 fixed the mount-point arithmetic. This release fixes what that bug
exposed: the saved configuration was invisible, the menu promised "saved" before
anything was written, quitting discarded changes silently, and two review jumps
could not re-confirm an unchanged routing. **Nothing about downloading changed.**

The governing principle added here: *treat the user as if they know nothing.* No
answer may be "edit the file" or "delete the file"; every state must be reachable,
explainable and reversible from the prompts alone.

#### Added

- **Routing state markers.** Every line of the routing display now carries
  `[saved]`, `[NOT SAVED]`, `[this run only]` or `[built-in default]`, computed
  against a mirror of what is actually on disk (`remember_saved_routing`,
  `routing_marker`, `slot_saved`). The header names the config path, or says it
  does not exist yet and where it will be created. An unsaved-changes warning
  appears whenever something is pending.
- **`[7]` show the saved config file.** Prints the path, the numbered contents,
  and a plain-language legend for every key; with no file it explains that
  nothing has been saved yet and that `[Enter]` creates it. It also states that
  the file is machine-local and that other users never see your paths.
- **`[8]` why did the last attempt fail?** `finalize_routing` now records the
  failing stage (`validate` / `layout` / `lock` / `logdir` / `config`) and root.
  `[8]` prints them and re-runs the *same read-only checks* live — it creates
  nothing. If the cause was fixed in the meantime it reports that the root passes
  now and to press `[Enter]`. The diagnosis doubles as a re-check button.
- **Save-or-discard on quit.** `q` asks first **only when routing changes are
  unsaved**: `[Enter]` quit without saving, `[1]` save first then quit, `[2]` go
  back to what you were doing, `[q]` quit without saving. `[1]` runs the full
  check-and-build sequence before writing. If it fails, the reason is announced
  and a second ask offers `[1]` return to the routing menu or `[Enter]`/`[q]` quit
  anyway. A one-shot guard makes any nested `q` quit immediately, so the
  confirmation can never recurse. Ctrl+C and EOF are never delayed by a prompt.
- **Discard notice on every exit.** `finish` and the summary footer state when
  unsaved routing changes were discarded and name the config file that was not
  written.
- **Config provenance header.** `write_config` writes a comment block: what wrote
  it, the build id, the timestamp, a legend for every key, the machine-local
  notice, and the fact that a save regenerates the file. `load_config` already
  ignored `#` lines, so this is backward compatible.
- **Drop warnings.** `load_config` counts comment lines and unknown keys and warns
  that a save will not preserve them, instead of destroying them silently.
- **`canonical_path` + `normalize_routing`.** Textual canonicalization (collapse
  `//`, strip trailing `/`) applied at the two points where the table becomes
  real: the end of `load_config` and the start of `finalize_routing` (and
  `apply_log_routing`). It deliberately does **not** resolve `.` or `..`, so
  traversal still reaches the validator and is refused.
- **`pending_notice`** after every mutating routing choice, stating that the
  change is pending and what saves or discards it.

#### Changed

- **Truthful labels.** `[1]`/`[2]` now read "saved when you press `[Enter]`",
  `[4]` reads "never saved", `[6]` reads "reset to the built-in default", and
  `[Enter]` names the whole sequence including SAVE.
- `prompt_routing` no longer clears the pending flag on entry, so arriving from
  review `[1]` preserves an unsaved change instead of silently reclassifying it.
- `[4]` sets an explicit session-only flag, so "this run only" is distinguishable
  from "saved" in the display instead of looking identical.
- Review row 1 shows `[NOT SAVED]` when routing changes are pending.
- `place_log` reports whether it moved the log, re-attached it where it already
  was, or relocated it from a previous root (naming that root, because earlier log
  lines point there).

#### Fixed

- **#28 — `place_log` was not idempotent.** It moved the log onto itself on
  re-entry; GNU `mv` refuses that with exit 1, so review `[1]` → `[Enter]` looped
  back to the routing menu forever and review `[9]` always printed "log location
  not applied". A same-path guard makes re-entry a reported no-op.
- **#29 — review `[9]` persisted a change that had failed to apply.** It called
  `write_config` regardless of `apply_log_routing`'s result — an accidental
  force-save. It now writes only on success and restores the previous log mode
  and directory **in memory** on failure. A failed `write_config` leaves the
  pending flag set, so the quit prompt still knows something is unsaved.
- **#25 — one directory typed two ways became two roots.** Paths were stored as
  typed, so `/x` and `/x/` were distinct to `unique_roots`, and two `flock` opens
  of the same lock file contend even inside one process — the run would be shown
  its own PID as the owner. Canonicalization makes it one root and one lock.
- **#27 / #33 — invisible state and silent discard.** Covered by the markers,
  labels, quit prompt and discard notice above.
- **#30 — the config was anonymous and lossy.** No header, no provenance, and
  hand-added comments vanished on the next save with no warning.

#### Won't do

- **#34 — an explicit "save anyway" for a routing that fails validation.**
  Considered and rejected. It would put an asterisk on the one rule that is
  currently clean — *never persist what could not be validated and built* — and an
  advanced escape hatch contradicts treating the user as knowing nothing. The real
  need (a drive that is not plugged in yet) is answered by `[8]`, which says to
  mount it and press `[Enter]`, and by `[6]`, which resets from the menu. Removing
  #29's accidental force-save and refusing to add a deliberate one is one coherent
  decision.

#### Kept

- Every download behaviour, verdict, guard order, redaction rule and log line
  outside the routing/config area. The finalize order is unchanged:
  validate → heal → lock → place logs → persist.
- Per-run options (verification, submodules, extra refs) are still asked every run
  and still never persisted, so `q` at those prompts never asks about saving.
- No auto-deletion except the user-elected husk delete; read-only lists;
  `q` means quit everywhere; emoji never inside table cells; nothing written
  beside the script.

#### Docs

- Issue rows #23–#34 added; #21/#22 retargeted to 0.1.3.
- Status section simplified: every changelog entry is gated and published unless
  it says otherwise, instead of enumerating versions.
- Prompt preview and Prompt 1 rewritten for the new menu, markers and quit flow;
  Configuration rewritten around "you never need to touch this file".
- Four design rules added (know-nothing user, visible state, label as promise,
  idempotence for re-enterable functions) and fail-closed extended to persistence.
- Six lessons added, including the off-by-N and the accidental force-save.
- Known limits: mountedness-vs-existence and tmpfs, config regeneration,
  machine-local config. The trailing-slash limit is removed because it is fixed.

#### Gate

`bash -n`; static checks (single shebang, single `main "$@"`, no `set -x`); the
scratch harness; targeted cells for `mount_point_of` across all prefixes,
`canonical_path`, `normalize_routing` + `unique_roots` dedupe, and `place_log`
re-entry (same primary, with mirror, different primary). Manual: review `[1]` →
`[Enter]` → `[Enter]` confirms instead of looping; review `[9]` twice unchanged,
then with an unwritable directory (refused, old mode kept, config untouched);
`q` with pending changes from several prompt types; `q` with nothing pending must
not prompt; Ctrl+C mid-download must not prompt; nested `q` inside the quit
confirmation exits immediately; a trailing-slash default plus a slash-free slot
for the same directory yields one lock; a real udisks-mounted drive run; one clone
plus an up-to-date rerun; the three leak greps. Tag only after the gate passes;
`git push --atomic origin main v0.1.2`.

#### Deferred to 0.1.3

Mountedness proof + `/run/media` label requirement (#26), permanent derivation
cells in `passiveclone-gate.sh` (#24), the clone progress bar (#21) and the legacy
changelog expansion (#22).

#### Status

Gated and published.

<a id="v011"></a>
### v0.1.1 — 2026-12-16 · correct `/run/media` mount-point derivation

A one-line bugfix release. On a systemd desktop, external drives mount under
`/run/media/<user>/<label>` — the exact path shape the mount-point guard got
wrong, so the two-disk workflow (GitHub on the internal disk, Hugging Face on the
external drive) was refused at the routing prompt even with the drive mounted.

#### Fixed

- **`mount_point_of` derived `/run/media/run/media` for every `/run/media` path.**
  The branch hardcoded the `/run/media/` prefix but reused the array indices of
  the `/media` branch. `IFS='/' read -r -a c` keeps the leading empty field, so
  for `/run/media/<user>/<label>/<sub>` the elements are
  `c[0]="" c[1]=run c[2]=media c[3]=<user> c[4]=<label> c[5]=<sub>`: the printed
  mount point was built from `run` and `media` instead of the user and label.
  The branch now uses `c[3]`/`c[4]` with a `${#c[@]} -ge 5` field-count guard, so
  `/run/media/<user>/<label>/<sub>` resolves to `/run/media/<user>/<label>`, and
  the mount point itself resolves to itself. A path with no label falls back to
  the unchanged path, exactly as before.
- **The refusal hit existing directories too, not just creation.**
  `validate_path_common` runs the mount check for every `/media`, `/mnt` and
  `/run/media` path, present or absent, so a mounted, writable, already-populated
  external drive was refused with "the mount point is missing" — a diagnosis that
  blamed the machine for the guard's own arithmetic.
- **Suggestions and `mkdir` advice for `/run/media` were unreachable.**
  `suggest_download_dirs` uses the same derivation: the advice loop skipped every
  candidate whose mount point did not exist, and the validated-alternatives loop
  refused them all. Both work again with no change to that function — one
  derivation, one fix, three call sites healed.
- `/media/<label>` and `/mnt/<label>` were **correct and are untouched**. Their
  `'/%s/%s'` format string already consumes the `media`/`mnt` component, which is
  why the copied indices happened to work there and nowhere else.

#### Changed

- Nothing else. One line of behaviour changed; no prompt, verdict, guard order,
  routing rule, config key or log line was altered.

#### Kept

- Every path guard, the fail-closed finalize order, recognition tiers,
  ownership/writability checks, per-root locking, husk menu, repair guidance,
  redaction, env-only tokens, scrubbed `.git/config`, smudge-off first clone, the
  never-toggleable pointer scan, read-only lists, `q` quits everywhere, and no
  auto-deletion.
- The safety property itself: a missing mount point is still refused and
  passiveclone still never creates a mount point. Only the derivation was wrong;
  the rule was right.

#### Docs

- Issue **#23** records the bug and its blast radius; **#24** records that no gate
  cell asserted the `/run/media` derivation, which is why it shipped.
- Two gaps found while fixing it were documented rather than silently patched:
  **#25** trailing slashes making one directory two roots (fixed in v0.1.2), and
  **#26** existence-vs-mountedness plus `/run/media/<user>` on tmpfs (planned).
- Guards section spells out the three derived shapes; two new lessons: a
  hardcoded prefix plus copied indices is a silent off-by-N, and a fail-closed
  guard can disguise its own bug as an environment problem.

#### Gate

`bash -n`; the static checks; the scratch harness; a targeted `mount_point_of`
assertion over `/run/media/<user>/<label>/<sub>`, `/run/media/<user>/<label>`,
`/media/<label>/<sub>`, `/mnt/<label>/<sub>/<deep>` and a non-mount path; a real
udisks-mounted drive run — existing folder adopted, missing subfolder created on
the mounted drive, unmounted label refused with nothing created; one clone into
the external-drive slot in quick mode plus an up-to-date rerun that still
verifies; internal-disk root still validated and `~/Documents` still refused; the
three leak greps including the full-token grep.

#### Status

Gated and published.
<a id="v010"></a>
### v0.1.0 — 2026-12-16 · layout self-healing, host routing, log routing, safe concurrency

The complete, gated v0 scope. This release makes the layout survive any deletion,
lets one run fan out to several disks by host, lets two instances run safely at
once, and turns the old crash dead-ends into guided choices.

#### Added

- **Layout self-healing.** `ensure_layout(dir)` is the single owner of the layout
  invariant: it `mkdir -p`s `repo/`, `.log/`, `.summary/`, writes both markers,
  checks every exit code, and is idempotent. Deleting any part — `repo/`,
  `.log/`, `.summary/`, any two, all three, or the whole root — is rebuilt at the
  identical path on the next run. Healing creates; it never removes.
- **Root marker.** `<root>/.passiveclone-archive` is now the authoritative identity
  proof, living outside the deletable `repo/`. The repo marker is still written
  (dual markers) for legacy recognition of v0.0.1–v0.0.3 archives and to rescue a
  deleted root marker. Both are existence-only; contents are informational and
  never parsed or sourced. `stamp_marker` writes and checks each.
- **Mount-point-scoped never-create.** `mount_point_of` derives the mount point
  from the prefix (`/run/media/<user>/<label>`, `/media/<label>`, `/mnt/<label>`).
  A missing mount point is refused (an unmounted drive); a mounted drive with a
  missing subfolder is created; a download dir that is the missing mount point
  is refused. The safety property is preserved exactly; only its scope is
  corrected. (The `/run/media` derivation itself was wrong until v0.1.1 — see #23.)
- **Recognition tiers.** `download_dir_state` returns `ready` (root marker),
  `legacy` (repo marker), `empty`, `missing`, `inferred` (passiveclone-named logs
  but no marker), or `unrecognised`. Positive evidence of ownership, never
  "non-empty means ours".
- **Inferred-directory guidance.** `inferred_guidance` refuses to auto-adopt an
  inferred directory (fail-closed) and prints a deep explanation plus two
  deliberate remedies (touch the root marker, or empty/move the contents). A fresh
  marker is fully equivalent to a deleted one.
- **Ownership + writability guard.** `check_ownership` requires `-O` AND `-w` on
  the target or its nearest existing parent before any heal/create, naming the
  owner, your user, the `ls -ld` line, and the remedies. Root over a user-owned
  directory is refused.
- **Host routing.** A routing table maps hosts to roots: a default root plus up to
  10 mix-and-match slots (`prompt_routing`, `prompt_per_host`,
  `prompt_custom_slots`, `root_for_host`, `unique_roots`). Modes: one path for all
  hosts, per-host paths, or custom slots. Unassigned hosts fall back to the
  default. One run can fan out to two disks; two instances reading the same table
  split by host with no per-instance state.
- **Log routing.** `logdir_for_root` + `prompt_log_location` give three modes
  (default / single / perslot). `place_log` moves the temp log to the primary
  destination and mirrors the full log identically to every destination
  (multi-`tee`), preserving verbose-from-line-one in each. The summary is mirrored
  too. Review `[9]` changes it right before download via `apply_log_routing`.
- **Per-root concurrency lock.** `lock_root` / `acquire_all_locks` hold a kernel
  `flock` on `<root>/.passiveclone.lock` (PID + start + runid written inside). A
  second instance on the same root is notified and offered wait / take turns,
  choose another directory, or quit. The first instance is never interrupted; the
  kernel auto-releases on exit or death, so there are no stale locks.
- **Review `[8]` input source.** Re-select single / paste / file from the review
  screen; it re-runs pre-flight with fresh probes.
- **Husk menu.** `husk_menu` replaces the old "non-empty non-repo folder refused"
  dead-end with rename-aside / delete-folder / re-attach / skip. Re-attach does
  `git init` + remote add, then the normal fetch + force-reset, reusing existing
  bytes. Delete is the one user-elected, announced, single-repo exception to
  never-auto-delete.
- **Repair guidance.** `print_repair_guidance` is called when `git fsck` or
  `lfs fsck` proves corruption: it names the corrupt objects from the fsck output
  and prints safest-first exact commands plus irreparable advice. Detection only;
  nothing is auto-repaired or auto-deleted.
- **Multi-key configuration.** `write_config` / `load_config` persist and
  whitelist-parse `download_dir`, `slotN_dir`, `slotN_hosts`, `slotN_logdir`,
  `log_mode`, `log_dir`. Never sourced; unknown keys reported and ignored; atomic
  temp+rename; written only after the routing is validated and built.
- **Per-item root.** `it_root` records each item's routed root; the
  target-escapes-root guard now checks against that root, not a single global.
- **Gate harness.** New optional `passiveclone-gate.sh`: a scratch-only runner
  that sources the real functions (main not run) and automates the static checks,
  the internal-disk deletion matrix, the guards, routing and the lock, printing
  PASS/FAIL per cell. Mounted-drive, archive-adoption, network and leak cells stay
  manual and are listed as MANUAL.
- **README overhaul.** Detailed table of contents; feature table with an
  introduced-in column and planned/parked rows; issue tracker; supported-OS table;
  prompt preview with jump links; explicit anchors; bracketed host homepage links;
  verbose changelogs for v0.0.1–v0.1.0; an in-depth gate-harness section.

#### Changed

- GitHub pull refs and GitLab MR refs are ON by default (HF pr refs already
  were). The per-run skip toggles stay and the cost warning is kept. Hosts panel
  and prompts updated to say "ON by default".
- The directory prompt became the routing prompt. `[Enter]` now validates,
  heals, locks, places logs and persists; `[1]` all-hosts, `[2]` per-host,
  `[3]` custom slots, `[4]` this-run-only, `[5]` log location, `[6]` reset.
- **Fail-closed finalize order.** `finalize_routing` validates every root, then
  heals, then locks, then places logs, then persists — a directory that could not
  be built is never saved. This also fixes the old reset asymmetry (the config was
  cleared before validating).
- `relocate_log` was reduced to moving the log. Creation moved into
  `ensure_layout`; placement/mirroring into `place_log`. Creation and relocation
  are no longer the same job.
- Summary footer now reports active roots and log mode; the summary is
  mirrored to every log destination.
- Tool overview adds `flock` to the optional row (the concurrency lock needs it).
- Versioning paragraph declares v0.1.0 the complete, gated v0 scope.

#### Fixed

- Wiping `repo/` (leaving `.log/` + `.summary/`) was refused as "unrecognised"
  because the identity proof lived inside the deleted folder. The root marker
  breaks that circle.
- A deleted download folder on a mounted HDD could not be recreated because any
  missing path under a mount root was refused. Now only a missing mount point is
  refused.
- The reset choice cleared the saved config before validating the new directory.
- Concurrent instances fought over the single saved default (last writer wins).
  Host routing removes the contention.
- Two instances writing the same directory raced on git's index. The per-root
  lock makes the second back off cleanly.
- A power-loss husk was a dead-end refusal; it is now a guided choice.
- fsck reported corruption with no way forward; it now gives exact repair advice.

#### Removed

- The single-key-only config limitation (replaced by the routing table).
- The blanket "never create any missing path under a mount root" rule (narrowed
  to the mount point).
- The "attach mode is not part of v0" refusal (replaced by the husk menu, which
  includes re-attach).

#### Kept

- Every existing path guard: absolute-only, traversal refusal, protected/system
  paths, depth ≥ 3, target-escapes-root, non-empty-unrecognised refusal.
- Fail-closed verdicts, the never-toggleable pointer scan, redaction on captured
  streams, env-only tokens, scrubbed `.git/config`, credential-URL rejection.
- Smudge-off first clone on every host; HF mixed reset vs generic hard reset;
  hash-compared updated-vs-current; extra refs in the same fetch as heads.
- Read-only list files; `q` quits everywhere; emoji never inside table cells;
  nothing written beside the script; no auto-deletion except the user-elected
  husk delete.

#### Docs

- New top-level table of contents, feature table, issue tracker, OS table, prompt
  preview, changelog jump list, bracketed host links, explicit anchors.
- Verbose changelog entries for v0.0.1–v0.0.4 (expanded) and v0.1.0.
- In-depth gate-harness section; planned-features table including legacy
  changelog expansion and the clone progress bar (both then targeted at 0.1.1,
  retargeted to 0.1.3 in v0.1.2).
- v0.0.4 status flipped to "Gated and published" under the assume-published
  convention (the README ships only after the gate passes).

#### Parked to 0.1.1 (later retargeted to 0.1.3)

- **Clone progress bar.** git's native percentage progress already streams during
  clone. A rendered bar must not touch the redaction/tee pipeline, so it waits for
  a safe renderer — fail-closed wins over cosmetics.
- **Legacy changelog expansion.** The alpha/beta histories will be expanded with
  precise per-update detail.

#### Known limits added

- The concurrency lock needs `flock` (util-linux); without it the lock menu would
  misreport contention.
- Deleting `.log/` mid-run loses that run's log (tee writes to an unlinked inode).
- Worktree-only bit-rot remains invisible to current checks (hash tier planned).
- Self-hosted GitLab still does not fetch MR refs.

#### Gate

The v0.1.0 gate suite: `bash -n` + single-main + shebang-only static checks; the
scratch gate harness (internal-disk deletion matrix, guards, routing, lock,
unmounted refusal); manual mounted-drive creation and real-HDD wipe; adoption of
the existing multi-TB archive in quick mode with zero bytes re-downloaded;
`~/Documents` still refused; one GitHub repo cloned then up-to-date and still
verified; and the three leak greps including the full-token grep. Tag only after
the gate passes; `git push --atomic origin main v0.1.0`.

#### Status

Gated and published.

<a id="v004"></a>
### v0.0.4 — 2026-12-14 · standalone script, worktree warning

#### Removed

- The **code-folder concept**. `code_folder_overlap()` and its refusal are gone.
  `passiveclone.sh` reads nothing from its own directory, so where the script
  lives has no bearing on where archives go. A download directory that contains,
  or sits inside, the script's directory is no longer rejected. The concept had
  outlived its reason: it was real when the archive lived beside the script, but
  once the script became standalone it was only a constraint on the user.

#### Changed

- Overlap is now a **warning about a git worktree**, the real hazard.
  `git_worktree_at()` asks `git rev-parse --show-toplevel` at the nearest existing
  directory: if it answers, the worktree is named, the cost is explained
  (`git status` walks terabytes; `git add -A` could stage the collection), and the
  run proceeds; if it does not answer, nothing is printed. Someone running a loose
  `.sh` from `~/bin` never sees the message.
- Alternative-directory suggestions are anchored to the path you tried, not
  the script's location: a sibling `<path>-archive`, a child `<path>/passiveclone`,
  a parent-level `passiveclone-archive`, and the built-in default. Drive labels
  compare against the refused path's device.
- Suggestions are offered on the refusals where they help: a non-empty
  unrecognised directory, or a `repo/` without the archive marker.
- Dashboard and summary say `script location` instead of "code folder
  (untouched)". `stat` joins the optional-tool overview row, since drive labels
  depend on it.

#### Kept

- `script_dir` and the git-derived build identity remain as information. A
  standalone copy reports `build: unknown` — the honest answer, not a guess.
- "Nothing is ever written next to the script" is unchanged: logs start in the run
  temp directory and move into the chosen download directory.
- Every other guard untouched: absolute paths, traversal, protected and system
  paths, depth, removable-media never-create, marker recognition,
  target-escapes-root, and no auto-deletion.

#### Docs

- New **Get it** section: download one file, `chmod +x`, run. No clone required.
- "Development (code folder)" reframed as **Development** — a developer concern,
  not a tool concept.

#### Status

Gated and published.

<a id="v003"></a>
### v0.0.3 — 2026-12-14 · actionable overlap refusal

#### Added

- The code-folder overlap refusal named **which direction** the overlap ran and
  stated why the guard existed.
- Up to **three alternative download directories**, each re-checked against
  `validate_path_common` and the overlap guard before being printed, so a
  suggestion could not itself be refused on the next keystroke.
- A **drive label** per alternative, from comparing device numbers: `same drive`
  or `DIFFERENT drive`. A path under `/run/media/<user>` that actually sits on the
  internal disk is labelled different, so you cannot be talked into the accident
  the removable-media guard exists to prevent.
- The exact `mkdir -p -- '<path>'` command for a missing removable path, printed
  as advice.
- A fallback line when no alternative could be validated.

#### Changed

- The archive-recognition rule (`missing` / `empty` / `unrecognised` / `unmarked`
  / `ready`) moved into one function used by both the validator and the
  suggestion list, so advice and guard could never disagree.
- The suggestion helper saved and restored `validated_root`, because it calls a
  function that writes that global.

#### Fixed

- A guard placed before a branch had made that branch unreachable: candidates
  were filtered through the full validator, which refuses missing removable
  paths, so the `mkdir` advice meant for exactly those paths could never print.
  Validated candidates and advice became two separate lists.

#### Status

Gated and published. Superseded in part by v0.0.4, which removed the overlap
refusal itself; the drive labels, `mkdir` advice and shared recognition rule
survive.

<a id="v002"></a>
### v0.0.2 — 2026-12-14 · interaction overhaul and log-placement fix

#### Added

- Review-before-download screen: every setting plus every expected archive
  path (creator expansions included) in one place. `[Enter]` starts, `[1]`–`[7]`
  jump back to a specific prompt, `[q]` quits. Replaces the old destination confirm.
- Persisted default download directory with three choices: set a new saved
  default, use a directory for this run only, or reset to the built-in default.
  Stored in `~/.config/passiveclone/config`, whitelist-parsed, never sourced,
  written atomically.
- Brief explanations at every option prompt: what verification costs, what
  submodules are, what HF/GitHub/GitLab extra refs contain and why the last two
  were off by default.
- Per-target banner and footer with elapsed time, verdict and full path.
- `[q]` quits from every prompt, always saving the log and summary.

#### Changed

- All prompts use numbered options with explicit `[Enter]` and `[q]`.
- Hosts, tools, directories and settings render as bordered ASCII tables. Emoji
  appear in titles and verdicts only, never inside table cells.
- Terminology: "base" → "download directory", `report_summary` → "summary",
  "run log" → "log". Layout is now `<dir>/.log/`, `<dir>/.summary/`, `<dir>/repo/`.
- Separator lines between prompts and around every target.

#### Fixed

- `.log` and `.report_summary` were created in the code folder at startup and
  again in the default directory before any choice was made. The log now starts in
  the run temp directory and moves on selection; early exits fall back to
  `~/.local/state/passiveclone/`.
- `git xet install --skip-repo` fails on git-xet 0.2.1; the tool gate falls back
  to `git xet install` and states which registration path worked.
- Every HF update deleted and re-fetched `origin/pr/*` because `--prune` matched
  the whole `refs/remotes/origin/*` destination. Extra refs now ride in the same
  fetch, with a heads-only retry when the remote has an empty PR set.
- Pre-flight labelled a nonexistent GitHub repo as an auth problem; it now
  reports "DEAD or NO ACCESS".
- The git clone URL was rebuilt from the folder host, turning `localhost:3000`
  into `localhost_3000`. The git URL now keeps the real authority.
- `auth_used` was assigned inside a command substitution, so the log claimed
  "anonymous" on authenticated fetches. It is now derived in the main shell.
- The pointer scan treated an unreadable file as materialized. Unreadable now
  counts as pending, like missing.

#### Status

Gated and published.

<a id="v001"></a>
### v0.0.1 — 2026-12-14 · first gated downloader core

First working passiveclone: the full downloader core, written from scratch in six
batches against the legacy monolith's mechanics.

- **Startup**: banner, hosts/tools/directories overview, mandatory tool gate with
  install hints, directory prompt with log relocation, five per-run option
  prompts, verbose logging from line one, report on every exit.
- **URL pipeline**: pure parameter-expansion trimming, query/fragment removal,
  scheme and credential rejection, traversal refusal, browser-segment stripping,
  host normalization, and separate git-URL / folder builders.
- **Hosts**: GitHub, Hugging Face, GitLab, Codeberg, Bitbucket, ModelScope,
  self-hosted and generic http(s). Creator expansion with per-host APIs,
  private-inclusive listing where the token allows it, paging caps and
  order-preserving dedupe, confirmed before any download.
- **Clone / update**: smudge-off first clone on every host, full-history fetch,
  unshallow repair, discovered default branch, local branch mirroring, optional
  extra refs, isolated submodule handling, HF mixed reset vs generic hard reset,
  fake-root repair.
- **Materialization**: lfs pull → forced re-smudge → pinned HF snapshot fallback,
  proven by the pure-bash pointer truth detector.
- **Verification**: quick/full split, `git fsck --no-dangling --full`,
  exit-separated `lfs fsck`, recursive submodule fsck, metadata with a live
  `ls-remote` HEAD comparison. Skipped is never "verified".
- **Auth**: env + saved HF login chain, whoami check, redaction on captured
  streams, origin scrubbed after each repo, credential URLs rejected.
- **Reporting**: per-item status/action/category/URL/commits/size/full path,
  creator aggregates, dead-link list with line numbers, honest exit codes,
  interrupt leaves the partial on disk.

#### Gate

Gated with 12 real runs: a tiny GitHub repo (new, then update), a small HF LFS
repo (quick then full), a 3.3 GB HF model under a category header, an 8-repo
creator expansion, a repo with ~250 submodules (correctly reported BAD when
upstream submodules were unreachable), a dead-link refusal, ModelScope URL
mapping and interrupt, and argument / non-TTY refusals.

#### Status

Gated and published.
<!-- CHANGELOG:END -->

<a id="legacy-alpha"></a>
## LEGACY — alpha: the srcdl monolith (`0.1.0-alpha`)

Historical documentation. The ~7000-line Bash monolith archived GitHub, HF,
GitLab, Codeberg, Bitbucket, self-hosted hosts, npm and PyPI with flags, a
timer/supervisor, per-destination locks, and internal VCS commands. Its three
golden rules — **fail closed, never lie in the summary, never leak a token** — are
passiveclone's design rules. Superseded; mechanics reference only. A verbose,
precise per-update expansion of this history is planned for 0.1.3.

- **Era I (v0.0.1–v0.0.20, private):** the git cloner. List-driven clone/update,
  real exit codes, submodules protected from the main repo, Xet support,
  creator/org expansion, fetch+reset replacing pull, full raw output on failure,
  blob-filter clone dropped.
- **Era II (v0.0.21–v0.0.30, private):** the merged archiver. git+hf merged; the
  HF pipeline rewrite inverted clone/materialize order (smudge-off clone →
  LFS/Xet → pointer proof → pinned fallback); token chain + whoami + access probe
  redaction; the integrity library (fsck, lfs fsck, worktree tiers, crucial
  files); the shard-accounting fix (tensor bytes, not file sizes). The condemned
  workaround: `git lfs track` + a local commit — rewrote `.gitattributes` and
  invented an upstream-nonexistent commit; a permanent anti-regression warning.
- **Era III (v0.0.31–v0.0.35, private):** one code folder, two disks.
  Per-destination state/locks/summaries, adopt-never-move migration, internal git
  VCS. Four fail-open holes found and closed: unbound delete guard, silent disk
  check, package routes bypassing guards, pasted token surviving scrub.
- **Public release `v0.1.0` (2026-11-25), now `0.1.0-alpha`:** category groups as
  folder map, folder-follows-map relocation, privacy scrub, changelog as single
  source of truth.

The full alpha changelog and label decoder live in the legacy archive; labels
there are documentation only, never retagged.

<a id="legacy-beta"></a>
## LEGACY — beta: the cancelled clean rewrite (`0.1.0-beta`)

Historical documentation. A prompt-only, comment-free Bash rewrite: base +
`repo/ log/ report_summary/` layout, `[category]` lists, a URL parser with
separate git-URL/folder builders, ModelScope support, pre-flight probe,
smudge-off clone on every host, truth detector, pinned HF fallback, quick/full
verification split. Public-only by design. **Cancelled before shipping or
gating**; superseded by passiveclone, which keeps its proven mechanics and changes
the contract:

- auth/private repos moved from "future work" into v0 (saved-login chain,
  redaction, per-host tokens, scrub);
- startup dashboard (hosts / tools / directories) added;
- mandatory tool gate with install hints, refuse-before-download;
- every feature asked per run (verification, submodules, HF pr, GitHub pull,
  GitLab MR refs);
- hidden `.log/` + `.summary/` under the download directory (collision-proof);
- creator expansion confirms counts before downloading;
- legacy markers and migration dropped — fresh archives only.

Its git history, where it exists, is the beta changelog; preserved as history,
never shipped, never retagged. A precise per-update expansion is planned for 0.1.3.