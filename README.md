# passiveclone

Prompt-only, fail-closed, full-history git cloner. One file, no flags, no timer,
no locks. URL → clone/update → materialize real bytes → prove → report.

> **Status:** `v0.0.1`, `v0.0.2` and `v0.0.3` are gated and published. `v0.0.4`
> is written; its gate is pending at the time of this entry. Nothing is
> "verified" until it has actually run.

## Get it

Download `passiveclone.sh` — the raw file, or the zip/tar.gz from a release —
then:

    chmod +x passiveclone.sh
    ./passiveclone.sh

That is the whole installation. The script reads nothing from its own directory:
config lives in `~/.config/passiveclone/`, lists come from a path you type, logs
start in a temp directory and move to the download directory you choose. Put the
file anywhere — `~/bin`, a USB stick, `/tmp` — and it behaves identically. You do
not need to clone this repository to use it.

## Versioning

Releases are git tags only — there is no version string inside `passiveclone.sh`.
The banner identity comes from `git describe --tags --always --dirty`. A
standalone copy has no `.git`, so it reports `build: unknown`: the honest answer,
not a guess. The release filename carries the version.

| Lineage | Label | Status |
|---|---|---|
| Legacy srcdl monolith (~7000 lines) | `0.1.0-alpha` (legacy) | superseded; mechanics reference only |
| Cancelled clean rewrite | `0.1.0-beta` (cancelled) | cancelled before shipping; mechanics reference only |
| **passiveclone** | `v0.0.1` onward | active, this repository's tags |

Alpha and beta are semver pre-releases of the `0.1.0` passiveclone delivers.
Neither predecessor's tags are reused or retagged. `v0.1.0` is reserved for the
complete, gated v0 scope; `v1.0.0` when the parked features land and stability is
proven.

## The contract — what "downloaded" is allowed to mean

1. **All history**: every commit, branch and tag reachable from the remote.
   Never shallow, never blob-filtered, never a locally invented root commit.
2. **All real bytes for the current checkout**: no 130-byte LFS/Xet pointer stubs
   masquerading as files. Historical binaries are parked (opt-in later).
3. **Zero local commits**: HEAD is always a commit that exists upstream.
4. **Zero modified tracked files**: no rewriting `.gitattributes`, no adding
   ignore entries, no "helpful" fixups.
5. **Fail closed**: if success cannot be proven, report failure or unknown.
   Unknown is never 0. A skipped check is SKIPPED, never verified.

## Usage

    ./passiveclone.sh

No arguments, no flags (any argument → exit 3). Requires an interactive terminal;
cron and pipes are refused with exit 3 and never block on `read`.

Every prompt is numbered, shows `[Enter]` explicitly, and accepts `[q]` to quit
gracefully — the log and summary are always saved. Prompts, in order:

1. **Download directory**
   - `[Enter]` use the current default
   - `[1]` set a new **saved** default (permanent)
   - `[2]` use another directory **this run only** (not saved; good for testing)
   - `[3]` reset the saved default to `~/Downloads/passiveclone`
2. **Run options** — each asked every run, `[Enter]` keeps the current value:

   | Option | Default | Alternative |
   |---|---|---|
   | Verification | `full` (git fsck + lfs fsck) | `quick` (pointer proof only) |
   | Submodules | yes | skip this run |
   | HF pr refs (`refs/pr/*`) | yes | skip |
   | GitHub pull refs (`refs/pull/*/head`) | **off** | enable (can be enormous) |
   | GitLab MR refs (`refs/merge-requests/*/head`) | **off** | enable (can be enormous) |

   Each prompt explains what the option means and what it costs.
3. **Input** — `[1]` single URL · `[2]` paste (empty line ends) · `[3]` path to a
   `.txt` list · `[4]` quit.
4. **Category** (where applicable), then **pre-flight** and the dead-link gate.
5. **Review before download** — every setting and every expected archive path in
   one screen. `[Enter]` starts; `[1]`–`[7]` jump back to a specific prompt;
   `[q]` quits without downloading.

Chosen options are printed in the run plan, the log and the summary footer, so an
old log always explains itself.

