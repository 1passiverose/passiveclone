# passiveclone

Prompt-only, fail-closed, full-history git cloner. No flags, no timer, no
machinery — just: URL → clone/update → materialize real bytes → prove → report.

> **STATUS: v0 in progress.** Batch 1 (startup skeleton: dashboard, tool gate,
> base prompt, run options, verbose logging, report-on-every-exit) is written.
> The download core lands in batches 2–6. Nothing is "verified" until it has
> actually run. This README is the v0 specification and living document.

## Versioning

Releases are git tags only — there is no version string inside `passiveclone.sh`.
The banner identity comes from `git describe --tags --always --dirty`
(`unknown` outside a git repo — honest, never guessed).

| Lineage | Label | Status | Where it lives |
|---|---|---|---|
| Legacy srcdl monolith (~7000 lines) | `0.1.0-alpha` (legacy) | superseded; mechanics reference only | legacy/private archive |
| Cancelled clean rewrite | `0.1.0-beta` (cancelled) | cancelled before shipping; mechanics reference only | cancelled repository |
| **passiveclone** | `v0.1.0` onward | active | this repository's git tags |

Alpha and beta are semver pre-releases of the `0.1.0` passiveclone delivers.
Neither predecessor's tags are reused or retagged; passiveclone starts its own
history fresh. Milestones advance `v0.2.0`, `v0.3.0`, …; `v1.0.0` when the
parked features land and stability is proven. `v0.1.0` is tagged only when the
v0 scope is complete **and gated**.

## The contract — what "downloaded" is allowed to mean

1. **All history**: every commit, branch, tag reachable from the remote. Never
   shallow, never blob-filtered, never a locally invented root commit.
2. **All real bytes for the current checkout**: no 130-byte LFS/Xet pointer
   stubs masquerading as files. Historical binaries are parked (opt-in later).
3. **Zero local commits**: HEAD is always a commit that exists upstream.
4. **Zero modified tracked files**: no rewriting `.gitattributes`, no adding
   ignore entries, no "helpful" fixups.
5. **Fail closed**: if success cannot be proven, report failure or unknown.
   Unknown is never 0. A skipped check is SKIPPED, never verified.

## Usage

    ./passiveclone.sh

No arguments, no flags, no config file (any argument → exit 3). Requires an
interactive terminal; cron/pipes are refused with exit 3, never hang on `read`.
Prompts, in order:

1. **Base** — Enter = `~/Downloads/passiveclone`, or `c` to type another
   absolute path (`~` expanded). Validated before anything is created; the
   run log relocates with nothing lost if you change it.
2. **Run options** (asked every run, Enter = default):
   | Option | Default | Alternative |
   |---|---|---|
   | Verification | `full` (git fsck + lfs fsck) | `q` = quick (pointer proof only) |
   | Submodules | yes | `n` = skip this run |
   | HF PR refs (`refs/pr/*`) | yes | `n` = skip |
   | GitHub pull refs (`refs/pull/*/head`) | **off** | `y` = enable (can be enormous) |
   | GitLab MR refs (`refs/merge-requests/*/head`) | **off** | `y` = enable (can be enormous) |
3. **Input** — `[1]` single URL · `[2]` paste (empty line ends) · `[3]` path to
   a `.txt` list · `[4]` quit.
4. Category (where applicable), pre-flight gate if problems were found, then
   the destination confirm showing full paths before anything downloads.

The chosen options are printed in the run plan, the log, and the report footer,
so an old log always explains itself.

## Startup dashboard

Printed before any input prompt, all local-only (zero network calls):

- **Hosts panel** — supported hosts, creator-listing support (ModelScope =
  UNSUPPORTED, shown honestly), npm/PyPI shown as PLANNED.
- **Tool check** — per tool: version or MISSING, what it unlocks, and the exact
  install command for anything missing.
- **Directories panel** — code folder (untouched, for git pushes), default
  base, archive/log/report paths, free space, marker status. Re-printed after
  a base change.

## Tools

Mandatory for the cloner — missing tools mean **warn + install hints + refuse
(exit 3) before any download**, never a wasted partial run:

| Tool | Unlocks |
|---|---|
| `git` | everything |
| `git-lfs` | LFS bytes + `lfs fsck` |
| `git-xet` | HF Xet repos |
| one of `hf` / `huggingface-cli` / `uvx` / `python3+huggingface_hub` | HF snapshot fallback + saved-login token |
| `curl` **or** `python3` | creator listing, API probes, JSON |