## Startup dashboard

Printed before any input prompt, all local-only (zero network calls):

- **Hosts** — supported hosts, creator-listing support (ModelScope = UNSUPPORTED,
  shown honestly), npm/PyPI shown as PLANNED.
- **Tool check** — per tool: version or MISSING, what it unlocks, and the exact
  install command for anything missing.
- **Directories** — script location, built-in and saved defaults, config path,
  archive/log/summary paths, free space, marker status.

Tables use ASCII `+ - |` so they survive SSH and every log viewer. Emoji appear
in titles, prompts and verdicts only — never inside a table cell, where
double-width glyphs would break column alignment.

## Tools

Mandatory for the cloner. Missing tools mean **warn + install hints + refuse
(exit 3) before any download**, never a wasted partial run.

| Tool | Unlocks |
|---|---|
| `git` | everything |
| `git-lfs` | LFS bytes + `lfs fsck` |
| `git-xet` | Hugging Face Xet repos |
| one of `hf` / `huggingface-cli` / `uvx` / `python3+huggingface_hub` | HF snapshot fallback + saved-login token |
| `curl` **or** `python3` | creator listing, API calls, JSON |

Verification needs **zero extra installs**: `fsck` ships inside git, `lfs fsck`
inside git-lfs. Verification depth is a per-run choice, not an install question.
`realpath`, `df`, `du`, `stat` are optional; overview cells say `unknown` when
unreadable, and drive labels need GNU `stat`.

Filter registration runs once per run. `git xet install --skip-repo` is tried
first; builds without that flag fall back to `git xet install`, and the log states
which path worked.

## Directories

    ~/Downloads/passiveclone/            download directory (default, changeable)
    ├── .log/passiveclone-<runid>.log    verbose per-run log
    ├── .summary/summary-<runid>.txt     per-run summary
    └── repo/                            archives
        └── .passiveclone-archive        marker proving this is an archive

`runid` = `YYYYmmdd-HHMMSS-<pid>`, shared by log and summary so they correlate.

**Nothing is created until a directory is chosen.** The log starts in the run's
temp directory and is moved into `<directory>/.log/` on selection, with every
earlier line preserved. Nothing is ever written next to the script. A run that
ends before a choice keeps its log and summary in `~/.local/state/passiveclone/`
(`$XDG_STATE_HOME` honoured) and announces the path.

Logs and summaries live under the download directory, so a development checkout
stays clean for git pushes. Both files are written on **every** exit — success,
failure, quit, refusal, Ctrl+C — and kept forever. Logging is verbose from the
first script line.

## Configuration

`~/.config/passiveclone/config` (or `$XDG_CONFIG_HOME/passiveclone/config`) holds
one key:

    download_dir=/absolute/path

It is parsed against a whitelist and **never sourced**, so a typo or a hostile
line cannot execute. Unknown keys are reported and ignored. Written atomically
(temp file + rename) only when you choose `[1]` or `[3]` at the directory prompt.

## Guards (all fail-closed, all before any path is built)

- Absolute paths only; `..` and `.` components refused; `/`, `$HOME` and system
  paths refused (`/run/media/*` allowed); depth ≥ 3 components required.
- A missing path under `/media`, `/mnt`, `/run/media` is **refused, never
  created** — that is exactly what an unmounted drive looks like.
- Non-empty directory without `repo/` → refused. Non-empty `repo/` without the
  marker → refused. Empty → adopted and stamped, and the marker **write's exit
  code is checked**. These two refusals also offer alternatives (below).
- A directory inside a git worktree produces a **warning**, not a refusal
  (below). The marker guard is what does the fail-closed work.
- Target exists but is not a directory → refused. Repo path containing `..` or a
  leading `/` → refused before joining. Resolved target outside the repo root →
  refused.
- Interrupt: the partial is left on disk, announced with its full path +
  INCOMPLETE + rerun-to-repair. **Nothing is ever auto-deleted.**

### When the directory sits inside a git worktree

passiveclone does not care where the script lives. What it does care about is a
git worktree: archives inside one make `git status` walk terabytes and risk
`git add -A` staging your model collection.

`git rev-parse --show-toplevel` is asked at the nearest existing directory. If it
answers, the worktree is named, the cost is stated, and the run **proceeds** —
it is your choice, and an allowlist `.gitignore` in that repo is the second
defence. If it does not answer, nothing is printed at all. Someone running a
loose `.sh` from `~/bin` never sees this message.

### When a directory is refused

Two refusals offer a way out: a non-empty directory with no `repo/` inside, and a
`repo/` that is non-empty without the marker. For those, passiveclone prints:

- up to **three alternative directories** derived from **the path you tried** — a
  sibling `<path>-archive`, a child `<path>/passiveclone`, a parent-level
  `passiveclone-archive`, and the built-in default. Each is re-checked against the
  *same* guards before it is printed, so a suggestion cannot itself be refused on
  the next keystroke;
- a **drive label** for each, from comparing device numbers: `same drive as the
  path you tried` or `DIFFERENT drive from the path you tried`. A path under
  `/run/media/<user>` that actually sits on the internal disk is labelled as
  different, so you cannot be talked into the accident the removable-media guard
  exists to prevent;
- the exact `mkdir -p -- '<path>'` command for a missing path on removable media,
  printed as **advice only** — passiveclone still refuses to create anything under
  a removable-media root itself.

## Layout

    <directory>/repo/[<category>/]<host>/<owner>/<repo>/

No category → that level is skipped entirely. Host folders: lowercase, leading
`www.` stripped, port mapped to `_` (`localhost_3000`), `modelscope.ai` →
`modelscope.cn`, `hf.co` → `huggingface.co`. HF `datasets/`/`spaces/` and
ModelScope `models/`/`datasets/` keep their prefix in the folder so same-named
repos never collide.

Clone-URL building and folder building are **separate functions** — ModelScope
proves why: `models/O/N` clones from `https://www.modelscope.cn/O/N.git` but is
filed under `modelscope.cn/models/O/N`. The git URL keeps the real authority
(including any port); only the folder uses the underscore form.

## List format & categories

One parser for paste mode and `.txt` files:

    [models]
    https://huggingface.co/<owner>/<model>
    [engines]
    https://github.com/<owner>/<repo>
    # comment, dead link, do-not-download — pure comment, ignored

- `[category]` applies until the next header; duplicate headers merge.
- `#` lines are pure comments, never folders. Blank lines ignored in files; an
  empty line ends paste mode.
- Category rules: 1–64 chars, `A–Z a–z 0–9 _ -` only; spaces become `_` (logged).
  An invalid header in a file **refuses the whole file** before any download,
  listing every offending line number.
- **List files are read-only.** Dead links are reported with line numbers so you
  can comment them out yourself.

## Authentication & private repos

Log in **outside** passiveclone first (e.g. `uvx hf auth login`), or export tokens:
`HF_TOKEN`, `GH_TOKEN`, `GITLAB_TOKEN`, `CODEBERG_TOKEN`, `BITBUCKET_TOKEN`;
self-hosted via `SELF_HOSTED_DOMAIN` / `SELF_HOSTED_TYPE` (gitea|forgejo|gitlab) /
`SELF_HOSTED_TOKEN`. The saved HF login is discovered automatically:
env → library `get_token()` → token files → `stored_tokens`.

- URLs with embedded `user:pass@` credentials are **rejected**.
- Tokens travel via the environment, never argv. Every captured command stream
  passes the redaction filter before it reaches the terminal or the log.
  `origin` is scrubbed back to the clean URL after each repo, so no token rests
  in `.git/config`.
- A token is verified once at startup (whoami) and only its 3-char prefix and
  length are printed.
- Gated / approval-pending / 401 / 404 get a specific diagnosis, the exact fix
  hint, and **zero retries** — retrying cannot fix a permission.

## Creator expansion

One path segment after a known host = a profile. Expanded **before** any download,
with per-creator counts shown on the review screen — a 900-repo org never starts
unseen. Includes every repo your token can access (public + private), forks and
archived repos included.