Verification needs **zero extra installs**: `fsck` ships inside git, `lfs fsck`
inside git-lfs. Verification depth is a per-run toggle, never an install
question. `realpath`/`df`/`du` are optional (fallbacks exist; overview lines
say `unknown` when unreadable).

## Directories

    ~/Downloads/passiveclone/            base (default, changeable per run)
    ├── .log/passiveclone-<runid>.log    verbose per-run log
    ├── .report_summary/summary-<runid>.txt
    └── repo/                            archives
        └── .passiveclone-archive        marker proving this is an archive

`runid` = `YYYYmmdd-HHMMSS-<pid>`, shared by log and report so they correlate.
Changing the base generates the same three subdirs there. Logs and reports
live under the base so the **code folder stays untouched** for git pushes.
Both files are written on **every** exit — success, failure, quit, refusal,
Ctrl+C — and kept forever. Logging is verbose from the first script line.

## Guards (all fail-closed, all before any path is built)

- Absolute paths only; `..`/`.` components refused; `/`, `$HOME`, and system
  paths refused (`/run/media/*` allowed); depth ≥ 3 components required.
- A missing path under `/media`, `/mnt`, `/run/media` is **refused, never
  created** — that is exactly what an unmounted drive looks like.
- Base overlapping the code folder is refused (either direction).
- Non-empty base without `repo/` → refused. Non-empty `repo/` without the
  marker → refused. Empty → adopted + stamped, and the marker **write's exit
  code is checked**.
- Target exists but is not a directory → refused. Repo path containing `..`
  or leading `/` → refused before joining.
- Interrupt: the partial is left on disk, announced with its full path +
  INCOMPLETE + rerun-to-repair. Nothing is ever auto-deleted.

## Layout

    <base>/repo/[<category>/]<host>/<owner>/<repo>/

No category → that level is skipped entirely. Host folders: lowercase, leading
`www.` stripped, port mapped to `_` (`localhost_3000`), `modelscope.ai` →
`modelscope.cn`, `hf.co` → `huggingface.co`. HF `datasets/`/`spaces/` and
ModelScope `models/`/`datasets/` keep their prefix in the folder so same-named
repos never collide. Clone-URL building and folder building are **separate
functions** — ModelScope proves why.

## List format & categories

One parser for paste mode and `.txt` files:

    [models]
    https://huggingface.co/Qwen/Qwen3-8B
    [engines]
    https://github.com/owner/repo
    # comment, dead link, do-not-download — pure comment, ignored

- `[category]` applies until the next header; duplicate headers merge.
- `#` lines are pure comments (never folders). Blank lines ignored in files;
  an empty line ends paste mode.
- Category rules: 1–64 chars, `A–Z a–z 0–9 _ -` only; spaces become `_`
  (logged). Invalid header in a file **refuses the whole file** before any
  download, listing every offending line number.
- **List files are read-only.** Dead links are reported with line numbers so
  you can comment them out yourself.

## Authentication & private repos

Log in **outside** passiveclone first (e.g. `uvx hf auth login`), or export
tokens: `HF_TOKEN`, `GH_TOKEN`, `GITLAB_TOKEN`, `CODEBERG_TOKEN`,
`BITBUCKET_TOKEN`; self-hosted via `SELF_HOSTED_DOMAIN` / `SELF_HOSTED_TYPE`
(gitea|forgejo|gitlab) / `SELF_HOSTED_TOKEN`. The saved HF login file is
discovered automatically (env → library → token files → stored_tokens).

- URLs with embedded `user:pass@` credentials are **rejected**.
- Tokens travel via the environment, never argv. Every output stream passes
  the redaction chokepoint (terminal **and** log). `origin` is scrubbed back
  to the clean URL after each repo — no token at rest in `.git/config`.
- Gated / approval-pending / 401 / 404 get a specific diagnosis, the exact fix
  hint (login command / accept the license on the repo page), and **zero
  retries** — retrying cannot fix a permission.

## Creator expansion

One path segment after a known host = a profile. Expanded **before** any
download, with per-creator counts you confirm first — a 900-repo org never
starts unseen. Includes every repo your token can access (public + private),
forks and archived repos included.