| Host | Listing |
|---|---|
| GitHub | users → orgs API, paginated; the token owner's own private repos via the authenticated user endpoint |
| Hugging Face | bare profile = models + datasets + spaces; `datasets/<o>` / `spaces/<o>` = that type only; cursor paging |
| GitLab | user projects → groups incl. subgroups; token owner via membership listing |
| Codeberg / Gitea / Forgejo | users → orgs API |
| Bitbucket | repositories API, follows `next` pages |
| ModelScope | **UNSUPPORTED** — honest note, never a guess |
| Custom hosts | Gitea shape, then GitLab shape, else UNSUPPORTED |

Hard page cap (~200); order-preserving dedupe; an empty listing is classified
(network → SKIP) before being believed, and an HTTP 200 empty list is reported as
a *proven* empty listing. Children inherit the line's category and pass through
the same per-target wrapper. Duplicate coverage collapses to one download.

Known limit: collaborator repos on other accounts are not swept in — only your
own repos and org/group repos your token can see.

## Pre-flight

Parse everything → expand creators → dedupe → probe each unique explicit repo
with `git ls-remote` (transfers nothing) → print a report (invalid URLs,
duplicates, dead links with line numbers, creator counts) → if problems were
found, one gate: continue with the viable links, or quit.

Proven not-found = DEAD, skipped. GitHub and GitLab answer 401/403 for repos that
do not exist as well, so a refusal is reported as **DEAD or NO ACCESS** rather
than pretending to know which. A probe network error is UNKNOWN and the clone is
still attempted — a wifi blip never pre-emptively kills a link.

## Supported hosts

GitHub, Hugging Face (LFS + Xet + pinned snapshot fallback), GitLab, Codeberg,
Bitbucket, **ModelScope**, self-hosted (Gitea/Forgejo/GitLab), and any other git
service over http(s). `ssh://` and `git://` are refused; `http://` is preserved
for self-hosted. Default branches are always discovered, never hardcoded.
npm/PyPI: parked.

## Verification

| Mode | Runs | Proves |
|---|---|---|
| `quick` | pointer truth scan only | bytes arrived; fsck checks reported **SKIPPED (user)** |
| `full` (default) | + `git fsck --no-dangling --full` + `git lfs fsck` + recursive submodule fsck + metadata | history, payloads, gitlinks |

Invariants:

- The pointer scan is **never** toggleable — it is the only proof the download
  happened at all.
- Up-to-date repos are still verified on a full run; bit-rot does not wait for
  upstream.
- Metadata compares HEAD against a **live** `ls-remote`; a mismatch is UNKNOWN +
  rerun-to-refresh, not corruption. Verification never fetches.
- `git status` is not a verifier. `--connectivity-only` is never used.
- Xet-managed `lfs fsck` complaints are recorded as a skipped proof, not proven
  corruption and not a pass.
- Skipped is never "verified".

Typical workflow: quick on the first run to download everything, full on a later
run to prove it.

## Verdicts, retries, exit codes

Per layer: `0 OK / 1 BAD / 2 NETWORK-SKIP / 3 UNKNOWN`, combined by severity
BAD > UNKNOWN > NETWORK > OK. Timeout (124) and SIGKILL (137) are always UNKNOWN.
Access failures: zero retries. Network: a SKIP, retried next run. Everything
else: up to 3 attempts with a sleep, and the previous failure's phase, exit code
and redacted tail re-printed before each retry.

| Exit | Meaning |
|---|---|
| 0 | everything archived and verified per the enabled checks |
| 1 | anything BAD or PARTIAL |
| 2 | anything UNKNOWN or NETWORK-SKIP (retry those) |
| 3 | environment/usage refusal (tools, non-TTY, arguments, bad directory) |
| 130 | interrupted — partial left on disk and announced; rerun to repair |

## Summary report

Every item: STATUS, ACTION (new / updated / current / skipped / failed /
not-attempted), category, URL, commit count, size, **full path**, reason, and any
SKIPPED proofs. Creator children are tagged with their source line and rolled up
into per-creator aggregates. Footer: totals, run settings, exit code, timestamps,
log path, and proven-dead links with line numbers for manual commenting.

## Design rules (non-negotiable)

- No code comments except the shebang; the verbose logging is the documentation.
- No personal identifiers, accounts or personal directories in tracked files.
- No version constant; versions live in git tags and this file.
- The script is standalone: it reads nothing from its own directory and writes
  nothing beside itself.
- Prompts are numbered; `q` always means quit. Emoji never appear inside table
  cells.
- Fail closed: an unreadable inventory is `-1` (UNKNOWN), never 0. An empty
  variable in a guard means "unknown, refuse", never "match everything".
- Never lie: pointer stubs = INCOMPLETE; skipped = SKIPPED; no local commits.
- Never leak a token: redaction on captured streams, env-only tokens, scrubbed
  `.git/config`, credential URLs rejected, `GIT_TERMINAL_PROMPT=0`, never `set -x`.
- Smudge-off first clone on **every** host; HF updates `reset --mixed`, generic
  updates `reset --hard` (deliberate force-sync); updated-vs-current decided by
  comparing commit hashes, never by grepping output.
- Extra refs ride in the same fetch as heads, so `--prune` cannot delete and
  re-add them every run.
- Truth detector: pure bash, `git ls-files -s -z` into a temp file with the exit
  code checked; gitlinks and symlinks skipped; missing or unreadable files count
  as pending; at most 64 bytes read per file.
- One source of truth per rule: the archive-recognition rule lives in one
  function used by both the validator and the suggestion list, so advice can
  never contradict the guard.
- Name every guard after the resource it protects — a git worktree, not "the
  folder the script happens to be in".
- No Python heredocs; single-line `python3 -c` with argv only.
- Logging via `exec > >(tee ...)` with saved fds so arrays stay in the main shell;
  TTY checks test the saved fd; one temp dir + EXIT trap; wait for tee at teardown.
- Gate every change: `bash -n`, a targeted check, one real run into a scratch
  directory.

## Parked / next / never

- **Next tiers:** worktree size/hash checks, HF crucial-file completeness,
  commit-graph/MIDX and deep pack verify, historical LFS revisions (opt-in),
  HF mirror/enterprise host override.
- **Parked:** timer/supervisor/locks, internal VCS commands, npm/PyPI routes,
  per-list destination config, category auto-relocation (moving a URL to another
  category re-downloads unless you move the folder yourself), report rotation.
- **Never:** local commits in an archive; `git lfs track` + commit; `git xet
  checkout` (no such subcommand); `fsck --connectivity-only` as a verifier;
  `git status` as a verifier; editing your list files; deleting a partial archive.

## Known limits (stated, not hidden)

- Redaction covers captured command output (git, curl, python). Direct log lines
  are not passed through the filter; tokens are never typed at a prompt, so this
  is a defence-in-depth gap rather than a live leak.
- `api_fetch` writes an auth header into a mode-0600 file inside the run temp
  directory, removed by the EXIT trap. A SIGKILL can leave it in `$TMPDIR`.
- A category literally named `q` cannot be typed, because `q` means quit.
- Alternative-directory suggestions appear only for the two marker refusals, and
  only for paths that pass the guards *now*. A missing path on removable media is
  therefore advice with a `mkdir` command, never a listed candidate.
- Drive labels come from `stat -c %d`. Without GNU `stat` the label reads
  `drive unknown` rather than guessing.
- A standalone copy reports `build: unknown`; the release filename is the only
  version marker it carries.

## Development

For working on passiveclone itself (not needed to use it): a checkout holds
`passiveclone.sh`, `README.md`, `.gitignore`, `.git`. Plain git only; internal VCS
commands are parked. Tracked files: the three above, excluded by an allowlist
`.gitignore`. Explicit pathspecs only — never `git add -A`. One commit per change
set, gate every change, tag only gated milestones.

Keep the checkout out of any directory you also use as a download directory —
not because the tool refuses it (it warns and proceeds), but because `git status`
should not walk your archives.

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

<!-- CHANGELOG:BEGIN -->

## v0.0.4 — 2026-12-14 · standalone script, worktree warning