| Host | Listing |
|---|---|
| GitHub | users → orgs API, paginated (own private repos need the authenticated user endpoint; org private repos need a member token) |
| Hugging Face | bare profile = models + datasets + spaces; `datasets/<o>` / `spaces/<o>` = that type only; cursor paging |
| GitLab | user projects → groups incl. subgroups |
| Codeberg / Gitea / Forgejo | users → orgs API |
| Bitbucket | repositories API, follows `next` pages |
| ModelScope | **UNSUPPORTED** — honest note, never a guess |
| Custom hosts | Gitea shape, then GitLab shape, else UNSUPPORTED |

Hard page cap (~200); order-preserving dedupe; an empty listing is classified
(network → SKIP) before being believed. Children inherit the line's category
and pass through the same per-target wrapper. Duplicate coverage (explicit
line + creator line) collapses to one download.

## Pre-flight

Parse everything → expand creators → dedupe → probe each unique explicit repo
with `git ls-remote` (transfers nothing) → print a report (invalid URLs,
duplicates, dead links with line numbers, creator counts) → if problems were
found, one gate: proceed with viable links or abort. Proven not-found = DEAD,
skipped. A probe network error is UNKNOWN and the clone is still attempted.

## Supported hosts

GitHub, Hugging Face (LFS + Xet + pinned snapshot fallback), GitLab, Codeberg,
Bitbucket, **ModelScope**, self-hosted (Gitea/Forgejo/GitLab), and any other
git service over http(s). `ssh://`/`git://` refused; `http://` preserved for
self-hosted. ModelScope: browser URL ≠ git URL — `models/O/N` clones from
`https://www.modelscope.cn/O/N.git`; `datasets/O/N` keeps its prefix in both.
Default branches are always discovered, never hardcoded. npm/PyPI: parked.

## Verification

| Mode | Runs | Proves |
|---|---|---|
| `quick` | pointer truth scan only | bytes arrived; fsck/lfs fsck reported **SKIPPED (user)** |
| `full` (default) | + `git fsck --no-dangling --full` + `git lfs fsck` + submodule fsck + metadata | history, payloads, gitlinks |

Invariants: the pointer scan is **never** toggleable — it is the only proof
the download happened at all. Up-to-date repos are still verified on a full
run (bit-rot does not wait for upstream). Metadata compares HEAD against a
**live** `ls-remote`; a mismatch is UNKNOWN + rerun-to-refresh, not corruption.
`git status` is not a verifier. `--connectivity-only` is never used. Xet-managed
lfs-fsck complaints are warnings, not proven corruption. Skipped is never
"verified". Typical workflow: quick first run to download everything, full
second run to prove it.

## Verdicts, retries, exit codes

Per layer: `0 OK / 1 BAD / 2 NETWORK-SKIP / 3 UNKNOWN`; combined by severity
BAD > UNKNOWN > NETWORK > OK. Timeout (124) and SIGKILL (137) are always
UNKNOWN. Access failures: zero retries. Network: a SKIP, retried next run.
Everything else: up to 3 attempts, with the previous failure's phase, exit
code and redacted tail re-printed before each retry.

| Exit | Meaning |
|---|---|
| 0 | everything archived and verified (per enabled checks) |
| 1 | anything BAD / incomplete |
| 2 | anything UNKNOWN or NETWORK-SKIP (retry those) |
| 3 | environment/usage refusal (tools, non-TTY, arguments, bad base) |
| 130 | interrupted — partial left on disk, announced; rerun to repair |

## Summary report

Every item: STATUS, ACTION (new / updated / current / skipped / failed /
not-attempted), category, URL, commit count, size, **full path**. Creator
children tagged with their source line plus per-creator aggregates. Footer:
totals, run options, exit code, timestamps, log path, and proven-dead links
with line numbers for manual commenting.

## Design rules (non-negotiable)

- No code comments except the shebang; the verbose logging is the documentation.
- No personal identifiers or personal directories anywhere in tracked files.
- No version constant; versions live in git tags and this file.
- Fail closed: unreadable inventory = `-1` (UNKNOWN), never 0. Empty variables
  in guards mean "unknown, refuse", never "match everything".
- Never lie: pointer stubs = INCOMPLETE; skipped = SKIPPED; no local commits.
- Never leak a token: redaction on every stream, env-only tokens, scrubbed
  `.git/config`, credential URLs rejected, `GIT_TERMINAL_PROMPT=0`, never
  `set -x`.
- Smudge-off first clone on **every** host; HF updates `reset --mixed`, generic
  updates `reset --hard` (deliberate force-sync); updated-vs-current decided by
  comparing commit hashes, never by grepping output.