### Removed
- The **code-folder concept**. `code_folder_overlap()` and its refusal are gone.
  `passiveclone.sh` reads nothing from its own directory, so where the script
  lives has no bearing on where archives go. A download directory that contains,
  or sits inside, the script's directory is no longer rejected.

### Changed
- Overlap is now a **warning about a git worktree**, which is the real hazard.
  `git_worktree_at()` asks `git rev-parse --show-toplevel` at the nearest existing
  directory: if it answers, the worktree is named, the cost is explained, and the
  run proceeds; if it does not answer, nothing is printed.
- Alternative-directory suggestions are anchored to **the path you tried**, not
  the script's location: a sibling `<path>-archive`, a child `<path>/passiveclone`,
  a parent-level `passiveclone-archive`, and the built-in default. Drive labels
  compare against the refused path's device.
- Suggestions are offered on the refusals where they help: a non-empty
  unrecognised directory, or a `repo/` without the archive marker.
- Dashboard and summary say **`script location`** instead of `code folder
  (untouched)`. `stat` joins the optional-tool overview row, since drive labels
  depend on it.

### Kept
- `script_dir` and the git-derived build identity remain as information. A
  standalone copy reports `build: unknown` — the honest answer, not a guess.
- The behaviour "nothing is ever written next to the script" is unchanged: logs
  start in the run temp directory and move into the chosen download directory.
- Every other guard is untouched: absolute paths, traversal, protected and system
  paths, depth, removable-media never-create, marker recognition, target-escapes-
  root, and no auto-deletion.

### Docs
- New **Get it** section: download one file, `chmod +x`, run. No clone required.
- "Development (code folder)" reframed as **Development** — a developer concern,
  not a tool concept.

### Status
Written; gate pending at the time of this entry.

## v0.0.3 — 2026-12-14 · actionable overlap refusal

### Added
- The code-folder overlap refusal named **which direction** the overlap ran and
  stated why the guard existed.
- Up to **three alternative download directories**, each re-checked against
  `validate_path_common` and the overlap guard before being printed.
- A **drive label** per alternative, from comparing device numbers: `same drive`
  or `DIFFERENT drive`.
- The exact `mkdir -p -- '<path>'` command for a missing removable path, printed
  as advice.
- A fallback line when no alternative could be validated.

### Changed
- The archive-recognition rule (`missing` / `empty` / `unrecognised` / `unmarked`
  / `ready`) moved into one function used by both the validator and the suggestion
  list, so advice and guard could never disagree.
- The suggestion helper saved and restored `validated_root`, because it calls a
  function that writes that global.

### Fixed
- A guard placed before a branch had made that branch unreachable: candidates
  were filtered through the full validator, which refuses missing removable
  paths, so the `mkdir` advice meant for exactly those paths could never print.
  Validated candidates and advice became two separate lists.

### Status
Gated and published. Superseded in part by v0.0.4, which removed the overlap
refusal itself; the drive labels, `mkdir` advice and shared recognition rule
survive.

## v0.0.2 — 2026-12-14 · interaction overhaul and log-placement fix

### Added
- Review-before-download screen: every setting plus every expected archive path
  (creator expansions included) in one place. `[Enter]` starts, `[1]`–`[7]` jump
  back to a specific prompt, `[q]` quits. Replaces the old destination confirm.
- Persisted default download directory with three choices: set a new saved
  default, use a directory for this run only, or reset to the built-in default.
  Stored in `~/.config/passiveclone/config`, whitelist-parsed, never sourced,
  written atomically.
- Brief explanations at every option prompt: what verification costs, what
  submodules are, what HF/GitHub/GitLab extra refs contain and why the last two
  are off by default.
- Per-target banner and footer with elapsed time, verdict and full path.
- `[q]` quits from every prompt, always saving the log and summary.

### Changed
- All prompts use numbered options with explicit `[Enter]` and `[q]`.
- Hosts, tools, directories and settings render as bordered ASCII tables. Emoji
  appear in titles and verdicts only, never inside table cells.
- Terminology: "base" → "download directory", `report_summary` → `summary`,
  "run log" → "log". Layout is now `<dir>/.log/`, `<dir>/.summary/`, `<dir>/repo/`.
- Separator lines between prompts and around every target.

### Fixed
- `.log` and `.report_summary` were created in the code folder at startup and
  again in the default directory before any choice was made. The log now starts
  in the run temp directory and moves on selection; early exits fall back to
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

### Status
Gated and published.

## v0.0.1 — 2026-12-14 · first gated downloader core

First working passiveclone: the full downloader core, written from scratch in
six batches against the legacy monolith's mechanics.

- Startup: banner, hosts/tools/directories overview, mandatory tool gate with
  install hints, directory prompt with log relocation, five per-run option
  prompts, verbose logging from line one, report on every exit.
- URL pipeline: pure parameter-expansion trimming, query/fragment removal, scheme
  and credential rejection, traversal refusal, browser-segment stripping, host
  normalization, and separate git-URL / folder builders.
- Hosts: GitHub, Hugging Face, GitLab, Codeberg, Bitbucket, ModelScope,
  self-hosted and generic http(s). Creator expansion with per-host APIs,
  private-inclusive listing where the token allows it, paging caps and
  order-preserving dedupe, confirmed before any download.
- Clone/update: smudge-off first clone on every host, full-history fetch,
  unshallow repair, discovered default branch, local branch mirroring, optional
  extra refs, isolated submodule handling, HF mixed reset vs generic hard reset,
  fake-root repair.
- Materialization: lfs pull → forced re-smudge → pinned HF snapshot fallback,
  proven by the pure-bash pointer truth detector.
- Verification: quick/full split, `git fsck --no-dangling --full`, exit-separated
  `lfs fsck`, recursive submodule fsck, metadata with a live `ls-remote` HEAD
  comparison. Skipped is never "verified".
- Auth: env + saved HF login chain, whoami check, redaction on captured streams,
  origin scrubbed after each repo, credential URLs rejected.
- Reporting: per-item status/action/category/URL/commits/size/full path, creator
  aggregates, dead-link list with line numbers, honest exit codes, interrupt
  leaves the partial on disk.

Gated with 12 real runs: a tiny GitHub repo (new, then update), a small HF LFS
repo (quick then full), a 3.3 GB HF model under a category header, an 8-repo
creator expansion, a repo with ~250 submodules (correctly reported BAD when
upstream submodules were unreachable), a dead-link refusal, ModelScope URL
mapping and interrupt, and argument / non-TTY refusals.

<!-- CHANGELOG:END -->

---

## LEGACY — alpha: the srcdl monolith (`0.1.0-alpha`)

Historical documentation. The ~7000-line Bash monolith archived GitHub, HF,
GitLab, Codeberg, Bitbucket, self-hosted hosts, npm and PyPI with flags, a
timer/supervisor, per-destination locks, and internal VCS commands. Its three
golden rules — **fail closed, never lie in the summary, never leak a token** —
are passiveclone's design rules. Superseded; mechanics reference only.

- **Era I (v0.0.1–v0.0.20, private):** the git cloner. List-driven clone/update,
  real exit codes, submodules protected from the main repo, Xet support,
  creator/org expansion, fetch+reset replacing pull, full raw output on failure,
  blob-filter clone dropped.
- **Era II (v0.0.21–v0.0.30, private):** the merged archiver. git+hf merged; the
  HF pipeline rewrite inverted clone/materialize order (smudge-off clone →
  LFS/Xet → pointer proof → pinned fallback); token chain + whoami + access probe
  + redaction; the integrity library (fsck, lfs fsck, worktree tiers, crucial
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

## LEGACY — beta: the cancelled clean rewrite (`0.1.0-beta`)

Historical documentation. A prompt-only, comment-free Bash rewrite: base +
`repo/ log/ report_summary/` layout, `[category]` lists, a URL parser with
separate git-URL/folder builders, ModelScope support, pre-flight probe,
smudge-off clone on every host, truth detector, pinned HF fallback, quick/full
verification split. Public-only by design. **Cancelled before shipping or
gating**; superseded by passiveclone, which keeps its proven mechanics and
changes the contract:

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
never shipped, never retagged.