- Truth detector: pure bash, `git ls-files -s -z` into a temp file with the
  exit code checked; gitlinks/symlinks skipped; missing files count as pending;
  ≤ 64 bytes read per file.
- No Python heredocs; single-line `python3 -c` with argv only.
- Logging via `exec > >(tee ...)` with saved fds (arrays stay in the main
  shell); TTY checks test the saved fd; one temp dir + EXIT trap; wait for tee
  at teardown.
- Gate every batch: `bash -n`, targeted check, one real run into a scratch base.

## Parked / next / never

- **Next tiers:** worktree size/hash checks, HF crucial-file completeness,
  commit-graph/MIDX + deep pack verify, historical LFS revisions (opt-in).
- **Parked:** timer/supervisor/locks, internal VCS commands, npm/PyPI routes,
  per-list destination config, category auto-relocation (moving a URL to
  another category re-downloads unless you move the folder yourself), report
  rotation.
- **Never:** local commits in an archive; `git lfs track` + commit; `git xet
  checkout` (no such subcommand); `fsck --connectivity-only` as a verifier;
  `git status` as a verifier; editing your list files; deleting a partial.

## Development (code folder)

The code folder holds `passiveclone.sh`, `README.md`, `.gitignore`, `.git` —
anywhere **outside** the download base. Plain git only (internal VCS commands
are parked). Tracked files: the three above; everything else excluded by an
allowlist `.gitignore`. Explicit pathspecs only — never `git add -A`. One
commit per batch, gate every batch, tag only gated milestones.

## Lessons (inherited, keep alongside the changelog)

- A Python verifier lost indentation, printed nothing, `""` became 0, and the
  script claimed success over a tree of stubs → pure bash + fail-closed `-1`.
- Process substitution swallows exit status → inventory to a temp file, exit
  checked. Same for `lfs ls-files | grep -c` → capture listing and exit
  separately.
- Inverting clone/materialize order invents fake local root commits.
- `xargs` parses quotes: an apostrophe in a URL killed it → parameter
  expansion only.
- Verdict functions are called `fn || v=$?`, never `v=$(fn)`.
- In bash arithmetic an empty string equals 0 — validate before `-eq`.
- An empty variable in a `"$ROOT"/*` guard degenerates to `/*` — refuse when
  unbound. An unchecked marker write is a fail-open hole — check it.
- Name every guard after the resource it protects; re-check every expression
  built from a variable when its lifecycle changes.

<!-- CHANGELOG:BEGIN -->
(regenerate on demand from `git log --date=short --pretty='- %ad %s'`; subjects
and dates only — the "why" lives in Lessons above; no hooks)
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
  creator/org expansion, fetch+reset replacing pull, full raw output on
  failure, blob-filter clone dropped.
- **Era II (v0.0.21–v0.0.30, private):** the merged archiver. git+hf merged;
  the HF pipeline rewrite inverted clone/materialize order (smudge-off clone →
  LFS/Xet → pointer proof → pinned fallback); token chain + whoami + access
  probe + redaction; the integrity library (fsck, lfs fsck, worktree tiers,
  crucial files); the shard-accounting fix (tensor bytes, not file sizes).
  The condemned workaround: `git lfs track` + a local commit — rewrote
  `.gitattributes` and invented an upstream-nonexistent commit; a permanent
  anti-regression warning.
- **Era III (v0.0.31–v0.0.35, private):** one code folder, two disks.
  Per-destination state/locks/summaries, adopt-never-move migration, internal
  git VCS. Four fail-open holes found and closed (unbound delete guard, silent
  disk check, package routes bypassing guards, pasted token surviving scrub).
- **Public release `v0.1.0` (2026-11-25), now `0.1.0-alpha`:** category groups
  as folder map, folder-follows-map relocation, privacy scrub, changelog as
  single source of truth.

The full alpha changelog and label decoder live in the legacy archive; labels
there are documentation only, never retagged.

## LEGACY — beta: the cancelled clean rewrite (`0.1.0-beta`)

Historical documentation. A prompt-only, comment-free Bash rewrite: base +
`repo/ log/ report_summary/` layout, `[category]` lists, URL parser with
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
- hidden `.log/` + `.report_summary/` under the base (collision-proof);
- creator expansion confirms counts before downloading;
- legacy markers/migration dropped — fresh archives only.

Its git history, where it exists, is the beta changelog; preserved as history,
never shipped, never retagged.