# passiveclone

Prompt-only, fail-closed, full-history git cloner. One file, no flags, no timer.
URL → clone/update → materialize real bytes → prove → report. Per-host routing,
self-healing layout, and safe concurrent instances.

**Status:** every version in the [changelog](#changelog) below is gated and
published unless its own entry says otherwise. Nothing is "verified" until it
has actually run; each release records the gate suite it passed.

v0.1.2's published file was malformed (a concatenation, see #40). Use
v0.1.3 or later. v0.1.3 is v0.1.2's intended content as a single copy.

v0.1.9 was tagged on 2026-12-24 (`c7e2543`). Its changelog entry preserves the
gate record as drafted: the full gate was skipped by request. v0.2.0 was tagged
on 2026-12-25 (`7a88c42`) and adds the three clone modes (archive / standard /
shallow). v0.2.1 added the verification cache (#80) and was tagged on 2026-12-26;
an unchanged repo reuses its last verification record instead of re-hashing, and
says CACHED VERIFICATION. v0.2.2 is the security/reliability audit-hardening
pass over v0.2.1 — credential helper with clean URLs, fail-closed
cache/transport/pagination/JSON handling, `.gitattributes`-aware pointer
scanning, safe re-smudge, and atomic/symlink-checked config and lock writes.
v0.2.3 was a one-line bugfix over v0.2.2 that split the `release_root_lock`
same-line `local` cross-reference (#41 class, #82) so a direct call under
`set -u` no longer reads an unbound `root`. v0.2.4 added the summary
`runtime duration:` line, the bottom recap of metadata, non-OK pre-flight rows
and non-OK item blocks, moved `TOTALS:`/`EXIT CODE:` down, reworded the
dead/refused heading, and tracked `AGENTS.md`. **v0.2.5 is the current
release:** central redaction for every log line with readable 5xx summaries,
strict URL authority parsing and no token-prefix output, default-branch
discovery without a `main` fallback, mountedness proof with the `/run/media`
label requirement, physical symlink containment, independent summary routing
(`follow-log` remains the compatibility default), a fifth verification check
(worktree hash, never cached), commit-graph/MIDX verification, HF crucial-file
completeness, pointer size plus SHA-256 stale-payload refresh, the #61/#62
recoverable-state classifiers, a TTY-only clone progress bar that never
bypasses redaction, `retry failed links` at hub `[9]`, all-refused batch
summary/exit consistency, and 19 new helpers (221 → 240 functions). The risky
items are deferred and documented in [Planned features](#planned).

<a id="toc"></a>
## Table of contents

- [Get it](#get-it)
- [Changelog jump list](#changelog-jump)
- [What you will be asked (prompt preview)](#prompt-preview)
- [Supported platforms](#platforms)
- [Versioning](#versioning)
- [Feature table](#features)
- [Issue tracker](#issues)
- [Error dictionary](#errors)
- [The contract](#contract)
- [Usage](#usage)
- [Prompt 1 — Main menu and directory config](#prompt-routing)
  - [Download directory and per-host paths](#prompt-download)
  - [Log directory](#prompt-log)
  - [Summary directory](#prompt-summary)
- [Prompt 2 — Run options](#prompt-options)
  - [Clone mode](#clone-mode)
  - [Verification cache](#verify-cache)
- [Prompt 3 — Input source](#prompt-input)
  - [Retry failed links](#retry-failed)
- [Prompt 4 — Category and pre-flight](#prompt-category)
- [Prompt 5 — Download preview](#prompt-review)
- [Diagnostics](#diagnostics)
- [One apply point](#one-apply-point)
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
- [Help — logging in and getting a token](#help)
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
- [Changelog](#changelog) — [v0.2.5](#v025) · [v0.2.4](#v024) · [v0.2.3](#v023) · [v0.2.2](#v022) · [v0.2.1](#v021) · [v0.2.0](#v020) · [v0.1.9](#v019) · [v0.1.8](#v018) · [v0.1.7](#v017) · [v0.1.6](#v016) · [v0.1.5](#v015) · [v0.1.4](#v014) · [v0.1.3](#v013) · [v0.1.2](#v012) · [v0.1.1](#v011) · [v0.1.0](#v010) · [v0.0.4](#v004) · [v0.0.3](#v003) · [v0.0.2](#v002) · [v0.0.1](#v001)
- [LEGACY — pre-history (the ancestor tools)](#legacy-prehistory)
- [LEGACY — label decoder](#legacy-decoder)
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

Sanity-check any copy before trusting it (this is the check that v0.1.2
skipped):

```bash
bash -n passiveclone.sh                          # must be silent
grep -c '#!/usr/bin/env bash' passiveclone.sh    # 1
grep -c 'main "\$@"' passiveclone.sh             # 1
grep -c 'fi#!' passiveclone.sh                   # 0
grep -c 'set -x' passiveclone.sh                 # 0
grep -c 'write_config' passiveclone.sh           # 2
grep -c 'kind=\$url_kind' passiveclone.sh        # 0
grep -c 'type=\$url_kind' passiveclone.sh        # 2
grep -c '^format_runtime(){' passiveclone.sh     # 1
```

The v0.2.2 script is **not** byte-identical to v0.2.1. It closes the security and
reliability audit findings (credential helper, transport/cache/pagination/JSON
fail-closed rules, pointer-filter check, safe re-smudge, atomic config/cache,
and lock hardening) without changing menus, config keys or clone-mode semantics.

The v0.2.3 script is **not** byte-identical to v0.2.2: it is v0.2.2 plus the
one-line `release_root_lock` split (#82). It defines the same 220 functions and
changes no menu, config key or clone-mode semantics.

The v0.2.4 script is **not** byte-identical to v0.2.3: it adds the summary
`runtime duration:` line, the bottom recap of metadata, non-OK pre-flight rows
and non-OK item blocks, moves `TOTALS:` and `EXIT CODE:` into that recap, and
rewords the dead/refused link heading. It adds one function, `format_runtime`
(220 → 221), and changes no menu, config key, verification or clone-mode
semantics.

The v0.2.5 script is **not** byte-identical to v0.2.4: it adds central
redaction and readable 5xx lines, strict authority parsing, independent summary
routing, the worktree hash check, commit-graph/MIDX verification, HF
crucial-file completeness, the pointer size+SHA-256 stale refresh, the #61/#62
classifiers, the TTY clone progress bar, retry-failed-links state, mountedness
proof, physical symlink containment, and fixes for the audit findings. It adds
19 functions (221 → 240), one preference (`default_worktree_hash`), and summary
routing keys; menus gain appended entries only (`[9]` in the hub, `[3]` in
directory config, `[4]` in custom slots, `[9]` in verification checks) while
existing `[n]` hints stay put.

If the script arrives in fragments, assemble first and gate the assembled file —
never the fragments:

```bash
cat p1 p2 p3 p4 p5 p6 > passiveclone.sh
sha256sum passiveclone.sh
wc -c passiveclone.sh
wc -l passiveclone.sh
```

v0.2.2 and v0.2.3 define **220 functions** (214 from v0.2.1 plus seven new, one
removed: `auth_url_for_host`). The seven new functions are `host_token_present`,
`path_is_lfs_managed`, `mark_check_skipped`, `cache_record_invalidate`,
`safe_next_url`, `release_root_lock`, and `release_all_root_locks`. v0.2.4 adds
`format_runtime` for 221 functions. v0.2.5 adds 19 more for **240 functions**,
each defined once: `begin_batch`, `http_filename_from_line`, `load_retry_state`,
`path_is_mountpoint`, `place_summary_dests`, `prompt_summary_dirs`,
`redact_line`, `resolve_physical_path`, `retry_item_retryable`,
`retry_state_valid_file`, `run_clone_capture`, `run_retry_failed`,
`sha256_file`, `strict_authority`, `summarydir_for_root`,
`summary_routing_label`, `verify_hf_crucial_files`, `verify_worktree_hash`, and
`write_retry_state`. The assembled sha256, byte count and line count are pinned
in the [v0.2.5 changelog entry](#v025) and the [Development](#development)
section from the measured copy — they are measured, not guessed (#68). If your
assembled copy differs from the pinned hash, stop and reconcile the script
before trusting it.

Historical correction (#68): the published v0.1.6–v0.1.8 counts were wrong.
The tags measure:

| Version | Bytes | Newlines | Functions | sha256 |
| ---|---|---|---|---|
| v0.1.6 | 170,459 | 4,811 | 184 | `183f7f164bc5e729cd84b0b92419a8ea392d57b046bc6bd9c342316be0f8172e` |
| v0.1.7 | 170,459 | 4,811 | 184 | `d8256775a546fad5605f1086b32d130ca2646b9ccd787e6517dd7206cfe35b16` |
| v0.1.8 | 170,459 | 4,811 | 184 | `d8256775a546fad5605f1086b32d130ca2646b9ccd787e6517dd7206cfe35b16` |

v0.1.8 is byte-identical to v0.1.7 — v0.1.8 is a documentation-only release. Both
end at `fi` with no trailing newline. The `kind=`→`type=` log-label rename that
produced v0.1.7 is length-preserving, so the counts are unchanged from v0.1.6;
only the sha256 differs. The earlier published 170,464-byte / 168-function claims
and the `6f99af8f…` v0.1.6 base hash did not match the published tags; the
tag-measured values above are authoritative.

<a id="changelog-jump"></a>
## Changelog jump list

- [v0.2.5](#v025) — audit fixes and feature pass: central redaction, summary routing, worktree hash, graph/MIDX verify, HF crucial files, stale SHA-256 refresh, #61/#62 classifiers, retry failed links, progress bar, mountedness proof, all-refused exit consistency
- [v0.2.4](#v024) — summary: runtime duration, bottom recap of metadata, non-OK pre-flight rows and non-OK item blocks; totals/exit code moved down; AGENTS.md tracked
- [v0.2.3](#v023) — bugfix: `release_root_lock` same-line local cross-reference (#41 class, #82); a direct call under `set -u` is safe
- [v0.2.2](#v022) — security and reliability hardening: env-only credential helper, clean URLs, fail-closed cache/transport/pagination/JSON, atomic config/cache and lock hardening
- [v0.2.1](#v021) — verification cache: an unchanged repo reuses its last verification record, fail-closed and labelled CACHED VERIFICATION
- [v0.2.0](#v020) — three clone modes: archive / standard / shallow, fail-closed and never-downgrade
- [v0.1.9](#v019) — nested categories, honest exits, settings + help, GitHub login discovery, and the truth fixes
- [v0.1.8](#v018) — the legacy history, written out in full
- [v0.1.7](#v017) — error dictionary, and the type= log label
- [v0.1.6](#v016) — nested submenus, per-host checklist, diagnostics, one apply point
- [v0.1.5](#v015) — hub main menu, directory config split, and environment-failure honesty
- [v0.1.4](#v014) — four independent verification checks; saved run-option defaults
- [v0.1.3](#v013) — packaging fix: republish v0.1.2's script as a single copy
- [v0.1.2](#v012) — the config you can see: state markers, config view, failure diagnosis, save-or-discard on quit
- [v0.1.1](#v011) — bugfix: `/run/media` mount-point derivation (external drives usable again)
- [v0.1.0](#v010) — layout self-healing, host routing, log routing, safe concurrency, husk menu, repair guidance
- [v0.0.4](#v004) — standalone script, worktree warning
- [v0.0.3](#v003) — actionable overlap refusal, drive labels
- [v0.0.2](#v002) — interaction overhaul, log-placement fix
- [v0.0.1](#v001) — first gated downloader core

<a id="prompt-preview"></a>
## What you will be asked (prompt preview)

A condensed transcript, in order. Every prompt accepts `[q]` and shows `[Enter]`.
Since v0.1.6 every option list is vertical, groups are separated by a literal
`---` line, the full overview prints once at startup and then on demand in
diagnostics, and each menu carries one live context line. Every submenu has
`[0]` back (naming its real destination) and `[q]` quit.

```
🏠 MAIN MENU — pick a setting, or press [Enter] to start a batch
     roots: default ~/Downloads/passiveclone | slots 1 | log default | summary follow-log | clone archive | cache ON   [saved]
     <root> = each download root in the directory config; ~ = your home directory
     SAVE TIMING: directory changes are saved only at directory config [Enter]; run-option
     defaults are saved the moment you choose an 'and SAVE as default' option.
     directory config: applied; [Enter] starts a batch (choose input, review, download).
     the hosts/tools/directories overview printed once at startup; [5] diagnostics shows it again.
   [Enter] start a batch
   [1] directory config
   [2] verification checks
   [3] submodules
   [4] git references
   ---
   [5] diagnostics
   [6] settings (after a batch: exit or continue)
   [7] help (how to log in / get a token)
   [8] clone mode (archive / standard / shallow)
   ---
   [9] retry failed links (0 saved)
   ---
   [q] quit
   >
```

→ [Prompt 1](#prompt-routing)

```
📁 DIRECTORY CONFIG — which directory each host downloads into
     default (all unassigned hosts): ~/Downloads/passiveclone   [saved]
     slot 1: [huggingface.co] -> /run/media/<user>/<label>/hf   [saved]
     log mode: default   [saved]
     summary mode: follow-log   [saved]
       summary routing: follow-log (summary follows the log destinations; legacy behaviour)
     run-option defaults: saved (see [9])
     saved in: /home/<user>/.config/passiveclone/config
     directory changes are written ONLY when you press [Enter] here and every check passes.
     archives: <root>/repo/[<category>/]<host>/<owner>/<repo>/
     <root> = each download root listed above; ~ = your home directory
     SAVE TIMING: directory changes are checked, built and SAVED only when you press [Enter] here.
   [Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
   ---
   [1] download directory
   [2] log directory
   [3] summary directory
   ---
   [8] show the saved config file (path + contents)
   [9] view/reset run-option defaults
   [0] back to main menu
   [q] quit
   >
```

→ [Prompt 1](#prompt-routing)

```
📁 DOWNLOAD DIRECTORY   (the routing table above, then)
[Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
---
[1] single path for all hosts
[2] separate path per host (one host per directory) (active)
[3] custom host slots (group one or more hosts per path), up to 10
[4] change default directory (this run only, will not be saved)
[5] reset download directories to default: ~/Downloads/passiveclone
---
[0] back to directory config
[q] quit
>
```

→ [Download directory](#prompt-download)

```
🗂️ PER-HOST DIRECTORIES — one directory per host; anything not set uses the default
     default directory: ~/Downloads/passiveclone   [saved]
     hosts not listed here (self-hosted, or any other git host) are routed at custom host slots [3]
     SAVE TIMING: a path chosen here is checked, built and SAVED only when you press [Enter].
     [1] [ ] github.com       -> ~/Downloads/passiveclone   (default)
     [2] [x] huggingface.co   -> /run/media/<user>/<label>/hf   [saved]
     [3] [ ] gitlab.com       -> ~/Downloads/passiveclone   (default)
     [4] [ ] codeberg.org     -> ~/Downloads/passiveclone   (default)
     [5] [ ] bitbucket.org    -> ~/Downloads/passiveclone   (default)
     [6] [ ] modelscope.cn    -> ~/Downloads/passiveclone   (default)
   [Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
   ---
   [1]-[6] set or clear that host's directory
   ---
   [0] back to download directory
   [q] quit
   > 2
   🗂️ huggingface.co
     current : /run/media/<user>/<label>/hf
     default : ~/Downloads/passiveclone
   ---
   [Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
   ---
   [1] set or change the directory for this host
   [2] clear it — use the default directory
   ---
   [0] back to per-host directories
   [q] quit
   >
```

→ [Download directory](#prompt-download)

```
📝 LOG DIRECTORY — where the verbose log is written
     default : .log inside each download root (every root self-describing)
     single  : one custom directory holds the whole run's log
     perslot : each host slot may name its own log directory (set it at download directory [3])
     current mode: default   [saved]
     destinations for the routing as it stands right now:
       ~/Downloads/passiveclone/.log
       /run/media/<user>/<label>/hf/.log
     SAVE TIMING: a change here is checked, built and SAVED only when you press [Enter].
   [Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
   ---
   [1] default  (log inside each download root)
   [2] single   (one custom directory holds this run's log)
   [3] perslot  (each host slot may name its own log directory)
   [4] reset log location to <root>/.log
   ---
   [0] back to directory config
   [q] quit
   >
```

→ [Log directory](#prompt-log)

```
🧾 SUMMARY DIRECTORY — where the summary report is written
     follow-log : summary follows the log destinations (legacy default; mixed with log routing)
     default    : .summary inside each download root (independent of log routing)
     single     : one custom directory holds the run's summaries
     perslot    : each host slot may name its own summary directory (set it at download directory [3])
     Summaries are mirrored identically to every summary destination.
     current mode: follow-log   [saved]
     summary destinations for the routing as it stands right now:
       ~/Downloads/passiveclone/.summary
       /run/media/<user>/<label>/hf/.summary
     SAVE TIMING: a change here is checked, built and SAVED only when you press [Enter].
 [Enter] apply this directory config (check, build, lock, place summaries, SAVE if changed)
 ---
 [1] follow-log  (summary follows log routing; legacy behaviour)
 [2] default     (summary inside each download root, independent of log routing)
 [3] single      (one custom directory holds this run's summaries)
 [4] perslot     (each host slot may name its own summary directory)
 [5] reset summary routing to follow-log (legacy default)
 ---
 [0] back to directory config
 [q] quit
 >
```

→ [Summary directory](#prompt-summary)

```
⚠️ YOU HAVE UNSAVED ROUTING CHANGES        (only when something is unsaved)
[Enter] quit WITHOUT saving   [1] save first, then quit
[2] go back                   [q] quit WITHOUT saving
>
```

```
🧪 VERIFICATION CHECKS — five independent checks; all ON by default
   [1] git fsck (history + objects)     ON   [saved default]    cost: seconds
   [2] git lfs fsck (payload hashes)    OFF  [saved default]    cost: re-reads EVERY stored binary
   [3] submodule fsck (recursive)       ON   [built-in default] cost: scales with submodule count
   [4] live remote HEAD comparison      ON   [built-in default] cost: one ls-remote; needs network
   [9] worktree hash (checkout bytes)   ON   [built-in default] cost: hashes every checkout file; never cached
   always ON, never toggleable: the pointer truth scan and the local assertions
   (shallow state, HEAD resolvable, commit count). They are free, and they are
   where a SHALLOW archive is caught in archive/standard mode; shallow mode expects depth 1.
   [2] is the expensive one: on a 951 GB archive it took 49 minutes while [1] took
   1 second. Turn OFF only what you do not want to pay for.
   current selection: custom (4/5)
   verification cache: ON [saved default] | record expiry: indefinite (records never expire by age) | reuse limit: 0 (0 = no limit)   [7] opens it
 [Enter] accept these checks for this run
 [1]-[4] flip that check (this run only)
 [5] all ON
 [6] all OFF
 [7] verification cache (reuse unchanged records; expiry and reuse limits)
 [8] SAVE these five as the default for future runs
 [9] flip worktree hash (this run only)
 [0] back to main menu
 [q] quit
 >
```

→ [Prompt 2](#prompt-options)

```
🧾 VERIFICATION CACHE — reuse an unchanged repo's last verification record
   a record lives at <repo>/.git/.passiveclone-verification: these exact bytes passed these checks on this date.
   an unchanged repo reuses its record and says CACHED VERIFICATION; a changed repo is checked fresh.
   the record dies with the repo's .git: delete the repo and the next clone is fully checked.
   always fresh, never cached: pointer truth scan, worktree hash tier, HF stale-payload check,
   HEAD/commit-count/shallow assertions, metadata and the live remote HEAD comparison.
   reusable per check: git fsck (refs + HEAD), git lfs fsck (LFS OID inventory), submodule fsck (gitlinks).
   worktree hash reads every checkout file and is NEVER cached even when the cache is ON.
   cache: ON   [saved default]
   record expiry: indefinite (records never expire by age)   [built-in default]
   reuse-count limit: 0 (0 = no limit)   [built-in default]
   force full verification this run: OFF   (this run only, will not be saved)
   ⚠️ INDEFINITE: records never expire by age; a reused record cannot detect decay since its date.
   SAVE TIMING: a default is written the moment you choose an 'and SAVE as default' option.
 [Enter] back to verification checks (same as [0])
 ---
 [1] cache ON (this run only)
 [2] cache OFF (this run only)
 [3] cache ON, and SAVE as default
 [4] cache OFF, and SAVE as default
 [5] force full verification this run (ignore every record; this run only, will not be saved)
 [6] set record expiry (type a number + d/h/m/s, or indefinite)
 [7] set reuse-count limit (type an integer; 0 = no limit)
 ---
 [0] back to verification checks
 [q] quit
 >
```

→ [Verification cache](#verify-cache)

```
🔗 GIT REFERENCES — hidden pull/merge request refs, per host
  each option opens its own screen, where the choice is made and can be saved
  SAVE TIMING: a run-option default is written the moment you choose 'and SAVE as default'.
[Enter] back to main menu (same as [0])
---
[1] Hugging Face - PR refs (pull request references)   ON    [saved default]
[2] GitHub - PR refs (pull request references)         OFF   [saved default]
[3] GitLab - MR refs (merge request references)        ON    [built-in default]
---
[0] back to main menu
[q] quit
>
```

→ [Prompt 2](#prompt-options)

Turning a ref switch OFF prints a warning: the next update fetches heads only
with `--prune`, which deletes the PR/MR refs an earlier run archived (#72).
Since v0.2.0 that warning is scoped to archive mode: standard and shallow mode
preserve already-archived refs instead of pruning them.

```
🩺 DIAGNOSTICS — the overview, and why the last directory check failed
  overview snapshot checked at 00:11:04 (hosts and tools are cached)
  [2] re-probes hosts and tools: it re-runs the mandatory tool gate, so a tool that has
      gone missing ends this run with exit 3. The check is side-effect-free: LFS/Xet
      filters are registered per repository only, never in global git config.
[Enter] back to main menu (same as [0])
---
[1] show the overview (cached hosts and tools, live directories panel)
[2] refresh the overview (re-probe hosts and tools)
[3] why did the last directory check fail?
---
[0] back to main menu
[q] quit
>
```

→ [Diagnostics](#diagnostics)

```
⚙️ SETTINGS — what happens after a batch finishes
    [1] continue : return to the main menu after a batch (change a setting, run again)
    [2] exit     : leave passiveclone when the batch finishes (the default)
    current: exit   [built-in default]
    exiting after a batch releases the download-root lock sooner;
    continuing keeps the lock and lets you flip a check and rerun one repo cheaply.
    SAVE TIMING: a run-option default is written the moment you choose an 'and SAVE as default'.
  [Enter] keep current: exit
  ---
  [1] continue after a batch (this run only)
  [2] exit after a batch (this run only)
  [3] continue, and SAVE as default
  [4] exit, and SAVE as default
  ---
  [0] back to main menu
  [q] quit
  >
```

→ [Prompt 2](#prompt-options)

```
📚 HELP — how to do things passiveclone deliberately does not do for you
  passiveclone never asks for a password or a token. You log in ONCE, outside
  passiveclone, and it discovers the saved login on the next run.
[Enter] open the token tutorial (same as [1])
---
[1] token — how to log in / get a token for each host
---
[0] back to main menu
[q] quit
>
```

→ [Help](#help)

```
🧬 CLONE MODE — how much of each repository is fetched
   roots: default ~/Downloads/passiveclone | slots 1 | log default | summary follow-log | clone archive | cache ON   [saved]
   [1] archive  : full history, all branches + tags + PR/MR refs, local branch mirrors, real bytes, verified (active)
   [2] standard : stock git clone — full history, all branches + tags, one checkout; no PR/MR refs, no branch mirrors
   [3] shallow  : latest commit of the default branch only (--depth 1); NOT an archive
   current: archive   [built-in default]
   materialization and verification run in EVERY mode: real bytes and proof are never optional by mode.
   modes apply to NEW clones only: an existing repo is never downgraded (history and archived refs are preserved;
   archive mode heals a shallow repo, shallow mode never truncates a full one).
   SAVE TIMING: a run-option default is written the moment you choose an 'and SAVE as default'.
 [Enter] keep current: archive
 ---
 [1] archive (this run only)
 [2] standard (this run only)
 [3] shallow (this run only)
 [4] archive, and SAVE as default
 [5] standard, and SAVE as default
 [6] shallow, and SAVE as default
 ---
 [0] back to main menu
 [q] quit
 >
```

→ [Clone mode](#clone-mode)

Choosing standard or shallow prints its consequence at the moment of the choice.
Shallow prints four lines: it is not an archive; history, other branches and
PR/MR refs are absent and completing them later requires upstream to still exist;
existing full archives are never truncated; and on HF repos the weights dominate,
so shallow saves git history, not model bytes.

```
📥 INPUT SOURCE — what should passiveclone download?
[Enter] no action here; choose [1], [2] or [3]
---
[1] single repository or profile URL
[2] paste several URLs (empty line ends)
[3] path to a .txt list file
---
[0] back to main menu
[q] quit
>
```

→ [Prompt 3](#prompt-input)

```
🏷️ CATEGORY (folder levels above the host folder)
[Enter] no category
[type a name] 1-64 chars total, A-Z a-z 0-9 _ - only; spaces become _
[type a/b] / makes subfolders: up to 4 levels, each level non-empty
[q] quit
>
```

```
🔎 PRE-FLIGHT  (parse -> expand creators -> dedupe -> probe)
```

→ [Prompt 4](#prompt-category)

```
🚦 REVIEW BEFORE DOWNLOAD — nothing has been downloaded yet
      | # | SETTING            | VALUE                                    |
      | 1 | directory config   | default=~/Downloads/passiveclone slots=1 |
      | 2 | verification       | custom (4/5)                             |
      | 3 | submodules         | true                                     |
      | 4 | git references     | HF pr=true GitHub PR=false GitLab MR=true|
      | 5 | category           | <as parsed>                              |
      | 6 | input source       | single URL                               |
      | 7 | run-option defaults| saved                                    |
      | 9 | clone mode         | archive                                  |
      | - | log directory      | default (change it at [1] then [2])      |
      | - | summary directory  | follow-log (change it at [1] then [3])   |
      | - | after batch        | exit (change it at main menu [6])        |
      | - | verification cache | ON expiry=indefinite runs=0 ([2] then [7])|
    📂 DOWNLOAD PREVIEW (per-host routing; ~ = your home directory)
      📁 /run/media/<user>/<label>/hf/repo/huggingface.co/<owner>/<model>
    00:12:32 targets to download: 1 | skipped or refused: 0
    [Enter] start downloading with these settings
    [1] directory config
    [2] verification checks
    [3] submodules
    [4] git references
    ---
    [5] create a category for links without a [category] header
    [6] input source (single / paste / file)
    [7] view/reset run-option defaults
    ---
    [8] diagnostics
    [9] clone mode
    [0] return to main menu (discards this prepared batch; nothing is downloaded)
    [q] quit without downloading
    >
```

→ [Prompt 5](#prompt-review)

Row `9` is the clone mode, and its number matches menu key `[9]`. There is no row
`8`: key `[8]` is diagnostics, an action rather than a setting, exactly as the
`-` rows for log directory, summary directory, after-batch and verification
cache have no key of their own. The summary-directory row is new in v0.2.5
(#48); it is changed at `[1]` directory config → `[3]` summary directory. The
verification-cache row is new in v0.2.1 (#80); it is changed at `[2]`
verification checks → `[7]` verification cache.

After a batch finishes, passiveclone follows the after-batch setting. The default
is **exit**: the process leaves with the batch verdict, so a failed batch cannot
report success through `$?`. Choose settings `[6]` → continue to return to the hub
main menu after a batch, as v0.1.5–v0.1.8 did. Each batch writes its own summary
file.
<a id="platforms"></a>
## Supported platforms

Only Linux is gated. Everything else is not tested — it may work, but it has
never been run, so it is not claimed as supported.

| OS | Status | Notes |
| ---|---|---|
| Linux | supported, gated | the reference platform; every real run |
| macOS | not tested | system bash is 3.2 → refused by the Bash-4 gate; needs Homebrew bash. BSD `stat`/`df` → drive labels / free space read `unknown` (already graceful) |
| Windows | not tested | native cmd/PowerShell: no bash, unsupported. WSL2 / Git Bash: plausible, untested |
| BSD | not tested | bash + GNU coreutils via ports/pkg; `git-xet` availability varies |
| Android | not tested | Termux has bash/git; `git-xet` likely absent → the mandatory tool gate would refuse |
| iOS | not tested | no native toolchain; iSH emulation only, `git-xet` absent → tool gate would refuse |

The common non-Linux blocker is that `git-xet` is mandatory for every run, even
GitHub-only runs that never touch Xet. Making it conditional is planned (see
[Planned features](#planned)). The clone mode does not change that: the tool gate
runs before the mode is ever used. The verification cache adds no mandatory
tool: `cksum` is optional, and without it every check simply runs fresh.

<a id="versioning"></a>
## Versioning

Releases are git tags only — there is no version string inside `passiveclone.sh`.
The banner identity comes from `git describe --tags --always --dirty`. A
standalone copy has no `.git`, so it reports `build: unknown`: the honest answer,
not a guess. The release filename carries the version.

| Lineage | Label | Status |
| ---|---|---|
| Legacy srcdl monolith (~7000 lines) | 0.1.0-alpha (legacy) | superseded; mechanics reference only |
| Cancelled clean rewrite | 0.1.0-beta (cancelled) | cancelled before shipping; mechanics reference only |
| passiveclone | v0.0.1 onward | active, this repository's tags |

Alpha and beta are semver pre-releases of the `0.1.0` passiveclone delivers.
Neither predecessor's tags are reused or retagged. `v0.1.0` is the complete,
gated v0 scope. `v0.1.1` and `v0.1.2` are corrective releases on that scope;
`v0.1.3` republishes v0.1.2's intended content as a single runnable file after a
packaging error (#40) — the only deliberate exception to "never retag" is that
the broken tag was left in place and a new tag issued, not moved. `v0.1.4`
adds per-check verification control and saved run-option defaults. `v0.1.5`
adds the hub main menu, the directory-config split, and environment-failure
honesty (ENV-FAIL / NOT-ATTEMPTED). `v0.1.6` nests the submenus, turns per-host
routing into a checklist, moves the overview into diagnostics, and reduces
routing to a single apply-and-write point; like v0.1.5 it changes no download
behaviour. `v0.1.7` adds the Error dictionary and renames the per-item log label
`kind=` to `type=`; like v0.1.5/v0.1.6 it changes no download behaviour.
`v0.1.8` writes the legacy history out in full — the ancestor tools, the label
decoder, and every alpha and beta milestone with its source — and closes #22.
It is documentation only: `passiveclone.sh` is byte-identical to v0.1.7.
`v0.1.9` adds nested categories, honest quit exit codes, a settings submenu with
exit-after-batch as the default, a help/token tutorial, GitHub login discovery,
and the truth fixes #69–#73/#75, plus the measurement and gate-harness
documentation corrections (#68/#74/#78). It was tagged on 2026-12-24 (`c7e2543`);
its entry preserves the gate record as drafted (the full gate was skipped by
request). That content is the base v0.2.0 ships.
`v0.2.0` is the first minor beyond the v0 scope: it adds the three clone modes
(archive / standard / shallow), the `default_clone_mode` preference, mode-aware
verification and the never-downgrade update rules (#79). It was tagged on
2026-12-25 (`7a88c42`). Archive mode is byte-for-byte v0.1.9's download
behaviour, so the default path is unchanged.
`v0.2.1` adds the verification cache (#80): a verification record inside each
repo's `.git/`, per-check reuse keyed on fingerprints, the revalidation policy
(expiry + reuse-count limit), three new preferences (13 total at that release;
v0.2.5 adds `default_worktree_hash` for 14), and the
`ask_verify [7]` cache submenu with SAVE moved to `[8]`. A reused record is
labelled CACHED VERIFICATION — a narrowed claim, never a fresh proof. The record
path is `.git/.passiveclone-verification` because it must die with the object
database: a root-level ledger would survive a `repo/` wipe, and a re-clone
landing the same HEAD would claim "verified" about unchecked bytes. The dotfile
name matches the house marker scheme (`.passiveclone-archive`,
`.passiveclone.lock`).
`v0.2.2` is the security/reliability audit-hardening release. Tokens move from
inline URLs to a per-run credential helper fed by exported environment variables
only; known hosts force HTTPS; custom-host plaintext HTTP is refused when a token
is configured; API pagination and JSON parsing fail closed on cross-host,
non-HTTPS, malformed or capped results; the cache refuses malformed/zero/future
records, records skipped-without-proof checks as SKIPPED, and invalidates a stale
record on any non-OK run or write failure; the pointer scan honours
`.gitattributes`; re-smudge backs up and restores existing files; config and lock
writes use same-directory staging with symlink/non-regular refusal, sorted lock
acquisition, rollback and stale-metadata truncation. No menu, config key or
clone-mode semantics change.
`v0.2.3` is a one-line bugfix over v0.2.2: `release_root_lock` captures `fd` on
its own line so the cross-reference reads the function's own `root`, not the
caller's (#41 class, #82). 220 functions; no menu, key or behaviour change.
`v0.2.4` extends the summary only: a `runtime duration:` line in the header, a
bottom recap carrying the duplicated metadata block (`build:` through
`run-option defaults:`), non-OK pre-flight rows and non-OK item blocks, and the
existing dead/refused link list under a reworded heading; `TOTALS:` and
`EXIT CODE:` move down into that recap. It adds `format_runtime` (221 functions)
and tracks `AGENTS.md` via the `.gitignore` allowlist. No menu, key or
verification behaviour changes.
`v0.2.5` is the reliability and feature pass over v0.2.4. It centralises
redaction (`redact_line` wraps every log line and URL display) and summarises
long 5xx failures with a parsed filename; parses URL authorities strictly and
removes token-prefix output; discovers default branches without a `main`
fallback; proves mountedness via `/proc/self/mountinfo`, `findmnt` or `mount`
and requires a `/run/media` drive label; resolves symlinks physically for
containment; adds independent summary routing (`follow-log` remains the default
for backward compatibility) with summary-mode metadata; adds the fifth
verification check (worktree hash, never cached) and `default_worktree_hash`
(14 preferences total); verifies commit-graph and multi-pack-index artifacts and
folds their fingerprints into cache format 2; verifies HF crucial files and
shards; refreshes HF stale payloads by pointer size plus SHA-256 oid; classifies
stale `index.lock` (#61) and `unexpectedGitObject` (#62, skipped proof only with
fresh fsck and live HEAD proof); adds a TTY-only progress bar fed through the
redaction pipeline; adds `retry failed links` state (mode 0600) and hub `[9]`;
makes an all-refused batch write its summary, `TOTALS` BAD and exit 1; fixes
the stale `report_written` flag so batch 2+/interrupt summaries always write;
and fixes the review input-source flow, creator pagination truncation, Python
`-I` isolation and API transport parity. Risky items remain deferred and
documented in [Planned features](#planned).
`v1.0.0` is reserved for when the parked features land and stability is proven.

<a id="features"></a>
## Feature table

| Feature|What it does|Introduced|Status|
| ---|---|---|---|
| Full-history clone|smudge-off first clone, all branches and tags, never shallow|v0.0.1|active (archive mode; standard/shallow added in v0.2.0)|
| Update path|fetch + reset; HF `--mixed`, generic `--hard`; hash-compared|v0.0.1|active|
| Unshallow repair|detects a shallow repo and fetches full history|v0.0.1|active in archive/standard; never runs in shallow mode|
| Discovered default branch|never hardcoded; symbolic-ref → set-head → on-disk fallback|v0.0.1|active|
| Local branch mirroring|local branches created for offline browsing|v0.0.1|archive mode only since v0.2.0|
| Extra refs (HF PR / GitHub PR / GitLab MR)|hidden PR/MR refs fetched in the same fetch as heads|v0.0.1|active (archive mode; preserved on update in the others)|
| Submodule integration|recursive update, isolated so it cannot sink the main repo|v0.0.1|active|
| Materialization|lfs pull → forced re-smudge → pinned HF snapshot fallback|v0.0.1|active in every clone mode|
| Pointer truth detector|pure bash, fail-closed `-1`, ≤64 bytes read per file|v0.0.1|active in every clone mode; never cached|
| Fake-root repair|local history with no upstream merge-base is reset to upstream|v0.0.1|active; worded as shallow rollover in shallow mode|
| Auth chain|env + saved HF login; whoami; redaction; origin scrub|v0.0.1|active|
| Credential helper|tokens from exported env only via a per-run temporary helper (`-c credential.helper=...`); clean URLs and `origin`; helper failure fails closed|v0.2.2|active (audit C1)|
| Transport policy|known hosts force HTTPS and canonicalize known `www.`; custom host `http://` refused with a token; non-HTTPS `api_fetch` strips auth|v0.2.2|active (audit H1)|
| Transactional cache write|record parse requires every key; zero/future dates refused; non-OK or write failure removes stale record; skipped-without-proof never reusable|v0.2.2|active (audit C2/C3/H2/L1/L2)|
| Fail-closed pagination/JSON|next/cursor must be same-host HTTPS; partial failures, repeated cursors, malformed/control-char JSON and 200-page caps → UNKNOWN|v0.2.2|active (audit H3/H4)|
| Pointer filter check + safe re-smudge|pointer scan honours `.gitattributes` via `git check-attr -z filter`; re-smudge backs up and restores on checkout failure|v0.2.2|active (audit M1/M2)|
| Atomic config/lock hardening|same-dir `mktemp` mode 0600, symlink/non-regular refusal, sorted root locks with rollback/wait resume, stale lock metadata truncated through fd|v0.2.2|active (audit M4/M5/L3/L4)|
| Lock-release local hygiene|`release_root_lock` captures fd on its own line so a direct call under `set -u` is safe (#41 class)|v0.2.3|active (#82)|
| Creator expansion|per-host APIs, private-inclusive, paging caps, dedupe|v0.0.1|active|
| Pre-flight probe|`git ls-remote` transfers nothing; dead-link gate|v0.0.1|active|
| URL pipeline|normalization, browser stripping, separate git/folder builders|v0.0.1|active|
| Category lists|`[category]` headers, `#` comments, read-only list files|v0.0.1|active|
| Summary + exit codes|per-item report, creator aggregates, honest exit codes|v0.0.1|active|
| Summary bottom recap|runtime duration in the header; metadata block duplicated; non-OK pre-flight rows and item blocks copied below; totals/exit code moved down|v0.2.4|active|
| Interrupt safety|partial left on disk, announced, exit 130|v0.0.1|active|
| Verbose logging|from line one; temp start, moved on selection|v0.0.1|active|
| Startup dashboard|hosts / tools / directories, local-only|v0.0.1|active|
| Mandatory tool gate|missing tools → warn + install hints + refuse|v0.0.1|active|
| Review-before-download|every setting + expected path on one screen|v0.0.2|active|
| Saved default directory|whitelist config, atomic write|v0.0.2|active|
| Per-run option explanations|each prompt states meaning and cost|v0.0.2|active|
| Per-target banner/footer|elapsed time, verdict, full path|v0.0.2|active|
| `q` quits everywhere|log + summary always saved|v0.0.2|active|
| ASCII tables|emoji never inside cells|v0.0.2|active|
| Shared recognition rule|one function used by validator and suggestions|v0.0.3|active|
| Alternative directories|path-anchored suggestions + drive labels + mkdir advice|v0.0.3|active|
| Standalone script|code-folder concept removed; script location is informational|v0.0.4|active|
| Worktree warning|names the worktree, states the cost, proceeds|v0.0.4|active|
| Layout self-healing|root marker + `ensure_layout` rebuild any deleted part|v0.1.0|active|
| Dual markers|root marker authoritative; repo marker rescues a deleted root marker|v0.1.0|active|
| Mount-point-scoped creation|missing mount point refused; mounted subfolder created; `/run/media` derivation corrected in v0.1.1|v0.1.0|active|
| Recognition tiers|ready / legacy / empty / missing / inferred / unrecognised|v0.1.0|active|
| Inferred guidance|no auto-adopt; deep warning + deliberate remedies|v0.1.0|active|
| Ownership guard|`-O` AND `-w` before any heal/create|v0.1.0|active|
| Host routing|up to 10 mix-and-match slots; unassigned → default|v0.1.0|active|
| Log routing|default / single / perslot; mirrored to every destination|v0.1.0|active|
| Concurrency lock|per-root `flock`; second instance waits / switches / quits|v0.1.0|active|
| Review input-source jump|re-select single / paste / file (`[8]` → `[6]` in v0.1.6)|v0.1.0|active|
| PR/MR refs on by default|GitHub PR + GitLab MR default on; toggles stay|v0.1.0|active|
| Husk menu|rename-aside / delete-folder / re-attach for crash husks|v0.1.0|active|
| Repair guidance|fsck BAD → named objects + exact commands + irreparable advice|v0.1.0|active|
| Multi-key config|routing + log keys, whitelist-parsed, never sourced|v0.1.0|active|
| Gate harness|scratch-only auto-runner for the automatable gate cells, described in depth below|v0.1.0|described; permanent file never committed (#74)|
| Routing state markers|`[saved]` / `[NOT SAVED]` / `[this run only]` / `[built-in default]` per line|v0.1.2|active|
| Config file view|prints the path, numbered contents and a key legend|v0.1.2|active|
| Failure diagnosis|names the failing stage/root and re-runs the read-only check live|v0.1.2|active|
| Save-or-discard on quit|`q` asks first, but only when routing changes are unsaved|v0.1.2|active|
| Discard notice|every exit path and the summary state that unsaved changes were discarded|v0.1.2|active|
| Routing canonicalization|one directory is one root, however it was spelled|v0.1.2|active|
| Idempotent log placement|re-confirming an unchanged routing no longer fails|v0.1.2|active|
| Config provenance header|build, timestamp, key legend, machine-local notice in the file|v0.1.2|active|
| Single-copy artifact|v0.1.2's concatenated file republished as one runnable copy|v0.1.3|active|
| Five independent verification checks|fsck / lfs fsck / submodule fsck / remote HEAD / worktree hash, each toggleable, all ON|v0.1.4|active (fifth check added v0.2.5)|
| Derived verification label|`full (5/5)` / `quick (0/5)` / `custom (n/5)`, computed, never stored|v0.1.4|active (five checks since v0.2.5)|
| Saved run-option defaults|14 preferences, three layers, per-prompt "and SAVE as default"|v0.1.4|active (10 boolean + clone mode + expiry + reuse limit since v0.2.1; worktree hash added v0.2.5)|
| Defaults view + reset|lists all fourteen with provenance; reset-all to built-in|v0.1.4|active (fourteen since v0.2.5)|
| Config write lock|brief `flock` around read-modify-write for concurrent instances|v0.1.4|active|
| Env-path canonicalization|`HOME` / `XDG_*` / `TMPDIR` joins canonicalized at startup|v0.1.4|active|
| git-lfs 5xx classification|`from HTTP 502` recognised as NETWORK-SKIP, not BAD|v0.1.4|active|
| Hub main menu|opens on one menu; `[Enter]` starts; post-batch behaviour set in settings since v0.1.9|v0.1.5|active|
| Cached overview|hosts/tools probed once ("checked at HH:MM"); directories panel live|v0.1.5|active|
| Active / this-run markers|`(active)` on mode options (shape-derived); `(this run only, will not be saved)` on never-saved options|v0.1.5|active|
| `~` display rendering|`display_path` renders `~` on screen; canonical absolute paths unchanged in code/config/locks/logs|v0.1.5|active|
| `[0]` return in every submenu|names its real destination (hub / review / directory config / download / log)|v0.1.5|active|
| ENV-FAIL verdict|local EIO/EACCES/ENOENT are environment failure, never proven corruption; exit 1|v0.1.5|active|
| NOT-ATTEMPTED status|a vanished root stops the batch; remaining targets not attempted; exit 2|v0.1.5|active|
| Per-target root liveness|root re-checked before every target (exists/dir/writable/mount/device)|v0.1.5|active|
| Summary writability fallback|verify destination writable, fall back to state dir, announce relocation|v0.1.5|active|
| Per-batch summary files|`summary-<runid>-batch2.txt`, … so a second batch never overwrites the first|v0.1.5|active|
| Nested directory config|directory config → download / log submenus; `[Enter]` apply on every directory screen, unwinding to the caller on success|v0.1.6|active|
| Per-host checklist|`[x]` / `[ ]` per known host, set or clear, grouped-host refusal instead of a shadowed slot|v0.1.6|active|
| Git references submenu|HF PR / GitHub PR / GitLab MR on one screen with state + provenance; keys unchanged|v0.1.6|active|
| Diagnostics submenu|show the cached overview, refresh it (side effects labelled), why the last directory check failed|v0.1.6|active|
| Overview on demand|full overview once at startup, then in diagnostics; one live context line on every menu|v0.1.6|active|
| Single apply point|`apply_log_routing` removed; `finalize_routing` is the only apply-and-write path|v0.1.6|active|
| Download preview|review's path block renamed; `[0]` returns to the hub with an explicit discard notice|v0.1.6|active|
| Vertical lists + `---` separators|every option list vertical; literal `---` group separators|v0.1.6|active|
| `defaults` failure stage|a failed preference write is recorded and explainable in diagnostics|v0.1.6|active|
| Error dictionary|message→cause→action lookup grouped by stage, observed/anticipated/benign tags|v0.1.7|active|
| Log label `type=`|per-item log prints `type=` (was `kind=`); internal identifiers and keys unchanged|v0.1.7|active|
| Legacy history expansion|every alpha and beta milestone written out with its date, its source and its decode rule (#22)|v0.1.8|active|
| Legacy label decoder|snapshot folder ↔ mined tag ↔ canonical archive tag ↔ ancient version string, in one table|v0.1.8|active|
| Ancestor pre-history|the three tools that existed before the monolith, dated from their own filenames|v0.1.8|active|
| Nested categories|`[main/subfolder]` makes subfolders; per-level validation, depth ≤ 4, total ≤ 64|v0.1.9|active|
| Structural containment|escapes-root check is prefix + component walk, not a prefix test alone|v0.1.9|active|
| Settings submenu|hub `[6]`: after a batch, exit (default) or continue to the hub; savable|v0.1.9|active|
| Honest quit exit code|a quit carries the accumulated batch verdict; quit before any batch is 0|v0.1.9|active|
| Help submenu + token tutorial|hub `[7]` → token: per-host login commands and how to verify them|v0.1.9|active|
| GitHub login discovery|`GH_TOKEN` → `GITHUB_TOKEN` → `gh auth token` → `hosts.yml`, exported and logged|v0.1.9|active|
| Prompt-boundary redaction|prompt answers and displayed URLs pass the redaction filter|v0.1.9|active|
| HF stale-size refresh|an LFS file whose size ≠ the index pointer's declared size is re-materialized|v0.1.9|active; never cached|
| Clone-retry partial handling|partial repo → update; non-repo husk → NETWORK-SKIP, never BAD|v0.1.9|active|
| Prune warning at the toggle|turning extra refs off warns that archived PR/MR refs will be pruned|v0.1.9|active (archive mode)|
| Host-list normalization|hosts lowercased/trimmed/deduped on entry and load; overlap refused|v0.1.9|active|
| Clone modes|archive (default, unchanged) / standard (stock git clone) / shallow (`--depth 1`, not an archive)|v0.2.0|active|
| Clone-mode preference|`default_clone_mode`, the 10th key, string-valued with its own validation branch|v0.2.0|active|
| Never-downgrade rule|modes apply to new clones only; a full archive is never truncated by a lesser mode|v0.2.0|active|
| PR/MR-ref preservation|standard/shallow keep already-archived refs in the fetch so `--prune` cannot delete them|v0.2.0|active|
| Mode-aware shallow assertion|shallow is expected in shallow mode, BAD in archive/standard, unreadable still UNKNOWN|v0.2.0|active|
| Mode-scoped claim|metadata line, item reason, verification header and summary all name the mode|v0.2.0|active|
| Verification cache|an unchanged repo reuses its last verification record per check and says CACHED VERIFICATION; ON by default, savable|v0.2.1|active (#80)|
| Verification record|`<repo>/.git/.passiveclone-verification`; format-versioned, whitelist-parsed, never sourced; dies with the object database|v0.2.1|active (#80)|
| Per-check keying|fsck keyed on refs + HEAD, lfs fsck on the LFS OID inventory, submodule fsck on gitlink shas; a change invalidates only its own check|v0.2.1|active (#80)|
| Revalidation policy|optional record expiry (`<n>d\|h\|m\|s` or `indefinite`, loudly labelled) + reuse-count limit (`0` = none); whichever trips first refuses reuse|v0.2.1|active (#80)|
| Fail-closed cache refusal|13 refusal triggers in v0.2.1; v0.2.2 adds required-key/line checks, zero/future-date refusal, stale-record invalidation and SKIPPED-without-proof never reused; no `cksum` or an unreadable listing → empty fingerprint → the check runs fresh|v0.2.1|active (#80; hardened v0.2.2)|
| Honest cached label|banner, per-check log line, item reason and summary name CACHED VERIFICATION; a reused check's date never refreshes|v0.2.1|active (#80)|
| Force-full this run|ignore every record for this run only; never savable|v0.2.1|active (#80)|
| Directory config split (flat)|Download group + Log group in one numbered list|v0.1.5|superseded in v0.1.6 by nested submenus|
| Review log-location jump|`[9]` change log routing immediately before download|v0.1.0|removed in v0.1.6 (log changes at directory config `[2]`, applied at `[Enter]`)|
| Verification quick/full binary|one switch for all checks|v0.0.1|superseded in v0.1.4 by independent checks (five since v0.2.5)|
| Central line redaction|every log line, section, prompt answer and displayed URL passes `redact_line`/`redact_secrets`/`redact_one`; #16 closed|v0.2.5|active|
| Readable 5xx failure lines|parse the filename out of a long signed 5xx URL and print `HTTP <status> failure: <file> (signed URL summarised)` through redaction|v0.2.5|active (#39)|
| Strict URL authority parsing|reject malformed/embedded-credential/control/IPv6/out-of-range-port authorities; canonicalize known hosts and default ports|v0.2.5|active|
| Default-branch discovery without `main` fallback|symbolic-ref → set-head → on-disk discovery; unproven branch is UNKNOWN, never assumed `main`|v0.2.5|active|
| Mountedness proof + label requirement|prove a filesystem is mounted via `/proc/self/mountinfo`, `findmnt`, or `mount`; refuse `/run/media/<user>` without a label|v0.2.5|active (#26)|
| Physical symlink containment|resolve physical paths and require the target inside the canonical repo root; symlink escapes and non-regular targets refused|v0.2.5|active|
| Independent summary routing|`summary_mode=follow-log\|default\|single\|perslot`, `summary_dir`, `slotN_summarydir`; default `follow-log` preserves legacy coupling|v0.2.5|active (#48)|
| Worktree hash check|regular files via `git hash-object --no-filters` vs index blob; LFS via SHA-256 vs pointer `oid sha256:` + size; Xet skipped honestly; fail closed; never cached|v0.2.5|active|
| Commit-graph / MIDX verification|verify existing `git commit-graph verify` / `multi-pack-index verify` artifacts; artifact fingerprint folded into cache format 2|v0.2.5|active|
| HF crucial-file completeness|Hugging Face model repos only: verify config, tokenizer, weights and every shard referenced by `*.index.json`; fail closed when inspection fails|v0.2.5|active|
| HF stale-payload SHA-256 refresh|compare pointer size plus `oid sha256:`; honest no-tool/unreadable/absent/symlink/non-regular states; never cached|v0.2.5|active|
| Retry failed links|persist raw non-OK retryable source URLs to a 0600 state file (`config_dir/retry-urls`); hub `[9]` routes through preflight/review/batch; rewritten or removed after retry|v0.2.5|active|
| All-refused batch consistency|completed all-refused batch writes its summary, `TOTALS` BAD, `EXIT CODE: 1` and `run_exit=1`; quit before any batch stays exit 0|v0.2.5|active|
| Stale-lock / unexpectedGitObject classifiers|#61 stale `index.lock` classified as recoverable local state (ENV-FAIL, exact remedy, never auto-delete); #62 skipped-proof only with fresh fsck + live HEAD proof, else fail closed|v0.2.5|active|
| TTY-only clone progress bar|rendered bar only on a TTY, fed after redaction through `tee`, so screen and output file never bypass redaction|v0.2.5|active (#21)|
| Python isolation + API transport parity|`python3 -I` isolation; creator pagination truncation fails closed as UNKNOWN; curl/python3 transport paths behave the same|v0.2.5|active|
| Batch summary flag reset|`begin_batch` clears `report_written`, so batch 2+ and interrupts always write their summary|v0.2.5|active|
| Permanent gate harness file|build and commit `passiveclone-gate.sh`; add it to the `.gitignore` allowlist|—|deferred; not committed (#74; tracked files are four since v0.2.4)|
| Permanent derivation cells in the harness|fold the check-script cells into `passiveclone-gate.sh`|—|deferred with the harness (#24)|
| LFS staging on the target filesystem|stage LFS on the destination filesystem (#45)|—|deferred|
| UI reorganization|the menus are admittedly scattered; regroup settings and screens after features land|—|planned (#81; v0.2.1's SAVE 7→8 move in `ask_verify` is an interim state recorded for that rework)|
| README rework / restructure|restructure the long README after the feature backlog lands|—|planned future work|
| PR-ref-aware cache toggle|an explicit switch to invalidate cached verification when PR refs change|—|future enhancement (dropped in v0.2.1: per-check keying already invalidates fsck (~1 s) without touching lfs fsck (~49 min), because PR refs add git objects, not LFS payloads — #80)|
| Bare / mirror clone mode|refs-only archive with no worktree; needs its own verification set and `lfs fetch --all`|—|parked (a fourth mode, not a variant of shallow)|
| Per-root option defaults|quick on the HDD, full on the laptop|—|parked (fan-out conflict unresolved, #51)|
| Per-root config file|`<root>/.config/config` per download root|—|parked (bootstrap + fan-out, #51)|
| Per-root clone mode|archive on the HDD, shallow on the laptop|—|parked (same fan-out conflict as #51)|
| Worktree hash tier|hash checkout files to catch worktree bit-rot|v0.2.5|shipped as the fifth verification check; never cached|
| HF crucial-file completeness|verify config/tokenizer/weights and referenced shards|v0.2.5|shipped for Hugging Face model repos|
| Historical LFS revisions|opt-in download of past binary versions|—|deferred|
| commit-graph / MIDX deep verify|deeper pack verification|v0.2.5|shipped when the artifact exists; artifact fingerprint in cache format 2|
| HF mirror / enterprise override|alternate HF endpoints|—|deferred|
| Conditional git-xet gate|require git-xet only when an Xet repo is in the list|—|deferred|
| Self-hosted GitLab MR refs|fetch MR refs on self-hosted GitLab|—|deferred|
| Discovery for GitLab / Codeberg / Bitbucket tokens|extend saved-login discovery beyond GitHub and HF|—|deferred|
| Save a routing that fails validation|explicit "force-save" escape hatch|—|won't do (see #34)|
| Save a destructive decision as a default|"always delete", "always continue past dead links"|—|won't do (see #35)|
| Truncate an existing archive to satisfy a lesser mode|shallow mode shrinking a full repo|—|won't do (never-downgrade, #79)|
| Root-level verification ledger|a verification ledger outside the repo, surviving a `repo/` wipe|—|won't do (#80: a re-clone lands the same HEAD, so the ledger would claim "verified" about unchecked bytes; the record lives in `.git/` and dies with the object database)|
| Refresh a reused check's date|stamping today onto a check that did not run today|—|won't do (#80: a fresh copy of an old proof is still an old proof; expiry would never trip)|
| npm / PyPI routes|package registries|—|parked|
| api_fetch stdin header|auth header never touches disk|—|parked|
| log_line redaction|route direct log lines through the filter|v0.2.5|shipped via central `redact_line` (#16 closed)|
| Category auto-relocation|moving a URL between categories without re-download|—|parked|
| Report rotation|prune old logs/summaries|—|parked|
| Timer / supervisor|scheduling and process supervision|—|parked|

<a id="issues"></a>
## Issue tracker

Found-in is the version where the issue existed; status is where it landed.

| #|Issue|Found in|Status|
| ---|---|---|---|
| 1|README said v0.0.4 `gate pending` while the tag was pushed|v0.0.4|fixed in v0.1.0 (assume-published convention)|
| 2|Marker lived inside deletable `repo/`; wiping `repo/` was refused|v0.0.1|fixed in v0.1.0 (root marker + healing)|
| 3|Missing path under a mount root refused even when the drive was mounted|v0.0.1|fixed in v0.1.0 (mount-point scoping)|
| 4|Layout creation split across two functions; healed by accident|v0.0.1|fixed in v0.1.0 (`ensure_layout`)|
| 5|Reset cleared the config before validating the new directory|v0.0.2|fixed in v0.1.0 (finalize order)|
| 6|One saved default → concurrent instances overwrote each other|v0.0.2|fixed in v0.1.0 (host routing)|
| 7|No guard against two instances writing the same directory|v0.0.1|fixed in v0.1.0 (per-root lock)|
| 8|Review screen could not jump back to input mode|v0.0.2|fixed in v0.1.0 (`[8]`, now `[6]`)|
| 9|fsck detected corruption but gave no repair advice|v0.0.1|fixed in v0.1.0 (repair guidance)|
| 10|Power-loss husk was a dead-end refusal|v0.0.1|fixed in v0.1.0 (husk menu)|
| 11|Creator-table host names were not clickable|v0.0.4|fixed in v0.1.0 (bracket links)|
| 12|Full-token leak grep had never been run on any version|v0.0.1|open — standing gate item, tests delivered|
| 13|Without `flock` the lock menu misreports contention|v0.1.0|known limit — install util-linux|
| 14|Deleting `.log/` mid-run loses that run's log (unlinked inode)|v0.0.2|known limit — never delete mid-run|
| 15|SIGKILL can leave the api-header temp file in `$TMPDIR`|v0.0.1|known limit — stdin fix parked|
| 16|Direct `log_line` output bypasses the redaction filter|v0.0.1|fixed in v0.2.5 (central `redact_line` wraps every log/plain/section line and URL display; prompt/URL half fixed earlier in v0.1.9 #69)|
| 17|Worktree-only bit-rot is invisible to current checks|v0.0.1|fixed in v0.2.5 (fifth verification check: regular files against index blobs, LFS against pointer SHA-256 + size, symlinks checked, Xet skipped honestly, never cached)|
| 18|Self-hosted GitLab does not fetch MR refs (gitlab.com only)|v0.0.1|known limit — deferred|
| 19|`git-xet` mandatory even for runs that never touch Xet|v0.1.0|deferred — conditional gate; tool gate/filter registration are side-effect-free since v0.2.5 (filters registered per repository, never global git config)|
| 20|A category literally named `q` cannot be typed|v0.0.2|known limit — by design|
| 21|No rendered progress bar during clone|v0.1.0|fixed in v0.2.5 (TTY-only bar after the redaction filter; never bypasses redaction)|
| 22|Legacy changelog is terse|v0.1.0|fixed in v0.1.8 (ancestor pre-history, label decoder, per-version alpha and beta histories, each with its source)|
| 23|`/run/media` mount point derived as `/run/media/run/media`, so every path on a udisks-mounted drive was refused as "unmounted" — including directories that already existed|v0.1.0|fixed in v0.1.1 (correct indices + field-count guard)|
| 24|No gate cell asserted the `/run/media/<user>/<label>` derivation, so #23 shipped|v0.1.0|targeted cells delivered in v0.1.2, v0.1.4, v0.1.5 and every release since; permanent harness fold deferred, and the harness file itself was never committed (#74)|
| 25|Saved paths kept a trailing slash, so one directory spelled two ways became two roots and the run contended with its own lock|v0.1.0|fixed in v0.1.2 (`canonical_path` + `normalize_routing`); label spellings swept in v0.1.6|
| 26|The mount check proves the directory exists, not that a filesystem is mounted on it; `/run/media/<user>` with no label passes and sits on tmpfs|v0.1.1|fixed in v0.2.5 (mountedness proven via `/proc/self/mountinfo` → `findmnt` → `mount`, fail closed when unproven; `/run/media` requires a drive label)|
| 27|Routing state was invisible and `[1]` said "saved path" while nothing was written until `[Enter]`|v0.0.2|fixed in v0.1.2 (markers + truthful labels)|
| 28|`place_log` moved the log onto itself on re-entry, so review `[1]` looped forever and review `[9]` always reported "not applied"|v0.1.0|fixed in v0.1.2 (same-path guard); the second apply path that exposed it was removed in v0.1.6 (#54)|
| 29|Review `[9]` wrote the config even when applying the log routing had failed — an accidental force-save|v0.1.0|fixed in v0.1.2 (persist only on success, roll back memory); the whole second path was removed in v0.1.6 (#54)|
| 30|The config had no header or provenance, and a save silently destroyed user comments and unknown keys|v0.0.2|fixed in v0.1.2 (header + drop warnings); preservation deliberately not implemented|
| 31|No way to see the config file, or learn it existed, from inside the tool|v0.0.2|fixed in v0.1.2 (config view)|
| 32|No way to re-read why the last routing attempt failed|v0.1.0|fixed in v0.1.2 (failure diagnosis); moved to diagnostics and given a how-to block in v0.1.6|
| 33|`q` discarded unsaved routing changes silently|v0.0.2|fixed in v0.1.2 (save-or-discard prompt + discard notice)|
| 34|Save a routing that fails validation ("force-save")|v0.1.2|won't do, by design — it would put an asterisk on "never persist what could not be built". Reset, view and diagnosis cover the real need|
| 35|Run options were asked every run with no way to remember a choice (e.g. GitHub PR refs always off)|v0.0.2|fixed in v0.1.4 (saved defaults for 8 preferences; a 9th added in v0.1.9; a 10th — string-valued clone mode — in v0.2.0; three more in v0.2.1 — verification cache, record expiry, reuse limit — 13 total; a 14th — worktree hash — in v0.2.5). Decisions are never savable — husk delete, pre-flight continue, review confirm, lock choice and quit-confirm stay per-run consent|
| 36|Verification was a binary full/quick, so keeping the 1-second `git fsck` meant also paying for a 49-minute `lfs fsck` — or losing both|v0.0.1|fixed in v0.1.4 (four independent checks, all ON by default; a fifth check — worktree hash — added in v0.2.5)|
| 37|Env-derived paths (`HOME`, `XDG_*`, `TMPDIR`) were joined raw, so a trailing slash still produced `//` after #25|v0.1.2|fixed in v0.1.4 (`canonical_path` + `join_path` at startup)|
| 38|`classify_network` did not recognise git-lfs's `from HTTP 502` wording, so a CDN outage that defeated every strategy would be labelled BAD instead of NETWORK-SKIP|v0.0.1|fixed in v0.1.4 (5xx signatures added)|
| 39|One 502 prints a ~1500-character signed URL; 27 of them is a wall of noise|v0.1.3|fixed in v0.2.5 (parser extracts the filename from query string/original URL and prints a readable `HTTP <status> failure: <file> (signed URL summarised)` line, still through central redaction)|
| 40|The published v0.1.2 artifact was the whole script concatenated ~13 times (1.8 MB). The `fi#!` seam has no newline, so `#` was not word-initial, `fi` never closed the `if`, and `bash -n` failed — the file could not run|v0.1.2|fixed in v0.1.3 (single copy republished; the broken tag was left in place, not moved)|
| 41|`save_default` used a same-line `local` cross-reference; bash expands all words before the builtin runs, so `set -u` read an unbound `n` and killed the shell on SAVE; rollback would also restore the wrong key|v0.1.4|fixed in v0.1.5 (prev on its own line; correct-key rollback)|
| 42|Root validated once at routing, never re-checked; after the drive vanished, more targets were attempted against a dead path and labelled BAD|v0.1.4|fixed in v0.1.5 (per-target root liveness; stop batch, rest NOT-ATTEMPTED)|
| 43|Local EIO / EACCES / ENOENT classified BAD; a vanished disk is an environment failure, not proven corruption|v0.1.4|fixed in v0.1.5 (`classify_local_io` before `classify_failure`; ENV-FAIL, no retry)|
| 44|`write_report` swallowed its own mkdir failure then redirected into a path that no longer existed, losing the summary; it only fell back when `summary_file` was empty, not when it became unwritable|v0.1.4|fixed in v0.1.5 (writability check + state-dir fallback + relocation notice)|
| 45|LFS staging on the target filesystem|v0.1.4|deferred (risky change; documented in [Planned features](#planned))|
| 46|No single main menu; settings were a question gauntlet and the overview scrolled away|v0.1.4|fixed in v0.1.5 (hub main menu); the overview itself moved to diagnostics in v0.1.6 (#59)|
| 47|Download routing mixed download and log choices in one numbered list|v0.1.4|fixed in v0.1.5 (Download group + Log group); nested into real submenus in v0.1.6|
| 48|Summary routing is coupled to log routing; giving it its own keys would silently relocate summaries for `log_mode=single` users on first run|v0.1.5|fixed in v0.2.5 (independent `summary_mode`/`summary_dir`/`slotN_summarydir`; default `follow-log` preserves the legacy destination for `log_mode=single` users)|
| 49|Save-timing suffixes repeated per option; `$download_directory` in labels; no `~` rendering|v0.1.4|fixed in v0.1.5 (one timing sentence per submenu; `<root>` labels; `~` display rendering)|
| 50|No marker showing which mode is active or which options are never saved|v0.1.4|fixed in v0.1.5 (`(active)` shape-derived; `(this run only, will not be saved)`)|
| 51|Per-root config (`<root>/.config/config`)|v0.1.5|parked — bootstrap paradox, fan-out ownership unresolved, a root wipe would erase preferences, external drive carries machine-local paths. Global config retained|
| 52|Lock A is held while idling at the hub (before and after a batch), so a second instance on the same root waits even when no download is running|v0.1.5|known limit — lock acquired at directory-config `[Enter]`, held to exit. Exit-after-batch (v0.1.9 default) releases it sooner; continue mode still idles holding it|
| 53|Review had no return-to-main-menu; the only exits were start or quit, and leaving review discarded the prepared batch with no notice|v0.0.2|fixed in v0.1.6 (`[0]` return with an explicit discard notice)|
| 54|Log routing had a second apply-and-write path (`apply_log_routing`) reachable from review `[9]`: a partial copy of `finalize_routing` that skipped root validation, healing and locking. Both #28 and #29 came from that copy disagreeing with the original|v0.1.0|removed in v0.1.6 — `finalize_routing` is the only apply-and-write point; log changes are pending like all routing|
| 55|`prompt_per_host` matched a slot only when its host string was exactly that one host, so typing a path for a host already inside a multi-host slot appended a second slot. `root_for_host` returns the first match, so the path just typed was silently ignored and a slot was wasted|v0.1.0|fixed in v0.1.6 (the checklist shows `(grouped in slot N)` and refuses the duplicate, pointing at custom host slots)|
| 56|Duplicate action keys: the input menu had `[4] quit` and `[q] quit` with no way back to its caller; custom slots and the defaults view had `[Enter] back` and `[0] back`|v0.0.2|fixed in v0.1.6 (one key per action; `[Enter]` either applies or is explicitly labelled "same as [0]")|
| 57|Diagnostics actions sat in the hub's numbered list among settings, and "refresh the overview" was unlabelled although it re-runs the mandatory tool gate (a vanished tool ends the run, exit 3) and re-registers LFS/Xet filters, which can write global git config|v0.1.5|fixed in v0.1.6 (diagnostics submenu; the side effects are stated on screen); hardened in v0.2.5: tool check is side-effect-free and filters register per repository only, never global git config|
| 58|`explain_last_failure` only knew the stages `finalize_routing` records, so a failed preference write was invisible to it, and its name promised any "attempt" while it covered directory checks only|v0.1.2|fixed in v0.1.6 (renamed to "why did the last directory check fail?", how-to block, new `defaults` stage)|
| 59|The overview printed above every screen (~75 lines), so each menu cost about three screens of scroll before its options were reachable|v0.1.5|changed in v0.1.6 (full overview once at startup, then on demand in diagnostics; one live context line on every menu)|
| 60|`prompt_per_host` asked all six known hosts in sequence with no way to jump to one, and offered no way to clear a host back to the default once set|v0.1.0|fixed in v0.1.6 (checklist picker + `[2] clear it`)|
| 61|A stale `.git/index.lock` left by a crashed run makes `reset` fail "File exists" / "Another git process … stale"; labelled BAD though it is recoverable local state, not corruption|v0.1.4 (seen in a real run)|fixed in v0.2.5 (classified as recoverable local state/ENV-FAIL, printed with the exact `pgrep` + `rm` remedy, never auto-deleted)|
| 62|`git lfs fsck` prints `pointer: unexpectedGitObject … should have been a pointer but was not` for files upstream committed as real blobs under an LFS attribute; labelled BAD (false positive) though fsck OK + HEAD==remote prove it is upstream's own tree|v0.1.4 (seen in a real run)|fixed in v0.2.5 (skipped-proof only with fresh fsck OK proof, live remote HEAD comparison ON, resolved default branch and targeted `ls-remote` matching local HEAD; otherwise fail closed BAD/NETWORK-SKIP/ENV-FAIL/UNKNOWN)|
| 63|No user-facing error→cause→action dictionary; the Issue tracker is development history, not troubleshooting|v0.1.5|fixed in v0.1.7 (Error dictionary section)|
| 64|Three v0.1.8 wording errors: "retargeted four" (really five); byte-identity claimed from equal size alone; "every hash prefix" when six of 34 were checked|v0.1.8|fixed in v0.2.5 (correction notes appended to the v0.2.5 changelog entry; historical v0.1.8/v0.1.9 entries preserved as shipped)|
| 65|Quitting after a batch exited 0 even when the summary said `EXIT CODE: 1` — `q` called `finish 0` and discarded `run_exit`; anything scripting around `$?` read success|v0.1.0 (seen in a real 17-target run)|fixed in v0.1.9 (a quit carries the batch verdict; quit before any batch still 0; EOF/interrupt keep their own codes)|
| 66|A `[category]` header could not contain `/`, so nested subfolders were impossible|v0.0.1|fixed in v0.1.9 (per-level validation, depth ≤ 4, total ≤ 64; the escapes-root guard hardened in the same commit)|
| 67|No choice of what happens after a batch — it always returned to the hub|v0.1.5|fixed in v0.1.9 (settings submenu; exit is the new default, continue is savable)|
| 68|Published counts wrong: 170,464 bytes / 168 functions / v0.1.6 base `6f99af8f…`; the tags measure 170,459 / 184 / `183f7f16…`|v0.1.6|fixed in v0.1.9 (tag-measured values authoritative; both readings recorded)|
| 69|A credential URL pasted at a prompt was logged verbatim by `ask` before rejection, and printed in pre-flight and the summary — contradicting #16's "not a live leak" premise|v0.0.1|fixed in v0.1.9 (prompt answers and URL displays redacted)|
| 70|HF update: `reset --mixed` leaves old real bytes and the pointer scan only detects stubs, so a changed upstream binary was reported OK when `lfs fsck` was off|v0.0.1 (mechanism reproduced in scratch)|fixed in v0.1.9 (size-truth refresh); extended in v0.2.5 to compare pointer `oid sha256:` too, with honest no-tool/unreadable/absent states (never cached)|
| 71|A clone retry into the partial it had just left failed "destination path already exists" and was labelled BAD, turning a network blip into a proven failure|v0.0.1 (reproduced in scratch)|fixed in v0.1.9 (partial repo → update path; non-repo husk → NETWORK-SKIP)|
| 72|Turning extra refs OFF pruned previously archived PR/MR refs on the next update, with no warning at the toggle|v0.0.1 (reproduced in scratch)|fixed in v0.1.9 (warning on every OFF choice); scoped to archive mode in v0.2.0 — standard and shallow preserve archived refs instead of pruning them|
| 73|Custom-slot hosts were matched case-sensitively, so `GitHub.com` never matched and routing silently fell back to the default; cross-slot overlap was not refused|v0.1.0 (reproduced in scratch)|fixed in v0.1.9 (normalized on entry and on load; overlap refused, naming the slot)|
| 74|README claimed `passiveclone-gate.sh` was a tracked file; the repo tracks exactly three files and the allowlist would not permit it|v0.1.0|docs corrected in v0.1.9; the repo now tracks four files (AGENTS.md added in v0.2.4) and building the permanent harness remains deferred|
| 75|Three small false labels: review's input-source row was static; an empty list file exited instead of returning to the menu; the unknown-key warning overstated what a save drops|v0.1.5|fixed in v0.1.9|
| 76|GitHub auth read `GH_TOKEN` only, so a `gh auth login` saved login was invisible and GitHub ran anonymously|v0.0.1|fixed in v0.1.9 (env → `gh auth token` → `hosts.yml`)|
| 77|No in-tool guidance for obtaining a token; logging in was assumed knowledge|v0.0.1|fixed in v0.1.9 (help submenu + README Help section)|
| 78|The documented README structure gate counts its own prose: `^# passiveclone` also matches the config example, and `CHANGELOG:BEGIN`/`END`, the v018 anchor and `<strong>` all appear inside the gate description|v0.1.0|fixed in v0.1.9 (anchored patterns; expected counts stated)|
| 79|No choice of how much of each repository is fetched — archive or nothing. There was no way to take a stock git clone, or a current-commit-only download of a huge repo|v0.0.1|fixed in v0.2.0 (three clone modes: archive default / standard / shallow; never-downgrade; PR/MR-ref preservation; mode-aware verification)|
| 80|Every run re-hashed every repo from scratch: a txt list of already-cloned repos paid the full 49-minute `lfs fsck` again even when only one repo had a new commit|v0.0.1|fixed in v0.2.1 (verification cache: a per-repo record at `.git/.passiveclone-verification`, per-check fingerprint keying, 13 fail-closed refusal triggers, CACHED VERIFICATION labelling, expiry + reuse-count revalidation. The record lives inside `.git/` so it dies with the object database — a root-level ledger was rejected because it survives a `repo/` wipe and a re-clone lands the same HEAD, which would claim "verified" about unchecked bytes. A reused check's date never refreshes: a fresh copy of an old proof is still an old proof). Extended in v0.2.5: cache format 2 folds commit-graph/MIDX artifact fingerprints into the fsck key; worktree hash is never cached|
| 81|The menus are admittedly scattered: settings live across several hub screens, verification SAVE sat at `[7]` among the check toggles, and the cache submenu had to nest inside verification|v0.1.5|planned — UI reorganization after features land, plus a README rework/restructure. v0.2.1's SAVE 7→8 move (`ask_verify [7]` = verification cache) is an interim state recorded for that rework; the #56 grep sweep was done for the renumber|
| 82|`release_root_lock` used a same-line `local` cross-reference (`local root=$1 fd=${root_lock_fd[$root]:-}`); bash expands `$root` from the caller's scope before the local exists, so a direct call under `set -u` read an unbound `root` and a caller with a different `root` would release the wrong fd. Latent in v0.2.2 (the sole caller's loop variable matched the argument).|v0.2.2|fixed in v0.2.3 (fd on its own line; direct-call and wrong-caller regression cells added)|
| 83|Default-branch discovery could fall back to a hardcoded `main`, claiming a branch that might not exist|v0.2.4 audit|fixed in v0.2.5 (discovery without a `main` fallback; unproven default branch reported UNKNOWN, fail closed)|
| 84|Nested review input-source flow lost the chosen input when returning to review|v0.2.4 audit|fixed in v0.2.5 (nested flow reparses/reviews the selected source; review input-source row stays accurate)|
| 85|Stale `report_written` suppressed the batch 2+ and interrupt summaries|v0.2.4 audit|fixed in v0.2.5 (`begin_batch` resets it; every completed batch and interrupt writes its summary)|
| 86|HF update could keep a same-size stale LFS payload because only size was compared|v0.2.4 audit|fixed in v0.2.5 (compare declared size and pointer `oid sha256:`; honest no-tool/unreadable states; never cached)|
| 87|All-refused batch could disagree between summary, totals and exit code|v0.2.4 audit|fixed in v0.2.5 (completed all-refused batch writes summary with `TOTALS` BAD and `EXIT CODE: 1`; `run_exit=1`; quit-before-batch stays 0)|
| 88|Malformed URL authority/port parsing accepted ambiguous forms|v0.2.4 audit|fixed in v0.2.5 (strict `authority` parser: credentials/brackets/control/whitespace/multiple colons/non-numeric/leading-zero/out-of-range port refused; canonical host + port)|
| 89|Listing/API URLs could be logged or displayed unredacted|v0.2.4 audit|fixed in v0.2.5 (central `redact_line` wraps `log_line`/`log_plain`/`log_section` and every URL display goes through `redact_one`)|
| 90|Token-prefix output in auth diagnostics disclosed part of a token|v0.2.4 audit|fixed in v0.2.5 (source and length only; no token prefix is printed)|
| 91|Creator pagination truncation could be reported as complete|v0.2.4 audit|fixed in v0.2.5 (pagination caps/truncation fail closed as UNKNOWN/incomplete; `python3 -I` isolation)|
| 92|Mount-point validation proved only existence, not mountedness|v0.2.4 audit|fixed in v0.2.5 (`/proc/self/mountinfo` → `findmnt` → `mount` proof; `/run/media` label requirement; unproven refused)|
| 93|Tool gate and filter registration could mutate global git config or require unused Xet|v0.2.4 audit|fixed in v0.2.5 (tool check side-effect-free; LFS/Xet filters registered per repository only, never global git config); conditional `git-xet` gate deferred (#19)|
| 94|Python helpers could import modules from the current working directory|v0.2.4 audit|fixed in v0.2.5 (`python3 -I` isolated mode for all Python helpers)|
| 95|Unredacted URL logging and redaction gaps outside the main filter|v0.2.4 audit|fixed in v0.2.5 (central redaction choke point plus readable 5xx summaries that still pass through it)|
| 96|Husk rename collided with an existing `.broken-<timestamp>` name|v0.2.4 audit|fixed in v0.2.5 (suffix `-1`, `-2`, … until a free name is found)|
| 97|Symlink containment relied on lexical prefixes|v0.2.4 audit|fixed in v0.2.5 (physical resolution with `realpath`/`readlink -m`/component walk; target must resolve inside the canonical repo root; symlink escapes and non-regular targets refused)|
| 98|Interrupt queued items were not marked NOT-ATTEMPTED|v0.2.4 audit|fixed in v0.2.5 (remaining queued items marked `NOT-ATTEMPTED` with environment wording on interrupt)|
| 99|Xet skip policy could blur skipped proof with OK|v0.2.4 audit|fixed in v0.2.5 (Xet `lfs fsck`/worktree hash recorded as `SKIPPED, NOT VERIFIED`; genuine corruption signatures still BAD)|
| 100|Python API transport diverged from curl path|v0.2.4 audit|fixed in v0.2.5 (transport parity for headers/pagination/errors; no CWD module shadowing)|
<a id="errors"></a>
## Error dictionary — message → cause → action

Look up the exact substring you saw in the log or on screen. Grouped by the
stage that produced it. The **Seen** column tells you whether it was observed
(and where fixed), is anticipated but not yet seen, or is benign-by-design.
Benign rows are NOT failures — do not "fix" them. Cross-references point at the
issue number and at [Verdicts](#verdicts) / [Repair guidance](#repair).

How to use: copy the distinctive part of the message, find the row, follow the
Action. If the row says "upgrade", the behaviour was fixed in a later tag. If it
says "benign", the tool already handled it and the line is informational.

### A. Startup, environment, usage

| Signature (what you see)|Cause|Action|Seen|
| ---|---|---|---|
| `FATAL: passiveclone requires Bash 4 or newer`|bash < 4 (macOS system bash is 3.2)|install bash 4+ (Homebrew) and run with it|gate|
| `FATAL: HOME is not set`|env has no HOME|export HOME, rerun|anticipated|
| `FATAL: passiveclone takes no arguments or flags`|you passed args/flags|run bare: `./passiveclone.sh`|gate|
| `FATAL: ... needs an interactive terminal`|cron / pipe / non-TTY|run in a real terminal|gate|
| `REFUSE: mandatory cloner tools missing: ...`|git / git-lfs / git-xet / HF-route / curl-or-python3 absent|install exactly what the hint lines name|gate|
| `input stream closed (EOF) at a prompt`|stdin closed or piped|interactive only; rerun in a terminal|anticipated|
| `api unavailable: neither curl nor python3 present`|no HTTP client for listing|install curl or python3|observed|
| `note: flock is absent`|util-linux missing|install util-linux for locking; else writes proceed unlocked|limit #13|
| `cksum ... missing` (optional tool row)|coreutils `cksum` absent|the verification cache cannot fingerprint a repo, so every enabled check runs fresh (fail-closed, never a false reuse); install coreutils to enable reuse|benign; 0.2.1 #80|
| `sha256 ... missing` (optional tool row)|no SHA-256 tool (`sha256sum`/`shasum`/`openssl` et al.)|worktree hash reports UNKNOWN and HF stale-payload refresh cannot prove same-size content (both never cached); the rest of verification still runs. Install coreutils (`sha256sum`) to enable these proofs|benign; 0.2.5|
| `tool check is side-effect-free: LFS/Xet filters are registered per repository, never in global git config`|tool gate / filter registration changed to per-repo|benign; no global git config mutation|benign; 0.2.5|
| `list file contains no URLs`; nothing to do then the run exits|on < 0.1.9 an empty list ended the whole run instead of returning to the menu|upgrade; it now returns to the input menu|#75 fixed 0.1.9|

### B. Paths, routing, guards

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| `refuse: ... must be an absolute path`|relative path given|give an absolute path|guard|
| `refuse: ... traversal component`|`..` or `.` in path|remove it|guard|
| `refuse: protected path` / `inside a system directory`|`/`, `$HOME`, `/etc`, `/usr`, …|choose a data directory|guard|
| `refuse: path too shallow (need at least three components)`|e.g. `/mnt/x`|add a subfolder|guard|
| `refuse: the mount point is missing ... UNMOUNTED drive`|drive not mounted; on < 0.1.1 also the `/run/media` derivation bug|mount the drive; if mounted and still refused on < 0.1.1, upgrade|#23 fixed 0.1.1|
| `refuse: /run/media paths require a drive label: /run/media/<user>/<label>[/...]`|path such as `/run/media/<user>` with no drive label|name the label and a subfolder under a mounted drive; a missing label is not a drive|#26 fixed 0.2.5|
| `refuse: no filesystem is mounted on the mount point: ...`|the directory exists on the root filesystem but mountedness is not proven|mount the drive (or check `/proc/self/mountinfo`/`findmnt`) and rerun; passiveclone never creates a mount point|#26 fixed 0.2.5|
| `refuse: the download directory IS the mount point and it is missing`|the selected directory is itself the mount point and absent|mount it first; passiveclone never creates the mount point|guard|
| `refuse: you do not OWN the directory`|not the owner|chown it yourself or choose an owned dir|guard|
| `refuse: the directory is not WRITABLE by you`|permissions|fix perms or choose a writable dir|guard|
| `refuse: non-empty directory is not a passiveclone download directory`|foreign non-empty dir|choose empty or a marker dir; read the printed alternatives|guard|
| inferred-directory guidance (non-empty, no marker, has passiveclone logs)|strong evidence but not proof|`touch '<dir>/.passiveclone-archive'` or empty/move contents, rerun|observed|
| `NOTE: ... sits inside a git worktree`|archives inside a worktree|warning only; proceed or move; allowlist `.gitignore`|0.0.4|
| `refuse: exists and is not a directory`|target path is a file|remove/rename the file|guard|
| `refuse: resolved target escapes the repo root`|routing/URL mismatch; since v0.1.9 a crafted `..`/empty component in the joined target; since v0.2.5 a symlink whose physical target leaves the canonical repo root|re-check routing and URL; the guard is structural containment plus physical symlink resolution, not a prefix test|guard; hardened #66 in 0.1.9, #97 in 0.2.5|
| one directory typed two ways = two roots / contends with own lock|trailing slash not canonicalized on < 0.1.2|upgrade|#25 fixed 0.1.2|
| mount check passes on a leftover dir / `/run/media/<user>` on tmpfs on < 0.2.5|existence ≠ mountedness|always name the label AND a subfolder; upgrade for the mountedness proof chain and label requirement|#26 fixed 0.2.5|
| `refuse: host already routed elsewhere (first matching slot wins)`|that host lives in another slot|remove it from the named slot first, then add it here|#73 fixed 0.1.9|
| `category rule: ... / separates up to 4 levels`|header or typed category broke the nesting rule|each level non-empty, `A–Z a–z 0–9 _ -`, ≤ 4 levels, ≤ 64 total|#66 fixed 0.1.9|
| `⚠️ turning this OFF ... DELETES the PR/MR refs an earlier run archived`|extra refs switched off|leave it ON if those refs are the only copy. Since v0.2.0 this warning is archive mode only: standard and shallow mode preserve archived refs instead of pruning them|#72 fixed 0.1.9; scoped #79 in 0.2.0|

### C. Config, persistence

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| `cannot create the config directory` / `cannot lock` / `cannot write` / `cannot install the config file`|`~/.config/passiveclone` unwritable|fix perms; the value stays this-run-only|observed|
| `config: ignoring bad default_X '...' (expected true\|false)`|hand-edited bad value|built-in used; set it via the prompt / `[9]`|0.1.4|
| `config: ignoring bad summary_mode '...' (expected follow-log\|default\|single\|perslot); follow-log is used`|hand-edited bad summary mode|built-in `follow-log` used; set it at directory config `[3]` summary directory|0.2.5|
| `config: ignoring bad default_clone_mode '...' (expected archive\|standard\|shallow)`|hand-edited bad clone-mode value|built-in `archive` used; set it via `[8]` clone mode|0.2.0|
| `config: ignoring bad default_cache_expiry '...' (expected indefinite or <n>d\|h\|m\|s)`|hand-edited bad expiry value|built-in `indefinite` used; set it via verification checks `[7]` → `[6]`|0.2.1 #80|
| `config: ignoring bad default_cache_runs '...' (expected a non-negative integer, 0 = no limit)`|hand-edited bad reuse-limit value|built-in `0` used; set it via verification checks `[7]` → `[7]`|0.2.1 #80|
| `config: ignoring unknown key`|hand-added key|ignored; a routing save regenerates the file without it, a defaults-only save copies routing lines verbatim|observed; wording corrected #75 in 0.1.9|
| `UNSAVED routing changes were DISCARDED` / save-or-discard prompt|quit with pending routing|choose save-first, or accept the discard|#33 fixed 0.1.2|
| `THE SAVE FAILED ... stage/root`|routing failed validation|mount drive / fix path; diagnostics `[3]` re-checks live|0.1.2|
| review `[1]` loops / `[9]` "not applied" on < 0.1.2|`place_log` not idempotent|upgrade|#28 fixed 0.1.2|
| hand-added comments/keys vanish on save|config is regenerated by design|expected; `load_config` warns|limit #30|
| `refuse: config path is a symlink or not a regular file: ...` / `changed to a symlink or non-regular file`|config path is/became a symlink, directory or special file|remove the symlink or use a real regular config path; no override|0.2.2 guard|
| `refuse: config lock path is a symlink or not a regular file`|config lock path is/became a symlink or special file|remove it or fix `~/.config/passiveclone`; the save is refused|0.2.2 guard|
| `cannot create a temporary config file beside: ...`|config directory unwritable / full|fix permissions or free space; the value stays this-run-only|0.2.2|

### D. Network, auth, listing

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| `probe DEAD` / `DEAD or NO ACCESS`|404 / 401 / 403 / gated|fix token / accept license; comment out truly-dead links|observed|
| `probe UNKNOWN ... clone will still be attempted`|transient network|retry; not pre-emptively killed|observed|
| `api rate limit reached (HTTP 403)`|anonymous GitHub limit|export a token or wait|observed|
| `api transport failure (curl exit N)` / `(python3 exit N)`|network / TLS|check connection; retry|observed|
| `HF token could not be verified`|bad/expired token|`uvx hf auth login --force`, rerun|observed|
| `no HF token: downloading ANONYMOUSLY`|gated/private will refuse|log in outside passiveclone|observed|
| `no GitHub token: github.com runs ANONYMOUSLY`|no env token and no gh login found|`gh auth login` outside passiveclone, then rerun|#76 fixed 0.1.9|
| `GitHub token found via: gh auth token`|gh's saved login was discovered|benign; informational|benign|
| `creator expansion UNSUPPORTED on ModelScope/custom`|no proven listing API|note only; never a guess|observed|
| `api listing parse FAILED: UNKNOWN`|malformed JSON|never read as "empty"; retry|observed|
| `api pagination: refusing next URL with control/whitespace/backslash characters` / non-absolute / non-HTTPS / no host / embedded credentials / cross-host / non-default port|untrusted or malformed pagination link|listing is UNKNOWN (never followed); retry or report the host API|0.2.2|
| `api listing hit the 200-page cap; listing incomplete: UNKNOWN`|more pages than the hard cap|listing treated as UNKNOWN/incomplete; narrow the creator scope|0.2.2|
| `api_fetch: refusing to send host auth over plaintext/non-HTTPS URL`|a non-HTTPS API URL with a token|auth header stripped (fail closed); use HTTPS|0.2.2|
| `reject: URL carries embedded credentials` / `reject: malformed URL authority (...)`|credentials or a malformed host/port in a pasted URL|pasted credentials are never accepted; fix the URL or export the token; malformed authority is refused before any path is built|0.2.5 strict authority (#88)|
| `reject: plaintext http:// refused for a host with a configured token`|custom host URL over http while its token is exported|use `https://` or unset the token for anonymous access|0.2.2|
| token source/length logged instead of a token prefix|auth diagnostic in earlier releases|upgrade to v0.2.5: only source and length are logged, never any prefix|#90 fixed 0.2.5|
| 5xx `from HTTP 502` labelled BAD on < 0.1.4|classifier missed git-lfs wording|upgrade; now NETWORK-SKIP|#38 fixed 0.1.4|
| `HTTP <status> failure: <filename> (signed URL summarised)`|long signed 5xx URL summarised into a readable line|benign; the filename is parsed from the query string or URL tail and the line still passes through central redaction|#39 fixed 0.2.5|

### E. Clone, update, history

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| `clone: archive mode - smudge OFF, full history, all branches and tags`|archive mode (the default)|benign; states the fetch scope|benign; 0.2.0|
| `clone: standard mode - smudge OFF, stock git clone ref scope ...`|standard mode chosen|benign; stock ref scope, no PR/MR refs|benign; 0.2.0|
| `clone: shallow mode - smudge OFF, latest commit of the default branch only (--depth 1, single branch); NOT an archive`|shallow mode chosen|benign; read the NOT-an-archive line|benign; 0.2.0|
| `history sync (shallow): fetch --depth 1 --prune origin +refs/heads/<db>...`|shallow-mode history sync|benign; the single-branch shallow fetch|benign; 0.2.0|
| `shallow mode: current commit only; the previous tip becomes unreachable ...`|shallow update rollover|benign by design; the old tip is gone in shallow mode|benign; 0.2.0|
| `shallow mode applies to NEW clones only ... updating without truncation (never downgrade)`|shallow mode met a full-history repo|benign; never-downgrade, nothing lost|benign; 0.2.0|
| `preservation: this repo already carries PR/MR refs ... keeping them in the fetch`|standard/shallow mode met archived refs|benign; `--prune` cannot delete them|benign; 0.2.0|
| `local branch mirroring: archive mode only; skipped in <mode> mode ...`|standard/shallow mode|benign; existing local branches are never deleted|benign; 0.2.0|
| `shallow rollover: the previous tip is not in the new shallow history; resetting to the current upstream tip`|shallow update where the tip moved|benign; the shallow analogue of fake-root repair|benign; 0.2.0|
| `shallow rollover: unreachable objects expired and pruned (the old tip is gone by design ...)`|gc after a shallow rollover|benign; not a re-download|benign; 0.2.0|
| `verification cache: refs and gitlinks unchanged by the fetch (per-check reuse may be considered)`|the update brought no new refs or gitlinks|benign; a matching record may be reused per check|benign; 0.2.1 #80|
| `verification cache: refs or gitlinks changed (or unreadable) this run; the affected checks run fresh`|the fetch changed refs/gitlinks, or a listing was unreadable|benign; fail-closed — fsck / submodule fsck run fresh, lfs fsck still keyed on its own inventory|benign; 0.2.1 #80|
| `clone failed (exit N): BAD/NETWORK/UNKNOWN`|access / network / unknown|act per verdict; access never retries|observed|
| `clone exited 0 but HEAD does not resolve: BAD`|empty husk|husk menu offers rename/delete/re-attach next run|observed|
| `clone left a readable git repo behind; switching to the UPDATE path`|a failed clone left a usable partial|benign; the update path heals it|#71 fixed 0.1.9|
| `stopping retries: NETWORK-SKIP ... rerun to get the husk menu`|partial folder with no readable history|rerun; choose rename / delete / re-attach|#71 fixed 0.1.9|
| `fatal: expected 'acknowledgments'`|remote has an empty PR/MR set|benign; auto heads-only retry; NOTICE not failure|benign|
| `shallow repository detected ... unshallow`|shallow clone in archive/standard mode|auto unshallow before checks; never runs in shallow mode|observed; mode-gated 0.2.0|
| `still shallow after unshallow: BAD`|unshallow failed|history still shallow; retry / inspect|observed|
| `fake-root detected ... resetting to real upstream`|locally invented root|auto repair to upstream|observed|
| `reset failed (exit 128): BAD` + `index.lock: File exists` / `Another git process ... stale` on < 0.2.5|stale lock left by a crashed run; v0.2.5 classifies it as recoverable local state/ENV-FAIL|confirm no git process (`pgrep -af git`), `rm` only that `.git/index.lock`, rerun single URL; never delete the repo. `RECOVERABLE LOCAL STATE (not corruption)` prints the same remedy and passiveclone never deletes it|#61 fixed 0.2.5|
| `discovered default branch has no remote ref: BAD`|branch gone upstream|check repo/branch|anticipated|
| `remote branch listing failed: UNKNOWN`|ref read failed|retry|anticipated|
| `extra refs: ref listing failed; ref state UNKNOWN (fail closed)`|`for-each-ref` failed while checking archived PR/MR refs|UNKNOWN; retry rather than risk pruning archived refs|0.2.2|
| `WARNING: could not create local branch`|ref conflict|inspect that branch|anticipated|

### F. Materialization, LFS, Xet

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| `pass N/M: K pointer/missing file(s) pending`|stubs not yet real bytes|normal mid-stage; materialization runs|benign|
| `truth detector UNKNOWN: inventory unreadable`|`ls-files` failed|never read as 0; retry|observed|
| `materialization refused by the host (GATED/AUTH/MISSING)`|access|zero retries; fix token/license|observed|
| `FINAL materialization verdict NETWORK-SKIP`|CDN / network|retry next run|observed|
| `FINAL ... BAD: K file(s) still pointers or missing - INCOMPLETE`|stubs remain after all strategies|rerun; if persists inspect upstream|observed|
| `re-smudge could not restore 'X'`|checkout failed|stays counted pending; if it says the backup was preserved, restore from the named backup path|observed; backup/restore 0.2.2|
| `re-smudge could not remove 'X' before restore`|removal of the old file failed|stays counted pending; inspect permissions|0.2.2|
| `WARNING: re-smudge could not restore 'X' or its backup ...`|restore from backup failed|original bytes remain in the named backup file; recover manually|0.2.2|
| `stale-size: 'X' is N bytes but this checkout declares M - refreshing it` / `stale-hash: ... SHA-256 ... differs from the pointer oid ... - refreshing it`|upstream changed the binary; the worktree held an old version (size or same-size content)|benign; materialization fetches the current bytes; never cached|#70 fixed 0.1.9; SHA-256 proof added 0.2.5|
| `stale-content: cannot SHA-256 ... content staleness is UNPROVEN` / `stale-payload check: ... SHA-256 tool unavailable; matched size ... could NOT compare content ...`|unreadable file, hashing failure or no SHA-256 tool|content staleness is explicitly unproven (not a false all-match); install a SHA-256 tool or fix permissions|0.2.5|
| `stale-payload check: ... LFS-listed path(s) had no parseable git-lfs pointer size+oid (Xet or non-pointer object); skipped honestly, not proven fresh`|Xet or non-pointer object under an LFS listing|benign skipped proof; bytes are still examined by the pointer scan and worktree hash where possible|0.2.5|
| `stale-payload check: ... absent or not regular materialized files ...`|LFS-listed path missing/symlink in the checkout|nothing to compare yet; materialization and verification still decide|0.2.5|
| `stale-payload check: every LFS file matches the declared size and SHA-256 oid`|every LFS file compared cleanly|benign; informational (only printed when nothing was unproven/skipped/absent)|benign; 0.2.5|
| `git-lfs complained on a Xet-managed repo ... skipped proof` / `worktree hash: ... Xet-managed file(s) skipped honestly`|git-lfs / SHA-256 cannot validate Xet bytes|recorded `SKIPPED, NOT VERIFIED`, not corruption and not a pass; genuine corruption signatures still BAD|benign; 0.2.5 #99|
| `pointer: unexpectedGitObject ... should have been a pointer but was not`|upstream committed real blobs for LFS-attributed paths|v0.2.5 excused as `SKIPPED, NOT VERIFIED` only when the fsck proof is fresh (not cached) and OK, remote-HEAD comparison is ON, the default branch resolves, and a targeted `ls-remote` matches local HEAD; otherwise fail closed BAD/NETWORK-SKIP/ENV-FAIL/UNKNOWN. Never a false success; do NOT re-download|#62 fixed 0.2.5|
| `.gitattributes:NN ... is not a valid attribute name`|upstream mangled attribute token|benign; git skips it; do not edit `.gitattributes`|benign|
| `Unstaged changes after reset: M ...` (HF)|`--mixed` design: worktree real bytes vs index pointers|benign; not an error|benign|
| `git lfs install --local failed` / `git-xet filter registration failed`|registration issue|snapshot fallback covers it; warning|observed|

### G. Verification

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| `object database: BAD ... missing blob/corrupt`|proven corruption|follow [Repair guidance](#repair); rerun / re-fetch|observed|
| `object database: UNKNOWN (killed ... 124/137)`|timeout / SIGKILL|never a verdict; retry|observed|
| `commit-graph: absent` / `multi-pack-index: absent`|no such artifact exists in this repo|benign; nothing to verify. If present, `git commit-graph verify` / `multi-pack-index verify` runs and its fingerprint is part of the cache key|benign; 0.2.5|
| `commit-graph: BAD (verify exit N; the artifact is corrupt or inconsistent)` / `multi-pack-index: BAD ...`|the artifact failed verification|delete/regenerate the corrupt artifact or repair the objects as directed; never treated as OK|0.2.5|
| `commit-graph: UNKNOWN (verify exit N without a recognisable signature; fail closed)` / `multi-pack-index: UNKNOWN ...`|verify failed without a known signature, or was killed|fail closed; retry/inspect|0.2.5|
| `commit-graph: ENV-FAIL` / `multi-pack-index: ENV-FAIL`|local I/O while verifying the artifact|environment failure, not proven corruption; check disk/permissions|0.2.5|
| `worktree hash: UNKNOWN (no SHA-256 hashing tool available; checkout bytes cannot be proven) - never cached`|no SHA-256 tool|checkout bytes are unproven, never a pass; install a SHA-256 tool|0.2.5|
| `worktree hash: BAD '<file>' blob ... differs from index blob ...` / `worktree hash: BAD LFS file ...`|the checkout bytes differ from the index/LFS pointer|worktree bit-rot or locally altered bytes; re-checkout from git or restore the file; never cached so it is rechecked every run|0.2.5 #17|
| `worktree hash: BAD malformed LFS pointer ...` / `worktree hash: BAD symlink ...`|invalid LFS pointer fields or symlink target blob mismatch|inspect/restore the checked-out entry; fail closed|0.2.5|
| `worktree hash: UNKNOWN (index/unreadable/unsupported filter/...; fail closed)`|index/temp unreadable, unsupported filter attribute, or tool/hash failure|fail closed; fix permissions/tooling and rerun; never cached|0.2.5|
| `worktree hash: OK (...)`|every tracked non-Xet/non-gitlink checkout entry matched its index blob or LFS pointer SHA-256 + size|fresh proof this run (never cached); Xet payloads are recorded as skipped, not proven|0.2.5|
| `HF crucial files: BAD missing model config` / `missing tokenizer files` / `missing weight files`|a Hugging Face model repo lacks config, tokenizer, or weight files|inspect the upstream repo; incomplete snapshot reported BAD|0.2.5|
| `HF crucial files: BAD weight index '...' references missing shard ...` / `malformed weight index ...`|`*.index.json` references a shard absent from the tree/checkout or has invalid `weight_map`|incomplete or malformed snapshot reported BAD; inspect upstream|0.2.5|
| `HF crucial files: UNKNOWN ... fail closed`|tree/index unreadable, python3 unavailable, unreadable crucial file, or temp failure|fail closed; fix the environment/tool and rerun|0.2.5|
| `HF crucial files: OK (...)`|model repo has config, tokenizer, weights and every index-referenced shard present as regular readable files|benign; HF model repos only|0.2.5|
| `LFS payloads: BAD (exit 1)`|corrupt payload OR the #62 false-positive|distinguish by signature: `unexpectedGitObject` = #62 (not corruption) only when excused by fresh fsck + live HEAD proof; `corrupt/mismatch` = real|observed|
| `LFS payloads: BAD (unexpectedGitObject cannot be excused: ...)`|#62 signature without a fresh fsck proof, cached fsck, remote HEAD OFF, unknown default branch, unresolvable HEAD, or HEAD != live remote|fail closed; enable fsck/remote_head, run fresh, or ensure the checkout matches upstream|#62 fixed 0.2.5|
| `lfs fsck unexpectedGitObject proof: targeted ls-remote origin refs/heads/<db> (no fetch)`|targeted proof request on the failure path|benign; network failure yields NETWORK-SKIP, local I/O ENV-FAIL, refusal BAD, other UNKNOWN; never a false pass|0.2.5|
| `WARNING: git lfs fsck unexpectedGitObject is an upstream committed real blob ... recorded as skipped proof`|fsck OK fresh + HEAD matches live remote|`SKIPPED, NOT VERIFIED` not corruption, not a fresh pass|#62 fixed 0.2.5|
| `submodule objects: BAD`|submodule corrupt|repair guidance|observed|
| `git fsck: CACHED VERIFICATION (record matches refs + HEAD; last verified <date>) - not a fresh proof`|an unchanged repo reuses its last fsck result|benign; a narrowed claim ("passed on `<date>`"), not a fresh proof. To force a fresh pass use verification checks `[7]` → `[5]` force-full, or set an expiry/reuse limit|benign; 0.2.1 #80|
| `git lfs fsck: CACHED VERIFICATION (record matches the LFS OID inventory; ...)`|an unchanged repo reuses its last lfs fsck result|benign; the expensive check is reused only while the LFS OID inventory is unchanged|benign; 0.2.1 #80|
| `submodule fsck: CACHED VERIFICATION (record matches the gitlink shas; ...)`|an unchanged repo reuses its last submodule fsck result|benign; reused only while the gitlink shas are unchanged|benign; 0.2.1 #80|
| `verification cache: overall verdict <v> is not OK; no record written`|a check failed or was unproven this run|benign; a failed or unproven run is never cached, so the next run checks fresh|benign; 0.2.1 #80|
| `verification cache: cannot resolve the git dir` / `cannot install the record ... next run checks fresh`|the record could not be written|benign; fail-closed — no record means the next run checks fresh, never a false reuse|benign; 0.2.1 #80|
| `verification cache: cannot create a temporary record beside ...` / `cannot stage the record; NOT written`|cache directory unwritable or full|fix permissions/space; any stale existing record is removed so the next run checks fresh|0.2.2|
| `verification cache: previous record invalidated (overall verdict was not OK / cannot stage / cannot install)`|non-OK run or failed record write|benign; stale proof is removed; next run checks fresh|0.2.2|
| `verification cache: WARNING: could not remove stale verification record`|record path unwritable during invalidation|remove it manually or fix permissions; do not trust a stale record|0.2.2|
| cache record `format=2` with `artifact_fp=`|v0.2.5 cache format folds commit-graph/MIDX fingerprints into the fsck key|an old format-1 record is refused and checks run fresh; no manual migration needed|0.2.5|
| `metadata: default branch UNKNOWN (origin/HEAD unset and branch discovery unproven): fail closed`|default branch could not be proven|fix/refetch the remote HEAD; never silently assumed to be `main`|0.2.5 #83|
| `metadata: repository is SHALLOW: BAD (full history is a contract requirement in <mode> mode)`|shallow archive in archive/standard mode|unshallow (archive mode heals automatically on update)|observed; mode-aware 0.2.0|
| `metadata: repository is SHALLOW as chosen (shallow mode: current commit only; NOT a full-history archive)`|shallow mode chose depth 1|benign; the assertion is scoped, not silenced|benign; 0.2.0|
| `metadata: HEAD unresolvable: BAD` / `commit count unprovable or zero: BAD`|empty / corrupt|inspect|observed|
| `metadata: HEAD differs from the live remote: UNKNOWN`|upstream moved|rerun to refresh; NOT corruption|observed|
| `metadata: live comparison hit the network: NETWORK-SKIP`|network|retry|observed|
| local metadata BAD when disk vanishes mid-verify|assertions discard stderr|#42 root gate prevents reaching it on a dead root; classify planned|limit|
| `ALL FIVE OFF: pointer proof only` (screen/log/summary; older releases said `ALL OPTIONAL CHECKS OFF`)|you disabled all five checks (fsck, lfs fsck, submodule fsck, remote HEAD, worktree hash)|claim narrowed; warned, not hidden; summary says checkout bytes and live remote were NOT examined|benign; 0.2.5|

**CACHED VERIFICATION is not SKIPPED.** A cached check ran and passed on an earlier
date and its result is being reused because the repo is unchanged; a SKIPPED
check did not run at all (you turned it off, or it had nothing to examine, or
git-lfs cannot validate Xet). Both narrow the claim, but differently: cached
narrows it in time ("passed on that date"), skipped narrows it in scope ("not
examined"). Neither is ever presented as a fresh pass, and a check recorded as
SKIPPED is never reused — it runs fresh next time it is enabled.

### H. Locks, husks, concurrency

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| `another passiveclone run owns this directory ... owner PID`|second instance on same root|wait / choose another / quit; first never interrupted|observed|
| `refuse: cannot open the lock file under`|perms|fix perms|observed|
| `refuse: root lock path is a symlink or not a regular file`|lock path is/became a symlink, directory or special file|remove it or use an owned root; no lock is taken|0.2.2 guard|
| lock metadata truncated, no stale tail|old lock metadata was longer than new metadata|benign; truncation through the lock fd is the v0.2.2 fix|benign; 0.2.2|
| `release_root_lock: root: unbound variable` on a direct call under `set -u` (v0.2.2)|same-line `local` cross-reference read the caller's `root`|upgrade to v0.2.3; the shipped call path was unaffected|#82 fixed 0.2.3|
| husk menu (files present, no readable git history)|crash husk|rename-aside / delete / re-attach / skip|observed|
| husk rename target already exists (`<name>.broken-<timestamp>`)|two husks renamed within the same second or an existing suffix|v0.2.5 appends `-1`, `-2`, … until free; nothing overwritten|#96 fixed 0.2.5|
| `waited an hour; returning to routing`|lock held a long time|choose another root|observed|
| second instance waits while first idles at hub|root lock held to exit|known limit; quit the first or use another root. Since v0.1.9 exit-after-batch is the default, so the lock is released sooner; continue mode still idles holding it|limit #52|

### I. Logging, summary, interrupt

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| `refuse: cannot create .log and .summary under` / `cannot move the log into`|root unwritable|fix perms|observed|
| `WARNING: cannot create the fallback directory ... log stays at`|state dir unwritable|log remains in temp|observed|
| `summary RELOCATED to the state directory`|chosen summary dest unwritable|announced; read it there|#44 fixed 0.1.5|
| `summary is mirrored to N destinations` / `note: summary mirror skipped (cannot create)...`|independent summary routing derived multiple/one destination|benign; primary destination is written and mirrors are announced; check permissions on skipped mirror|0.2.5 #48|
| `retry state: ...` (saved failed links; count only; 0600; path symlink/unreadable refused)|`config_dir/retry-urls` state for hub `[9]` retry|saved raw URLs are displayed redacted only; a non-regular/unreadable state file is ignored or refused rather than overwritten|0.2.5|
| `all-refused batch` summary `TOTALS` BAD / `EXIT CODE: 1` while process exited 0 on < 0.2.5|all links refused, stale report flag/exit mismatch|upgrade; a completed all-refused batch now writes its summary and exits 1; quit before any batch remains 0|#87 fixed 0.2.5|
| `batch N ... log and summary saved` missing on batch 2+ / interrupt on < 0.2.5|stale `report_written` flag|upgrade; `begin_batch` resets it and every batch/interrupt writes its summary (`-batchN` filename)|#85 fixed 0.2.5|
| `git's progress streams below through the redaction filter; an interactive terminal also gets a rendered bar (never bypasses redaction)`|TTY clone progress|benign; the bar renders on fd 3 from the already-redacted stream, and the output file matches non-TTY redacted content|0.2.5 #21|
| summary says `EXIT CODE: 1` but the process exited 0 after quitting|on < 0.1.9 `q` called `finish 0` and discarded the batch verdict|upgrade; a quit now carries the batch verdict|#65 fixed 0.1.9|
| deleting `.log/` mid-run loses that run's log|`tee` writes an unlinked inode|never delete mid-run|limit #14|
| `INTERRUPTED ... partial LEFT ON DISK ... exit 130`|Ctrl+C|rerun same dir to repair|observed|
| SIGKILL leaves api-header temp in `$TMPDIR`|EXIT trap didn't run|stdin fix parked|limit #15|
| `unexpected termination (see log)`|crash|summary still written; inspect log|observed|

### J. Packaging / historical

| Signature|Cause|Action|Seen|
| ---|---|---|---|
| downloaded copy fails `bash -n` with `unexpected end of file`|concatenated artifact (v0.1.2)|use v0.1.3+; run the sanity greps|#40 fixed 0.1.3|
| `fi#!` seam / file ~13× expected size|concatenation|re-download single copy; assembly gate|#40 fixed 0.1.3|

<a id="contract"></a>
## The contract — what "downloaded" is allowed to mean

Since v0.2.0 the contract is scoped by clone mode — archive (the default),
standard, and shallow. Materialization and verification are orthogonal to the
mode: they run in every mode.

**All real bytes for the current checkout — in every mode.** No 130-byte
LFS/Xet pointer stubs masquerading as files, in archive, standard or shallow.
Historical binaries are parked (opt-in later). Since v0.1.9 this also means the
*current version's* bytes: an HF update whose upstream binary changed refreshes the
stale file instead of keeping the old one (#70). Since v0.2.5 the HF stale-payload
refresh compares the declared pointer size **and** SHA-256 `oid`; when no hashing
tool exists or a file is unreadable/absent/symlinked/non-regular the result is
explicitly unproven or skipped, never a false all-match claim.

**Checkout bytes are part of the proof** (v0.2.5). The fifth verification check
hashes regular worktree files with `git hash-object --no-filters` against the
index blob, verifies symlink target blobs, and checks LFS materialized files by
SHA-256 plus declared size against the pointer. Missing files, type mismatches,
malformed pointers, unmerged index entries and mismatches are BAD; unreadable
files, unsupported filter attributes, tool failures and a missing SHA-256 tool
are UNKNOWN. Xet-managed payloads cannot be proven against a git-lfs `oid` and
are recorded as `SKIPPED, NOT VERIFIED`; gitlinks are skipped honestly. The
worktree hash tier is never cached even when the verification cache is ON.

**Summary and cache are honest, independent artifacts** (v0.2.5). Summary
routing has its own keys (`summary_mode`, `summary_dir`, `slotN_summarydir`)
and an independent destination list; the default `summary_mode=follow-log`
preserves the legacy coupling to log destinations so existing `log_mode=single`
users do not silently relocate. The verification cache format 2 folds existing
commit-graph/MIDX artifact fingerprints into the fsck key; absent artifacts are
reported informational, corrupt/unverifiable artifacts are never OK.

**History and refs — per mode:**

| Mode|History|Branches + tags|PR/MR refs|Local branch mirrors|
| ---|---|---|---|---|
| archive (default)|full, never shallow, never blob-filtered, never a locally invented root commit|all|fetched per the per-host toggles|yes|
| standard|full — stock `git clone` semantics|all|not fetched for new clones|no|
| shallow|latest commit of the default branch only (`--depth 1`, single branch)|default branch tip only|not fetched|no|

Shallow is not an archive, and every place the claim appears — the choice
screen, the verification header, the metadata line, the item reason and the
summary — says so.

**Never downgrade.** Modes apply to new clones only. An existing full archive
is never truncated by shallow mode and never loses archived PR/MR refs under
standard/shallow — preservation keeps them in the fetch so `--prune` cannot delete
them (#79, extending #72). Upgrades heal: archive mode unshallows a shallow repo,
and standard mode does the same, because full history is part of both promises.

**Zero local commits — in every mode:** HEAD is always a commit that exists
upstream.

**Zero modified tracked files:** no rewriting `.gitattributes`, no adding
ignore entries, no "helpful" fixups.

**Fail closed:** if success cannot be proven, report failure or unknown.
Unknown is never 0. A skipped check is SKIPPED, never verified. This applies
to persistence too: a routing that could not be built is never written, and
since v0.1.6 there is exactly one code path that applies and writes routing.

**The exit code is part of the report**, not a separate courtesy. Since v0.1.9 a
quit carries the accumulated batch verdict, so the summary's `EXIT CODE:` and
the process's `$?` agree (#65). Quitting before any batch is 0 — nothing was
attempted. Since v0.2.5 a completed all-refused batch also writes its summary
with `TOTALS` BAD and `EXIT CODE: 1`, sets `run_exit=1`, and keeps normal
`-batchN` summary numbering; the stale `report_written` flag no longer
suppresses batch 2+ or interrupt summaries.

**A prefix test is not a containment check.** Since v0.1.9 the escapes-root guard
requires the root prefix and walks the remaining components refusing `..`,
`.` or empty, and it shipped in the same commit as the category loosening it
protects (#66). Since v0.2.5 containment also resolves the target's physical
path (through symlinks and existing ancestors) and requires it to stay inside
the canonical repo root; symlink escapes and non-regular targets are refused.

**Mount points are proven, not assumed** (v0.2.5, #26). A download directory
under `/media`, `/mnt` or `/run/media` is validated only when mountedness is
proven by `/proc/self/mountinfo`, falling back to `findmnt`, then `mount`;
absence or an unproven result is fail-closed refusal. `/run/media` paths must
name a drive label (`/run/media/<user>/<label>[/...]`); a missing label is not a
drive. The mount point itself is never created.

**Turning a verification check off does not weaken the contract — it narrows what
is claimed.** OK means "the enabled checks passed", and every disabled check is
named in the log and the summary. Since v0.2.0 the claim is also mode-scoped:
a shallow-mode OK is labelled "shallow mode scope", never read as a full archive.

**A reused verification record is a narrowed claim, never a fresh proof** (v0.2.1,
#80). CACHED VERIFICATION means "these exact bytes passed this check on that
date" — not "just proved now". The record lives inside the repo's
`.git/.passiveclone-verification`, so it dies with the object database and can never
outlive the bytes it describes; a root-level ledger was rejected because it
would survive a `repo/` wipe and a re-clone landing the same HEAD would claim
"verified" about unchecked bytes. Reuse is refused whenever anything is in
doubt — no record, an unreadable or malformed record, an unknown format version,
a fingerprint mismatch, anything fetched into that check's scope, any
materialization work this run, a changed device or clone mode, a prior non-OK or
SKIPPED verdict, a zero or future-dated record, a tripped age or reuse-count
limit, cache off, or force-full this run. A reused check's date never refreshes:
a fresh copy of an old proof is still an old proof, so the expiry you set always
bounds the claim. A non-OK run invalidates any existing record; a failed or
skipped-without-proof check is recorded SKIPPED and never reused; and a failure
to create, stage or install a new record removes any stale existing record so the
next run checks fresh. The always-on checks — the pointer truth scan, the
worktree hash tier, the HF stale-payload check, the HEAD/commit-count/shallow
assertions, the metadata and the live remote HEAD comparison — are never cached.
Cache format 2 (v0.2.5) additionally keys fsck on the fingerprints of existing
commit-graph and multi-pack-index artifacts; the worktree hash check always runs
fresh and is never part of a reused record.

**Tokens never enter URLs, argv or `.git/config`** (v0.2.2, audit C1). Exported
environment tokens feed a per-run temporary git credential helper (mode 0700,
isolated from inherited helpers), URLs and `origin` stay clean, and a helper
creation failure fails closed for authenticated hosts. Known hosts force HTTPS;
custom hosts refuse plaintext `http://` when a token is configured; non-HTTPS
API calls never send auth headers. URL authorities are parsed strictly since
v0.2.5 (no credentials, brackets/IPv6, control/whitespace/backslash, malformed
host labels, non-numeric or out-of-range ports, leading zeros normalized) and
known hosts canonicalize to lower-case HTTPS with default ports omitted. Auth
diagnostics log token source and length only — never a token prefix. Python
helpers run with `python3 -I` so the current directory cannot shadow modules,
and curl/python3 API transports share the same URL/header/pagination/error
policy. API pagination validates every next/cursor URL
(same host, HTTPS, default port, no credentials/control characters) and treats
partial/malformed/capped listings as UNKNOWN.

**Every displayed and logged line passes one redaction choke point** (v0.2.5,
closing #16). `log_line`, `log_plain`, `log_section`, prompt answers (`ask`),
pre-flight rows, item URLs and summary URLs all pass through `redact_line` /
`redact_secrets` / `redact_one`: exported token values, token-shaped strings,
query/header secrets, credentialed URLs, bearer tokens and long signed 5xx URLs
are masked. A long 5xx line is replaced by a readable
`HTTP <status> failure: <filename> (signed URL summarised)` using a parser that
extracts the filename from the query string or URL tail from the already
redacted stream; it never weakens redaction. The optional TTY clone progress bar
receives only the already-redacted stream (`tee` writes the output file first,
then the display branch redacts each bar line), so screen and non-TTY output
share the same redaction guarantees.

**Retry state holds raw links privately** (v0.2.5). A completed batch persists
raw source URLs for non-OK retryable items (excluding DEAD/refused/SKIPPED and
non-retryable by-design failures) to `$config_dir/retry-urls` mode 0600,
atomically staged and never following a symlink/non-regular path; unreadable
state is not overwritten. Hub `[9]` loads the saved links as an input source
(`retry failed links (N saved)`), routes through pre-flight/review/batch, and
rewrites or removes the state after the retry. Counts are shown, URLs are
displayed redacted only, and the file is never read as a saved decision.

**CACHED VERIFICATION is distinct from SKIPPED.** A cached check ran and passed on
an earlier date and is being reused because the repo is unchanged; a skipped
check did not run at all. Both narrow the claim — cached in time, skipped in
scope — and neither is presented as a fresh pass. A check recorded as SKIPPED is
never reused.

**Environment failure is not corruption.** A vanished disk, an unreadable file or a
path that no longer exists is reported as ENV-FAIL (or NOT-ATTEMPTED), never as
proven BAD. The wording "environment, not corruption" lives in one function.

A message that names a recoverable local state (a stale lock, an upstream
non-pointer object) is documented in the [Error dictionary](#errors) with its
manual remedy; it is not silently "fixed" and it is not a false success. Since
v0.2.5 the stale `.git/index.lock` class prints
`RECOVERABLE LOCAL STATE (not corruption)` with the `pgrep` + targeted `rm`
remedy and consumes no auto-delete; the `unexpectedGitObject` class is excused
as `SKIPPED, NOT VERIFIED` only with a fresh (not cached) fsck OK proof, live
remote-HEAD comparison ON, a valid discovered default branch, and a targeted
`ls-remote` matching local HEAD — otherwise it fails closed.

**Tool checks and filter registration are side-effect-free** (v0.2.5). The
tool gate never writes git config; LFS/Xet filters are registered per
repository for the commands that need them. The diagnostics refresh re-probes
hosts/tools without mutating global state.

<a id="usage"></a>
## Usage

```bash
./passiveclone.sh
```

No arguments, no flags (any argument → exit 3). Requires an interactive terminal;
cron and pipes are refused with exit 3 and never block on `read`. Every prompt is
numbered, shows `[Enter]` explicitly, and accepts `[q]` to quit gracefully — the
log and summary are always saved. Every submenu also offers `[0]` back to its
caller (the hub, review, directory config, download directory, log directory
or summary directory).

Since v0.1.6 every option list is vertical, groups inside a prompt are separated
by a literal `---` line, and one key does one job: `[Enter]` either applies the
directory config or is explicitly labelled "same as [0]". The duplicate
`[4] quit` / `[q] quit` pair in the input menu is gone.

Since v0.1.9 the hub gains two entries, added after the existing ones so no
`[n]` hint moved: `[6]` settings (what happens after a batch) and `[7]` help
(how to log in / get a token). Exit-after-batch is the default; choose
settings → continue to return to the hub as v0.1.5–v0.1.8 did.

Since v0.2.0 the hub gains `[8] clone mode`: choose archive (the default,
full history + all refs + real bytes + verified), standard (stock git clone),
or shallow (`--depth 1`, the current commit only — not an archive). Review
reaches the same screen at `[9]`. The choice is a savable preference
(`default_clone_mode`), but it never changes materialization or verification —
real bytes and proof run in every mode. See [Clone mode](#clone-mode).

Since v0.2.1 the verification screen gains `[7] verification cache` (an unchanged
repo reuses its last verification record and says CACHED VERIFICATION), and SAVE
moves from `[7]` to `[8]`. Since v0.2.5 the verification screen has five checks;
`[9]` flips worktree hash and `[8]` saves all five. The cache submenu is nested
inside verification checks. See [Verification cache](#verify-cache).

Since v0.2.5 the hub gains `[9] retry failed links (N saved)` (appended after
clone mode and separated by `---`), and summary routing is configured separately
at directory config `[3] summary directory`. The hub (1–9) and review (0–9) keep
their numbering; the review table gains a summary-directory row. See
[Retry failed links](#retry-failed) and [Summary directory](#prompt-summary).

<a id="prompt-routing"></a>
## Prompt 1 — Main menu and directory config

### The hub

`[Enter]` starts a batch (choose input → review → download). If the directory
config has not been applied yet, `[Enter]` opens it first so you can check, build
and apply — there is still exactly one place where routing is written.

`[1]` directory config · `[2]` verification checks · `[3]` submodules ·
`[4]` git references · `---` · `[5]` diagnostics · `[6]` settings · `[7]` help ·
`[8]` clone mode · `---` · `[9]` retry failed links (N saved) · `---` · `[q]` quit.

`[6]` and `[7]` were new in v0.1.9, `[8]` clone mode is new in v0.2.0, and `[9]`
retry failed links is new in v0.2.5; all were appended, so no existing `[n]` hint
moved. Renumbering a menu invalidates every hint elsewhere (#56), so an additive
entry is the cheap correct choice. The v0.2.1 cache submenu is nested inside
verification checks (`[2]` → `[7]`), so the hub itself did not move; only the
verification screen's SAVE key moved 7→8, and that renumber was swept (#56).

Above the options the hub prints one live context line
(`roots: default … | slots N | log <mode> | summary <mode> | clone <mode> | cache ON/OFF`
with its marker), the `<root>` legend, one save-timing sentence, and the
directory-config status (applied / NOT APPLIED YET / UNAPPLIED changes). The full
hosts/tools/directories overview prints once at startup and then on demand in
[Diagnostics](#diagnostics).

After a batch, passiveclone follows the after-batch setting. Since v0.1.9 the
default is exit: the process leaves with the batch verdict, so a failed batch
cannot report success through `$?` (#65). Choose `[6]` settings → continue to
return to the hub as v0.1.5–v0.1.8 did. Each batch writes its own summary file.

### Directory config

A routing table maps each host to a download root. By default every host uses one
root (`~/Downloads/passiveclone`). Every line carries its state:

| Marker|Meaning|
| ---|---|
| `[saved]`|this exact value is in the config file|
| `[NOT SAVED]`|changed in memory; written only when you press `[Enter]` and every check passes|
| `[this run only]`|chosen with download directory `[4]`; never written, by design|
| `[built-in default]`|nothing saved for this line and nothing changed|

The menu is nested since v0.1.6:

`[Enter]` apply this directory config — checks every root, heals anything
missing, acquires the per-root lock, places the logs and summaries, then saves
if changed.
`---` `[1]` download directory → [Download directory](#prompt-download) ·
`[2]` log directory → [Log directory](#prompt-log) ·
`[3]` summary directory → [Summary directory](#prompt-summary) `---` `[8]` show
the saved config file — path, numbered contents, key legend. `[9]` view/reset
run-option defaults — lists all fourteen saved preferences with provenance and
offers reset-all-to-built-in. See [Prompt 2](#prompt-options). `[0]` back to the
main menu (or to review, when entered from review). `[q]` quit.

`[Enter]` is available on every screen in the directory tree — directory
config, download directory, per-host directories, a single host, custom host
slots, log directory and summary directory. It always calls the same
`finalize_routing`, it is
idempotent, and on success it prints `DIRECTORY CONFIG CONFIRMED` and unwinds
straight back to whoever opened directory config (the hub or review). You never
have to walk back up three levels to commit a change.

One save-timing sentence per screen. Labels use the `<root>` placeholder and
render `~` for your home directory on screen; the canonical absolute paths used
in code, config, locks and logs are unchanged. No label carries a trailing slash,
so a directory is spelled one way everywhere.

Unassigned hosts fall back to the default root. Two concurrent instances reading
the same table naturally split by host — GitHub to the laptop, HF to the HDD.

**Quitting with unsaved routing changes.** `q` asks first, and only when routing
changes are unsaved: `[Enter]` quit without saving, `[1]` save first then quit,
`[2]` go back, `[q]` quit without saving. A failed save announces the reason,
names the stage and root, and asks again. Every exit path states whether unsaved
changes were discarded. Ctrl+C and EOF are never delayed by a prompt.

Since v0.1.9 a quit also carries the batch verdict (#65): quitting after a BAD
batch exits 1, after an UNKNOWN/NETWORK batch exits 2, and before any batch exits
0 — nothing was attempted.

<a id="prompt-download"></a>
## Download directory and per-host paths

Reached from directory config `[1]`. The routing table is printed above the
options, then:

`[Enter]` apply this directory config. `---` `[1]` single path for all hosts ·
`[2]` separate path per host (one host per directory) ·
`[3]` custom host slots (group one or more hosts per path), up to 10 ·
`[4]` change default directory (this run only, will not be saved) ·
`[5]` reset download directories to default: `~/Downloads/passiveclone`
`---` `[0]` back to directory config · `[q]` quit.

### The three shapes, and `(active)`

The option matching the current shape carries `(active)`, derived by
`routing_mode`: no slots → `[1]`; any slot holding two or more hosts → `[3]`;
otherwise → `[2]`. A custom setup built entirely from single-host slots therefore
shows `[2]` as active, because functionally it is per-host.

`[2]` and `[3]` are not two flavours of one thing. They differ in how many hosts
one slot may hold:

|  |what it does|slots it can create|
| ---|---|---|
| `[2]` per-host checklist|pick one known host at a time and set or clear its directory|single-host slots only|
| `[3]` custom host slots|add/remove a slot and type the host list yourself, comma-separated|any slots, including multi-host|

### The per-host checklist

```
🗂️ PER-HOST DIRECTORIES — one directory per host; anything not set uses the default
  default directory: ~/Downloads/passiveclone   [saved]
  hosts not listed here (self-hosted, or any other git host) are routed at custom host slots [3]
  SAVE TIMING: a path chosen here is checked, built and SAVED only when you press [Enter].
  [1] [ ] github.com       -> ~/Downloads/passiveclone   (default)
  [2] [x] huggingface.co   -> /run/media/<user>/<label>/hf   [saved]
  [3] [ ] gitlab.com       -> ~/Downloads/passiveclone   (default)
  [4] [ ] codeberg.org     -> ~/Downloads/passiveclone   (default)
  [5] [ ] bitbucket.org    -> ~/Downloads/passiveclone   (default)
  [6] [ ] modelscope.cn    -> ~/Downloads/passiveclone   (default)
```

`[x]` = this host has its own path; `[ ]` = it uses the default. `modelscope.ai`
maps to `modelscope.cn`. Before v0.1.6 this screen asked all six hosts in
sequence, so reaching the last one meant pressing Enter five times (#60).

Pressing a host opens its own screen:

`[Enter]` apply this directory config · `---` ·
`[1]` set or change the directory for this host ·
`[2]` clear it — use the default directory · `---` ·
`[0]` back to per-host directories · `[q]` quit.

`[2] clear` is new and necessary: without it, a host you once routed could never
go back to the default.

### A host inside a grouped slot

If a host already lives in a multi-host slot, the checklist shows it as
`[x] huggingface.co -> /run/media/<user>/<label>/models (grouped in slot 1)` and
pressing it refuses to create a second slot:

```
refuse: huggingface.co is grouped in slot 1 [huggingface.co,modelscope.cn] -> /run/media/<user>/<label>/models
a second slot for the same host would be ignored: the first matching slot always wins
edit that slot at download directory [3] custom host slots, or remove huggingface.co from it first
```

That refusal is #55. Before v0.1.6, typing a path for a grouped host appended a
new single-host slot; `root_for_host` returns the first match, so the path you
had just typed was silently ignored and one of the ten slots was wasted. A
checklist that shows a value the code does not use is a false label.

### Custom slots, this-run-only, reset

`[3]` opens the slot editor: `[1]` add a slot, `[2]` remove a slot, `[3]` set a
slot's log directory (used by `perslot` log mode), `[4]` set a slot's summary
directory (used by `perslot` summary mode), plus `[Enter]` apply and `[0]` back.
Slots are capped at 10 across per-host and custom together; when the cap is
reached the screen says so and the host stays at the default.

Since v0.1.9 the host list you type is normalized — lowercased, spaces
removed, empty entries dropped, duplicates collapsed — and the same normalization
runs when the config is loaded (#73). Before that, a slot typed as `GitHub.com`
never matched `github.com`, so routing silently fell back to the default while the
screen showed a path the code did not use: the #55 class again, through case
instead of grouping.

A host that already lives in another slot is now refused at entry, naming that
slot, rather than added as an entry that would be ignored:

```
refuse: host already routed elsewhere (first matching slot wins): slot 1:github.com
remove it from that slot first, then add it here
```

`[4]` sets a default for this run only and is never written to the config file.
`[5]` resets the default to the built-in root and clears every slot; it is a
pending change like any other, applied at `[Enter]`.

<a id="prompt-log"></a>
## Log directory

Reached from directory config `[2]`. One screen, not a wrapper around another
screen: the modes and the reset are together.

`[Enter]` apply this directory config. `---` `[1]` default — log inside each
download root · `[2]` single — one custom directory holds this run's log ·
`[3]` perslot — each host slot may name its own log directory ·
`[4]` reset log location to `<root>/.log` · `[0]` back to directory config ·
`[q]` quit.

The screen prints the current mode with its marker and the destinations for the
routing as it stands right now, deduplicated, so you can see where the files
would actually land before you commit anything. It also states that summary
routing is configured separately at directory config `[3] summary directory`.

The full log is mirrored identically to every destination, keeping
verbose-from-line-one intact in each. `[4]` clears the single-mode directory and
every per-slot log directory, so logs return inside each root. Since v0.2.5 log
and summary routing are **independent** (#48): `[4]` changes log routing only,
and the summary reset lives on the summary screen.

A log change is **pending, not immediate**. Since v0.1.6 it is applied and saved
only at `[Enter]`, exactly like a download-directory change. Review no longer has
a log jump that applies on the spot; see [One apply point](#one-apply-point) for
why that second path was removed.

<a id="prompt-summary"></a>
## Summary directory

Reached from directory config `[3]`. Summary routing has its own keys,
independent of log routing (#48; new in v0.2.5):

| Mode|Where summaries land|
| ---|---|
| `follow-log` (default)|follow the log destinations — the legacy behaviour; `log_mode=single` users keep their existing summary location on upgrade|
| `default`|`.summary` inside each download root, independent of log routing|
| `single`|one custom directory (`summary_dir`) holds the run's summaries|
| `perslot`|each host slot may name its own summary directory (`slotN_summarydir`), set at custom slots `[4] set a slot's summary directory`|

`[Enter]` apply this directory config. `---` `[1]` follow-log · `[2]` default ·
`[3]` single (asks for an absolute path, `~` expanded) · `[4]` perslot ·
`[5]` reset summary routing to follow-log (clears the single and per-slot
summary directories) `---` `[0]` back to directory config · `[q]` quit.

The screen prints the current mode with its marker (`[saved]` / `[NOT SAVED]` /
`[built-in default]`), the destinations for the routing as it stands right now,
and the save-timing sentence. Summaries are mirrored identically to every
summary destination; each mirror is announced (`summary mirror: <dir>/.summary/summary-<runid>.txt`),
and a mirror that cannot be created is skipped with a note while the primary
destination is still written. Summary files use `.summary` under a root even in
`follow-log` when log routing points there. The summary metadata records
`summary mode: <mode>` alongside `log mode: <mode>`. Summary routing changes
are pending, checked and saved by the same single `finalize_routing` point as
all other directory routing.
<a id="prompt-options"></a>
## Prompt 2 — Run options

Reached from the hub (`[2]` verification, `[3]` submodules, `[4]` git references,
`[6]` settings, `[8]` clone mode) or from review (`[9]` clone mode). Each option
has its own screen. What `[Enter]` keeps comes from your saved default instead of
a hardcoded one. Every screen has `[0]` back and `[q]` quit.

### Three layers

| Layer|Lives in|Written when|
| ---|---|---|
| built-in default|the script|never (conservative fallback: everything ON; exit after a batch; archive mode; cache ON, indefinite, no reuse limit)|
| saved default|the config file|the moment you choose "and SAVE as default"|
| this-run choice|memory|every prompt; never written unless you save it|

Each prompt shows which layer the current value came from: `[saved default]`,
`[built-in default]` or `[this run only]`.

### Verification — five independent checks

| #|Check|Default|Cost|
| ---|---|---|---|
| 1|git fsck --no-dangling --full|ON|seconds; also verifies existing commit-graph / MIDX artifacts|
| 2|git lfs fsck|ON|re-reads every stored binary — 49 min on a 951 GB archive|
| 3|recursive submodule fsck|ON|scales with submodule count; nothing to examine if submodules are skipped|
| 4|live remote HEAD comparison|ON|one ls-remote; needs network|
| 9|worktree hash (checkout bytes)|ON|hashes every checkout file; never cached|

One looping screen: `[1]`–`[4]` flip those checks for this run, `[9]` flips the
fifth check (worktree hash), `[5]` all ON, `[6]` all OFF, `[7]` verification
cache (new in v0.2.1), `[8]` save the current five as the default, `[Enter]`
accept, `[0]` back. The key `[9]` is appended so `[1]`–`[8]` keep their meanings.
The costs are shown side by side so the trade is visible — that is the whole
point of splitting them. The label `full (5/5)` / `quick (0/5)` /
`custom (n/5)` is derived, never stored; all-off is explicitly reported as
`ALL FIVE OFF: pointer proof only` on screen, in the log and in the summary.

Since v0.2.1 the screen also carries a verification-cache line (ON/OFF, record
expiry, reuse limit) and `[7]` opens the [Verification cache](#verify-cache)
submenu. SAVE moved from `[7]` to `[8]` to make room; that renumber was swept
(#56). The cache lets an unchanged repo reuse its last successful check instead
of re-hashing, and says CACHED VERIFICATION — it never turns a check off. The
fifth check is **never cached** even while the cache is ON.

The worktree hash tier (new in v0.2.5) is the fifth check: regular tracked
files are hashed with `git hash-object --no-filters` and compared to the index
blob SHA; symlink targets are checked against the index symlink blob; LFS
materialized files are hashed with the optional SHA-256 tool and compared to
the pointer's `oid sha256:` and declared `size`; gitlinks are skipped honestly
and Xet-managed files are recorded `SKIPPED, NOT VERIFIED` (Xet bytes cannot be
proven against a git-lfs pointer). Missing files, type mismatches, malformed
pointers, unmerged entries and mismatches are BAD; unreadable files, unsupported
filter attributes, tool/hash failures and a missing SHA-256 tool are UNKNOWN.
It is always fresh, never cached, and the default is savable as
`default_worktree_hash` (see [Worktree hash](#worktree-hash)).

The always-ON local assertions are mode-aware since v0.2.0: a shallow repository
is expected in shallow mode and BAD in archive/standard mode. The pointer scan
and the HEAD/commit-count assertions run in every mode.

### Submodules

`[Enter]` keep current · `[1]` yes (this run only) · `[2]` no (this run only) ·
`[3]` yes, and SAVE as default · `[4]` no, and SAVE as default · `[0]` back ·
`[q]` quit. Applies to every host.

### Git references

Hub `[4]` and review `[4]` open one screen listing the three per-host switches
with their state and provenance:

```
[1] Hugging Face - PR refs (pull request references)   ON    [saved default]
[2] GitHub - PR refs (pull request references)         OFF   [saved default]
[3] GitLab - MR refs (merge request references)        ON    [built-in default]
```

Each opens its own screen with `[1]`/`[2]` for this run and `[3]`/`[4]` to choose
and save as default, plus `[0]` back to git references.

| Option|Default|Scope|
| ---|---|---|
| Hugging Face PR refs (refs/pr/*)|yes|huggingface.co only|
| GitHub PR refs (refs/pull/*/head)|on|github.com only|
| GitLab MR refs (refs/merge-requests/*/head)|on|gitlab.com only|

The switches are already per-host, so "PR refs off for GitHub" needs no extra
scoping — just save it.

Turning one OFF warns you first (#72, new in v0.1.9). The next update fetches
heads only with `--prune`, which deletes the PR/MR refs an earlier run
archived into that repo. For a closed PR whose fork is gone, that ref may be the
only surviving copy of the code, and passiveclone never re-downloads a deleted ref
automatically. The log said this before; the switch did not. Now every OFF choice
— this-run or saved — prints the warning at the moment you make it.

Since v0.2.0 that warning is scoped to archive mode. In standard and shallow
mode the per-host toggles do not fetch PR/MR refs for new clones, but an existing
repo that already carries them keeps them in the fetch (preservation), so
`--prune` cannot delete them. The destructive prune only happens when you
explicitly turn a toggle off in archive mode.

The labels changed in v0.1.6; the keys did not. The menu says "GitHub - PR
refs" while the persisted key is still `default_github_pull_refs` and the summary
still prints `github_pull=`. Renaming a stored key would silently reset every
saved preference on upgrade, so a label rename never renames a key.

### Settings — what happens after a batch (new in v0.1.9, #67)

Hub `[6]`. One preference, two choices:

```
⚙️ SETTINGS — what happens after a batch finishes
  [1] continue : return to the main menu after a batch (change a setting, run again)
  [2] exit     : leave passiveclone when the batch finishes (the default)
  current: exit   [built-in default]
[Enter] keep current
---
[1] continue after a batch (this run only)
[2] exit after a batch (this run only)
[3] continue, and SAVE as default
[4] exit, and SAVE as default
---
[0] back to main menu
[q] quit
```

It is the ninth boolean preference, `default_exit_after_batch`, built-in `true`.
It drops straight into the existing boolean machinery — no new key family, no new
validation branch, no wider display column. A tri-state (hub / exit / ask each
time) would need all three; it is noted as a later enhancement, not shipped.
(The clone mode added in v0.2.0 is string-valued and does need all three — see
[Clone mode](#clone-mode).)

The default changed deliberately. v0.1.5–v0.1.8 always returned to the hub.
v0.1.9 exits by default so the process exit code is the batch verdict (#65). Two
consequences are stated on the screen rather than left to be discovered:

Exiting releases the download-root lock sooner, which improves the #52 known
limit (the lock is held while idling at the hub).

Continuing keeps the lock, and keeps the cheap "return to hub → flip `lfs fsck`
off → rerun one repo" workflow. With exit as the default that workflow requires
choosing continue first.

### What can never be saved

Preferences, not decisions. The husk menu (including delete), the pre-flight
"continue past dead links" gate, the review confirm, the lock-contention choice
and the quit confirmation are consent or destructive acts. They are re-taken
every time and have no save option, by design (#35). The v0.2.1 force-full
verification choice is the same kind of thing: a this-run decision, never a
saved default.

<a id="clone-mode"></a>
## Clone mode (new in v0.2.0, #79)

Hub `[8]` and review `[9]`. One preference, three choices, controlling how much of
each repository is fetched:

```
🧬 CLONE MODE — how much of each repository is fetched
   roots: default ~/Downloads/passiveclone | slots 1 | log default | summary follow-log | clone archive | cache ON   [saved]
   [1] archive  : full history, all branches + tags + PR/MR refs, local branch mirrors, real bytes, verified (active)
   [2] standard : stock git clone — full history, all branches + tags, one checkout; no PR/MR refs, no branch mirrors
   [3] shallow  : latest commit of the default branch only (--depth 1); NOT an archive
   current: archive   [built-in default]
   materialization and verification run in EVERY mode: real bytes and proof are never optional by mode.
   modes apply to NEW clones only: an existing repo is never downgraded (history and archived refs are preserved;
   archive mode heals a shallow repo, shallow mode never truncates a full one).
   SAVE TIMING: a run-option default is written the moment you choose 'and SAVE as default'.
 [Enter] keep current: archive
 ---
 [1] archive (this run only)
 [2] standard (this run only)
 [3] shallow (this run only)
 [4] archive, and SAVE as default
 [5] standard, and SAVE as default
 [6] shallow, and SAVE as default
 ---
 [0] back to main menu
 [q] quit
```

| Mode|Git shape|History|Branches + tags|PR/MR refs|Local mirrors|
| ---|---|---|---|---|---|
| archive (default)|clone --no-single-branch + extra refspecs|full, never shallow|all|per the per-host toggles|yes|
| standard|stock git clone|full|all|not fetched for new clones|no|
| shallow|clone --depth 1 (single branch)|latest commit only|default branch tip|not fetched|no|

The option matching the current mode carries `(active)`. The default is archive,
which is byte-for-byte the v0.1.9 download behaviour, so an existing workflow is
unchanged.

Materialization and verification are orthogonal to the mode. Real bytes and
proof run in every mode: the pointer scan, the LFS materialization pipeline and
the five checks are never optional by mode. What the mode changes is what is
fetched, not whether truth is proven.

Never downgrade. Modes apply to new clones only. Shallow mode meeting a full
archive updates it with full history and never truncates it; standard/shallow
meeting a repo that already carries PR/MR refs keeps them in the fetch
(preservation) so `--prune` cannot delete them. Archive mode heals a shallow repo
via the existing unshallow repair, and standard mode does the same because full
history is part of both promises. Upgrades heal; downgrades refuse.

The honest cost note. On HF repos the weights dominate and git history is
mostly pointers, so shallow saves git history, not model bytes — the LFS
double-store (worktree + `.git/lfs/objects`) exists in every materialized clone,
stock git included. Shallow earns its keep on code repos with heavy history and PR
traffic; on HF it is a "current snapshot, no archaeology" choice, not a size win.
The screen says so.

The preference. `default_clone_mode` is the tenth key and the first
string-valued one (`archive|standard|shallow`, built-in `archive`). Unlike the
boolean preferences it needs its own validation branch in `load_config` and a
wider display column in the defaults view (`standard` is eight characters) — the
three things the v0.1.9 settings note said a tri-state would need. A bad value is
ignored with a warning and the built-in `archive` is used; a missing key means
built-in, so an older config loads unchanged.

Choosing standard or shallow prints its consequence at the moment of the choice,
exactly as the ref toggles do. The claim is then scoped per mode everywhere it
appears — the verification header, the metadata line, the item reason and the
summary's `clone_mode:` line — so a shallow-mode OK is never read as a full
archive.

<a id="verify-cache"></a>
## Verification cache (new in v0.2.1, #80)

Verification checks `[7]`. An unchanged repo reuses its last successful
verification record instead of re-hashing, and says **CACHED VERIFICATION**. The
scenario it exists for: a `.txt` list of already-cloned repos where only one got a
new commit — that one is fully checked, the rest reuse their records and say so.
The first run still checks everything (no records exist yet); the speedup starts
on run 2.

```
🧾 VERIFICATION CACHE — reuse an unchanged repo's last verification record
  a record lives at <repo>/.git/.passiveclone-verification: these exact bytes passed these checks on this date.
  an unchanged repo reuses its record and says CACHED VERIFICATION; a changed repo is checked fresh.
  the record dies with the repo's .git: delete the repo and the next clone is fully checked.
  always fresh, never cached: pointer truth scan, worktree hash tier, HF stale-payload check,
  HEAD/commit-count/shallow assertions, metadata and the live remote HEAD comparison.
  reusable per check: git fsck (refs + HEAD + artifact fingerprints), git lfs fsck (LFS OID inventory), submodule fsck (gitlinks).
  worktree hash reads every checkout file and is NEVER cached even when the cache is ON.
  cache: ON   [saved default]
  record expiry: indefinite (records never expire by age)   [built-in default]
  reuse-count limit: 0 (0 = no limit)   [built-in default]
  force full verification this run: OFF   (this run only, will not be saved)
  ⚠️ INDEFINITE: records never expire by age; a reused record cannot detect decay since its date.
  SAVE TIMING: a default is written the moment you choose an 'and SAVE as default' option.
[Enter] back to verification checks (same as [0])
---
[1] cache ON (this run only)
[2] cache OFF (this run only)
[3] cache ON, and SAVE as default
[4] cache OFF, and SAVE as default
[5] force full verification this run (ignore every record; this run only, will not be saved)
[6] set record expiry (type a number + d/h/m/s, or indefinite)
[7] set reuse-count limit (type an integer; 0 = no limit)
---
[0] back to verification checks
[q] quit
```

### Where the record lives, and why there

The record is `<repo>/.git/.passiveclone-verification`. It lives inside the
repo's `.git/`, so it **dies with the object database**: delete the repo and the
record goes with it, and the next clone is fully checked. A root-level ledger was
considered and rejected — it would survive a `repo/` wipe, and a re-clone landing
the same HEAD would then claim "verified" about bytes that were never checked.
The record must not outlive the bytes it describes. The dotfile name matches the
house marker scheme (`.passiveclone-archive`, `.passiveclone.lock`). The path is
resolved with `git rev-parse --absolute-git-dir`, so it lands in the real git dir
even for a worktree or a re-attached husk.

The record is format-versioned (`format=2` since v0.2.5; `format=1` earlier),
whitelist-parsed and **never sourced**, exactly like the config file. An
unknown format version, an unreadable record, or any odd line refuses reuse —
fail-closed. Format 2 adds `artifact_fp` over existing commit-graph/MIDX
artifacts to the fsck key; a format-1 record is refused and the checks run fresh.

### What is reused, and what never is

Only the three expensive checks are reusable, each keyed on its own contents:

| Check|Fingerprint key|
| ---|---|
| git fsck|refs + HEAD + commit-graph/MIDX artifact fingerprints|
| git lfs fsck|the LFS OID inventory|
| submodule fsck|the gitlink shas|

Per-check keying is why a change invalidates only the check it affects: new PR
refs add git objects, not LFS payloads, so they invalidate `fsck` (~1 s) but not
`lfs fsck` (~49 min). That is also why a separate "invalidate on PR-ref change"
toggle was dropped — the keying already does the job (recorded as a future
enhancement in [Planned features](#planned)).

Never cached, always run: the pointer truth scan, the **worktree hash tier**
(new in v0.2.5), the HF stale-payload check (size + SHA-256 oid since v0.2.5),
the HEAD/commit-count/shallow assertions, the metadata, and the live remote HEAD
comparison. These are cheap or are the always-on truth proofs; caching the
worktree hash was rejected because checkout bytes can decay after the record's
date and the check exists to catch exactly that. Caching the others would buy
nothing and risk a stale claim.

### When reuse is refused (the check runs fresh)

Reuse is refused — and the check runs — whenever anything is in doubt:

- no record, or an unreadable/malformed record, or an unknown format version, or
  a record missing a required key or carrying an unexpected line;
- a zero-dated or future-dated record (beyond the small clock-skew allowance);
- a fingerprint mismatch for that check's scope;
- anything fetched into that check's scope this run;
- any materialization / repair work this run;
- the device changed, or the clone mode differs from the record's;
- the prior verdict for that check was not OK, or that check was SKIPPED before;
- the age limit or the reuse-count limit tripped;
- the cache is OFF, or force-full was chosen this run.

`cksum` is optional. Without it — or if a listing is unreadable — the fingerprint
is empty and reuse is refused, so every check runs fresh. Fail-closed by design:
the cache can only ever skip work it can prove is unchanged, never guess. A failed
or non-OK overall verification removes any existing record, and any failure to
create, stage or atomically install a new record also removes a stale existing
record, so the next run checks fresh rather than trusting an old proof. A check
that returned OK without proof is written as SKIPPED, never OK.

### Revalidation policy — expiry and reuse limit

Two optional bounds, each its own preference:

**Record expiry** (`default_cache_expiry`): `indefinite` (the built-in, loudly
labelled) or a positive number plus a unit — `d` (days), `h` (hours), `m`
(minutes), `s` (seconds). Month and year were dropped so `m` unambiguously means
minutes. There is no preset number; you type it.

**Reuse-count limit** (`default_cache_runs`): an integer, `0` = no limit. After
that many reuses the check runs fresh again.

If both are set, whichever trips first refuses the reuse. `indefinite` is labelled
loudly because a record that never expires by age can be reused forever, and a
reused record cannot detect decay that happened after its date — the expiry (or
the reuse limit) is the only bound on that risk.

### Honest dates — a reused check never looks fresh

The record stores, per check, a verdict, a date and a reuse count. Two rules keep
it honest:

**Reusing a check never refreshes its date.** Otherwise an old record would look
brand-new forever and the expiry you set would never fire. A fresh copy of an
old proof is still an old proof. A zero date (`date=0`) or a future date beyond
the small clock-skew allowance is refused rather than reused.

**If only one check re-runs today, only that check gets today's date.** A reused
check keeps its original date, so the expiry still applies to it. When the
overall verdict is OK the record is rewritten: reused checks carry their
original dates forward (and their reuse count increments), freshly-run checks
get today's date. When nothing was reused, the whole record is today-dated.

A check that returned OK *without proving* (git-lfs cannot validate Xet payloads;
submodules you skipped) is recorded **SKIPPED**, never reused — it runs fresh next
time it is enabled. A failed overall verdict — and any failure to create, stage
or install a new record — removes an existing stale record, so the next run
cannot reuse a proof whose replacement did not land.

### CACHED VERIFICATION is not SKIPPED

A cached check ran and passed on an earlier date and is being reused because the
repo is unchanged; a SKIPPED check did not run at all. Both narrow the claim —
cached narrows it in time ("passed on that date"), skipped narrows it in scope
("not examined") — and neither is ever presented as a fresh pass. The banner, the
per-check log line, the item reason and the summary all name CACHED VERIFICATION
explicitly.

### The preferences

The cache adds `default_verify_cache` (boolean, built-in `true`),
`default_cache_expiry` (`indefinite` | `<n>d|h|m|s`, built-in `indefinite`) and
`default_cache_runs` (integer, built-in `0`). Together with the other savable
preferences — including `default_worktree_hash` added in v0.2.5 — there are
**14** keys total. Each has its own validation branch in `load_config`; a
missing key means built-in, so an older config loads unchanged. See
[Configuration](#configuration).

### Known limit

A reused record does not detect decay that happened after its date. If a payload
bit-rotted since the last real check, a reused record will not see it — that is
the trade for the speed, and the expiry / reuse limit is how you bound it. The
worktree hash tier (v0.2.5) catches checkout bit-rot fresh every run, but it is
never cached itself and cannot prove Xet-managed bytes against a git-lfs
pointer. Force-full this run ignores every record when you want a fresh proof
now.

<a id="prompt-input"></a>
## Prompt 3 — Input source

```
📥 INPUT SOURCE — what should passiveclone download?
[Enter] no action here; choose [1], [2] or [3]
---
[1] single repository or profile URL
[2] paste several URLs (empty line ends)
[3] path to a .txt list file
---
[0] back to main menu
[q] quit
```

`[0]` names its real caller: "back to main menu" from the hub, "back to review"
when opened from review `[6]`. The old `[4] quit` duplicate is gone (#56).
Not a preference — never savable.

Choosing a source from review re-parses the input and re-runs pre-flight, then
opens a fresh review screen; after that batch the after-batch setting decides
whether you land at the hub or the process exits. Since v0.2.5 the nested
review flow preserves the newly chosen source through this reparse/review cycle
(#84), and an input source can also come from the saved retry list.

Since v0.1.9 an empty list file returns to this menu instead of ending the run
(#75). Paste mode already behaved that way; the file path did not, so one empty
input quietly exited while the other did not. Both now agree.

<a id="retry-failed"></a>
### Retry failed links (new in v0.2.5)

After a batch, passiveclone can persist retryable failures for a later run.
The state file is `$config_dir/retry-urls` — mode 0600, written atomically via
a same-directory temp file, refused if the path is a symlink or not a regular
file. It stores the **raw source URLs** of non-OK items that are retryable,
excluding DEAD/refused links, `SKIPPED` items, creator/page aggregate rows, and
non-retryable by-design failures (`NO ACCESS`, invalid URL, duplicate/not a
repository page, target escapes/not a directory, etc.). Counts are logged and
shown; raw saved URLs are never printed in menus or logs (display redacts).

Hub `[9] retry failed links (N saved)` loads the saved list as an input source
labelled `retry failed links (N saved)` and runs the same parse → preflight →
category → review → batch path as any other input. The saved links are re-parsed
and re-probed, never trusted as decisions. After a retry batch, `write_retry_state`
rewrites the state with the remaining retryable URLs (merging links from the
previous file not in this batch), or removes the file when nothing remains. An
unreadable saved file is refused rather than overwritten; a failed write leaves
the previous state untouched and logs a warning. The file is local state only,
belongs to this user/machine, and is never synced. See
[Configuration](#configuration).

<a id="prompt-category"></a>
## Prompt 4 — Category and pre-flight

Category (where applicable), then pre-flight: parse → expand creators → dedupe →
probe each unique explicit repo with `git ls-remote` (transfers nothing) → report
→ if problems were found, one gate: continue with the viable links, or quit.
Category is per-input, not a preference, so it has no saved default.

### Nested categories (new in v0.1.9, #66)

A `/` in a category now makes subfolders. `[models/q4]` files the repo under
`<root>/repo/models/q4/<host>/<owner>/<repo>/`.

```
🏷️ CATEGORY (folder levels above the host folder)
[Enter] no category
[type a name] 1-64 chars total, A-Z a-z 0-9 _ - only; spaces become _
[type a/b] / makes subfolders: up to 4 levels, each level non-empty
[q] quit
```

The rule, in full:

- 1–64 characters total (unchanged from the old single-level rule).
- Up to 4 levels, separated by `/`.
- Each level non-empty and matching `A–Z a–z 0–9 _ -`.
- Refused: empty levels (`a//b`, `/a`, `a/`), `.` or `..` levels, dots and any
  other character. Refusing is the fail-closed choice; empty levels are not
  silently collapsed.
- Spaces become `_`, logged, exactly as before.

The rule lives in one function (`category_valid`), used by the typed prompt,
the file-header parser and `ask_category_again`, so the three cannot diverge — a
prompt that accepts what the parser rejects is the #55 class of false label.

⚠️ Renaming a category re-downloads the repo. passiveclone has no category
auto-relocation (it is parked; srcdl's folder-follows-map was deliberately
dropped). Editing `[models]` to `[models/q4]` orphans the existing copy and
downloads it again at the new path. On a multi-hundred-GB or 1.1 TB repo that is
hours of bandwidth. The prompt says so before you type, and the
[Lists](#lists) section repeats it.

This loosens a rule the [LEGACY alpha](#legacy-alpha) section records as
deliberately tightened from srcdl. It is a deliberate partial loosening — `/` is
now a separator — while the per-level character class is unchanged, and it shipped
in the same commit as the hardened containment guard it depends on.

<a id="prompt-review"></a>
## Prompt 5 — Download preview

The screen is still headed `🚦 REVIEW BEFORE DOWNLOAD — nothing has been downloaded yet`.
Its path block is renamed `📂 DOWNLOAD PREVIEW` (it was
"EXPECTED LOCATIONS AFTER DOWNLOAD"). Every setting and every expected archive
path is on one screen. `[Enter]` starts; `[q]` quits without downloading. If the
directory config has unapplied changes, `[Enter]` applies it first.

The settings table's row numbers match the menu keys:

```
+------+----------------------------+----------------------------------------------------+
| #    | SETTING                    | VALUE                                              |
+------+----------------------------+----------------------------------------------------+
| 1    | directory config           | default=~/Downloads/passiveclone slots=1           |
| 2    | verification               | custom (4/5)                                       |
| 3    | submodules                 | true                                               |
| 4    | git references             | HF pr=true GitHub PR=false GitLab MR=true          |
| 5    | category (header-less lin… | <as parsed>                                        |
| 6    | input source               | single URL                                         |
| 7    | run-option defaults        | saved                                              |
| 9    | clone mode                 | archive                                            |
| -    | log directory              | default (change it at [1] then [2])                |
| -    | summary directory          | follow-log (change it at [1] then [3])             |
| -    | after batch                | exit (change it at main menu [6])                  |
| -    | verification cache         | ON expiry=indefinite runs=0 ([2] then [7])         |
+------+----------------------------+----------------------------------------------------+
```

Row `9` is the clone mode (new in v0.2.0), and its number matches menu key `[9]`.
There is no row `8`: key `[8]` is diagnostics, an action rather than a setting,
exactly as the `-` rows for log directory, summary directory, after-batch and
verification cache have no key of their own. The log row has no key because log
routing is changed at `[1]` → `[2]`; since v0.2.5 the summary row has no key
because summary routing is changed at `[1]` → `[3]`. The after-batch row has no
key either: it is changed at hub `[6]`.
The verification-cache row is new in v0.2.1 (#80); it is changed at `[2]`
verification checks → `[7]` verification cache, and it is shown here because
whether a repo reuses its last record or is checked fresh is part of what you are
confirming.

Row 6 now shows the source you actually chose (#75). It used to print the static
string `single / paste / file` regardless of the choice — a label showing
something the code was not using.

Row 1 shows `[NOT SAVED]` when routing changes are pending and renders the
default root with `~`. Row 2 shows the derived label; if any check is off, a
per-flag line follows the table, and if all five are off you get an explicit
`ALL FIVE OFF: pointer proof only` warning. The totals line carries a timestamp:
`00:12:32 targets to download: 1 | skipped or refused: 0`.

```
[Enter] start downloading with these settings
[1] directory config
[2] verification checks
[3] submodules
[4] git references
---
[5] create a category for links without a [category] header
[6] input source (single / paste / file)
[7] view/reset run-option defaults
---
[8] diagnostics
[9] clone mode
[0] return to main menu (discards this prepared batch; nothing is downloaded)
[q] quit without downloading
```

Each jump opens the same screen the hub uses, with `[0]` labelled "back to
review", so it returns to review rather than the hub.

`[5]` only affects lines that have no `[category]` header; a line that already
has one keeps it.

`[0]` is new in v0.1.6 (#53). Leaving review throws the parsed list away — the
next `[Enter]` at the hub asks for the input source again — so the option says so
and the log announces it:

```
returning to the main menu: this prepared batch is DISCARDED and nothing was downloaded
the parsed list is not kept; [Enter] at the main menu asks for the input source again
```

<a id="diagnostics"></a>
## Diagnostics

Hub `[5]` and review `[8]`. Three entries, and the overview lives here now:

```
🩺 DIAGNOSTICS — the overview, and why the last directory check failed
  roots: default ~/Downloads/passiveclone | slots 1 | log default | summary follow-log | clone archive | cache ON   [saved]
  overview snapshot checked at 00:11:04 (hosts and tools are cached)
  [2] re-probes hosts and tools: it re-runs the mandatory tool gate, so a tool that has
      gone missing ends this run with exit 3. The check is side-effect-free: LFS/Xet
      filters are registered per repository only, never in global git config.
[Enter] back to main menu (same as [0])
---
[1] show the overview (cached hosts and tools, live directories panel)
[2] refresh the overview (re-probe hosts and tools)
[3] why did the last directory check fail?
---
[0] back to main menu
[q] quit
```

`[1]` prints the cached hosts and tools panels plus the live directories
panel, so free space, marker status and config status are current even though the
probe is a snapshot. `[2]` re-probes and then prints the result, so you see what
changed instead of being told "re-probed". It is side-effect-free since v0.2.5:
the mandatory tool gate runs again and a missing tool still ends the run with
exit 3, but no global git config is written; LFS/Xet filters are registered per
repository only.

### `[3]` why did the last directory check fail?

How to use it. Press `[Enter]` at directory config to run the checks. When one
fails, the failing stage and root are recorded. Fix the cause — mount the drive,
choose another directory, wait for the other instance — then come back and read
this again. For a refused path it re-runs the same checks live and tells you
whether it passes now. It creates nothing.

Stages: `validate`, `layout`, `lock`, `logdir`, `summarydir` (new in v0.2.5),
`config`, and `defaults` (new in v0.1.6). With nothing recorded it says "no
failure has been recorded in this run yet."

Its scope is directory checks and config writes only. A failed download is
explained in the summary report, not here — which is why v0.1.6 renamed it from
"why did the last attempt fail?" (#58). Before v0.1.6 a failed preference write
recorded nothing, so this screen was blind to it; `save_default` and
`reset_all_defaults` now record the `defaults` stage.

For a message-by-message lookup of download and environment failures (a stale
git lock, an upstream non-pointer object, a CDN 5xx, a refused path), see the
[Error dictionary](#errors).

<a id="one-apply-point"></a>
## One apply point

v0.1.6 removed `apply_log_routing`. This is the story, because the removal is a
design decision rather than a cleanup (#54).

What it was. A ~15-line mini-copy of `finalize_routing`. It re-checked only
log directories and called `place_log`. It skipped root validation, layout
healing and locking, because those had already happened.

Why it existed. In v0.1.0 the review screen had `[9] log location`. You were
one keystroke from downloading — if you changed the log directory there, it had
to take effect immediately, not at some later apply button. So review `[9]`
called `apply_log_routing`, then `write_config`.

It caused both of the ugly routing bugs.

#28 — `place_log` did `mv log → dest` unconditionally. Re-entering with
nothing changed meant moving the file onto itself; GNU `mv` exits 1. So review
`[9]` said "log location NOT applied" every single time, and directory-config
`[Enter]` looped forever.

#29 — review `[9]` called `write_config` regardless of whether the apply
succeeded. A log routing that failed validation got written to disk anyway: an
accidental force-save, precisely what the contract forbids.

v0.1.2 patched both (a same-path guard; persist-only-on-success plus a memory
rollback). The patches were correct, but the shape stayed wrong: a partial copy
of an apply path has to re-implement or deliberately skip every rule the original
owns, and both bugs came from the copy disagreeing with the original.

Why it goes now. The log screen lives under directory config, review has no
log jump, so the copy has no caller left. Deleting it leaves exactly one
apply-and-write point: `finalize_routing`. `write_config` has exactly one call
site. The rollback code goes with it, because nothing is applied until finalize,
which never writes on failure.

What changes for you. A log-directory change becomes pending like every other
routing change — `[NOT SAVED]`, applied when you press `[Enter]`. If you return to
review and press `[Enter]` to start, `ensure_routing_applied` sees the pending
change and opens directory config first. One extra keystroke; no side door.

v0.1.9 does not add a second path. The settings and help submenus write only
preferences (through `save_default`) or nothing at all; neither touches routing.
v0.2.0's clone-mode submenu is the same: it writes only the `default_clone_mode`
preference (through `save_default`) or nothing, and never touches routing.
v0.2.1's verification-cache submenu is the same: it writes only the three cache
preferences (through `save_default`) or nothing, and never touches routing. The
verification record it writes lives inside each repo's `.git/`, not in the config
file, so it is not a routing write either. v0.2.5's summary directory screen is
part of directory config and commits through the same `finalize_routing` point;
the retry state file is separate local state (0600) outside the config file and
never a routing write.

<a id="dashboard"></a>
## Startup dashboard

Printed once before the first menu, all local-only (zero network calls):

Hosts — supported hosts, creator-listing support (ModelScope = UNSUPPORTED),
npm/PyPI shown as PLANNED.

Tool check — per tool: version or MISSING, what it unlocks, the exact
install command for anything missing.

Directories — script location, built-in and default roots, every host slot,
log mode, summary mode, config path, config status, run-option defaults status,
archive/log/summary paths (and summary mirrors when independent summary routing
adds them), the per-repo verification record path, free space, marker status.

The hosts and tools panels are probed once and cached, labelled "overview
snapshot checked at HH:MM:SS". The directories panel always renders live.

Since v0.1.6 the overview is on demand, not on every screen (#59). It printed
above every menu before, which cost about 75 lines — roughly three screens of
scroll before the options were reachable, worse with nested submenus. Now it
prints once at startup (it is the mandatory tool gate's evidence) and then in
[Diagnostics](#diagnostics). Every menu instead carries one live context line:

```
  roots: default ~/Downloads/passiveclone | slots 1 | log default | summary follow-log | clone archive | cache ON   [saved]
```

so the state that must agree with the markers is never invisible. The `cache`
field is new in v0.2.1 (#80) and `summary` is new in v0.2.5 (#48). Free space and
marker status are one keystroke away at `[5]` → `[1]`.

Tables use ASCII `+ - |`. Emoji appear in titles, prompts and verdicts only —
never inside a table cell.

<a id="tools"></a>
## Tools

Mandatory for the cloner. Missing tools mean warn + install hints + refuse
(exit 3) before any download, never a wasted partial run.

| Tool|Unlocks|
| ---|---|
| git|everything|
| git-lfs|LFS bytes + lfs fsck|
| git-xet|Hugging Face Xet repos|
| one of hf / huggingface-cli / uvx / python3 + huggingface_hub|HF snapshot fallback + saved-login token|
| curl or python3|creator listing, API calls, JSON|

Verification needs zero extra installs: `fsck` ships inside git, `lfs fsck`
inside git-lfs. Each check is a per-run choice, not an install. `realpath`, `df`,
`du`, `stat`, `flock`, `cksum`, and a SHA-256 tool (`sha256sum`, `shasum`, or
`openssl`) are optional; overview cells say `unknown` when unreadable, drive
labels need GNU `stat`, both the concurrency lock and the config write lock need
`flock` (util-linux), and the verification cache needs `cksum` to fingerprint a
repo — without it every enabled check runs fresh (fail-closed, never a false
reuse, v0.2.1 #80). Without a SHA-256 tool, the worktree hash tier reports
UNKNOWN (never a pass) and the HF stale-payload refresh says same-size content
could not be compared; both are never cached. `python3` helpers run with `-I`
isolation, and `curl`/`python3` API transports follow the same safety policy.

The tool gate runs at startup and again whenever you refresh the overview in
diagnostics. Since v0.2.5 it is **side-effect-free**: it never writes global git
config; LFS/Xet filters are registered per repository for the git commands that
need them. The clone mode does not change the gate — it runs before the mode is
ever used. The conditional `git-xet` gate (requiring git-xet only when an Xet
repo is listed) remains deferred; see [Planned features](#planned).

`gh` (the GitHub CLI) is not required. Since v0.1.9 it is one of the ways a
saved GitHub login is discovered, but `GH_TOKEN` in the environment works
without it. See [Help](#help) and [Authentication](#auth).

<a id="directories"></a>
## Directories

```
<root>/                              download root (default or a host slot)
├── .passiveclone-archive            ROOT marker — authoritative identity
├── .passiveclone.lock               per-root concurrency lock
├── .log/passiveclone-<runid>.log    verbose per-run log
├── .summary/summary-<runid>.txt     per-run summary (batch 1)
└── repo/                            archives
    └── .passiveclone-archive        repo marker — legacy recognition + rescue
```

`runid` = `YYYYmmdd-HHMMSS-<pid>`, shared by log and summary so they correlate.
A second batch in the same run writes `summary-<runid>-batch2.txt` (and so on) so
it never overwrites the first batch's summary; the stale `report_written` flag
was fixed in v0.2.5 (#85) so batch 2+ and interrupt summaries always write.

Summary routing can place `.summary/` elsewhere: `summary_mode=follow-log`
(default) follows log destinations, `default` keeps `.summary` in every download
root, `single` writes under `<summary_dir>/.summary`, and `perslot` uses each
slot's `slotN_summarydir` (falling back to its root). Summaries are mirrored
identically to every summary destination. Log and summary routing are
independent since v0.2.5 (#48).

Retry state lives beside the config: `~/.config/passiveclone/retry-urls` (or
`$XDG_CONFIG_HOME/passiveclone/retry-urls`), mode 0600, raw retryable source URLs
only, rewritten/removed after a retry batch. It is not inside any download root
and not part of the tool's script directory.

The root marker lives outside the deletable `repo/`, so wiping `repo/` (or
`.log/`, or `.summary/`, or the whole root) is healed at the identical path on the
next run. Both markers are existence-only proofs; contents are informational and
never parsed or sourced.

Each archive also carries a verification record inside its own `.git/`
(`<repo>/.git/.passiveclone-verification`, new in v0.2.1 #80). It is not a tracked
file and not at the root: it lives with the object database, so deleting the repo
deletes the record and the next clone is fully checked. A root-level ledger was
rejected because it would survive a `repo/` wipe and a re-clone landing the same
HEAD would claim "verified" about unchecked bytes. See
[Verification cache](#verify-cache).

Nothing is created until the directory config is applied. The log starts in the
run's temp directory and is moved (and mirrored) on confirmation, with every
earlier line preserved. Confirming the same routing again re-attaches the log
where it already is. Nothing is ever written next to the script. A run that ends
before a choice keeps its log and summary in `~/.local/state/passiveclone/`
(`$XDG_STATE_HOME` honoured). Both files are written on every exit and kept
forever. If the chosen summary destination becomes unwritable, the summary is
relocated to the state directory and the relocation is announced (#44).

<a id="configuration"></a>
## Configuration

`~/.config/passiveclone/config` (or `$XDG_CONFIG_HOME/passiveclone/config`).
Parsed against a whitelist and never sourced, so a typo or a hostile line
cannot execute. Unknown keys are reported and ignored. Written atomically: a
mode-0600 same-directory `mktemp` file (`.config.tmp.XXXXXXXX`), then `mv -fT`;
temp files are cleaned on failure. Since v0.2.2 the config path and its lock path
are refused if they are symlinks or non-regular files, rechecked after lock
acquisition and again immediately before install; the atomic install preserves
the single apply point.

Two key families, two write timings — each label says which:

| Family|Keys|Written|
| ---|---|---|
| routing (paths)|download_dir, slotN_dir, slotN_hosts, slotN_logdir, slotN_summarydir, log_mode, log_dir, summary_mode, summary_dir|only at [Enter] on a directory screen, after every directory check passes|
| preferences|default_<option>|the moment you choose "and SAVE as default"|

A path can fail a check, so its write is deferred. A preference cannot fail a
check, so there is nothing to defer for — it is written immediately and the label
says so. A preference save copies the routing lines verbatim from disk; it
never writes an unvalidated path (the lesson of #29). Since v0.1.6 there is only
one routing write path, so there is no second door to guard (#54).

```text
# passiveclone configuration (machine-local state, not part of the script)
# written by passiveclone build <build> at <timestamp>
# you never need to edit this file by hand: every key is set from the menus
# a save regenerates the whole file; comments and unknown keys are not preserved
# routing keys are written ONLY by the directory config menu, after every directory check passes
# default_* keys are run-option preferences, written the moment you save them
# download_dir : root for every host not assigned to a slot
# slotN_dir    : root for slot N (1-10)
# slotN_hosts  : comma-separated hosts assigned to slot N
# slotN_logdir : optional log directory for slot N (perslot mode)
# slotN_summarydir : optional summary directory for slot N (perslot mode)
# log_mode     : default | single | perslot
# log_dir      : custom log directory when log_mode=single
# summary_mode : follow-log | default | single | perslot
# summary_dir  : custom summary base directory when summary_mode=single
# default_<option> : true|false saved default for a run option
# default_clone_mode : archive | standard | shallow saved clone mode
# default_verify_cache : true|false verification cache (reuse unchanged records)
# default_cache_expiry : indefinite | <n>d|h|m|s record age limit
# default_cache_runs : integer reuse-count limit (0 = no limit)
download_dir=/absolute/path
slot1_dir=/absolute/path
slot1_hosts=huggingface.co,modelscope.cn
log_mode=default
summary_mode=follow-log
default_fsck=true
default_lfs_fsck=false
default_submodule_fsck=true
default_remote_head=true
default_worktree_hash=true
default_submodules=true
default_hf_pr_refs=true
default_github_pull_refs=false
default_gitlab_mr_refs=true
default_exit_after_batch=true
default_clone_mode=archive
default_verify_cache=true
default_cache_expiry=indefinite
default_cache_runs=0
```

The fourteen preference keys, in save order, are `default_fsck`,
`default_lfs_fsck`, `default_submodule_fsck`, `default_remote_head`,
`default_submodules`, `default_hf_pr_refs`, `default_github_pull_refs`,
`default_gitlab_mr_refs`, `default_exit_after_batch`, `default_clone_mode`,
`default_verify_cache`, `default_cache_expiry`, `default_cache_runs`, and
`default_worktree_hash`. The boolean keys are the first eight plus
`default_exit_after_batch`, `default_verify_cache`, and `default_worktree_hash`:
values are `true` or `false`, anything else is ignored with a warning and the
built-in value is used. `default_clone_mode` is string-valued
(`archive|standard|shallow`), `default_cache_expiry` is `indefinite` or
`<n>d|h|m|s`, and `default_cache_runs` is a non-negative integer — each with its
own validation branch. A missing key means built-in, so an older config loads
unchanged.

Summary routing is written by the routing save path: `summary_mode` is always
emitted (`follow-log` is the built-in default), `summary_dir` only when set, and
`slotN_summarydir` per set slot. `follow-log` preserves the legacy destination
for existing users; the other modes decouple the summary from log routing
(#48, new in v0.2.5).

`default_worktree_hash` is new in v0.2.5 (boolean, built-in `true`) and is the
fourteenth preference. It controls whether the fifth verification check
(worktree hash) runs; it is toggled at verification checks `[9]` and saved at
`[8]` together with the other four checks. Because a missing key means
built-in, an older config loads unchanged and starts with the worktree hash
check ON.

`default_exit_after_batch` is new in v0.1.9 (#67) and was the only key v0.1.9
added. Its built-in is `true` — passiveclone exits after a batch with the batch
verdict. Set it to `false` to return to the hub main menu after a batch, as
v0.1.5–v0.1.8 did. It is changed at hub `[6]` settings. Because a missing key means
built-in, an existing config needs no migration: it simply picks up the new
default.

`default_clone_mode` is new in v0.2.0 (#79) and is the only key that release
added. It is the first string-valued preference: `archive`, `standard` or
`shallow`, built-in `archive`. Because it is not boolean it needs its own
validation branch in `load_config` (a bad value is ignored with a warning and the
built-in `archive` is used) and a wider display column in the defaults view
(`standard` is eight characters). It is changed at hub `[8]` clone mode or review
`[9]`. Because a missing key means built-in, an existing config needs no
migration: it simply picks up archive mode, which is byte-for-byte the previous
download behaviour.

`default_verify_cache`, `default_cache_expiry` and `default_cache_runs` are new in
v0.2.1 (#80) and are the only keys this release adds. `default_verify_cache`
(boolean, built-in `true`) turns the verification cache on or off.
`default_cache_expiry` (`indefinite` | `<n>d|h|m|s`, built-in `indefinite`) bounds
how old a record may be and still be reused; `indefinite` is loudly labelled
because a record that never expires by age can be reused forever.
`default_cache_runs` (integer, built-in `0` = no limit) bounds how many times one
record may be reused. Each has its own validation branch in `load_config`; a bad
value is ignored with a warning and the built-in is used. The defaults view column
widens again to fit `indefinite` (ten characters). They are changed at verification
checks `[2]` → `[7]` verification cache. Because a missing key means built-in, an
existing config needs no migration: it simply picks up cache ON, indefinite, no
reuse limit — and the first run still checks everything because no records exist
yet.

v0.1.6 and v0.1.7 renamed menu/log labels only — no key changed. v0.1.8 changed no
code at all, so neither keys nor labels moved.

Since v0.1.9 the host list in `slotN_hosts` is normalized on load as well as on
entry: lowercased, spaces removed, empty entries dropped, duplicates collapsed
(#73). A hand-written `GitHub.com` used to load verbatim and then never match
`github.com`, so routing silently fell back to the default while the screen showed
a path the code did not use.

Up to 10 slots. A slot needs both `_dir` and `_hosts` to load. Paths are
canonicalized on load and before every save, so `/x` and `/x/` are one root.

Concurrent instances: preference writes take a brief `flock` on
`~/.config/passiveclone/.config.lock` around read-modify-write, so a second
instance saving a default cannot erase the first one's. The lock path is
refused if it is a symlink or non-regular file (checked before and after open).
Without `flock` the write proceeds unlocked and says so.

You never need to touch this file:

- directory config `[8]` shows it (path, numbered contents, key legend);
- download directory `[5]` resets download directories;
- log directory `[4]` resets the log location only;
- summary directory `[5]` resets summary routing to `follow-log` (log `[4]` no
  longer moves summaries);
- directory config `[9]` views and resets run-option defaults;
- hub `[8]` clone mode sets the fetch scope (archive / standard / shallow);
- verification checks `[2]` → `[7]` verification cache sets the cache, expiry and
  reuse limit; `[9]` toggles the worktree hash check (saved by `[8]` with the
  other checks);
- diagnostics `[3]` explains a refused save and re-checks it live.

It is machine-local state: never part of the script, never tracked in git, never
shared. Do not sync it between machines. A per-root config file is parked (#51):
the config is what tells the tool where the roots are, so a per-root file has a
bootstrap problem, and a fan-out run's ownership of it is unresolved.
<a id="guards"></a>
## Guards (all fail-closed, all before any path is built)

Absolute paths only; `..` and `.` components refused; `/`, `$HOME` and system
paths refused (`/run/media/*` allowed); depth ≥ 3 components required.

Mount-point-scoped never-create (hardened v0.2.5, #26): under `/media`, `/mnt`,
`/run/media` the mount point is derived and tested — `/run/media/<user>/<label>`,
`/media/<label>`, `/mnt/<label>`. A missing label (for example `/run/media/<user>`
alone) is refused as not a drive. Mountedness is **proven**, not inferred from the
directory's existence: `/proc/self/mountinfo` is checked first, then `findmnt
--mountpoint`, then `mount`; if no proof is available the target is refused
fail-closed. A proven mount point with a missing subfolder → create the subfolder;
missing or unproven mount point → refuse. passiveclone never creates a mount
point.

Ownership + writability: the target (or its nearest existing parent) must
be owned by you (`-O`) and writable (`-w`) before any heal or create.

Recognition tiers: root marker → ours, heal; repo marker → ours, re-stamp
root; empty → adopt + stamp; missing → create if the mount check passes;
passiveclone-named logs but no marker → inferred, refuse with guidance;
non-empty with none of the above → refuse.

A directory inside a git worktree produces a warning, not a refusal.

Target exists but is not a directory → refused. Repo path containing `..` or a
leading `/` → refused before joining.

Category levels (v0.1.9, #66): each level of a `[a/b]` header or typed
category must be non-empty and match `A–Z a–z 0–9 _ -`; `.` / `..` levels, empty
levels (`a//b`, `/a`, `a/`), more than 4 levels and more than 64 characters total
are refused. One function owns the rule, so the prompt and the file parser
cannot disagree.

Resolved target containment (v0.1.9 #66; physical resolution v0.2.5 #97): the
escapes-root check is no longer a prefix test alone. It refuses an empty root,
requires the `$root/repo/` prefix, walks the remaining components refusing `..`,
`.` or empty, and since v0.2.5 resolves the target's physical path (available
ancestors through symlinks) and requires it to stay inside the canonical repo
root. A prefix test passes `$root/repo/../../…`; a symlink pointing outside the
root is refused too, as is a non-regular target. It shipped in the same commit as
the category loosening it protects; physical resolution closed the remaining
symlink gap.

A non-empty repo folder with no readable git history opens the husk menu.

Batch-time liveness (#42): validating a root once at routing is not a lifetime
guarantee. Before every target the root is re-checked (exists, is a directory,
writable, the mount point still proven mounted, same device as recorded at
apply). A root that vanished, unmounted, became unwritable or changed device
stops the batch; the remaining targets are NOT-ATTEMPTED, never BAD, and an
interrupt marks every queued target NOT-ATTEMPTED (#98).

Persistence is guarded too: a routing that fails any check is never written, and
since v0.1.6 nothing is applied at all until `finalize_routing` runs, so there is
no partially-applied state to roll back. A preference save never touches routing.
There is no override.

The verification cache is fail-closed too (v0.2.1, #80; hardened in v0.2.2): reuse
is refused whenever anything is in doubt — no record, a malformed or unreadable
record, an unknown format version, a missing required key, a zero/future date, a
fingerprint mismatch, anything fetched, repair work this run, a changed device or
clone mode, a prior non-OK or SKIPPED verdict, a tripped limit, cache off, or
force-full. A non-OK run or a failed record write invalidates any stale existing
record, and a check that returned OK without proof is recorded SKIPPED and never
reused. The record lives inside the repo's `.git/`, so it can never outlive the
bytes it describes or become a tracked file; writes use a same-directory temp
file and atomic install. See [Verification cache](#verify-cache).

Security and transport guards (v0.2.2; hardened v0.2.5): tokens travel from
exported environment variables to a per-run git credential helper, never in URLs,
argv or `.git/config`; `origin` stays clean and a dirty URL is still scrubbed on
interrupt/exit. Known hosts force HTTPS; custom-host plaintext HTTP is refused
when a token is configured, and non-HTTPS API requests never send auth headers.
URL authorities are parsed strictly since v0.2.5: embedded credentials, brackets
or IPv6, control characters/whitespace/backslash, empty or malformed host labels,
multiple colons and non-numeric/out-of-range ports are refused; a single numeric
port in 1–65535 is canonicalized without leading zeros, known hosts are
lower-cased, and default ports are omitted. Token diagnostics name the source and
length only — never a prefix. API pagination refuses non-HTTPS, cross-host,
credentialed or control-character next URLs; partial listings, malformed JSON,
truncated/capped listings and the 200-page cap return UNKNOWN. All Python helpers
run in isolated mode (`python3 -I`) so the current directory cannot shadow
modules, and the curl/python3 transports follow the same header/pagination/error
policy. Every log line, section, prompt answer and displayed URL passes central
redaction (`redact_line`/`redact_secrets`/`redact_one`), including long signed
5xx URLs, which are summarised as a readable `HTTP <status> failure: <filename>
(signed URL summarised)` line. Config, lock and retry-state paths refuse
symlinks/non-regular files and writes stage beside their target with mode 0600
where applicable. The tool gate is side-effect-free: LFS/Xet filters are
registered per repository, never in global git config.

Interrupt: the partial is left on disk, announced, exit 130. Nothing is ever
auto-deleted — deletion happens only when you explicitly elect it at the husk
menu, or when a stale binary is removed to be re-materialized at the current
version (#70).

<a id="worktree"></a>
## When the directory sits inside a git worktree

passiveclone does not care where the script lives. What it cares about is a git
worktree: archives inside one make `git status` walk terabytes and risk
`git add -A` staging your model collection. `git rev-parse --show-toplevel` is
asked at the nearest existing directory. If it answers, the worktree is named,
the cost is stated, and the run proceeds. If it does not answer, nothing is printed.

<a id="refused"></a>
## When a directory is refused

A non-empty unrecognised directory is refused with up to three alternative
directories derived from the path you tried — a sibling `<path>-archive`, a child
`<path>/passiveclone`, a parent-level `passiveclone-archive`, and the built-in
default — each re-checked against the same guards. Each carries a drive label
(`same drive` / `DIFFERENT drive`) from comparing device numbers. For a missing
path on removable media whose mount point exists, the exact
`mkdir -p -- '<path>'` command is printed as advice. Guard, alternatives and
advice share one mount-point derivation. Diagnostics `[3]` re-prints the whole
refusal on demand and re-runs the checks live.

<a id="inferred"></a>
## Inferred-directory guidance

If a directory is non-empty, carries no marker, but holds passiveclone-named
log/summary files, that is strong evidence it was yours — yet not proof.
passiveclone refuses to auto-adopt and prints two deliberate remedies: (a) if it
really is yours, `touch '<dir>/.passiveclone-archive'` and rerun; (b) if unsure,
move the contents aside or empty it yourself. A marker is existence-only, so a
fresh marker at the same path is fully equivalent to a deleted one.

<a id="husk"></a>
## The husk menu

A crash can leave a repo folder with files but no readable git history:

`[1]` rename it aside to `<name>.broken-<timestamp>` (v0.2.5 appends `-1`, `-2`, …
if that name already exists, so nothing is overwritten; #96), then fresh clone
`[2]` DELETE this whole repo folder (files + `.git`), then fresh clone
`[3]` keep the files and re-attach (`git init` + fetch + force-reset)
`[Enter]` skip this repo (report BAD, touch nothing)

This is the one controlled exception to "never auto-delete": deletion only happens
when you explicitly choose `[2]`, for that one repo, announced in the log. It has
no save-as-default option and never will (#35).

Since v0.1.9 the husk menu is also reachable within the same run after a
failed clone (#71). A clone that fails on the network leaves a partial folder;
the retry now inspects it instead of blindly cloning again. A readable partial
repo switches to the update path; a non-repo husk stops as NETWORK-SKIP and tells
you to rerun for this menu. Before that, the retry hit
`destination path already exists and is not an empty directory` and the generic
classifier called it BAD — a wifi blip recorded as a dead repo.

Re-attach (`[3]`) creates a fresh `.git/`, so no verification record exists yet
and the re-attached repo is fully checked on its next verification (v0.2.1, #80).
A rename-aside or delete likewise leaves no record behind: the record dies with
the `.git/` it lived in.

<a id="lock"></a>
## Concurrency lock

Each download root carries a kernel advisory lock (`.passiveclone.lock`, held via
`flock`). The first instance owns it; a second is notified (owner PID) and
offered: `[Enter]` wait / take turns, `[1]` choose another directory, `[2]` quit
now. The first instance is never interrupted. The kernel releases the lock on
exit, Ctrl+C, SIGKILL or power loss — no stale locks. Disjoint roots never contend,
and one directory typed two ways is still one root. Needs `flock` (util-linux).

Since v0.2.2 multiple roots are acquired in sorted order, a contention failure
releases every lock already taken, and the wait path resumes full acquisition of
all roots rather than stopping at the contended one; `finalize_routing` releases
locks on every failure path. Lock paths that are symlinks or non-regular files are
refused (checked before and after open). On acquisition, stale lock metadata is
truncated through the lock fd before the new pid/start/runid lines are written, so
the file never accumulates an old tail.

The lock is acquired when the directory config is applied (`[Enter]` on any
directory screen) and held to exit, including while idling at the hub before and
after a batch (#52, a stated known limit). Re-acquiring an already-held root lock
is idempotent, which is what makes `[Enter]` safe to press repeatedly.
Since v0.2.3 `release_root_lock` captures its fd on its own line, so releasing a
lock no longer depends on the caller's `root` variable (#82).

Since v0.1.9 exit-after-batch is the default (#67), so a finished run releases the
lock immediately instead of holding it while you idle at the hub. Choosing
settings → continue restores the old behaviour and the old #52 window with it.

The config file has its own short-lived lock for preference writes; see
[Configuration](#configuration). The per-repo verification record (v0.2.1, #80) is
written under the same root lock, so two instances never write one repo's record
at the same moment.

Do not confuse passiveclone's root lock with a git `index.lock` inside a repo.
A stale `.git/index.lock` left by a crashed run is a different thing (#61); since
v0.2.5 `classify_failure` names it `RECOVERABLE LOCAL STATE (not corruption)`,
reports ENV-FAIL and prints the exact `pgrep` + targeted `rm` remedy. It is
documented in the [Error dictionary](#errors), and passiveclone never
auto-deletes it.

<a id="layout"></a>
## Layout

```
<root>/repo/[<category>/[<subfolder>/]]<host>/<owner>/<repo>/
```

No category → that level is skipped entirely. Since v0.1.9 a category may contain
`/`, so `[models/q4]` produces `repo/models/q4/<host>/<owner>/<repo>/` — up to
4 levels (#66). Host folders: lowercase; `www.` is stripped only for known hosts
(`github.com`, `huggingface.co`, `gitlab.com`, `codeberg.org`, `bitbucket.org`,
`modelscope.cn`), so a custom `www.example.test` stays distinct from
`example.test`; port mapped to `_` (`localhost_3000`), `modelscope.ai` →
`modelscope.cn`, `hf.co` → `huggingface.co`. The same known-host canonicalization
is used by the URL builder and credential helper. HF `datasets/` / `spaces/` and
ModelScope `models/` / `datasets/` keep their prefix so same-named repos never
collide. Clone-URL building and folder building are separate functions —
ModelScope proves why: `models/O/N` clones from
`https://www.modelscope.cn/O/N.git` but is filed under `modelscope.cn/models/O/N`.

<a id="lists"></a>
## List format and categories

One parser for paste mode and `.txt` files:

```
[models]
https://huggingface.co/<owner>/<model>
[models/q4]
https://huggingface.co/<owner>/<model>
[engines]
https://github.com/<owner>/<repo>
# comment, dead link, do-not-download — pure comment, ignored
```

`[category]` applies until the next header; duplicate headers merge. `#` lines are
pure comments. Blank lines ignored in files; an empty line ends paste mode.

Category rules: 1–64 characters total; `/` separates up to 4 levels; each
level must be non-empty and use `A–Z a–z 0–9 _ -` only. Spaces become `_`
(logged). Empty levels (`a//b`, `/a`, `a/`), `.` or `..` levels, dots and any other
character are refused — refusing is the fail-closed choice, so an empty level is
never silently collapsed. An invalid header refuses the whole file before any
download, listing every offending line number. List files are read-only.

⚠️ Renaming a category re-downloads the repo. passiveclone has no category
auto-relocation (it is parked; srcdl's folder-follows-map was deliberately
dropped). Editing `[models]` to `[models/q4]` orphans the existing copy and
downloads it again at the new path. On a multi-hundred-GB or 1.1 TB repo that is
hours of bandwidth. The typed prompt says so before you type, and this section
repeats it.

Nested categories loosen a rule the [LEGACY alpha](#legacy-alpha) section
records as deliberately tightened from srcdl. It is a deliberate partial
loosening — `/` is now a separator — while the per-level character class is
unchanged, and it shipped together with the hardened containment guard.

<a id="help"></a>
## Help — logging in and getting a token

Hub `[7]` opens the help submenu; `[1]` (or `[Enter]`) opens the token tutorial.
The same text is printed in the tool, so you never have to leave it to find this
(#77).

passiveclone never asks for a password or a token. You log in once, outside
passiveclone, and it discovers the saved login on the next run. The
AUTHENTICATION section at startup names the source it found and the length —
never the value and never a token prefix (prefix output was removed in v0.2.5
#90).

| Host|Log in / get a token|Discovered automatically|
| ---|---|---|
| GitHub|`gh auth login`|yes — `gh auth token`, then `~/.config/gh/hosts.yml`|
| GitHub (no gh CLI)|create a personal access token, then `export GH_TOKEN=<token>`|yes (env)|
| Hugging Face|`uvx hf auth login`|yes — library `get_token()`, token files, `stored_tokens`|
| Hugging Face (env)|`export HF_TOKEN=<token>`|yes (env)|
| GitLab|`export GITLAB_TOKEN=<token with read_repository>`|env only|
| Codeberg / Gitea / Forgejo|`export CODEBERG_TOKEN=<access token>` (Settings → Applications)|env only|
| Bitbucket|`export BITBUCKET_TOKEN=<repository access token or app password>`|env only|
| Self-hosted|`export SELF_HOSTED_DOMAIN=<host> SELF_HOSTED_TYPE=gitea\|forgejo\|gitlab SELF_HOSTED_TOKEN=<token>`|env only|

`gh auth token` prints the token gh saved — useful proof that the login exists.
Gated Hugging Face models additionally need the licence accepted on the model
page in your browser; a token alone is not enough.

How to check it worked:

Startup AUTHENTICATION names the source and length only (no prefix since v0.2.5).
GitHub: paste your own profile URL; the log prints
`GitHub authenticated as: <login>`.
Hugging Face: startup prints `HF token verified: authenticated as <name>`.
Definitive test: a private repo clones. Anonymously it is refused (404/401).

Before v0.1.9 GitHub read `GH_TOKEN` only, so a `gh auth login` login was invisible
and GitHub ran anonymously (#76). Teaching the command and implementing the
discovery shipped in the same release, because a tutorial that names a command the
code ignores is a false promise. GitLab, Codeberg, Bitbucket and self-hosted are
still env-only; extending discovery to them is future work.

<a id="auth"></a>
## Authentication and private repos

Log in outside passiveclone first, or export tokens:

| Host|Login / token|Discovery|
| ---|---|---|
| GitHub|`gh auth login`|`GH_TOKEN` → `GITHUB_TOKEN` → `gh auth token` → `~/.config/gh/hosts.yml`|
| GitHub without gh|`export GH_TOKEN=<token>`|env|
| Hugging Face|`uvx hf auth login`|env → library `get_token()` → token files → `stored_tokens`|
| Hugging Face env|`export HF_TOKEN=<token>`|env|
| GitLab|`export GITLAB_TOKEN=<token with read_repository>`|env|
| Codeberg / Gitea / Forgejo|`export CODEBERG_TOKEN=<access token>`|env|
| Bitbucket|`export BITBUCKET_TOKEN=<repository access token or app password>`|env|
| Self-hosted|`SELF_HOSTED_DOMAIN` / `SELF_HOSTED_TYPE` / `SELF_HOSTED_TOKEN`|env|

The saved HF login is discovered automatically. The saved GitHub login is now
also discovered automatically (#76): before v0.1.9 passiveclone read only
`GH_TOKEN`, so `gh auth login` — which writes gh's own config and the system
keyring, and registers a git credential helper — was invisible. passiveclone runs
git with inherited credential helpers isolated (`credential.helper=`) and, since
v0.2.2, supplies its own per-run temporary helper (`-c credential.helper=<path>`)
only for configured tokens; `GIT_TERMINAL_PROMPT=0` stays set. It never borrows
an unknown system helper. The discovery chain asks the gh CLI for the active
token, which reads the keyring for you.

URLs with embedded `user:pass@` credentials are rejected. Tokens travel via
exported environment variables and the per-run credential helper, never in
URLs, git argv or `.git/config`; helper creation failure fails closed for
authenticated hosts. Every captured command stream passes the redaction filter
before it reaches the terminal or the log. Since v0.1.9 prompt answers and
displayed URLs also pass redaction, so a pasted credential URL is not logged
verbatim before rejection, nor printed in the pre-flight table or the summary
(#69).

`origin` is kept on the clean URL (no token at rest); the dirty-URL scrub still
runs after a repo and on interrupt/EXIT as defence in depth. Known hosts force
HTTPS; custom hosts refuse plaintext `http://` when a token is configured, and
non-HTTPS API calls never send auth headers. A token is verified once at startup
(whoami); only its source and length are logged — no value and no prefix.
URLs are parsed with the strict authority rules (malformed authority,
embedded credentials, IPv6 brackets, control/whitespace/backslash, invalid
host labels, non-numeric/out-of-range ports refused), and every displayed URL
passes `redact_one`. Prompt answers and log lines pass the central redaction
choke point (`redact_line`/`redact_secrets`); `python3` helpers run with `-I`.

Gated / approval-pending / 401 / 404 get a specific diagnosis, the exact fix
hint, and zero retries.

<a id="creators"></a>
## Creator expansion

One path segment after a known host = a profile. Expanded before any download,
with per-creator counts on the review screen. Includes every repo your token can
access (public + private), forks and archived repos included.

| Host|Listing|
| ---|---|
| GitHub [[1]](https://github.com)|users → orgs API, paginated; the token owner's own private repos via the authenticated user endpoint|
| Hugging Face [[1]](https://huggingface.co)|bare profile = models + datasets + spaces; `datasets/<o>` / `spaces/<o>` = that type only; cursor paging|
| GitLab [[1]](https://gitlab.com)|user projects → groups incl. subgroups; token owner via membership listing|
| Codeberg / Gitea / Forgejo [[1]](https://codeberg.org) [[2]](https://gitea.io) [[3]](https://forgejo.org)|users → orgs API|
| Bitbucket [[1]](https://bitbucket.org)|repositories API, follows `next` pages|
| ModelScope [[1]](https://modelscope.ai) [[2]](https://modelscope.cn)|UNSUPPORTED — honest note, never a guess|
| Custom hosts|Gitea shape, then GitLab shape, else UNSUPPORTED|

Hard page cap (~200); order-preserving dedupe; an HTTP 200 empty list is reported
as a proven empty listing. Since v0.2.2 pagination follows `next`/cursor URLs only
when they are absolute HTTPS on the expected host with the default port and no
embedded credentials, whitespace or control characters; a partial page failure,
repeated cursor, malformed JSON, control character in a parsed field, or hitting
the 200-page cap returns UNKNOWN instead of a silent partial success. Since v0.2.5
creator pagination truncation is reported as UNKNOWN/incomplete (#91), all Python
API helpers run with `python3 -I` isolation so a module in the current directory
cannot shadow them (#94), and curl/python3 API transport paths apply the same
safe URL/header/pagination/error policy (#100). Children inherit the line's
category. Known limit: collaborator repos on other accounts are not swept in.

Since v0.1.9 a `gh auth login` login reaches this path too (#76): the token is
discovered and exported before expansion runs, so listing your own profile now
includes your private repos without exporting anything by hand.

<a id="preflight"></a>
## Pre-flight

Parse everything → expand creators → dedupe → probe each unique explicit repo
with `git ls-remote` (transfers nothing) → report → if problems were found, one
gate: continue with the viable links, or quit. Proven not-found = DEAD, skipped.
GitHub and GitLab answer 401/403 for repos that do not exist as well, so a refusal
is reported as DEAD or NO ACCESS. A probe network error is UNKNOWN and the clone
is still attempted; a probe local-I/O error is ENV-FAIL, not a dead link. The
continue gate is consent, never a saved default.

Since v0.1.9 the URL column of the pre-flight report passes the redaction filter,
so a rejected credential URL is not printed with its secret intact (#69).

<a id="hosts"></a>
## Supported hosts

GitHub, Hugging Face (LFS + Xet + pinned snapshot fallback), GitLab, Codeberg,
Bitbucket, ModelScope, self-hosted (Gitea/Forgejo/GitLab), and any other git
service. `ssh://` and `git://` are refused. Since v0.2.2 known hosts (GitHub,
Hugging Face, GitLab, Codeberg, Bitbucket, ModelScope) upgrade `http://` to HTTPS
and canonicalize known `www.` aliases; custom hosts preserve anonymous `http://`
but refuse it when a token is configured. Default branches are always discovered.
npm/PyPI: parked.

<a id="verification"></a>
## Verification

Five independent checks, all ON by default, each toggleable per run and each
savable as a default:

| Check|Runs|Proves|Cost|
| ---|---|---|---|
| git fsck|`git fsck --no-dangling --full` plus existing commit-graph/MIDX verify|every object matches its own hash; existing optional metadata artifacts are valid|seconds|
| git lfs fsck|`git lfs fsck`|SHA-256 payloads match their OIDs|re-reads every stored binary|
| submodule fsck|fsck per initialised submodule, recursive|gitlink objects|scales with submodule count|
| live remote HEAD|one `ls-remote`|HEAD is a commit that exists upstream|one round-trip|
| worktree hash|hash every checkout file, LFS SHA-256+size, symlink targets|checkout bytes match index blobs / LFS pointers|hashes every checkout file; never cached|

Never toggleable: the pointer truth scan, and the local metadata assertions —
shallow state, HEAD resolvable, commit count non-zero, plus the HF crucial-file
completeness check for Hugging Face model repos. Those are free, and they are
where a SHALLOW archive is caught in archive/standard mode. Since v0.2.0 the
shallow assertion is mode-aware: a shallow repository is expected in shallow
mode (the chosen depth 1), BAD in archive/standard mode, and an unreadable shallow
state is still UNKNOWN. Only the network comparison is optional.

The label is derived: `full (5/5)`, `quick (0/5)`, `custom (n/5)`. It is never
stored, so the five flags are the single source of truth. The fifth check is
toggled by `[9]` in `ask_verify`; `[1]`–`[8]` keep their previous meanings and
`[8]` saves all five. `default_worktree_hash` (boolean, built-in `true`) is the
fourteenth savable preference.

Mode-scoped claim (v0.2.0, #79). The verification header prints the clone
mode (`🧪 VERIFICATION (<label>, clone mode: <mode>)`), the metadata line names
it, and an OK item in standard/shallow mode gets a scoped reason
(`… mode scope; not a full-history archive`) instead of a bare "verified
complete". Materialization and the pointer scan run in every mode — what the mode
changes is what is fetched, not whether truth is proven. A shallow-mode OK is
never read as a full archive.

Verification cache (v0.2.1, #80; hardened v0.2.2; format 2 in v0.2.5). An
unchanged repo can reuse its last successful record for the three expensive
checks instead of re-hashing, and says CACHED VERIFICATION — a narrowed claim
("these exact bytes passed this check on that date"), never a fresh proof. The
always-on checks — the pointer truth scan, the **worktree hash tier**, the HF
stale-payload check, the HF crucial-file check, the HEAD/commit-count/shallow
assertions, the metadata and the live remote HEAD comparison — are never cached.
Cache format 2 adds `artifact_fp`, the fingerprints of existing commit-graph and
multi-pack-index artifacts, to the fsck key; an old format-1 record is refused
and the checks run fresh. Reuse is refused whenever anything is in doubt (no
record, a malformed/unreadable record, an unknown format version, a missing
required key, a zero or future date, a fingerprint mismatch, anything fetched
into that check's scope, repair work this run, a changed device or clone mode, a
prior non-OK or SKIPPED verdict, a tripped age or reuse-count limit, cache off,
or force-full this run), and a reused check's date never refreshes. A non-OK run
or a failed record write removes a stale existing record, and a check that
returned OK without proof is recorded SKIPPED and never reused. See
[Verification cache](#verify-cache).

Why split them. On a real 951 GB archive, `git fsck` took 1 second and
`git lfs fsck` took 49 minutes. Under the old binary switch, escaping the
49-minute check meant throwing away the 1-second one too (#36).

The HF stale-payload refresh (v0.1.9, #70; SHA-256 proof v0.2.5). Splitting the
checks made turning off the expensive one safe for history — but not, it turned
out, for HF updates. `reset --mixed` deliberately leaves already-downloaded
binaries alone. If upstream changed a binary, the worktree keeps the old real
bytes, and the pointer scan asks only "is this still a stub?" — old real bytes
answer "no" and pass. With `lfs fsck` off, that was a stale archive reported
complete.

So HF updates compare each LFS file's worktree size **and SHA-256 hash** against
the pointer in the index (`size N` and `oid sha256:<hash>`). A size mismatch
logs `stale-size` and refreshes; a same-size hash mismatch logs `stale-hash` and
refreshes; materialization then fetches the current bytes. The log is honest
when proof is unavailable: no SHA-256 tool logs `stale-payload check: SHA-256
tool unavailable; matched size for N file(s) but could NOT compare content
(same-size stale payloads may remain) - never cached`; an unreadable or
unhashable file logs `stale-content: ... content staleness is UNPROVEN for this
file`; Xet/non-pointer LFS-listed paths and absent/symlink/non-regular checkout
entries are counted and stated as skipped/absent. Only when every category is
zero does it say `stale-payload check: every LFS file matches the declared size
and SHA-256 oid`. The check is never cached (v0.2.1, #80): it runs on every HF
update regardless of any record.

Worktree hash (v0.2.5, #17). The fifth check proves the **checkout bytes**
themselves. It lists the index with `git ls-files -s -z` and the `filter`
attribute for every path with a batched `git check-attr -z --stdin filter`.
Regular tracked files are hashed with `git hash-object --no-filters`
(batched with `--stdin-paths`, with a per-file fallback that names the reason)
and compared to the index blob SHA; symlinks are checked against the index
symlink blob; gitlink entries are skipped honestly. Paths with the `lfs` filter
validate the index pointer (version line, exactly one `oid sha256:` of 64 hex
digits, exactly one `size`, optional `ext-*`), then compare the materialized
file's size and `sha256_file` hash against that pointer. A malformed pointer,
missing file, type mismatch, unmerged index entry (`stage != 0`) or hash
mismatch is BAD. Unreadable files, an unreadable index/blob, unsupported filter
attributes, malformed index entries, `git hash-object` failures and a missing
SHA-256 tool are UNKNOWN (fail closed). Xet-managed paths (by attribute or Xet
pointer blob) are counted and recorded as `SKIPPED, NOT VERIFIED` — Xet bytes
cannot be proven against a git-lfs `oid`. The check is **never cached**, even
when the cache is ON.

Commit-graph / MIDX verification (v0.2.5). The fsck step looks for the optional
`objects/info/commit-graph` and `objects/pack/multi-pack-index` artifacts using
`git rev-parse --git-path`. Absent artifacts are reported informational (`absent
(no artifact to verify; not an error)`). When present they are verified with
`git commit-graph verify` / `git multi-pack-index verify`: success is OK, a
recognisable corruption/inconsistency signature is BAD, killed/timeout or an
unrecognisable non-zero failure is UNKNOWN, and local I/O is ENV-FAIL. Their
fingerprints are folded into the fsck cache key and the format-2 record's
`artifact_fp`, so a changed artifact invalidates the cached fsck proof.

HF crucial-file completeness (v0.2.5). For Hugging Face **model** repos only
(`url_hf_type=model`), metadata verification inspects the HEAD tree and checkout:
a model config (`config.json|yaml|yml|params.json`), tokenizer files
(`tokenizer.json`, `tokenizer.model`, `vocab*`, SentencePiece/BPE/tiktoken
files, etc.), and weight files (`*.safetensors`, `*.bin`, `*.pt`, `*.pth`,
`*.gguf`, `*.msgpack`, `*.h5`, `*.onnx`, `*.ckpt`) must exist as regular,
readable checkout files. Every `*.index.json` is parsed with isolated
`python3 -I` and every shard named in its `weight_map` must exist in the HEAD
tree and as a regular, readable checkout file; a symlink counts BAD. Missing
config/tokenizer/weights, missing shards, malformed indexes or an index naming no
shards are BAD; unreadable tree/index/blob, `python3` unavailable or an
unreadable file is UNKNOWN (fail closed). Non-model HF repos and other hosts are
not subjected to this check.

Invariants: the pointer scan is never toggleable; it honours `.gitattributes`
filters via `git check-attr -z filter`, counts only paths whose filter is `lfs`
or `xet`, and fails closed toward counting a pointer when the attribute lookup
errors (v0.2.2). Forced re-smudge backs up any existing file before removal and
restores it (or leaves the backup path named) if checkout fails, so a replacement
attempt cannot destroy real bytes (v0.2.2). Up-to-date repos are still
verified (possibly via a cached record, labelled CACHED VERIFICATION); a HEAD
mismatch is UNKNOWN + rerun-to-refresh, not corruption; verification never
fetches; `git status` is not a verifier; `--connectivity-only` is never used;
Xet-managed `lfs fsck` complaints are a skipped proof, not proven corruption and
not a pass; skipped is never "verified"; submodule local I/O errors are ENV-FAIL,
not proven corruption, and an unreadable extra-ref listing fails closed (v0.2.2).
Default-branch discovery never falls back to a hardcoded `main` (v0.2.5, #83): it
tries `symbolic-ref refs/remotes/origin/HEAD`, then remote set-head, then on-disk
remote refs; an unproven default branch is reported UNKNOWN and the live remote
comparison is not attempted.

Environment honesty (#43): a local EIO / EACCES / ENOENT (or stale / read-only /
disconnected-transport) signature during fsck or lfs fsck is ENV-FAIL, not proven
corruption, and aborts without retry. `classify_local_io` runs before the network
classifier but after the access classifier, and it excludes ssh
`Permission denied (publickey/password)` so a remote auth denial is not
mislabelled. Stated limitation: the local metadata assertions still report BAD if
the disk vanishes mid-verification (they discard stderr, so there is nothing to
classify); the per-target root gate (#42) is what prevents reaching them on a
dead root.

A recoverable upstream condition is documented, not mislabelled as corruption:
`git lfs fsck` printing
`pointer: unexpectedGitObject … should have been a pointer but was not` for files
upstream committed as real blobs under an LFS attribute (#62). Since v0.2.5 this
is excused as `SKIPPED, NOT VERIFIED` only when all of the following hold: the
fsck check returned OK **fresh** (not reused from cache), the live remote HEAD
comparison is ON, a valid default branch is resolved, local HEAD is resolvable,
and a targeted `git ls-remote origin refs/heads/<branch>` on the failure path
matches local HEAD; any other error signature in the fsck output still fails
closed. Otherwise it is BAD (or NETWORK-SKIP/ENV-FAIL/UNKNOWN as classified by the
targeted proof), never a false success; do not re-download.

A stale `.git/index.lock` (`index.lock: File exists`, `Another git process`,
`unable to create …lock`) is classified since v0.2.5 as `RECOVERABLE LOCAL STATE
(not corruption)`, reported ENV-FAIL, and printed with the exact remedy: confirm
no git process is running (`pgrep -af git`), then remove ONLY that
`.git/index.lock` and rerun. passiveclone never deletes it (#61).

All five off is allowed but loud. The screen warns `ALL FIVE OFF: pointer proof
only`, `verify_item` logs it, and the summary carries a `POINTER PROOF ONLY` line
naming what was not examined. OK still means "the enabled checks passed" — it
never means "everything was proven". Each disabled check is named individually
in `SKIPPED, NOT VERIFIED`, distinct from the Xet case, which is a different
reason for the same word. A reused check is named in `CACHED VERIFICATION`,
distinct again: it ran and passed on an earlier date, so it narrows the claim in
time rather than in scope (v0.2.1, #80).

<a id="repair"></a>
## Repair guidance

fsck detects; it does not repair. When the object database or an LFS payload is
proven corrupt, passiveclone names the corrupt objects and prints exact,
safest-first options: rerun to re-fetch missing objects; move the corrupt object
store aside and re-fetch; delete a single corrupt LFS object and rerun. If
upstream is gone, keep what verifies OK — the archive is PARTIAL. Nothing is
changed automatically.

For a message that is NOT corruption — a stale git `index.lock` (#61) or an
upstream non-pointer object (#62) — follow the [Error dictionary](#errors)
instead; do not re-download or move the object store. Since v0.2.5 both are
classified in the output: #61 prints `RECOVERABLE LOCAL STATE (not corruption)`
with the exact remedy (ENV-FAIL, nothing auto-deleted), and #62 is excused as
`SKIPPED, NOT VERIFIED` only when the fresh fsck + live remote HEAD proof chain
passes; otherwise it fails closed.

<a id="verdicts"></a>
## Verdicts, retries, exit codes

Per layer: `0 OK / 1 BAD / 2 NETWORK-SKIP / 3 UNKNOWN / 4 ENV-FAIL`, combined by
severity BAD > ENV-FAIL > UNKNOWN > NETWORK > OK. Timeout (124) and SIGKILL (137)
are always UNKNOWN. Access failures: zero retries. Network: a SKIP, retried next
run. ENV-FAIL: abort, no retry, no fallback. Everything else: up to 3 attempts
with a sleep.

A CDN 5xx during materialization is NETWORK-SKIP, not BAD — including git-lfs's
`Fatal error: Server error … from HTTP 502` wording, which v0.1.4 added (#38).
Since v0.2.5 a long signed 5xx URL is summarised through central redaction as
`HTTP <status> failure: <filename> (signed URL summarised)`, with the filename
parsed from the query string or URL tail (#39). A local I/O error is ENV-FAIL,
not BAD (#43): a vanished disk is an environment failure, not proven corruption.
NOT-ATTEMPTED marks targets the batch never reached because the root died (#42)
or the run was interrupted (#98); it is retryable, never a verdict on the repo.

A completed batch where every link was refused, dead, skipped or not a repository
is reported consistently since v0.2.5 (#87): `TOTALS` is BAD, the summary is
written with `EXIT CODE: 1` and the normal `-batchN` filename, and `run_exit` is
1 (the process exits 1 under exit-after-batch or on quit). Quitting before any
batch is still exit 0 — nothing was attempted.

Retry failed links (v0.2.5). After a batch, `write_retry_state` persists raw
source URLs for non-OK **retryable** items only (BAD/NETWORK-SKIP/UNKNOWN/
PARTIAL/ENV-FAIL/NOT-ATTEMPTED), excluding DEAD/refused links, `SKIPPED` items,
page/creator aggregate rows and non-retryable by-design reasons (`NO ACCESS`,
`INVALID URL`, duplicate/not a repository page, unsupported, target escapes/not
a directory, user skipped). State lives at `$config_dir/retry-urls` mode 0600,
written atomically through a same-directory temp file and refusing a
symlink/non-regular existing path; an unreadable existing file is never
overwritten. Hub `[9]` shows only `N saved`, loads the raw links through the
normal parse → preflight → review → batch path (redisplayed redacted), and
after that retry batch rewrites the file with remaining URLs or removes it when
none remain. The file is never read as a saved decision.

A retry looks at what the last attempt left (v0.1.9, #71). A clone that fails
on the network leaves a partial folder. The retry inspects it: a readable git repo
switches to the update path, and a non-repo husk stops as NETWORK-SKIP with husk
guidance. Repeating the same clone into a non-empty directory produced
`destination path already exists`, which the generic classifier called BAD — a
transient blip recorded as a proven failure.

Since v0.2.0 an OK is also mode-scoped (#79). A shallow-mode OK means the
enabled checks passed at depth 1 — not a full-history archive. The mode is named
in the verification header, the metadata line, the item reason and the summary's
`clone_mode:` line, so a narrowed claim is never read as a full one. The shallow
assertion itself is mode-aware: expected in shallow mode, BAD in archive/standard.

Since v0.2.1 a reused check is still an OK for exit-code purposes (#80) — the
cache does not change the verdict severity or the exit code — but it is labelled
CACHED VERIFICATION, never a fresh proof. A cached OK narrows the claim in time
("passed on that date"); it is not a new pass, and it never inflates a verdict.

For a message-by-message lookup, see the [Error dictionary](#errors).

| Exit|Meaning|
| ---|---|
| 0|everything archived and verified per the enabled checks|
| 1|anything BAD, PARTIAL or ENV-FAIL|
| 2|anything UNKNOWN, NETWORK-SKIP or NOT-ATTEMPTED (retry those)|
| 3|environment/usage refusal (tools, non-TTY, arguments, bad directory)|
| 130|interrupted — partial left on disk and announced; rerun to repair|

The exit code is part of the report (v0.1.9, #65). A quit now carries the
accumulated batch verdict: quitting after a BAD batch exits 1, after an
UNKNOWN/NETWORK batch exits 2, and before any batch exits 0 — nothing was
attempted. EOF (3) and interrupt (130) keep their own non-zero codes, so they are
never a false success either.

Before v0.1.9, `q` called `finish 0` unconditionally. A real 17-target run wrote
`TOTALS: OK=15 BAD=2` and `EXIT CODE: 1` into the summary, then printed
`finished with exit code 0` on quit. The summary was truthful; `$?` was not, and
anything scripting around passiveclone read success.

Since exit-after-batch is the default (#67), the normal path also ends with the
batch verdict rather than returning to the hub.

<a id="summary"></a>
## Summary report

Every item: STATUS, ACTION, category, URL, commit count, size, full path, reason,
and any SKIPPED or CACHED VERIFICATION proofs named individually. Creator children
are tagged with their source line and rolled up into per-creator aggregates.
Header: run id, note, build, script location, default download root, active roots,
log mode, `summary mode: <mode>`, optional unsaved-routing warning,
started/ended timestamps, runtime duration, the derived verification label plus
all nine flags (including `worktree_hash=`), after-batch behaviour, clone mode,
verification-cache counters, run-option defaults source, optional
`POINTER PROOF ONLY` line when every check is off, the full pre-flight report
and the full ITEMS list.
Bottom recap: the dead/broken/refused link list with line numbers, a
`PRE-FLIGHT REPORT:` carrying only non-OK rows, an ITEMS block copying every
non-OK item block from above (path, reason, SKIPPED and CACHED lines included),
totals (including ENV-FAIL and NOT-ATTEMPTED), exit code, the exact metadata
block from `build:` through `run-option defaults:`, and the log/summary paths.
The metadata block is captured once and reused verbatim at top and bottom.
Summaries are mirrored to every independent summary destination (not only log
destinations; see [Summary directory](#prompt-summary)). Each batch writes its
own summary file; if the destination is unwritable the primary summary is
relocated to the state directory and the relocation is announced (#44).
An all-refused completed batch writes a summary with `TOTALS` BAD and
`EXIT CODE: 1`; batch 2+ uses `-batchN` and the stale `report_written` flag is
reset by `begin_batch` (#85, #87).

Since v0.1.9 the summary also carries an `after_batch: exit_after_batch=<true|false>`
line (#67). It is separate from the `settings:` line so the process behaviour is
visible without parsing the menu state, and so the `settings:` line stays
comparable with older logs.

Since v0.2.0 the summary also carries a `clone_mode: <archive|standard|shallow>`
line (#79). Like `after_batch:`, it is separate from the `settings:` line so the
fetch scope is visible without parsing the menu state, and the `settings:` line
stays comparable with older logs. In standard/shallow mode an OK item's reason
gains a mode-scope suffix (`… mode scope; not a full-history archive`) so a
narrowed archive is never read as a full one.

Since v0.2.1 the summary also carries a
`verification_cache: <ON|OFF> expiry=<...> runs=<...> force_full=<...> reused=<n> fresh=<n> refused=<n>`
line (#80). Like `after_batch:` and `clone_mode:`, it is separate from the
`settings:` line so the cache policy and its run counters are visible without
parsing the menu state, and the `settings:` line stays comparable with older
logs (the nine-flag `settings:` line gained `worktree_hash=` in v0.2.5; the
`summary mode:` line is also new in v0.2.5 for independent summary routing).
Each item that reused a record gains a
`CACHED VERIFICATION (reused, not a fresh proof): <checks>` block naming the reused
checks, distinct from `SKIPPED, NOT VERIFIED` (a check that did not run): cached
narrows the claim in time, skipped narrows it in scope, and neither is a fresh
pass.

Since v0.2.4 the summary header carries
`runtime duration: <n>d <n>h <n>m <n>s` after `ended:` — the end-start elapsed
time, computed once per report in the shortened no-comma format (`3d 6h 4m 38s`),
with all four fields present and negative clock adjustments clamped to zero. The
same metadata block is printed again at the bottom so screen-tail readers see the
context without scrolling up. The bottom `PRE-FLIGHT REPORT:` omits OK rows, the
bottom ITEMS block copies only non-OK items (OK items and expanded creators are
omitted), and `TOTALS:` / `EXIT CODE:` move down after those recap blocks. The
dead-link heading is reworded to `Dead, broken, or refused links (comment them
out yourself; passiveclone never edits your lists):`; the `line N: URL` entries
are unchanged.

The `settings:` line keeps the internal flag names (`github_pull=`, `gitlab_mr=`)
even though the menus now say "PR refs" / "MR refs": a log must stay comparable
across versions, and a label rename never renames a key.

Since v0.1.7 the per-item log line prints `type=` (it was `kind=`); the internal
`url_kind` / `it_kind` identifiers are unchanged. The rename is length-preserving,
so byte and line counts are unchanged and only the sha256 differs.

Since v0.1.9 the URL fields — item lines, the pre-flight block and the dead-link
list — pass the redaction filter, so a rejected credential URL cannot leave its
secret in a file that is kept forever (#69).

<a id="design-rules"></a>
## Design rules (non-negotiable)

No code comments except the shebang; the verbose logging is the documentation.
No personal identifiers, accounts or personal directories in tracked files.
No version constant; versions live in git tags and this file.
The script is standalone: it reads nothing from its own directory and writes
nothing beside itself.

Prompts are numbered; `q` always means quit; every submenu offers `[0]` back to
its real caller. Emoji never appear inside table cells.

One key, one action. Two keys that do the same thing are a defect unless the
duplication is explicit (`[Enter]` labelled "same as [0]").

New menu entries are appended, never inserted. Renumbering invalidates every
`[n]` hint elsewhere; an additive entry costs nothing and a renumber costs a
grep sweep and a risk (#56). v0.1.9's `[6]` settings and `[7]` help were appended
for exactly this reason, and v0.2.0's `[8]` clone mode and review `[9]` too.
v0.2.1 nested the cache inside verification checks rather than adding a hub
entry, so the hub did not move; only the verification screen's SAVE key moved
7→8, and that renumber was swept (#56, #81). v0.2.5 appended hub `[9]` retry
failed links, verification `[9]` worktree hash, directory config `[3]` summary
directory and custom slots `[4]` summary directory; all earlier keys keep their
meanings.

Every option list is vertical; groups inside a prompt are separated by a literal
`---` line, never by a comment that prints nothing.

Treat the user as if they know nothing. No answer may be "edit the file" or
"delete the file". Every state must be reachable, explainable and reversible
from the prompts alone.

State you cannot see is state you cannot trust. A deferred write needs a
visible pending marker, a truthful label, and a notice when it is discarded.

A label is a promise. If a menu says "saved", the code must have saved it at
that moment — or the label must name the moment it will. A label rename never
renames a persisted key.

A checklist must show the value the code actually uses. If a host is routed by a
grouped slot, say so and refuse to create a shadow entry that would be ignored.
The same rule covers case and whitespace: normalize at every entry point,
including the config loader, or `GitHub.com` becomes a displayed path the code
never uses (#73).

Save preferences, never decisions. A preference is safe to reuse blindly;
a decision is consent or a destructive act and must be re-taken every time.

Two write timings, each labelled. A preference has nothing to validate, so
it is written when you save it. A path must be validated and built first, so it
is written only at `[Enter]` on a directory screen.

One apply-and-write point. `finalize_routing` is the only path that applies
routing and the only caller of `write_config`. Never add a partial copy of it for
a "quick" jump; a partial copy has to re-implement or skip every rule the original
owns, and that is where #28 and #29 came from.

A preference save never writes routing. Routing lines are copied verbatim
from disk, so an unvalidated path can never reach the file by a side door.

Anything a menu can re-enter must be idempotent — including `[Enter]` pressed
twice, and applying from a nested screen.

Fail closed: an unreadable inventory is `-1` (UNKNOWN), never 0. An empty
variable in a guard means "unknown, refuse", never "match everything".

A prefix test is not a containment check. `[[ $target != "$root/repo/"* ]]`
passes `$root/repo/../../…`. Require the prefix and walk the remaining
components refusing `..`, `.` or empty. When a guard is only unreachable because
another rule blocks its input, harden it in the same commit as the loosening
that makes it reachable, and name what it was protecting (#66).

Fail closed applies to persistence too: never write a routing that could
not be validated and built, and provide no override.

Never lie: pointer stubs = INCOMPLETE; skipped = SKIPPED; no local commits;
environment failure ≠ corruption, worded in exactly one function.

The exit code is part of the report. A quit carries the accumulated batch
verdict, so the summary's `EXIT CODE:` and the process's `$?` agree. A verdict the
process does not carry is a verdict nothing downstream reads (#65).

Name what a cheap check does not see. The pointer scan asks "is this still a
stub?"; old real bytes answer "no" and pass. Before trusting a cheap check with
the expensive one turned off, state the failure shape it cannot detect (#70).

A retry inspects what the last attempt left behind. Repeating the same
command into the partial it just created produces a different error, and a
generic classifier will call that proven failure. Change strategy, don't repeat
(#71).

Turning a preservation feature off is a destructive act. Warn at the moment
of the choice, not only in the output afterwards (#72).

A mode applies to new clones only; it never downgrades an existing archive.
Shallow mode never truncates a full repo, and standard/shallow never delete
archived PR/MR refs. Upgrades heal (archive unshallows a shallow repo); downgrades
refuse. A lesser mode is a choice about what to fetch next, not a licence to
destroy what a fuller mode already built (#79).

Preservation keeps already-archived refs in the fetch. When standard/shallow
mode meets a repo that carries PR/MR refs, the refspec rides along so `--prune`
cannot delete them — the #72 hazard, closed for the modes that did not opt into
the destructive prune (#79).

A mode-scoped claim is still a claim. The verification header, the metadata
line, the item reason and the summary all name the clone mode, so a shallow-mode
OK is never read as a full-history archive. Materialization and verification are
orthogonal to the mode: what changes is what is fetched, not whether truth is
proven (#79).

A reused verification record is a narrowed claim, never a fresh proof. CACHED
VERIFICATION means "these exact bytes passed this check on that date". The record
lives inside the repo's `.git/` so it dies with the object database and can never
outlive the bytes it describes; a root-level ledger was rejected because it
survives a `repo/` wipe and a re-clone landing the same HEAD would claim
"verified" about unchecked bytes (#80).

Reusing a check never refreshes its date. A fresh copy of an old proof is still
an old proof; stamping today onto a check that did not run today would let the
receipt refresh itself forever and the expiry would never fire. When only one
check re-runs, only that check gets today's date (#80).

Per-check keying: each reusable check is keyed on its own contents — fsck on
refs + HEAD, lfs fsck on the LFS OID inventory, submodule fsck on the gitlink
shas — so a change invalidates only the check it affects. New PR refs invalidate
fsck (~1 s) but not lfs fsck (~49 min), because PR refs add git objects, not LFS
payloads (#80).

The cache is fail-closed: reuse is refused whenever anything is in doubt, and a
missing `cksum` or an unreadable listing means an empty fingerprint and a fresh
check. The always-on checks — the pointer scan, the worktree hash tier, the HF
stale-payload check, the HF crucial-file check, the HEAD/commit-count/shallow
assertions, the metadata and the live remote HEAD — are never cached (#80).
Cache format 2 adds commit-graph/MIDX artifact fingerprints to the fsck key;
worktree hash is never cached because checkout bytes can decay after any record's
date.

CACHED VERIFICATION is not SKIPPED. A cached check ran and passed on an earlier
date and is being reused because the repo is unchanged; a skipped check did not
run at all. Both narrow the claim — cached in time, skipped in scope — and
neither is a fresh pass. A check recorded SKIPPED is never reused (#80).

A recoverable local state (a stale lock, an upstream non-pointer object) is
documented with its manual remedy, not silently "fixed" and not a false success.
Turning a check off narrows the claim, never inflates it.

Every displayed or logged line passes one redaction choke point. `redact_line`
wraps `log_line`/`log_plain`/`log_section`; `redact_one`/`redact_secrets` wrap
prompt answers, pre-flight rows, item URLs and summary URLs. A long signed 5xx
URL is summarised into `HTTP <status> failure: <filename> (signed URL
summarised)` from the already-redacted stream, and the parser never weakens
redaction (#39). The optional progress bar renders only on a TTY from the
redacted stream after `tee` writes the output file, so the screen never bypasses
redaction (#21).

Prove a claim; never infer it from a proxy. A mount point is proven
mounted via `/proc/self/mountinfo` → `findmnt` → `mount`, not inferred from
directory existence, and `/run/media/<user>` without a label is not a drive
(#26). A URL authority is parsed strictly and canonicalized; malformed hosts,
ports, credentials and control characters are refused before any path is built
(#88). Default-branch discovery never guesses `main`; unproven means UNKNOWN
(#83). Symlink containment resolves physical paths and refuses escapes (#97).
Stale HF payloads are proven by pointer SHA-256 and size; no hashing tool means
unproven, never an all-match claim (#70, #86). `unexpectedGitObject` is excused
only with fresh fsck proof + live remote HEAD match, otherwise fail closed
(#62).

State files are private and truthful. The retry list holds raw URLs at mode 0600,
atomically staged, refuses symlinks/non-regular/unreadable paths, and is displayed
redacted only. It is an input source, never a saved decision. Every completed
batch—including one where all links were refused—writes its summary with matching
verdict and exit code, and `begin_batch` resets the summary flag (#85, #87).
Interrupts mark queued targets NOT-ATTEMPTED, never BAD (#98).

Tool checks and filter registration are side-effect-free: no global git config
writes, filters registered per repository only; Python helpers run with `-I`
isolation; curl/python3 API transports share one safety policy (#93–#95, #100).

Defer risky changes rather than sneak them in: committed gate harness,
conditional `git-xet` capability gate, historical LFS revisions, LFS staging on
the target filesystem (#45), HF endpoint mirror/override, self-hosted GitLab MR
refs, broader saved-login discovery, tri-state after-batch (#67) and the
UI/README restructure are explicitly deferred/documented, not silently dropped.

Never leak a token: redaction on captured streams and on prompt answers and
displayed URLs, env-only tokens via a per-run credential helper (never in URLs,
argv or `.git/config`), clean `origin` with scrub on interrupt/EXIT, credential
URLs rejected, `GIT_TERMINAL_PROMPT=0`, never `set -x`. If the helper cannot be
created, authenticated hosts fail closed (v0.2.2, audit C1).

Transport and cache fail closed: known hosts force HTTPS, custom-host plaintext
HTTP refuses a configured token, non-HTTPS API calls strip auth, pagination next
URLs must be same-host HTTPS, malformed/missing-key/zero-or-future-dated cache
records are refused, skipped-without-proof is written SKIPPED, and any non-OK run
or failed record write removes a stale record (v0.2.2).

Lock and config persistence are guarded paths: symlink/non-regular config, config
lock and root lock paths are refused before and after open, config/cache writes
stage in a same-directory temp file and install atomically, and root locks are
sorted, rolled back on failure, and resumed fully after a wait (v0.2.2).

Teach a command and implement its discovery in the same release. A tutorial
naming `gh auth login` while the code reads only `GH_TOKEN` is a false promise
(#76/#77).

Smudge-off first clone on every host; HF updates `reset --mixed`, generic
updates `reset --hard`; updated-vs-current decided by comparing commit hashes.
Extra refs ride in the same fetch as heads, so `--prune` cannot delete and
re-add them every run.

Truth detector: pure bash, `git ls-files -s -z` into a temp file with the exit
code checked; gitlinks and symlinks skipped; missing/unreadable count as
pending; at most 64 bytes read per file.

One source of truth per rule: recognition in one function; canonicalization in
one function used by every entry point, including env-derived paths; host-list
normalization in one function used by the prompt and the loader; the category
rule in one function used by the typed prompt, the file parser and
`ask_category_again`; the five verification flags, with the label derived from
them; the ENV-FAIL wording in one function.

One function owns the layout invariant (`ensure_layout`).

Name every guard after the resource it protects, and assert the value it derives.

A display rendering may differ from the identity only when it is derived at
print time, maps back unambiguously, and the real path is always viewable;
renderings are never parsed back (`~` on screen, absolute everywhere else). No
label carries a trailing slash the canonical path does not have.

A cached panel must be labelled as a snapshot, and any part that must agree
with live markers (the directories panel) cannot be cached.

Reference material is on demand; live state is not. The overview prints once at
startup and then in diagnostics; every menu carries one live context line so the
markers are never off-screen.

A troubleshooting dictionary is documentation, not a verdict: benign rows say
"not a failure, do not fix it", and anticipated rows are labelled not-yet-observed
so the table never claims a run that did not happen.

A history is held to the same rule as a verdict: every entry cites its source —
a tag, a commit, a dated filename or a named document. Where the evidence is
gone, write "no surviving record"; never fill a gap with a plausible paragraph.
Where two sources disagree, show both and name the authoritative one. Identical
size is not identical bytes. A spot-check is not a full check.

A gate that counts its own documentation is not a gate. Anchor the patterns
(`^# passiveclone$`, `^<!-- CHANGELOG:BEGIN -->$`) and state the count you
actually expect, or the prose describing the check makes the check fail (#78).

Renumbering a menu invalidates every `[n]` hint elsewhere; sweep them with a
grep, not from memory.

No Python heredocs; single-line `python3 -c` with argv only.

Logging via `exec > >(tee ...)` with saved fds; TTY checks test the saved fd;
one temp dir + EXIT trap; wait for tee at teardown.

Never auto-delete an archive. The two exceptions are user-elected: the husk
`[2] delete`, and removing a stale binary so it is re-materialized at the current
version (#70). A stale `index.lock` is never auto-deleted; the remedy is printed
and the user removes it (#61). The retry state file is rewritten or removed only
by `write_retry_state` after a completed retry batch leaves nothing retryable.

Assemble, then gate the assembled file — never the parts. `bash -n` plus
occurrence counts, not line-anchored patterns.

Gate every change: `bash -n`, a targeted check, one real run into a scratch
directory; tag only gated milestones.

<a id="parked"></a>
## Parked / next / never

v0.2.5 shipped the former next-tier backlog: mountedness proof + `/run/media`
label requirement (#26), readable 5xx failure lines through central redaction
(#39), worktree hash checks (fifth verification check), HF crucial-file
completeness, commit-graph/MIDX verification with cache format 2, the TTY clone
progress bar (#21), the #61/#62 classifiers (stale `index.lock`, `lfs fsck …
unexpectedGitObject`), the #64 wording corrections (appended to the v0.2.5
entry, history preserved), independent summary routing defaulting to
`follow-log` (#48), universal central redaction (#16), retry failed links, and
the v0.2.4 audit fixes (#83–#100). Historical LFS revisions remain deferred
(opt-in). v0.2.2 was the security/reliability audit-hardening pass, v0.2.3 the
one-line lock-release bugfix (#82), v0.2.4 the summary recap/runtime update plus
AGENTS.md.

The UI reorganization (#81) is planned after features land: the menus are
admittedly scattered, and v0.2.1's SAVE 7→8 move in `ask_verify` (the cache
submenu took `[7]`) and v0.2.5's appended `[9]` keys are interim states recorded
for that rework, not a final layout. A PR-ref-aware cache toggle was considered
for v0.2.1 and dropped: per-check keying already invalidates fsck (~1 s) without
touching lfs fsck (~49 min), because PR refs add git objects, not LFS payloads;
it is recorded as a future enhancement, not shipped (#80).

Deferred risky items (documented, not silently dropped): building and
committing the permanent gate harness (#74) and folding the per-release
derivation cells into it (#24); the conditional `git-xet` capability gate (#19 —
the tool gate runs before input is parsed, so the requirement has to be deferred
to per-item time or re-checked after parsing; side-effect-free filter
registration shipped in v0.2.5); historical LFS revisions (opt-in); LFS staging
on the target filesystem (#45); HF endpoint mirror/enterprise override;
self-hosted GitLab MR refs; broader saved-login discovery for GitLab / Codeberg /
Bitbucket; tri-state after-batch preference (#67 — hub / exit / ask each time;
the shipped boolean uses the existing preference machinery while a tri-state
needs a new key family, validation branch and wider display column, though the
string-valued machinery added in v0.2.0 could be reused); and the README
rework/restructure.

Parked: per-root option defaults and a per-root config file (#51 — a fan-out
run asks once, whose defaults win? and the config is what locates the roots, so a
per-root file has a bootstrap problem); per-root clone mode (the same fan-out
conflict — archive on the HDD, shallow on the laptop — unresolved); a bare/mirror
clone mode (a refs-only archive with no worktree, needing its own verification set
and `lfs fetch --all` — a fourth mode, not a variant of shallow); timer/supervisor,
internal VCS commands, npm/PyPI routes, per-list destination config, category
auto-relocation, report rotation, api_fetch stdin header. Universal `log_line`
redaction is no longer parked: central `redact_line` shipped in v0.2.5 (#16).

Never: local commits in an archive; `git lfs track` + commit;
`git xet checkout`; `fsck --connectivity-only` as a verifier; `git status` as a
verifier; editing your list files; auto-deleting a partial archive; saving a
routing that failed validation; saving a destructive decision as a default;
truncating an existing archive to satisfy a lesser clone mode (never-downgrade,
#79); a root-level verification ledger that survives a `repo/` wipe (#80 — a
re-clone lands the same HEAD, so it would claim "verified" about unchecked bytes;
the record lives in `.git/` and dies with the object database); stamping today's
date onto a reused check (#80 — a fresh copy of an old proof is still an old
proof, and the expiry would never fire).

<a id="planned"></a>
## Planned features

| Feature|Target|Notes|
| ---|---|---|
| Permanent gate harness file|deferred|#74 — build and commit `passiveclone-gate.sh`, add `!/passiveclone-gate.sh` to the allowlist `.gitignore`. Deferred as risky in v0.2.5; per-release checks remain scratch scripts|
| Permanent derivation cells in the harness|deferred|#24 — fold the per-release check-script cells into the harness once it exists|
| Conditional git-xet gate|deferred|#19 — require `git-xet` only when an Xet repo is present. Ordering constraint: the tool gate runs before input is parsed, so the requirement must be deferred to per-item time or re-checked after parsing; side-effect-free filter registration shipped in v0.2.5|
| Historical LFS revisions|deferred|opt-in past binary versions; deferred risky change in v0.2.5|
| LFS staging on the target filesystem|deferred|#45 — deferred risky change; staging follows the tool's default location|
| HF mirror / enterprise override|deferred|alternate endpoints for Hugging Face; deferred risky change until an endpoint override can be verified safely|
| Self-hosted GitLab MR refs|deferred|extend extra refs beyond gitlab.com; deferred risky change|
| Broader saved-login discovery|deferred|GitLab / Codeberg / Bitbucket tokens beyond the GitHub discovery shipped in v0.1.9 and the HF/Hugging Face token handling|
| Tri-state after-batch preference|deferred|#67 — hub / exit / ask each time; the string-valued preference machinery exists (`default_clone_mode`), so it can be reused rather than building a new key family; deferred risky change|
| README rework / restructure|planned|rework and restructure this very long README in a future pass, preserving historical entries verbatim; also recorded in the [Design rules](#design-rules) deferrals|
| UI reorganization|next (#81)|the menus are admittedly scattered; regroup settings and screens after features land. v0.2.1's SAVE 7→8 move in `ask_verify` and v0.2.5's appended `[9]` keys are interim states recorded for that rework|
| PR-ref-aware cache toggle|future enhancement|dropped in v0.2.1: per-check keying already invalidates fsck (~1 s) without touching lfs fsck (~49 min), because PR refs add git objects, not LFS payloads (#80)|
| Bare / mirror clone mode|parked|a refs-only archive with no worktree; needs its own verification set and `lfs fetch --all`. A fourth mode, not a variant of shallow (#79)|
| Per-root clone mode|parked|archive on the HDD, shallow on the laptop; the same fan-out conflict as #51|
| Per-root option defaults / per-root config|parked|#51 — fan-out ownership and the bootstrap constraint are unresolved|
| npm / PyPI routes|parked|package registries|
| api_fetch stdin header|parked|auth header never touches disk (`curl --config -`)|
| Legacy changelog expansion|shipped in v0.1.8|#22 closed: ancestor pre-history, label decoder, and every alpha and beta milestone with its date and source. See [LEGACY — alpha](#legacy-alpha) and [LEGACY — beta](#legacy-beta)|

<a id="known-limits"></a>
## Known limits (stated, not hidden)

Central redaction (v0.2.5, #16) routes every `log_line`, `log_plain`, `log_section`,
captured command output, prompt answer, pre-flight row, item URL and summary URL
through the filter; the old parked `log_line` item is closed. Long signed 5xx URLs
are summarised as `HTTP <status> failure: <filename> (signed URL summarised)` from
the already-redacted stream (#39), and the optional progress bar renders only from
the redacted stream after `tee`, so the output file and screen see the same
redacted bytes (#21). Residual limit: redaction is pattern-based over known
credential/token shapes and query keys — it is a fail-closed safety net, not a
guarantee that every secret-shaped string a user places in an arbitrary free-form
name will be caught.

`api_fetch` writes an auth header into a mode-0600 file inside the run temp
directory, removed by the EXIT trap. A SIGKILL can leave it in `$TMPDIR`.

A category literally named `q` cannot be typed, because `q` means quit.

Renaming a category re-downloads the repo. There is no category
auto-relocation (parked). Editing `[models]` to `[models/q4]` orphans the existing
copy and downloads it again at the new path — hours of bandwidth on a
multi-hundred-GB repo (#66).

The HF stale-payload refresh (v0.2.5) compares both pointer size and
`oid sha256:`: a size mismatch is `stale-size`, a same-size hash mismatch is
`stale-hash`, and both trigger refresh. It is not a universal proof: without a
SHA-256 tool (`sha256sum`, `shasum` or `openssl`) it checks size only, logs that
matched-size content could not be compared, and never claims all files match; an
unreadable or unhashable file is logged as `stale-content` and unproven; Xet
pointers carry no plain `sha256:` oid/size and are skipped; an absent, symlink or
non-regular checkout entry is called out rather than passed silently. The
refresh relies on `git lfs ls-files -n`, so a path git-lfs quotes specially may
be skipped while the pointer scan and enabled checks still run (#70, #86).

A reused verification record does not detect decay since its date (v0.2.1,
#80). If an object or payload bit-rotted after the last real check, a reused
record will not see it — that is the trade for the speed, and the expiry / reuse
limit bounds it. The worktree hash check (v0.2.5) is never cached and hashes the
checkout fresh every run, but it covers only the working tree, not expired
records for the object/LFS stores. Force-full ignores every record when you want
a fresh proof now.

The containment guard (v0.2.5) refuses `..`, `.` and empty components, requires
the root prefix, resolves physical paths and requires the physical target to stay
inside the canonical `repo/` root; a symlink escape is refused, and an existing
non-directory target is refused separately. A race between the check and a later
filesystem mutation by another process is still outside the script's control;
passiveclone does not lock the archive against external writers (#66, #97).

Exit-after-batch is the default since v0.1.9. The cheap "return to hub, flip
`lfs fsck` off, rerun one repo" workflow requires choosing settings → continue.
Continuing keeps the root lock held while idling (#52); exiting releases it
sooner (#67).

GitHub discovery reads the first `oauth_token` in gh's hosts file. With
multiple hosts configured in `~/.config/gh/hosts.yml`, the fallback may pick a
token for a different host. `gh auth token` is tried first and is host-aware;
the file fallback exists for machines without the gh CLI (#76).

Drive labels come from `stat -c %d`. Without GNU `stat` the label reads
`drive unknown` rather than guessing.

A standalone copy reports `build: unknown`; the release filename is the only
version marker it carries.

Both locks need `flock` (util-linux). Without it the root-lock menu would
misreport contention, and preference writes proceed unlocked — two instances
saving a default at the same moment can clobber each other. The log says when
the config write is unlocked.

The root lock is held while idling at the hub, before and after a batch (#52),
so a second instance on the same root waits even when no download is running.
Since v0.1.9 the default exits after a batch, which shortens that window.

Deleting `.log/` mid-run loses that run's log. `tee` holds the file open;
deleting it removes the name but keeps writing to an unlinked inode that vanishes
at exit. Healing recreates `.log/` for the next run, not the current one.

Worktree-only bit-rot is caught by the fifth check, worktree hash (v0.2.5),
when enabled: regular files are compared to their index blob SHAs, symlinks to
their index entry, and LFS files to pointer size + SHA-256. It is never cached,
so checkout bytes are hashed fresh every run. Stated limits: gitlinks are
skipped honestly; Xet-managed payloads cannot be proven against a git-lfs
SHA-256 and are reported `SKIPPED, NOT VERIFIED`; a missing SHA-256 tool makes
the check UNKNOWN (fail closed); unreadable files, unreadable attributes,
unsupported filters and hash failures are UNKNOWN; malformed pointers, type
mismatches, missing files, unmerged index entries and mismatches are BAD.

Self-hosted GitLab does not fetch MR refs (only gitlab.com does); broader
self-hosted MR refs are deferred in [Planned features](#planned).

Mount points are proven mounted since v0.2.5 (#26) through `/proc/self/mountinfo`,
then `findmnt`, then `mount`; `/run/media/<user>` without a drive label is
refused as not a drive. Stated limit: on a system where all three probes are
unavailable or unreadable, a mounted drive is refused fail-closed; directory
existence is never accepted as proof. A mount that disappears after validation is
caught again by the per-target root gate (#42).

The local metadata assertions (HEAD unresolvable, commit count zero) still report
BAD if the disk vanishes mid-verification, because they discard stderr and have
nothing to classify; the per-target root gate (#42) prevents reaching them on a
dead root.

A stale git `index.lock` (#61) is classified since v0.2.5 as
`RECOVERABLE LOCAL STATE (not corruption)`, reported ENV-FAIL with the exact
manual remedy (confirm no git process is running, then remove ONLY
`.git/index.lock`); passiveclone never deletes it. `git lfs fsck …
unexpectedGitObject` (#62) is excused as `SKIPPED, NOT VERIFIED` only when a
fresh fsck check is OK (not a reused cache record), live remote HEAD is enabled
with a resolvable default branch and local HEAD, and a targeted
`ls-remote origin refs/heads/<branch>` matches local HEAD; otherwise it stays
BAD/UNKNOWN/ENV-FAIL/NETWORK-SKIP as classified — never a false success. Both
remain documented in the [Error dictionary](#errors).

All five verification checks can be off (`ALL FIVE OFF` on screen). The run then
proves only that no stub is masquerading as a file, plus the always-on metadata
and HF crucial-file checks. It is warned about on screen, in the log and in the
summary (`POINTER PROOF ONLY`), but it is allowed — the choice is yours, the claim
is narrowed.

Default-branch discovery never guesses `main` (v0.2.5): it tries
`refs/remotes/origin/HEAD`, remote `set-head`, then on-disk remote refs; an
unproven branch is UNKNOWN and the live remote comparison is not attempted.

Summary routing defaults to `follow-log`, keeping the legacy coupling to log
destinations. `summary_mode=default|single|perslot`, `summary_dir`,
`slotN_summarydir` route summaries independently, but changes affect future
summaries only; earlier summary files are not moved. An unwritable primary
destination relocates the summary to the state directory (or run temp as last
resort) and announces it; an unwritable mirror is logged and skipped without
losing the primary (#44, #48).

Retry state lives in `$config_dir/retry-urls` at mode 0600 with raw source URLs;
only counts and redacted URLs are displayed. It stores only retryable non-OK
failures, excluding dead/refused/skipped/unsupported/user-skipped entries and
non-repository pages. An existing symlink, non-regular or unreadable path is
refused unchanged; write failures warn and never silently discard saved links.
It is machine-local alongside the config, and nothing retries automatically —
hub `[9]` is an explicit user action.

Commit-graph and MIDX verification runs only when those optional artifacts exist
(`git rev-parse --git-path`); absent artifacts are informational, not an error.
A present artifact with a recognisable corruption signature is BAD; a killed,
timed-out or unrecognisable failure is UNKNOWN, and local I/O is ENV-FAIL. Cache
format 2 refuses format-1 records and folds artifact fingerprints into the fsck
key, so changing an artifact invalidates a reused fsck record.

HF crucial-file completeness applies only to Hugging Face model repos
(`url_hf_type=model`), not datasets, spaces or other hosts. It needs the HEAD
tree and isolated `python3 -I`; if the tree, index or python is unavailable it
fails closed UNKNOWN, while missing files, malformed indexes or an index naming
no shards are BAD and a crucial symlink counts BAD. It is always on and never
cached.

The clone progress bar renders only when its bar output is a TTY; it consumes
only the already-redacted stream after `tee` writes the output file, and renders
the bar line through `redact_line`, so a non-TTY run and the log file stay
identical and no progress path bypasses redaction.

A completed batch where every link was refused, dead, skipped or not a repository
is still a completed batch: since v0.2.5 it writes a summary with `TOTALS` BAD
and `EXIT CODE: 1` and carries exit 1. Only quitting before any batch exists
remains exit 0, because nothing was attempted.

Option defaults are global, not per-root. A fan-out run asks once, so
per-root defaults would conflict; that is why they are parked.

Shallow mode is not an archive. It keeps only the latest commit of the default
branch; history, other branches and PR/MR refs are absent, and completing them
later requires upstream to still exist. The claim is scoped per mode everywhere
it appears, so a shallow OK is never read as a full archive (#79).

Shallow mode saves git history, not model bytes. On HF the weights dominate and
the LFS double-store (worktree + `.git/lfs/objects`) exists in every materialized
clone, stock git included; depth 1 trims the git-history pack, which is small on
HF. The mode earns its keep on code repos with heavy history, not as an HF size
win (#79).

Standard mode does not fetch PR/MR refs for new clones, but it preserves
already-archived refs on update (the refspec rides along so `--prune` cannot
delete them). The destructive prune only happens when you explicitly turn a
toggle off in archive mode (#79, extending #72).

Clone mode is global, not per-root. A fan-out run asks once, so per-root modes
would conflict; that is why per-root clone mode is parked, alongside per-root
option defaults (#51).

A save regenerates the config file. Comments and unknown keys you added by
hand are not preserved by a routing save; `load_config` counts them and warns.
A defaults-only save copies the routing lines verbatim, so unknown keys
survive that path. The warning distinguishes the two since v0.1.9 (#75).

The config is machine-local. Syncing `~/.config` between machines carries
paths that may not exist on the other machine.

Since v0.1.6 the overview is not above every screen (#59). Free space, marker
status and the full tool table are at diagnostics `[1]`; each menu carries only
the one-line live routing context. Refreshing the overview re-runs the tool gate
and can end the run with exit 3 if a tool has gone missing.

The per-host checklist covers the six known hosts only. Self-hosted and any other
git host are routed at custom host slots; the screen says so.

The legacy history is only as complete as the surviving evidence. The alpha
lineage is reconstructed from snapshot folders and a mined git repo, so two
milestones carry two different dates (change-date vs snapshot-mtime) and both are
shown; the beta left no `.git` at all, so its narrative comes from its own README
and the design discussion is not recoverable. Every gap is labelled in the
[LEGACY](#legacy-alpha) sections rather than filled in.
<a id="gate-harness"></a>
## The gate harness, in depth

`passiveclone-gate.sh` is a described development aid, not a committed file
(#74). The repository tracks exactly four files: `passiveclone.sh`, `README.md`,
`AGENTS.md`, and `.gitignore` (`AGENTS.md` added in v0.2.4). The allowlist
`.gitignore` does not currently permit a fifth file. Per-release checks have run
as scratch scripts; the permanent harness is deferred as a documented risky item
in v0.2.5, not silently dropped.

The section below specifies what the permanent harness should do when it is
built. It is not evidence that the file exists in the checkout. Before v0.1.9
this section said the file was tracked and the feature row said `active`; both
were wrong, and #74 records that.

**What it is.** A scratch-only test runner. It sources `passiveclone.sh` to load
the real functions — the script's `if [[ ${BASH_SOURCE[0]} == "$0" ]]` guard
means sourcing does not run `main`, so no download, no prompts, no network.
The harness then calls those functions directly against throwaway directories it
creates, and prints `PASS` / `FAIL` per cell with a final summary and exit code.

**Why scratch-only is safe.** Every directory it touches is created under a
single throwaway base inside your own cache (`~/.cache/passiveclone-gate-<pid>`),
and the whole base is deleted by an EXIT trap. It never reads, writes, or deletes
any real archive, your `~/Downloads`, or any configured root. The destructive
gate steps (deleting `repo/`, deleting markers) happen only to these scratch
dirs. Your real archive is never touched by the harness.

**How to run it, once it exists.**

```bash
bash passiveclone-gate.sh
```

It expects `passiveclone.sh` beside it (or set `PC=/path/to/passiveclone.sh`).
It needs `git`, `flock`, and GNU `stat`/`id` for the ownership and lock cells.

**What it covers (automatable cells).**

Static: `bash -n`; exactly one shebang occurrence anywhere in the file;
exactly one `main "$@"`; no `set -x`.

Deletion matrix, internal disk: intact layout idempotent; `repo/` deleted;
`.log/` deleted; `.summary/` deleted; any two deleted; all three deleted (empty
dir adopted); whole dir missing (created); root marker deleted but repo marker
present (legacy re-stamp); both markers deleted with a full repo (refused);
both markers deleted but passiveclone logs present (inferred, refused);
foreign non-empty dir (refused).

Guards: relative / traversal / `/` / `$HOME` / shallow / system paths refused;
read-only dir refused by the ownership guard; `mount_point_of` derivation;
unmounted-drive path refused and nothing created.

Routing: `root_for_host` returns the slot root for an assigned host and the
default for an unassigned one; `logdir_for_root` for default / single / perslot.

Lock: a held lock makes `lock_root` report busy; after release it acquires.

Added by the v0.1.2 gate (targeted checks): `mount_point_of` asserted for every
prefix; `canonical_path` on trailing slashes, duplicate slashes, `/`, traversal
and relative input; `normalize_routing` + `unique_roots` proving one directory
spelled two ways yields exactly one root; `place_log` called twice with the same
primary, then with a mirror, then with a different primary — all must succeed and
preserve earlier log lines.

Added by the v0.1.4 gate: assembly integrity; the four verification flags and
their individual SKIPPED lists; the derived label at 4/0/n; zero network calls
with `remote_head` off; defaults resolution and bad-value rejection;
`save_default` rollback; `reset_all_defaults`; routing lines byte-identical after
a preference save; `join_path` / env canonicalization.

Added by the v0.1.5 gate (42 cells): the `routing_mode` shape rule and
`active_tag`; `display_path`; `root_alive` for an existing and a vanished root;
`combine_verdict` / `verdict_name` / `classify_local_io` / `classify_failure` with
ENV-FAIL (including the ssh-publickey exclusion); `compute_exit` with ENV-FAIL and
NOT-ATTEMPTED; `failure_reason` wording; `mark_not_attempted`; #41 `save_default`
surviving `set -u` and rolling back the correct key; #44 `write_report`
relocating to the state dir; per-batch summary suffixes; and the brace-group
capture proving globals propagate.

Added by the v0.1.6 gate (54 targeted cells, all passing):
the shape rule and `(active)` still hold after the nesting;
`display_path` unchanged; per-host set, clear, grouped-host refusal
(no duplicate slot created, `root_for_host` still returns the grouped root) and
the 10-slot cap; log reset clearing the mode, the single directory and every
per-slot log directory; the new `defaults` failure stage recorded on a failed
preference write, with the value kept this-run-only and the saved mirror
untouched; `context_line` rendering and its `[NOT SAVED]` marker;
`explain_last_failure` for the `defaults` stage and for "nothing recorded";
the git-references labels and the diagnostics entries rendering; back-label
routing for input source and directory config; the download submenu's reset
label; apply-from-a-nested-screen unwinding to the caller with
`routing_apply_done`, `routing_confirmed` and the config written; idempotent
re-apply; a log-mode change applying and persisting through the single path;
`write_config` having exactly one call site, inside `finalize_routing`;
review rendering `DOWNLOAD PREVIEW`, returning 1 from `[0]` and printing the
discard notice; and the `---` separator count.

Added by the v0.1.7 gate: `grep -c 'kind=\$url_kind'` = 0 and
`grep -c 'type=\$url_kind'` = 2 (the length-preserving log-label rename); the
byte and line counts are unchanged from v0.1.6 (170,459 / 4,811 — corrected by
#68; the published figure was 170,464) because the rename is 4→4 characters at
two sites; the sha256 is recomputed after the rename. The v0.1.6 cells still
pass — v0.1.7 changes no behaviour. The Error dictionary is documentation and
adds no runtime cells.

Added by the v0.1.8 gate: nothing runtime, by design. v0.1.8 is a
documentation-only release — the legacy history expansion (#22) — so
`passiveclone.sh` is byte-identical to v0.1.7 and every cell above still passes
unchanged. The gate for that release was a documentation gate plus an
unchanged-script proof: confirm the script's sha256, byte count and line count
are exactly v0.1.7's; then check the README's structure and confirm the line
count grew rather than shrank. Every legacy claim must cite its source and every
gap must be labelled, not filled.

Added by the v0.1.9 gate (run against the machine-derived candidate):
`bash -n` silent; one shebang anywhere; one `main "$@"`; zero `fi#!`; zero
`set -x`; `write_config` exactly twice; `kind=$url_kind` = 0;
`type=$url_kind` = 2; 196 functions, each defined exactly once (184 + 12 new).
Nested categories (#66): `models/q4` and `a/b/c/d` accepted; `a//b`, `/a`,
`a/`, `a/../b`, `.`, `..`, five levels, 65 characters, `a.b` and `a b` all
refused. Prompt/file parity follows from the single `category_valid`.
Containment (#66): `target_within_root` accepts a path under the root and
refuses `$root/repo/../../etc`, an empty root, and a wrong prefix.
Quit exit code (#65): `run_exit=0/1/2` with a requested 0 exits 0/1/2;
requested 3 and 130 keep their own codes. These cells must call `init_logging`
first — without it fds 3/4 do not exist and `pause_logger` dies under `set -e`,
which looks like a code failure but is a harness defect.
After-batch preference (#67): built-in `true`, `default_var` mapped to
`opt_exit_after_batch`, `after_batch_label` rendering both states.
Host normalization (#73): `GitHub.com, HuggingFace.co , github.com` →
`github.com,huggingface.co`.
Redaction (#69): `redact_one` on a credential URL leaves no token substring.

Added by the v0.2.0 gate (#79): the static suite now expects 201 functions,
each defined exactly once (196 + 5 new: `extra_refs_present`, `clone_mode_label`,
`clone_mode_active`, `clone_mode_warning`, `prompt_clone_mode`); `write_config`
still exactly twice (the clone-mode submenu writes only a preference, never
routing); `kind=$url_kind` = 0 and `type=$url_kind` = 2 unchanged.
Clone mode (#79): `opt_clone_mode` built-in `archive`; `default_var[clone_mode]`
mapped to `opt_clone_mode`; `default_clone_mode` validated as
`archive|standard|shallow` with a bad value rejected and the built-in used;
`clone_mode_label` and `clone_mode_active` rendering all three states;
`clone_mode_warning` firing for standard and shallow; `prompt_clone_mode`
appended at hub `[8]` and review `[9]` with no existing `[n]` hint moved.
Never-downgrade (#79): `history_sync` on a full-history repo under shallow mode
updates without truncation; on a shallow repo under archive/standard mode the
unshallow repair runs; under shallow mode it never runs.
Preservation (#79): `extra_refs_present` detects already-archived PR/MR refs so
standard/shallow keep them in the fetch; an unreadable ref listing fails closed
toward preservation.
Mode-aware assertion (#79): `verify_metadata` treats a shallow repo as expected
in shallow mode and BAD in archive/standard; an unreadable shallow state is
UNKNOWN in every mode; the metadata line, the item reason and the summary
`clone_mode:` line all name the mode.

Added by the v0.2.1 gate (#80): the static suite now expects 214 functions,
each defined exactly once (201 + 13 new: `cache_duration_valid`,
`cache_duration_secs`, `cache_expiry_label`, `cache_expiry_warning`,
`prompt_verify_cache`, `cache_fp`, `cache_capture_before`, `cache_record_path`,
`cache_collect`, `cache_record_read`, `cache_check_reusable`,
`cache_record_write`, `note_cached`); `write_config` still exactly twice (the
cache submenu writes only preferences, never routing); `kind=$url_kind` = 0 and
`type=$url_kind` = 2 unchanged; `opt_verify_cache` present.
Verification cache (#80): `cache_duration_valid` accepts `<n>d|h|m|s` and
rejects month/year/zero/garbage; `cache_duration_secs` converts each unit;
`cache_expiry_label` renders `indefinite` loudly; the three preferences
(`default_verify_cache`, `default_cache_expiry`, `default_cache_runs`) each have
their own `load_config` validation branch with a bad value rejected and the
built-in used; `ask_verify` gains `[7]` verification cache and SAVE moves to
`[8]`, with the hub (1–8) and review (0–9) unchanged.
Per-check reuse (#80): `cache_check_reusable` refuses on no record, an
unreadable record, an unknown format version, a fingerprint mismatch, anything
fetched into that check's scope, materialization work this run, a changed device
or clone mode, a prior non-OK or SKIPPED verdict, a tripped age or reuse-count
limit, cache off, or force-full; a missing `cksum` or an unreadable listing gives
an empty fingerprint and a fresh check. A reused check's date never refreshes;
the record is written only when the overall verdict is OK; a check that returned
OK without proving (Xet, skipped submodules) is recorded SKIPPED and never
reused. The summary gains a `verification_cache:` line and a per-item CACHED
VERIFICATION block.

Added by the v0.2.2 gate (audit hardening; **120 targeted regression cells**,
all passing): the static suite now expects 220 functions, each defined exactly
once (214 + 7 new − 1 removed); `write_config` still exactly twice (no menu
changed); `kind=$url_kind` = 0 and `type=$url_kind` = 2 unchanged.
Credential helper (C1): `host_token_present`; `auth_url_for_host` removed;
tokens from exported env only, never in URLs/argv/`.git/config`; clean `origin`;
helper file mode 0700 and removed by the EXIT trap; helper creation failure
fails closed; `git_rewrite_args` includes the isolated helper and applies to
both reset paths.
Transport (H1): known hosts force HTTPS; custom-host plaintext `http://` is
refused when a token is present; non-HTTPS `api_fetch` strips auth;
`parse_source_url` canonicalizes known-host `www.` only (custom `www.` stays
distinct); `url_authority` is derived from normalized host+port.
Cache transaction (C2/C3/H2/L1/L2): `cache_record_read` requires every key and
rejects odd lines, zero and future dates; `cache_record_invalidate` removes a
stale record on a non-OK verdict or a write/stage/install failure;
`mark_check_skipped` records Xet/skipped-submodule checks as SKIPPED so they
can never be reused. Cache records are written through a same-directory temp
file and atomic install, cleaned on failure.
Pagination/JSON (H3/H4): `safe_next_url` refuses non-HTTPS, cross-host,
credential-bearing, non-default-port and whitespace/control URLs; partial
listing failures, repeated cursors, malformed JSON, field newlines/control
characters and the 200-page cap return UNKNOWN; `bitbucket_collect` and
`json_field_lines` fail closed; `scrub_remote_token` keeps `origin` clean.
Pointer/re-smudge (M1/M2): `path_is_lfs_managed` honours `.gitattributes` via
`git check-attr -z filter`, counts only `lfs`/`xet` filters and fails closed
toward counting a pointer; `strategy_resmudge` backs up existing files,
restores on checkout failure and removes only partial newly-created files.
Submodule/refs (H2): submodule local I/O errors are ENV-FAIL; unreadable extra
refs fail closed; history sync failures fail closed. Locks/config (M4/M5/L3/L4):
`release_root_lock` / `release_all_root_locks` manage fds and `active_roots`;
roots are acquired in sorted order; contention rolls back every acquired lock;
the wait path resumes full acquisition; stale lock metadata is truncated through
the lock fd; config and lock paths refuse symlinks/non-regular files before and
after open, rechecked before install; same-dir `mktemp` mode 0600, `mv -fT`,
temp cleanup on failure.

Added by the v0.2.3 gate (#82): the static suite still expects 220 functions,
each defined exactly once — the one-line split adds no function;
`write_config` still exactly twice; `kind=$url_kind` = 0 and `type=$url_kind` = 2
unchanged; `auth_url_for_host` still 0. A new static assertion proves the #41
class is gone: `grep -c 'local root=\$1 fd='` = 0.
New cells: `release_root_lock` called directly with no `root` variable in scope
under `set -u` returns 0, closes the fd and unsets the map entry (pre-fix: the
shell died with `root: unbound variable`); a caller holding a *different* `root`
releases the argument's fd, not the caller's (pre-fix: wrong-fd lookup, the exact
#41 mechanism). Unchanged and re-run: `release_all_root_locks` releasing every
held root and clearing `active_roots`; acquire → busy → release → re-acquire;
symlink/non-regular lock refusal (rc 2); stale-metadata truncation through the
lock fd; sorted acquisition, contention rollback and wait-path resume.

Added by the v0.2.4 gate: the static suite now expects 221 functions, each
defined exactly once, and adds `format_runtime` to the key-function list;
`write_config` stays exactly twice; `kind=$url_kind` = 0 and `type=$url_kind` = 2
unchanged; `auth_url_for_host` still 0; `local root=$1 fd=` still 0. Targeted
cells cover `format_runtime` (zero, seconds, minutes, hours, days and rollover)
and `write_report` summary rendering: `runtime duration:` directly after
`ended:`; top summary keeps the full pre-flight and ITEMS blocks without
`TOTALS:`/`EXIT CODE:`; bottom order is dead/broken/refused list, filtered
pre-flight (no OK rows), non-OK ITEMS only (all seven non-OK statuses copied with
path/reason/skipped/cached lines, OK and expanded creators excluded), totals,
exit code, exact duplicated metadata block, then log/summary paths; the reworded
dead-link heading; an all-OK run still prints the bottom section headers with no
rows. The README structure gate grows the v0.2.4 anchor and 19 changelog
versions; Development pins the measured v0.2.4 size/lines/hash/functions and adds
the `format_runtime` grep; historical v0.2.3 measurements are recorded from the
tag; `AGENTS.md` is tracked through the `.gitignore` allowlist.

Added by the v0.2.5 gate (feature and audit-hardening pass; **727 targeted
regression cells across nine scratch suites**, all passing): the static suite
now expects 240 functions, each defined exactly once (221 + 19 new:
`begin_batch`, `http_filename_from_line`, `load_retry_state`, `path_is_mountpoint`,
`place_summary_dests`, `prompt_summary_dirs`, `redact_line`, `resolve_physical_path`,
`retry_item_retryable`, `retry_state_valid_file`, `run_clone_capture`,
`run_retry_failed`, `sha256_file`, `strict_authority`, `summarydir_for_root`,
`summary_routing_label`, `verify_hf_crucial_files`, `verify_worktree_hash`,
`write_retry_state`); `write_config` stays exactly twice; `kind=$url_kind` = 0,
`type=$url_kind` = 2, `auth_url_for_host` = 0 and `local root=$1 fd=` = 0
unchanged; all nine new helper categories are added to the key-function list.
Central redaction and 5xx summarising: every log line/section/prompt/URL passes
`redact_line`/`redact_secrets`/`redact_one`; a long signed 5xx URL becomes
`HTTP <status> failure: <filename> (signed URL summarised)` without weakening
redaction; token prefixes are never printed (source/length only); malformed,
credential-bearing or out-of-range authorities are refused; Python helpers run
with `python3 -I` and creator pagination truncation returns UNKNOWN. Paths and
reporting: physical symlink containment and refusal of escaping targets; mountedness
proof via `/proc/self/mountinfo` → `findmnt` → `mount`; `/run/media/<user>`
without a label refused; all-refused completed batch writes summary, `TOTALS`
BAD, `EXIT CODE: 1`, `run_exit=1`; quit-before-batch stays 0; `begin_batch`
resets `report_written`; interrupts mark queued targets NOT-ATTEMPTED; summary
routing defaults `follow-log` and `default`/`single`/`perslot`, `summary_dir`,
`slotN_summarydir` route/mirror independently; summary metadata gains
`summary mode:` and the nine-flag `settings:` line with `worktree_hash=`.
Retry failed links: raw retryable source URLs persist at
`$config_dir/retry-urls` mode 0600 through same-directory temp + atomic install,
refusing symlink/non-regular/unreadable paths; display is count/redacted only;
hub `[9]` routes through parse → preflight → review → batch; post-retry rewrite
removes finished/non-retryable entries and deletes the file when empty.
Worktree hash: index listing, batched `git hash-object --no-filters`, symlink
targets, LFS pointer validation + SHA-256/size comparison, Xet skipped honestly,
missing tool/unreadable/invalid-pointer/unsupported-filter fail closed, never
cached; `ask_verify` appends `[9]` and preserves `[1]`–`[8]`, `[5]`/`[6]`/`[8]`
include all five checks, label renders `5/5`/`0/5`/`n/5` and `ALL FIVE OFF`.
Commit-graph/MIDX: verify only existing artifacts via `git rev-parse --git-path`;
absent informational, OK/BAD/UNKNOWN/ENV-FAIL handling; cache format 2 folds
artifact fingerprints into the fsck key. HF: stale refresh compares size and
`oid sha256:` with honest no-tool/unreadable/absent/symlink/non-regular states
and never claims all-match without proof; crucial-file completeness for model
repos checks weights/config/tokenizer and every `*.index.json` shard, failing
closed on tree inspection failure and counting crucial symlinks BAD. #61 stale
`index.lock` classifier and #62 fresh-fsck + live-remote-HEAD skipped-proof (and
fail-closed paths when off/cached) covered; TTY progress bar renders only on a
TTY from the redacted stream through `tee`, output file matches non-TTY.
README structure gate grows the v0.2.5 anchor (`v025`) and 20 changelog
versions; Development pins the measured v0.2.5 size/lines/hash/functions and the
new helper list; historical v0.2.4 measurements stay recorded from the tag;
`AGENTS.md` records v0.2.5 conventions and gate expectations.

**README structure gate** (anchored, so the gate does not count its own prose —
#78):

```bash
grep -c '^# passiveclone$' README.md                 # 1
grep -c '^<!-- CHANGELOG:BEGIN -->$' README.md       # 1
grep -c '^<!-- CHANGELOG:END -->$' README.md         # 1
grep -c '^<a id="v025"></a>$' README.md              # 1
grep -c '^<a id="v024"></a>$' README.md              # 1
grep -c '^<a id="v023"></a>$' README.md              # 1
grep -c '^<a id="v022"></a>$' README.md              # 1
grep -c '^<a id="v021"></a>$' README.md              # 1
grep -c '^### v0\.' README.md                        # 20 with v0.2.5
grep -c '^```' README.md                             # even
```

Table rows intact on single lines; no real `<strong>` tags; no spaced anchors
(`grep -n '<a id=[^"]'` empty); line count grew rather than shrank.

The old unanchored patterns counted the gate description itself. Measured on
README.md at v0.1.8: `^# passiveclone` matched 2 (line 1, and the
`# passiveclone configuration …` comment inside the config example fence);
`CHANGELOG:BEGIN` and `CHANGELOG:END` matched 3 each (the real markers plus
the two prose descriptions); `<a id="v018"></a>` matched 3; `<strong>`
matched 2, both inside the prose saying "zero `<strong>`". Four of the seven
assertions could never pass on the file that shipped. Anchor the patterns, and
count `<strong>` as a real tag rather than a substring.

**What it does NOT cover (stay manual).**

Mounted-drive subfolder creation (needs a real mounted drive).
Adopting your real multi-TB archive with zero bytes re-downloaded.
Real network clones / updates and the full verification path.
A real HF update whose upstream binary changed (#70) — the size + SHA-256 truth
refresh needs a live repo with a changed LFS object to prove end to end.
A real HF model repo with missing crucial files, a missing index shard, or an
unreadable tree; and a real commit-graph/MIDX corruption or invalid artifact.
A real worktree bit-rot (same-size byte change) and a real Xet-pointer checkout
to exercise the skipped-proof path.
An interrupted clone, then a retry (#71) — proving the partial-repo switch
and the husk NETWORK-SKIP path.
Retry failed links end to end on real failures (a NETWORK-SKIP batch, hub `[9]`,
raw state file mode 0600, redacted display, post-retry rewrite/removal).
Flipping a ref switch OFF and re-running in archive mode (#72) — proving the
prune warning fires and that the archived refs really are pruned.
A fresh clone in each clone mode, a shallow→archive heal, and a standard
update of an archive repo proving the PR/MR refs survive (#79).
The verification cache end to end (#80): a first run that checks everything and
writes records, then a second run where only one repo changed — that one is fully
checked and the rest reuse their records and say CACHED VERIFICATION; a reused
record's date staying put; an expiry or reuse limit tripping and forcing a fresh
check; force-full ignoring every record; and a deleted repo's record going with it.
An authenticated private-repo clone through the per-run credential helper
(v0.2.2, C1) — the helper's output was exercised locally, but a real server
accepting it needs a real token and a real private repo.
Real network pagination listing, and a real `.gitattributes` LFS/Xet repo
pointer scan (v0.2.2, H3/H4 and M1).
GitHub discovery on a machine logged in via `gh auth login` (#76) — the
startup AUTH line must name the source; a private repo must clone.
The three leak greps (run them after an authenticated run), including the
full-token grep (#12).
Ownership refusal for a dir owned by another user (needs root to set up).
Interactive flows: hub → directory config → download → per-host → host
navigation and the `[Enter]` unwind from each level; the log screen;
diagnostics `[1]` / `[2]`; the settings, help and clone-mode submenus; the
verification-cache submenu (`[2]` → `[7]`) and its expiry / reuse-limit / force-full
choices; the summary-directory submenu (`[3]` in directory config) and its
follow-log/default/single/perslot choices; the worktree-hash `[9]` toggle and its
effect on labels/tests; the retry failed links hub `[9]` flow and redacted
display; the save-or-discard quit prompt; the post-failure ask; review `[1]` /
`[6]` / `[8]` / `[9]` re-entry and `[0]` discard; the verification screen's
flip/save loop; the per-prompt "and SAVE as default" choices; marker↔context-line
consistency; and "Ctrl+C must never prompt".
The TTY progress bar on a real terminal (including Ctrl+C and non-TTY
equivalence); real mounted/unmounted drive behaviour with the new mountedness
proof; and the #61 stale-`index.lock` remedy path on a real interrupted git
operation.
Two concurrent instances saving a preference at the same moment (needs two
terminals and a real config), and multi-root lock contention across two
terminals (v0.2.2, M4/M5).

These are listed as `MANUAL` in the harness output so you know exactly what is
left. The harness exit code is 0 only if every automatable cell passed.

**How to read the output.** Each cell prints `PASS <name>` or `FAIL <name>`; on
FAIL the captured function output is shown indented so you see the reason. The
final line is `RESULT: pass=<n> fail=<n> manual=<n>`. A non-zero exit means at
least one automatable cell failed — fix it and re-run before tagging.

<a id="development"></a>
## Development

For working on passiveclone itself (not needed to use it): a checkout holds
`passiveclone.sh`, `README.md`, `AGENTS.md`, `.gitignore`, and `.git`. Tracked
files: the four above, excluded by an allowlist `.gitignore`:

```gitignore
/*
!/passiveclone.sh
!/README.md
!/AGENTS.md
!/.gitignore
```

`passiveclone-gate.sh` is not committed (#74); building it is a planned
enhancement, and it needs `!/passiveclone-gate.sh` added to that allowlist first.
Before v0.1.9 this section listed four tracked files including the harness; the
remote had only three tracked files from v0.1.9 through v0.2.3, and four since
v0.2.4 (`AGENTS.md` added).

Plain git only; internal VCS commands are parked. Explicit pathspecs only — never
`git add -A`. One commit per change set, gate every change, tag only gated
milestones, then `git push --atomic origin main <tag>`.

Keep the checkout out of any directory you also use as a download directory —
not because the tool refuses it (it warns and proceeds), but because `git status`
should not walk your archives.

### Assembly verification (mandatory since #40)

If the script arrives in fragments, assemble first and gate the assembled
file — never the fragments. v0.1.2 shipped a 1.8 MB concatenation because the
parts were checked and the joined file was not.

```bash
cat p1 p2 p3 p4 p5 p6 > passiveclone.sh
sha256sum passiveclone.sh
bash -n passiveclone.sh                            # must be silent
grep -c '#!/usr/bin/env bash' passiveclone.sh      # 1  (anywhere, NOT ^#)
grep -c 'main "\$@"' passiveclone.sh               # 1
grep -c 'fi#!' passiveclone.sh                     # 0  ← the v0.1.2 seam
grep -c 'set -x' passiveclone.sh                   # 0
grep -c 'opt_verify' passiveclone.sh               # 0
grep -c 'ask_run_options' passiveclone.sh          # 0  (removed in v0.1.5)
grep -c 'prompt_routing' passiveclone.sh           # 0  (renamed in v0.1.5)
grep -c 'routing menu' passiveclone.sh             # 0  (stale-hint sweep)
grep -c 'apply_log_routing' passiveclone.sh        # 0  (removed in v0.1.6)
grep -c 'prompt_log_location' passiveclone.sh      # 0  (renamed in v0.1.6)
grep -c 'EXPECTED LOCATIONS' passiveclone.sh       # 0  (renamed in v0.1.6)
grep -c 'write_config' passiveclone.sh             # 2  = definition + ONE call site
grep -c 'kind=\$url_kind' passiveclone.sh          # 0  (renamed in v0.1.7)
grep -c 'type=\$url_kind' passiveclone.sh          # 2  (v0.1.7)
grep -c 'opt_clone_mode' passiveclone.sh           # >0 (new in v0.2.0)
grep -c 'default_clone_mode' passiveclone.sh       # >0 (new in v0.2.0)
grep -c 'prompt_clone_mode' passiveclone.sh        # >0 (new in v0.2.0)
grep -c 'opt_verify_cache' passiveclone.sh         # >0 (new in v0.2.1)
grep -c 'default_verify_cache' passiveclone.sh     # >0 (new in v0.2.1)
grep -c 'cache_record_name' passiveclone.sh        # >0 (new in v0.2.1)
grep -c 'prompt_verify_cache' passiveclone.sh      # >0 (new in v0.2.1)
grep -c 'host_token_present' passiveclone.sh       # >0 (new in v0.2.2)
grep -c 'path_is_lfs_managed' passiveclone.sh      # >0 (new in v0.2.2)
grep -c 'mark_check_skipped' passiveclone.sh       # >0 (new in v0.2.2)
grep -c 'cache_record_invalidate' passiveclone.sh  # >0 (new in v0.2.2)
grep -c 'safe_next_url' passiveclone.sh            # >0 (new in v0.2.2)
grep -c 'release_root_lock' passiveclone.sh        # >0 (new in v0.2.2)
grep -c 'release_all_root_locks' passiveclone.sh   # >0 (new in v0.2.2)
grep -c 'auth_url_for_host' passiveclone.sh        # 0  (removed in v0.2.2)
grep -c 'local root=\$1 fd=' passiveclone.sh       # 0  (#41-class line, split in v0.2.3)
grep -c '^format_runtime(){' passiveclone.sh       # 1  (new in v0.2.4)
grep -c '^redact_line(){' passiveclone.sh          # 1  (new in v0.2.5)
grep -c '^path_is_mountpoint(){' passiveclone.sh   # 1  (new in v0.2.5)
grep -c '^resolve_physical_path(){' passiveclone.sh # 1 (new in v0.2.5)
grep -c '^verify_worktree_hash(){' passiveclone.sh # 1  (new in v0.2.5)
grep -c '^verify_hf_crucial_files(){' passiveclone.sh # 1 (new in v0.2.5)
grep -c '^run_clone_capture(){' passiveclone.sh    # 1  (new in v0.2.5)
grep -c '^place_summary_dests(){' passiveclone.sh  # 1  (new in v0.2.5)
grep -c '^write_retry_state(){' passiveclone.sh    # 1  (new in v0.2.5)
grep -c '^begin_batch(){' passiveclone.sh          # 1  (new in v0.2.5)
grep -c 'summary_mode' passiveclone.sh             # >0 (new in v0.2.5)
grep -c 'opt_worktree_hash' passiveclone.sh        # >0 (new in v0.2.5)
grep -c 'default_worktree_hash' passiveclone.sh    # >0 (new in v0.2.5)
grep -c 'retry_file' passiveclone.sh               # >0 (new in v0.2.5)
grep -cE '^[A-Za-z_][A-Za-z0-9_]*\(\)\{' passiveclone.sh   # 240 for v0.2.5
grep -oE '^[A-Za-z_][A-Za-z0-9_]*\(\)\{' passiveclone.sh | sort | uniq -d   # empty
wc -c passiveclone.sh
wc -l passiveclone.sh
tail -c 3 passiveclone.sh                          # fi, no trailing newline
```

Parts 1–5 each end with a newline; part 6 does not add one.

The v0.2.5 assembled sha256 is
`538bc006b746aee429f31f273222a528a46a3db1cd18aff82e2be883a2ef5cbc`, **281,997
bytes**, **7,690 lines**, **240 functions** — measured from the prepared copy at
gate time (not guessed, #68). v0.2.5 adds the v0.2.5 feature/audit pass and 19
new helpers (described in the [v0.2.5 changelog entry](#v025)): +57,843 bytes,
+1,410 lines and +19 functions over v0.2.4's 224,154 / 6,280 / 221.

The tagged/archived v0.2.4 assembled sha256 is
`588e1d5d72d9580af6bf115d0a79a1361d3d16b317dbef5d8cd982b6ddc5cd41`, **224,154
bytes**, **6,280 lines**, **221 functions** — measured from the gate copy
before publication (not guessed, #68). v0.2.4 adds the summary runtime line and
bottom recap, and the `format_runtime` helper: +2,144 bytes, +69 lines and one
function over v0.2.3.

The tagged v0.2.3 content measures
`db0f3e85747d91dd6b84214c47408eb077c48b6cc398f4e3ffe0dea17831b74a`, 222,010
bytes, 6,211 lines, 220 functions; v0.2.3 is v0.2.2 plus the one-line
`release_root_lock` split (#82), one line becomes two and the function count is
unchanged. The tagged v0.2.2 content measures
`0f425cedb423c0c67b6e38f924327513ba1716e2bcd8d34c16e7b8e0fe398773`, 222,004
bytes, 6,210 lines, 220 functions; v0.2.2 closed the security and reliability
audit findings over v0.2.1. The tagged v0.2.1 content measures
`0ee44dbf3041a58c420d3303b43f222fcfa776e613b7978c2a9be6b924ac1a33`, 208,039
bytes, 5,827 lines, 214 functions. The v0.2.0 assembled copy was measured at
189,874 bytes, 5,391 newlines, 201 functions,
sha256 `417178d031d1019a8f96f061f09586c738a2ee2b5a50af6c71ceee2a3eb3dc60`; its
entry records that the full gate was skipped by request. v0.2.0 was tagged on
2026-12-25 (`7a88c42`). Hash the assembled copy before publishing, and if it
differs from the published v0.2.4 hash, reconcile the script first and correct
these numbers.

Historical base hashes, measured from the tags (#68):

```
v0.1.6         183f7f164bc5e729cd84b0b92419a8ea392d57b046bc6bd9c342316be0f8172e
v0.1.7         d8256775a546fad5605f1086b32d130ca2646b9ccd787e6517dd7206cfe35b16
v0.1.8         d8256775a546fad5605f1086b32d130ca2646b9ccd787e6517dd7206cfe35b16
README v0.1.8  f7b5b83b49d4fb09c42804bff1dff899e7cc6255bcfb2d6072f4d9b6a3a673ec
v0.2.0         417178d031d1019a8f96f061f09586c738a2ee2b5a50af6c71ceee2a3eb3dc60
v0.2.1         0ee44dbf3041a58c420d3303b43f222fcfa776e613b7978c2a9be6b924ac1a33
v0.2.2         0f425cedb423c0c67b6e38f924327513ba1716e2bcd8d34c16e7b8e0fe398773
v0.2.3         db0f3e85747d91dd6b84214c47408eb077c48b6cc398f4e3ffe0dea17831b74a
```

v0.1.6, v0.1.7 and v0.1.8 are each 170,459 bytes / 4,811 newlines / 184
functions, ending at `fi` with no trailing newline. The published figures
(170,464 bytes, 168 functions, v0.1.6 base `6f99af8f…`) did not match the tags;
#68 records both readings and names the tag-measured values authoritative. There
is no surviving record of what artifact produced the published numbers. The
README's own v0.1.8 hash was never pinned before; it is now.

Each key function must be defined exactly once:

```bash
for f in canonical_path join_path display_path routing_mode active_tag \
          normalize_routing place_log mount_point_of write_config write_defaults \
          save_default default_marker verify_label ask_verify verify_item \
          review_settings write_report main main_hub prompt_directory_config \
          show_overview cache_overview ensure_routing_applied root_alive \
          classify_local_io failure_reason end_batch mark_not_attempted \
          log_run_plan combine_verdict prompt_download_dirs prompt_log_dirs \
          prompt_per_host prompt_custom_slots prompt_git_refs prompt_diagnostics \
          apply_from_menu routing_confirmed_block context_line input_menu \
          explain_last_failure category_valid target_within_root redact_one \
          normalize_host_list prune_warning hf_refresh_stale after_batch_label \
          prompt_settings prompt_help show_token_help gh_token_from_cli \
          gh_token_from_hosts_file resolve_github_token finish \
          extra_refs_present clone_mode_label clone_mode_active \
          clone_mode_warning prompt_clone_mode \
          cache_duration_valid cache_duration_secs cache_expiry_label \
          cache_expiry_warning prompt_verify_cache cache_fp cache_capture_before \
          cache_record_path cache_collect cache_record_read cache_check_reusable \
          cache_record_write note_cached \
          host_token_present path_is_lfs_managed mark_check_skipped \
          cache_record_invalidate safe_next_url release_root_lock \
          release_all_root_locks format_runtime \
          begin_batch http_filename_from_line load_retry_state \
          path_is_mountpoint place_summary_dests prompt_summary_dirs \
          redact_line resolve_physical_path retry_item_retryable \
          retry_state_valid_file run_clone_capture run_retry_failed \
          sha256_file strict_authority summarydir_for_root \
          summary_routing_label verify_hf_crucial_files \
          verify_worktree_hash write_retry_state; do
    printf '%-26s %s\n' "$f" "$(grep -c "^$f(){" passiveclone.sh)"
done
```

v0.2.2 defines 220 functions, each exactly once: 214 from v0.2.1 plus seven
new, one removed (`auth_url_for_host`). The seven new functions are
`host_token_present`, `path_is_lfs_managed`, `mark_check_skipped`,
`cache_record_invalidate`, `safe_next_url`, `release_root_lock`, and
`release_all_root_locks`. v0.2.3 keeps 220 — the one-line split adds no function.
v0.2.4 adds `format_runtime` for 221 functions, each defined exactly once.
v0.2.5 adds the 19 functions listed in the [v0.2.5 changelog entry](#v025), for
240 functions, each defined exactly once; `write_config` remains exactly twice,
`kind=$url_kind` 0, `type=$url_kind` 2, `auth_url_for_host` 0 and
`local root=$1 fd=` 0.

A trailing newline on every fragment except the last prevents the `fi#!` seam
entirely. If a duplicate is suspected, compare hashes before deleting anything:
`sha256sum p5 p6`.

<a id="lessons"></a>
## Lessons (inherited, keep alongside the changelog)

A Python verifier lost indentation, printed nothing, `""` became 0, and the
script claimed success over a tree of stubs → pure bash + fail-closed `-1`.

Process substitution swallows exit status → inventory to a temp file, exit
checked. Same for `lfs ls-files | grep -c` → capture listing and exit separately.

Inverting clone/materialize order invents fake local root commits.

`xargs` parses quotes: an apostrophe in a URL killed it → parameter expansion only.

Verdict functions are called `fn || v=$?`, never `v=$(fn)`.

A variable assigned inside `$( )` cannot reach the parent — derive such flags
in the main shell.

In bash arithmetic an empty string equals 0 — validate before `-eq`.

An empty variable in a `"$ROOT"/*` guard degenerates to `/*` — refuse when
unbound. An unchecked marker write is a fail-open hole — check it.

Name every guard after the resource it protects; re-check every expression
built from a variable when its lifecycle changes.

A guard placed before a branch can make that branch unreachable: filtering
candidates through the full validator silently removed every missing removable
path, so the advice meant for exactly those paths could never print.

A concept can outlive its reason. "Code folder" was real when the archive lived
beside the script; once the script became standalone it was only a constraint
on the user. Ask what the guard actually protects before keeping it.

Identity must live outside the thing the user is expected to delete. A
marker inside `repo/` cannot prove ownership of a directory whose `repo/` was
wiped. Put the authoritative marker at the root; heal the payload by construction.

A PID is not a persistent identity. It dies with the process and is
recycled. Persistent handles are names and paths; per-run uniqueness is the
runid. Concurrency is solved by host routing plus a kernel lock, not by PID.

A hardcoded prefix plus copied indices is a silent off-by-N. `IFS='/' read -r -a`
keeps the leading empty field, so in `/run/media/<user>/<label>` the user and
label are `c[3]` and `c[4]`. The `/media` branch looked identical and was right
only because its format string consumed the `media` component. Derive indices
from the array you actually built, and assert the derivation once per prefix —
including the modern one.

A fail-closed guard can disguise its own bug as an environment problem. The
refusal said "unmounted drive" while the arithmetic was wrong, so the message
blamed the machine. When a guard refuses, check the derived value it printed
before believing its diagnosis.

A correct write order is not enough if the state is invisible. Persistence
was deferred to `[Enter]` for good reason, but nothing showed that a commit step
existed, the label said "saved", and quitting discarded silently. The user read
it as data loss. Show the pending state, name the moment, announce the discard.

Idempotence is part of the contract for anything a menu can re-enter.
`ensure_layout` was built idempotent and survived re-entry; `place_log` was not,
and two menu options quietly depended on it — `mv` onto itself returned 1 and
turned "confirm" into an infinite loop.

A guard on downloads does not automatically guard the config. Review `[9]`
wrote the config even when applying the change had failed: an accidental
force-save. Fail-closed has to be stated for persistence explicitly, and an
override that nobody asked for is a bug, not a feature.

Two spellings of one path are two identities to a string comparison.
Canonicalize at every entry point into a table, or dedupe and locking will
disagree with the filesystem — a run can end up contending with its own lock.

A line-anchored count is not a duplication check. `grep -c '^#'` returned 1
on a file that was thirteen copies of the script, because every seam shebang sat
mid-line (`fi#!/usr/bin/env bash`, no newline). Count occurrences anywhere, count
function definitions, bound the size, and run `bash -n` on the assembled
file. Checking the fragments proves nothing about the join.

A binary switch can hide a 3000× cost difference. On a real 951 GB archive
`git fsck` took 1 second and `git lfs fsck` took 49 minutes. One `full`/`quick`
switch meant escaping the expensive check also threw away the cheap one. When
two things under one toggle differ by orders of magnitude, the toggle is the
bug — split it and show the costs side by side.

Preferences and decisions are different kinds of state. A preference is
safe to reuse blindly; a decision is consent or a destructive act. Letting
"always delete" or "always continue past dead links" become a saved default
would quietly eat the safety contract. Offer save only where reuse is harmless.

Two write timings are fine if each label names its own. A path must be
validated and built, so its write is deferred to `[Enter]`. A preference has
nothing to validate, so it is written the moment you save it. The confusion in
#27 was never the deferral — it was the label claiming "saved" before the write.

A convenience writer that regenerates the whole file can smuggle unvalidated
state. Saving one preference by re-emitting the in-memory routing table would
have persisted paths that never passed a check — #29 again, through a new door.
Copy the routing lines verbatim from disk and replace only your own keys.

Word expansion happens before the builtin runs, so `local a=$1 b=$a` reads the
OLD `a` — fatal under `set -u` (#41). Capture a cross-reference on its own line.

Validating a path once is not a lifetime guarantee; removable media can vanish
mid-run (#42). Re-check liveness before every target.

A report writer that swallows its own mkdir failure loses the evidence of the
failure it existed to record (#44). Verify the destination is writable, fall
back, and announce the relocation.

Hand-transcribing thousands of lines through chat is a lossy channel; `bash -n`
catches parse errors, not semantic drift. Per-part and assembled hashes turn
silent corruption into a loud, detectable mismatch.

Tool availability is not stable across turns; a delivery plan that depends on a
tool needs a fallback that does not (an anchor-asserted applier that gates its
own output). When the tool is gone, say which parts were machine-derived and
which were reconstructed instead of implying both were verified.

Fragment/revision explosion is itself a defect — keep one canonical name per
part; a revision replaces, never coexists.

Renumbering a menu invalidates every `[n]` hint elsewhere; a stale key hint is a
false label. Sweep them all with a grep, not from memory. Append new entries
instead, and the sweep is unnecessary (v0.1.9).

A cached panel must be labelled as a snapshot, and any part that must agree with
live markers cannot be cached.

A code fence inside a delivered file breaks a same-length outer fence; wrap the
delivery in a longer fence than any inner one.

A partial duplicate of an apply path is a bug factory (#54). `apply_log_routing`
was a 15-line copy of `finalize_routing` that skipped root validation, healing
and locking because "those already happened". Every rule the original owns had to
be re-implemented or deliberately skipped in the copy, and both #28 and #29 came
from the copy disagreeing with the original. Patching the copy fixed the
instances; deleting the copy fixed the class. When a shortcut needs its own
validation, ordering and idempotence, it is not a shortcut — it is a second
implementation.

A checklist that shows a value the code does not use is a false label (#55).
`prompt_per_host` matched a slot only on an exact single-host string, so typing a
path for a host inside a grouped slot appended a second slot — and
`root_for_host` returns the first match, so the new path was silently ignored and
a slot was burned. Show the grouped provenance and refuse the duplicate.

Two keys for one action is a defect the user notices before you do (#56). The
input menu had `[4] quit` and `[q] quit` and no way back; custom slots had
`[Enter] back` and `[0] back`. One key per action, and if a convenience alias
exists, label it as an alias.

Reference material on every screen is a tax, not a feature (#59). The overview
was ~75 lines above every menu, so each choice cost three screens of scroll —
and nesting made it worse. Print it once at startup, put it on demand behind one
key, and keep the live state to a single line that is always visible.

A comment is not output. `# line break` inside a script prints nothing at all;
a visible separator has to be a real line inside the quoted prompt string. Use
`---` and the user can see the grouping in any terminal.

A label rename is not a key rename (v0.1.7). `kind=` → `type=` changed two display
strings and nothing else; the internal `url_kind` / `it_kind` identifiers and every
config key stayed, so there is no migration and no behaviour change. A
length-preserving rename keeps the byte and line counts, which makes the gate's
size sanity check still meaningful — only the sha256 differs.

A troubleshooting dictionary is documentation, not a verdict (v0.1.7). Benign
rows say "not a failure, do not fix it" so the table cannot talk you into
deleting a good archive; anticipated rows are labelled not-yet-observed so it
never claims a run that did not happen. Recoverable local states (#61, #62) get
a manual remedy now and a classifier later — fail-closed in the meantime, never
a false success.

One archive can carry two date semantics, and both are true (v0.1.8). The alpha
lineage was reconstructed from snapshot folders, so `VERSION-MAP.txt` dates a tag
by the snapshot's file mtime while the hand-written changelog dates it by when
the change was made. For two milestones those differ by days. Neither is wrong;
they measure different events. Show both, name which one is authoritative for
the tag, and record the delta — silently picking one would erase real evidence.

A cancelled project's README can be the only surviving history (v0.1.8). The
beta rewrite left no `.git` at all: three files, one of them a 37 KB README that
carries the whole narrative — and, inside it, the entire alpha changelog,
relabeled and scrubbed. When the commits are gone, the document is the artifact.
Read it as a primary source, and say plainly which parts of the story it cannot
prove.

Provenance must name its own scrubbing (v0.1.8). The beta README states exactly
what it changed on the way through: alpha relabeling, fingerprint scrubbing
(distro/WM → generic Linux, timezone offsets → date-only), markdown structure
repair. That single sentence is what makes the copy trustworthy — a reader can
tell distortion from damage. Any history that passes through a rewrite owes the
same disclosure.

A prefix test is not a containment check (v0.1.9). `[[ $target != "$root/repo/"* ]]`
passes `$root/repo/../../…`. It was unreachable while the category regex forbade
`/` and `.`, so it was not a live bug — but loosening that regex would have made
it one. Harden the guard in the same commit as the loosening, and name what it
was protecting (#66).

A verdict the process does not carry is a verdict nobody reads (v0.1.9). The
summary said `EXIT CODE: 1` while the process exited 0, because quit hardcoded
`finish 0`. Anything scripting around `$?` read success. The exit code is part of
the report, not a separate courtesy (#65).

A cheap check that only looks for one failure shape can bless a different one
(v0.1.9). The pointer scan asks "is this still a stub?" — old real bytes answer
"no" and pass. When upstream changed the file, that is a stale archive reported
complete. Ask what the cheap check does not see before trusting it with the
expensive check turned off (#70).

A retry must look at what the last attempt left behind (v0.1.9). Cloning again
into the partial directory it just created fails "destination path already
exists", and a generic classifier calls that BAD — a wifi blip recorded as a dead
repo. Inspect the leftover and change strategy, don't repeat the same command
(#71).

Turning a preservation feature off is a destructive act (v0.1.9). Disabling PR
refs makes the next `--prune` delete the archived refs, often the only surviving
copy of closed-PR work. The log said so; the switch did not. Warn at the moment of
the choice, not only in the output afterwards (#72).

Exact matching is a silent fallback (v0.1.9). `GitHub.com` in a slot never
matched `github.com`, so routing quietly used the default while the screen showed
a path the code did not use — the #55 class again. Normalize at every entry point,
including the config loader (#73).

A gate that counts its own documentation is not a gate (v0.1.9). `^# passiveclone`
also matched the config example; `CHANGELOG:BEGIN`, the version anchor and
`<strong>` all appeared inside the prose describing the check. Four assertions
could never pass on the file that shipped. Anchor the patterns, and state the
count you actually expect (#78).

Discovery, not documentation, is what makes a login work (v0.1.9). Telling
users to run `gh auth login` would have been a false promise while the code read
only `GH_TOKEN`. Teach the command and implement the discovery in the same
release, or the tutorial is a lie (#76/#77).

A published number is a claim, and claims get measured (v0.1.9). Three
figures — byte count, function count, a base hash — were carried forward across
three releases without being re-measured against the tags, and all three were
wrong. "Recomputed at gate time" is not a pin. Measure the artifact you are
describing, and when a published number disagrees with it, record both and name
the authoritative one (#68).

A described file is not a shipped file (v0.1.9). The README devoted a whole
section to `passiveclone-gate.sh`, listed it as tracked, and marked the feature
`active` — for a file that was never committed. Documentation of an intended tool
must say it is intended, or a reader clones the repo and cannot find it (#74).

A mode is a choice about what to fetch next, not a licence to destroy what a
fuller mode already built (v0.2.0). Shallow mode meeting a full archive updates
it with full history and never truncates it; standard/shallow never delete
archived PR/MR refs. Upgrades heal (archive unshallows a shallow repo); downgrades
refuse. The never-downgrade rule is what lets a lesser mode coexist with the
archive contract instead of quietly eating it (#79).

Preservation closes the #72 hazard for the modes that did not opt into the
destructive prune (v0.2.0). When standard/shallow mode meets a repo that already
carries PR/MR refs, the refspec rides along in the fetch so `--prune` cannot
delete them. The destructive prune only happens when you explicitly turn a toggle
off in archive mode — a deliberate, warned choice, not a side effect of picking a
lesser mode (#79).

A mode-scoped claim is still a claim (v0.2.0). The verification header, the
metadata line, the item reason and the summary all name the clone mode, so a
shallow-mode OK is never read as a full-history archive. Materialization and
verification are orthogonal to the mode: what changes is what is fetched, not
whether truth is proven. Turning the mode down is not turning proof down (#79).

"Full clone" is a precise git term the default already satisfies (v0.2.0).
"Full" describes completeness of what you fetch per ref — complete history,
complete objects — not the total amount fetched. A stock `git clone` is already a
full clone; the archive mode is a full clone plus extra ref namespaces, not a
"fuller" history. Naming the archive "full" would imply the standard mode is
shallow or partial, which is false. Size is not the naming basis: the archive's
extra bytes are extra refs, and on HF the familiar 2× is the LFS double-store
(worktree + `.git/lfs/objects`) present in every materialized clone, stock git
included — not PR refs and not a passiveclone defect.

Shallow saves git history, not model bytes (v0.2.0). On HF the weights dominate
and git history is mostly pointers, so `--depth 1` trims a small pack, not the
payload. The mode earns its keep on code repos with heavy history and PR traffic;
on HF it is a "current snapshot, no archaeology" choice. The screen says so, so
the menu never promises a size win it cannot deliver (#79).

A reused proof is a narrowed claim, not a fresh one (v0.2.1). CACHED
VERIFICATION means "these exact bytes passed this check on that date" — not
"just proved now". Reusing a check never refreshes its date: a fresh copy of an
old proof is still an old proof, and stamping today onto a check that did not run
today would let the receipt refresh itself forever, so the expiry you set would
never fire. When only one check re-runs, only that check gets today's date (#80).

A verification record must die with the bytes it describes (v0.2.1). The record
lives inside the repo's `.git/`, so deleting the repo deletes the record and the
next clone is fully checked. A root-level ledger was rejected: it survives a
`repo/` wipe, and a re-clone landing the same HEAD would claim "verified" about
bytes that were never checked. Identity that outlives its subject is a false
claim (#80).

Per-check keying is what makes a cache safe to share across checks (v0.2.1).
Each reusable check is keyed on its own contents — fsck on refs + HEAD, lfs fsck
on the LFS OID inventory, submodule fsck on the gitlink shas — so a change
invalidates only the check it affects. New PR refs add git objects, not LFS
payloads, so they invalidate fsck (~1 s) but not lfs fsck (~49 min). A single
"invalidate on any change" flag would throw away the expensive check's reuse for
a cheap change — the #36 cost-asymmetry lesson, applied to caching (#80).

CACHED VERIFICATION is not SKIPPED (v0.2.1). A cached check ran and passed on an
earlier date and is being reused because the repo is unchanged; a skipped check
did not run at all. Both narrow the claim — cached in time, skipped in scope —
and neither is a fresh pass. A check that returned OK without proving (Xet,
skipped submodules) is recorded SKIPPED and never reused, so "OK" never silently
becomes a reusable proof it did not earn (#80).

A helper that only works because its caller happens to scope a variable is
latent, not correct (v0.2.3). `release_root_lock` read the caller's `root` through
a same-line `local` cross-reference; the shipped path worked by accident because
the sole caller's loop variable matched the argument. A direct call under
`set -u` died, and a caller with a different `root` would have released the wrong
fd. Capture a cross-reference on its own line, and add a direct-call regression
cell so the next reintroduction fails the gate instead of shipping (#82, #41).

A recap must repeat the header, not recompute it (v0.2.4). The top and bottom
metadata blocks are rendered from one captured `ended` stamp, one runtime value
and one metadata string, so the two copies cannot disagree by a second or drift
when one block is edited. Totals and exit code move down with the recap, and only
non-OK rows and items are duplicated so the bottom stays a triage list rather
than a second full report.

Redaction belongs at the choke point, not at each caller (v0.2.5). Routing every
`log_line`, `log_plain`, `log_section`, prompt answer, pre-flight row, item URL
and summary URL through `redact_line`/`redact_secrets`/`redact_one` closes the
#16 direct-log gap; a TTY progress bar that reads from the already-redacted
stream after `tee` cannot leak bytes that the file does not contain, and a 5xx
summariser built on the redacted line cannot weaken the mask (#16, #21, #39).

A hash claim needs the right hash and the right precondition (v0.2.5). Regular
worktree files compare to the index blob via `git hash-object --no-filters`;
LFS files compare size and `oid sha256:` via `sha256_file`; Xet payloads cannot
be proven that way and are skipped honestly rather than called OK. `worktree
hash` is never cached because checkout bytes can decay after any record's date.
HF stale-payload refresh without a SHA-256 tool says content comparison was
impossible instead of claiming an all-match; a reused verification record is
still only a proof about its date (#17, #70, #80).

A proof chain must state its preconditions and fail closed outside them (v0.2.5).
`unexpectedGitObject` (#62) is excused only with a fresh (non-cached) OK fsck,
live remote HEAD enabled, a resolvable default branch and local HEAD, and a
targeted `ls-remote` match; with `remote_head` off or a cached fsck the same
output stays BAD. `default-branch discovery` never falls back to `main`, missing
fsck/HEAD proof fails closed, and `stale index.lock` is diagnosed as recoverable
local state without deleting anything (#61, #62, #83).

Absent optional state is not a failure; present corrupt state is (v0.2.5).
Commit-graph/MIDX verification reports an absent artifact as informational, but
a present artifact that fails verification is BAD/UNKNOWN/ENV-FAIL and its
fingerprint is folded into cache format 2 so a changed artifact invalidates the
reused fsck record. The same honesty applies to tool checks and filter
registration: probe per-repository and keep the tool gate side-effect-free (#93,
#94).

A destination is not a side effect of another destination (v0.2.5). Summary
routing is its own configuration (`summary_mode=follow-log|default|single|perslot`,
`summary_dir`, `slotN_summarydir`); the compatibility default `follow-log` keeps
legacy log-coupled summaries unchanged, while explicit routing writes/mirrors
independently. The default makes the change additive rather than relocating
users' reports on first run (#48).

State that is an input, not a decision (v0.2.5). Retrying failed links keeps raw
retryable source URLs at `$config_dir/retry-urls` mode 0600, staged atomically
and refusing symlink/non-regular/unreadable paths; only counts/redacted URLs are
displayed, and hub `[9]` is an explicit action through the normal preflight,
review and batch path. A completed all-refused batch is still a batch: reset
`report_written` per batch, write its summary with BAD/`EXIT CODE: 1` and
`run_exit=1`, while quitting before any batch stays exit 0 (#85, #87). Queued
targets after an interrupt are NOT-ATTEMPTED, not BAD (#98).

Historical wording stays shipped; corrections go in the newer entry (v0.2.5).
The v0.1.8/v0.1.9 #64 notes are preserved as shipped and corrected here: the
#22 retarget chain has five retargets, not four; equal byte counts do not prove
byte-identity (the later hash/size verification did); and "every hash prefix"
meant six of the 34 mined tags were spot-checked, not all of them.

<!-- CHANGELOG:BEGIN -->
<a id="changelog"></a>
## Changelog

<a id="v025"></a>
### v0.2.5 — 2027-01-02 · audit fixes, central redaction, worktree hash, summary routing, retry failed links

Feature and audit-hardening pass over v0.2.4. It fixes the accepted P0–P3 audit
findings (#83–#100), centralises redaction, adds independent summary routing,
the fifth verification check (worktree hash), commit-graph/MIDX verification,
HF crucial-file completeness and SHA-256 stale-payload refresh, #61/#62
classifiers, mountedness proof and physical symlink containment, a TTY-only
clone progress bar, retry failed links at hub `[9]`, all-refused batch
consistency, and documents the risky/deferred items in [Planned features](#planned).
Existing menus keep their hints; new entries are appended only.

Added
Nineteen functions (221 → 240): `begin_batch`, `http_filename_from_line`,
`load_retry_state`, `path_is_mountpoint`, `place_summary_dests`,
`prompt_summary_dirs`, `redact_line`, `resolve_physical_path`,
`retry_item_retryable`, `retry_state_valid_file`, `run_clone_capture`,
`run_retry_failed`, `sha256_file`, `strict_authority`, `summarydir_for_root`,
`summary_routing_label`, `verify_hf_crucial_files`, `verify_worktree_hash`, and
`write_retry_state`.

Central redaction (#16, #39): `redact_line` wraps every `log_line`/`log_plain`/
`log_section`, with `redact_one`/`redact_secrets` on prompt answers, pre-flight
rows, item URLs and summary URLs; long signed 5xx lines summarise to
`HTTP <status> failure: <filename> (signed URL summarised)` without weakening
redaction; token output is source/length only (no token prefix); Python helpers
run with `python3 -I`; listing/API URLs are redacted and curl/python transports
share one safety policy with strict authority parsing (malformed hosts, embedded
credentials, control characters, extra colons, out-of-range/empty ports refused;
known hosts and default ports canonicalized).

Verification additions: fifth check `worktree hash` compares regular files to
index blob SHAs via batched `git hash-object --no-filters` with per-file
fallback, symlinks to index entries, and LFS files to validated pointer size +
`sha256_file`; Xet payloads are skipped honestly, missing SHA-256 tool /
unreadable / invalid-pointer / unsupported-filter / malformed-index states fail
closed, and it is never cached. `ask_verify` appends `[9]` (toggle), keeps
`[1]`–`[8]`, derives `full (5/5)`/`quick (0/5)`/`custom (n/5)`, and warns
`ALL FIVE OFF`/`POINTER PROOF ONLY`. `default_worktree_hash` (boolean, built-in
`true`) is the fourteenth preference; the summary `settings:` line gains
`worktree_hash=`. Commit-graph/MIDX artifacts are verified only when present
(`git rev-parse --git-path`; absent is informational), with OK/BAD/UNKNOWN/
ENV-FAIL classification and artifact fingerprints folded into the fsck cache key
and cache format 2's `artifact_fp` (format-1 records refused). HF crucial-file
completeness (model repos only) checks config/tokenizer/weights and every shard
named by `*.index.json` via `python3 -I`, failing closed on tree/index/python
problems and counting crucial symlinks BAD. HF stale-payload refresh compares
size and `oid sha256:` with honest no-tool/unreadable/absent/symlink/non-regular
states, never claiming an all-match without proof and never cached. Default
branch discovery uses `origin/HEAD` → set-head → on-disk refs with no hardcoded
`main` fallback; unproven is UNKNOWN and skips live remote comparison.

Paths and reporting: mountedness proof via `/proc/self/mountinfo` → `findmnt` →
`mount` (directory existence is never proof), `/run/media/<user>` without a
label refused (#26); `target_within_root` resolves physical paths and refuses
symlink escapes, and non-directory targets are refused; all-refused completed
batches write a summary with `TOTALS` BAD, `EXIT CODE: 1`, `run_exit=1` and
normal `-batchN` numbering, `begin_batch` resets `report_written`, and
quit-before-any-batch stays exit 0 (#85, #87); interrupts mark queued items
NOT-ATTEMPTED (#98); husk rename collisions are avoided (#96); creator
pagination truncation returns UNKNOWN; summary routing adds independent keys
`summary_mode=follow-log|default|single|perslot`, `summary_dir`,
`slotN_summarydir` (default `follow-log` preserves legacy coupling), summary
mirroring independent of log destinations, and `summary mode:` in metadata
(#48).

Retry failed links: hub `[9]` shows only `N saved`; `$config_dir/retry-urls` is
mode 0600, atomically written via same-directory temp + `mv`, refuses symlink/
non-regular/unreadable paths, stores raw URLs only for non-OK retryable items
(BAD/NETWORK-SKIP/UNKNOWN/PARTIAL/ENV-FAIL/NOT-ATTEMPTED, excluding dead,
refused, skipped, unsupported, user-skipped, non-repository pages and creators),
displays counts/redacted URLs only, routes through the normal parse → preflight
→ review → batch path, and is rewritten/removed after a retry batch finishes.
TTY-only clone progress bar (#21) feeds only from the already-redacted stream
after `tee` writes the output file, so the screen and file never bypass
redaction. #61 classifies stale `index.lock` / "Another git process" as
`RECOVERABLE LOCAL STATE (not corruption)` (ENV-FAIL, exact remedy, never
auto-deleted); #62 excuses `lfs fsck unexpectedGitObject` only with a fresh
(non-cached) OK fsck, live remote HEAD on, resolvable default branch + local
HEAD, and a targeted `ls-remote` match, otherwise failing closed. Tool checks
and filter registration are side-effect-free (no global git-config mutation).

Changed
Function count 221 → 240; `write_config` remains exactly twice, `kind=$url_kind`
0, `type=$url_kind` 2, `auth_url_for_host` 0, `local root=$1 fd=` 0. Preference
count 13 → 14 (`default_worktree_hash`). Menu entries appended only: hub `[9]`
retry failed links, `ask_verify` `[9]` worktree hash, directory config `[3]`
summary directory, custom slots `[4]` summary directory; all earlier `[n]` hints
keep their meanings. Summary metadata gains `summary mode:`, the nine-flag
`settings:` line and cache format 2 wording; the v0.2.4 summary top/bottom
recap contract is preserved. Cache records from format 1 are refused and
rewritten in format 2. Historical v0.1.8/v0.1.9 entries stay as shipped.

Correction notes for #64 (appended here; historical v0.1.8/v0.1.9 entries are
not rewritten): (1) "retargeted four" undercounts — the chain is five retargets
after the initial park (0.1.1 → 0.1.3 → 0.1.5 → 0.1.6 → 0.1.7 → 0.1.8);
(2) "byte-identical in size" claims identity from equal sizes alone — sizes
corroborate, they do not prove; the later direct hash/size check of the tagged
files is the proof; (3) "every hash prefix" in the label decoder means six of
the 34 mined tags were spot-checked (v0.0.1, v0.0.21, v0.0.31, v0.0.32,
v0.0.33, v0.0.34), plus v0.0.35 in the separate before-0.1.0 repo — not all 34.

Kept
All earlier menu keys and `[n]` hints; clone modes and never-downgrade; the
verification cache's fail-closed reuse rules and CACHED VERIFICATION labelling;
credential helper with clean URLs; transport/pagination/JSON/pointer/re-smudge/
lock/config hardening; the single apply-and-write point and two save timings;
summary top/bottom contract and per-batch filenames; historical changelog entries
verbatim; four tracked files and no committed gate harness.

Docs
`README.md` gains the v0.2.5 current-release paragraph, Versioning count (14
preferences), TOC/jump-list entries, TOC `Retry failed links`, feature-table
rows (shipped items including central redaction, readable 5xx, strict authority,
default-branch discovery, mountedness, physical containment, summary routing,
worktree hash, graph/MIDX, HF crucial files, HF stale SHA-256 refresh, retry
failed links, all-refused batch, #61/#62 classifiers, TTY progress bar, Python/
API parity, batch summary reset; deferred/planned rows), issue-tracker updates
for #16/#17/#21/#24/#26/#35/#36/#39/#45/#48/#57/#61/#62/#64/#70/#74/#80/#81 and
new rows #83–#100, many Error-dictionary rows, contract/usage/prompt/summary
sections, geometry/guards/help/creator/verification/repair/verdicts, summary
report contract, design rules, parked/next/never, Planned features rewrite
(deferred risky items plus README rework/restructure), Known limits rewrite,
gate-harness and Development measurements/key-function list, Lessons, and the
v0.2.5 changelog anchor/entry; the structure gate expects one `v025` anchor
and 20 `### v0.` headings and line count grew. `AGENTS.md` records the v0.2.5
snapshot, rules and gate expectations. #64 corrections live in this entry and
Lessons, preserving the historical v0.1.8/v0.1.9 text.

Gate
Static: `bash -n` silent; one shebang anywhere; one `main "$@"`; zero `fi#!`;
zero `set -x`; `write_config` exactly twice; `kind=$url_kind` 0;
`type=$url_kind` 2; `auth_url_for_host` 0; `local root=$1 fd=` 0;
`format_runtime` defined once; 240 functions each defined once; `uniq -d`
empty; ends at `fi` with no trailing newline. README structure gate: one
anchored `# passiveclone`; one begin/end marker; one each of v025/v024/v023/v022/v021
anchors; 20 `### v0.` headings; even fences; no spaced anchors; single-line
table rows; no real `<strong>`; line count grew.
Targeted regression suites (nine scratch suites, **727 PASS / 0 FAIL**):
`t_redact_url` 70 cells (central redaction, readable 5xx summaries, strict
authority, token-source logging, redaction gaps); `t_paths_report` 125
(mountedness proof, physical containment, husk collision, report/summary
contract and all-refused batch); `t_retry_batch` 69 (retry state validation,
0600 atomic rewrite/removal, routing through preflight/review/batch, raw-only
storage and redacted display, interrupt NOT-ATTEMPTED); `t_worktree` 54
(worktree hash regular/symlink/LFS/Xet/fail-closed/never-cached and menu
toggle/labels); `t_graph_cache` 30 (commit-graph/MIDX present/absent/verdicts
and cache format 2 artifact fingerprinting); `t_hf` 94 (HF crucial-file
completeness and stale-payload SHA-256 refresh honesty); `t_lfspolicy` 71
(LFS policy, #61/#62 classifiers, fail-closed proof paths); `t_api_pagination`
96 (strict authority/transport parity, Python `-I`, pagination truncation);
`t_tty_transport` 118 (TTY progress bar fd3 transport, redaction parity, non-TTY
output equivalence). Manual (still required on real hardware): real network
clones/updates, a real HF update with a changed payload, a real worktree
bit-rot, a real TTY progress bar run, real mount/unmount behaviour, retry
failed links on real network failures, interactive menu flows (`[9]` keys,
summary routing submenu), and the three leak greps (#12).

Measured from the assembled copy at gate time (#68): sha256
`538bc006b746aee429f31f273222a528a46a3db1cd18aff82e2be883a2ef5cbc`, bytes
281,997, lines 7,690, funcs 240. +57,843 bytes, +1,410 lines and +19 functions
over v0.2.4's 224,154 / 6,280 / 221.

Status
Gated and published.

<a id="v024"></a>
### v0.2.4 — 2026-12-30 · summary runtime duration, bottom recap, and AGENTS.md

Summary-only release over v0.2.3. The summary header gains a runtime duration;
the bottom repeats the metadata block and lists every non-OK pre-flight row and
non-OK item block for triage; totals and exit code move down with that recap;
the dead/refused heading is reworded; `AGENTS.md` records project conventions
and is tracked. No menu, prompt, config key, verification, cache, routing or
clone-mode semantics change.

Added
`format_runtime` (220 → 221 functions) and a `start_epoch` captured beside
`start_stamp`. Every summary now prints
`runtime duration: <n>d <n>h <n>m <n>s` directly after `ended:`, calculated from
the captured start/end epochs, all four fields present, no commas, no zero
padding, negative clock adjustments clamped to zero.

Bottom recap: after the top ITEMS list the summary repeats the dead/broken/
refused links, a `PRE-FLIGHT REPORT:` filtered to non-OK rows, an ITEMS block
copying every non-OK item block (BAD, NETWORK-SKIP, UNKNOWN, SKIPPED, PARTIAL,
ENV-FAIL, NOT-ATTEMPTED, with path/reason/SKIPPED/CACHED details), `TOTALS:` and
`EXIT CODE:`, then the exact metadata block from `build:` through
`run-option defaults:`, and finally the log/summary paths. OK rows and expanded
creators are omitted from the bottom lists; an all-OK run still emits the
section headers with no rows. The dead-link heading is reworded to
`Dead, broken, or refused links (comment them out yourself; passiveclone never
edits your lists):`; its `line N: URL` entries are unchanged.

Changed
`TOTALS:` and `EXIT CODE:` moved from the top to the bottom recap; the top keeps
its full pre-flight report and full ITEMS list. The end stamp, runtime and
metadata block are captured once and reused verbatim at both ends so the two
copies cannot drift or disagree by a second. The pointer-proof-only warning
stays in the top metadata section after `run-option defaults:`. Function count
220 → 221; `write_config` remains exactly twice, `kind=$url_kind` 0,
`type=$url_kind` 2, `auth_url_for_host` 0 and `local root=$1 fd=` 0.

Kept
Every menu, prompt and `[n]` hint; the thirteen preference keys and validation
branches; clone modes and never-downgrade; the single apply-and-write point;
decisions never savable; the four independent checks and never-toggleable
pointer scan; the fail-closed cache, credential helper, transport, pagination,
JSON, pointer-scan, re-smudge, lock and config rules; URL redaction in item,
pre-flight and dead-link fields; summary mirroring and per-batch filenames.

Docs
`README.md` gains the v0.2.4 anchor, current-release paragraph, jump-list entry,
versioning paragraph, feature-table row, summary-report contract, gate-harness
notes, Development measurements and historical v0.2.3 base hash; the structure
gate expects the v024 anchor and 19 changelog versions; a lesson records that a
recap must repeat captured metadata rather than recomputing it. `AGENTS.md` is
new and tracked through the `.gitignore` allowlist; Development lists four
tracked files.

Gate
Static: `bash -n` silent; one shebang anywhere; one `main "$@"`; zero `fi#!`;
zero `set -x`; `write_config` exactly twice; `kind=$url_kind` 0; `type=$url_kind`
2; `auth_url_for_host` 0; `local root=$1 fd=` 0; `format_runtime` defined once;
221 functions each defined once; `uniq -d` empty; ends at `fi` with no trailing
newline. README structure gate: one anchored `# passiveclone`; one begin/end
marker; one each of v024/v023/v022/v021 anchors; 19 `### v0.` headings; even
fences; no spaced anchors; single-line table rows; line count grew.
Targeted summary/regression suite: **39 PASS / 0 FAIL** covering
`format_runtime` zero/seconds/minutes/hours/days/rollover/invalid input and
`write_report` with all statuses (runtime placement and exact text, top
pre-flight and full ITEMS preserved, no top totals/exit, reworded heading,
dead entries retained, bottom pre-flight excluding OK rows, bottom ITEMS only
non-OK statuses with skipped detail, totals/exit ordering and counters, exact
metadata duplication, routing-warning duplication, runtime and metadata copied
to bottom, bottom runtime exact, paths and ordering, all-OK headers with empty
rows, final newline). The earlier summary fixture with 8 items (OK plus all
seven non-OK statuses) was also rendered and inspected. Manual (still required
on real hardware): a real run into a scratch directory and the three leak greps
(#12); visual check of the bottom recap on a real terminal.

Measured from the assembled copy at gate time (#68): sha256
`588e1d5d72d9580af6bf115d0a79a1361d3d16b317dbef5d8cd982b6ddc5cd41`, bytes
224,154, lines 6,280, funcs 221. +2,144 bytes, +69 lines and one function over
v0.2.3's 222,010 / 6,211 / 220.

Status
Gated and published.

<a id="v023"></a>
### v0.2.3 — 2026-12-27 · release_root_lock same-line local fix (#41 class, #82)

One-line bugfix over v0.2.2. `release_root_lock` declared
`local root=$1 fd=${root_lock_fd[$root]:-}` on one line; bash expands all words of
`local` before the builtin runs, so `$root` resolved to the caller's variable, not
the `$1` just assigned. The shipped path worked only because the sole caller
(`release_all_root_locks`) loops with a dynamically-scoped `root` equal to the
argument. A direct call under `set -u` died with `root: unbound variable`, and a
caller holding a different `root` would have released the wrong fd — the exact
#41 mechanism, reintroduced in v0.2.2's new lock helper. The fd capture now sits
on its own line.

This is the same class v0.1.5 fixed in `save_default` (#41), and the same cure:
put the cross-reference on its own line. It was found by an independent review of
the v0.2.2 candidate, not by a user report — the shipped call path never crashed.

Fixed
#82 — the #41 same-line `local` cross-reference in `release_root_lock`. Two
regression cells added: a direct call with no `root` in scope under `set -u`, and
a caller holding a different `root`. A static assertion (`grep -c 'local root=\$1 fd='`
= 0) now fails the gate if the pattern returns anywhere in the file.

Kept
Every menu, prompt and `[n]` hint; the thirteen preference keys and their
validation branches; clone modes and never-downgrade; the single apply-and-write
point; decisions never savable; the four independent checks and the
never-toggleable pointer scan; all v0.2.2 hardening (credential helper, transport
policy, fail-closed pagination/JSON, transactional cache, `.gitattributes`-aware
pointer scan, safe re-smudge, guarded atomic config and sorted root locks).
220 functions — the split adds none. No behaviour change on any shipped path.

Docs
Issue row #82; an Error-dictionary row in section H naming the pre-fix signature
and pointing at the upgrade; the Concurrency lock section records that releasing
a lock no longer depends on the caller's `root`; the Versioning sentence; the
gate-harness v0.2.3 cells and the new static assertion; Development pins the
measured v0.2.3 size/lines/hash and keeps v0.2.2 as historical; a v0.2.3
correction note appended to the v0.2.2 entry, which is otherwise preserved as
shipped; one lesson.

Gate
`bash -n` silent; one shebang anywhere; one `main "$@"`; zero `fi#!`; zero
`set -x`; `write_config` exactly twice; `kind=$url_kind` = 0; `type=$url_kind` = 2;
`auth_url_for_host` = 0; `local root=$1 fd=` = 0; 220 functions each defined once;
`uniq -d` empty; ends at `fi` with no trailing newline. Targeted: the two new
cells plus the v0.2.2 lock cells re-run unchanged (sorted acquisition, contention
rollback, wait-path resume, stale-metadata truncation, symlink/non-regular
refusal, acquire/busy/release). Manual: two-terminal contention on one root; one
real scratch run; the three leak greps (#12). Tag only after the gate passes;
`git push --atomic origin main v0.2.3`.

Measured from the assembled copy at gate time (#68): sha256
`db0f3e85747d91dd6b84214c47408eb077c48b6cc398f4e3ffe0dea17831b74a`, bytes
222,010, lines 6,211, funcs 220. One line becomes two: +1 line, +6 bytes over
v0.2.2's 222,004 / 6,210.

Status
Gated and published.

<a id="v022"></a>
### v0.2.2 — 2026-12-27 · security and reliability audit hardening

Audit-hardening release over v0.2.1. It closes the C1–C3, H1–H4, M1–M5 and
L1–L4 findings without changing menus, the thirteen preference keys, config
keys, routing rules or clone-mode semantics. Tokens move out of URLs and into a
per-run git credential helper fed only by exported environment variables;
transport, pagination, JSON and cache parsing fail closed; the pointer scan
honours `.gitattributes`; re-smudge backs up and restores real bytes; config and
lock writes use guarded same-directory staging; root locks acquire in sorted
order with rollback and full resume after a wait.

Added
**Per-run git credential helper (C1).** Inline URL credentials are gone.
`git_rewrite_args` passes `-c credential.helper=` plus
`-c credential.helper=<tmpfile>` (mode 0700, removed by the EXIT trap);
`host_token_present` decides whether a host is authenticated from exported
environment variables only. Clean URLs and `origin` stay token-free, and
`scrub_remote_token` still scrubs a dirty URL on interrupt/EXIT. If the helper
cannot be created, authenticated hosts fail closed with a warning instead of
falling back to anonymous access.

**Transport policy (H1).** Known hosts (`github.com`, `huggingface.co`,
`gitlab.com`, `codeberg.org`, `bitbucket.org`, `modelscope.cn`) force HTTPS and
canonicalize known `www.` aliases in both URL parsing and the credential
helper. Custom-host plaintext `http://` is refused when a token is configured;
anonymous `http://` remains available. Non-HTTPS `api_fetch` calls strip auth
headers. `url_authority` is derived from the normalized host and port; custom
`www.` hosts remain distinct from their bare host.

**`safe_next_url` and fail-closed pagination/JSON (H3/H4).** Pagination
`next`/cursor URLs must be absolute HTTPS on the expected host with the default
port and no credentials, whitespace or control characters. A partial page
failure, repeated cursor, malformed JSON, control character/newline in a parsed
field, or the 200-page cap returns UNKNOWN instead of a silent partial listing.
`json_field_lines` and `bitbucket_collect` reject newline/control injection.

**Transactional cache write and invalidation (C2/C3/H2/L1/L2).**
`cache_record_read` requires every expected key and rejects odd lines, zero
dates and future dates beyond the clock-skew allowance; `cache_record_write`
stages in a same-directory temp file and installs atomically, cleaning up on
failure; any create/stage/install failure or non-OK overall verdict removes a
stale existing record through `cache_record_invalidate`. `mark_check_skipped`
records an OK-without-proof check (Xet, skipped submodules) as SKIPPED, never
reusable. A reused check's date still never refreshes.

**`.gitattributes`-aware pointer scan (M1).** `path_is_lfs_managed` asks git
for the path's filter via `git check-attr -z filter`; only `lfs` and `xet`
paths count as potential pointers, and an attribute lookup error fails closed
toward counting the file as a pointer.

**Safe re-smudge (M2).** `strategy_resmudge` backs up an existing tracked file
before removing it and restores it if checkout fails (or reports the preserved
backup path if restore also fails); a newly-created partial file that never
existed before is removed on failure. Real bytes are never destroyed by a
failed replacement attempt.

**Submodule, refs and history fail-closed fixes.** Submodule local I/O errors
classify as ENV-FAIL instead of proven corruption; an unreadable extra ref
listing fails closed toward preservation/UNKNOWN; history-sync failures fail
closed rather than silently downgrading the claim.

**Lock/config hardening (M4/M5/L3/L4).** Root locks acquire in sorted order via
`release_root_lock` and `release_all_root_locks`, tracking open fds and
`active_roots`; contention rolls back every lock already taken, and the wait
path resumes full acquisition of all roots. Stale lock metadata is truncated
through the lock fd before new metadata is written. Config, config-lock and
root-lock paths refuse symlinks and non-regular files before and after open
and again before install. Config writes use same-directory
`mktemp` (`.config.tmp.XXXXXXXX`, mode 0600), `mv -fT`, cleanup on failure, and
preserve the single apply point.

**Seven new functions and one removal (214 → 220).** Added
`host_token_present`, `path_is_lfs_managed`, `mark_check_skipped`,
`cache_record_invalidate`, `safe_next_url`, `release_root_lock`,
`release_all_root_locks`; removed `auth_url_for_host`. No new preference keys
— still thirteen — and no new menu entries.

Changed
`parse_source_url` canonicalizes known-host `www.` and HTTPS upgrades; custom
hosts keep their own authority. `url_authority` rebuilt from normalized
host/port prevents authority/credential confusion.

Both `reset --mixed`/`reset --hard` paths run through `git_rewrite_args` so the
helper isolation applies consistently.

`api_fetch` strips auth headers on non-HTTPS URLs; API listings fail closed on
malformed pages, repeated cursors and page-cap exhaustion.

Cache verification records now remove stale records on non-OK or write failure;
skipped-without-proof checks are recorded SKIPPED instead of OK; zero/future
dates are refused.

Pointer scanning uses attribute-filter results rather than assuming every
worktree file is a pointer; submodule local I/O and extra-ref/history-sync
failures are classified fail closed.

`finalize_routing` releases all root locks on every failure path; lock
metadata is truncated through the open fd; config/lock symlink guards are
rechecked before replace install.

Kept
Every menu, prompt and `[n]` hint unchanged; the thirteen preference keys and
their validation branches unchanged; clone modes (archive / standard / shallow)
and never-downgrade rules unchanged; single apply-and-write point unchanged;
decisions never savable; no auto-delete except the user-elected husk delete,
stale-binary re-materialization, and the new cleanup of temporary/partial files
created by a failed write or re-smudge. Four independent verification checks,
the never-toggleable pointer scan, cached-verification labelling and the
fail-closed cache contract preserved.

Docs
Contract, security, cache, configuration, concurrency/lock, layout, verification,
error-dictionary and function-count sections updated for v0.2.2. The README
structure gate grows the v0.2.2 anchor and 17 changelog versions; Development
pins the v0.2.2 measured size/lines/hash/functions and adds the new-function
greps; historical v0.2.1 measurements are recorded from the tag.

Gate
`bash -n` silent; one shebang anywhere; one `main "$@"`; zero `fi#!`; zero
`set -x`; `write_config` exactly twice; `kind=$url_kind` = 0; `type=$url_kind` =
2; `auth_url_for_host` = 0; 220 functions each defined once; `uniq -d` empty;
ends at `fi` with no trailing newline. Targeted regression suite: **120 PASS, 0
FAIL** covering credential helper/env-only tokens/clean origin, known-host HTTPS
and custom-host refusal, `www.` canonicalization, `api_fetch` auth stripping,
`safe_next_url` rejection classes, pagination/JSON hardening, submodule ENV-FAIL,
`.gitattributes` pointer filtering, cache parse/zero-date/future-date refusal,
stale-record invalidation, skipped checks, re-smudge backup/restore/partial
cleanup, extra-refs/history-sync fail-closed, sorted lock acquisition, rollback,
wait-path resume, lock metadata truncation, symlink/non-regular config and lock
refusal, temp cleanup and atomic install. Manual: real authenticated clone with
the helper, real network pagination listing, real `.gitattributes` LFS repo
pointer scan, multi-root lock contention across real terminals, and the three
leak greps (#12). Tag only after the gate passes;
`git push --atomic origin main v0.2.2`.

Measured from the assembled copy at gate time (#68): sha256
`0f425cedb423c0c67b6e38f924327513ba1716e2bcd8d34c16e7b8e0fe398773`, bytes
222,004, lines 6,210, funcs 220.

Status
Gated and published.

**v0.2.3 correction (#82).** v0.2.2's `release_root_lock` carried a same-line
`local` cross-reference (#41 class): `local root=$1 fd=${root_lock_fd[$root]:-}`.
It was latent, not live — the sole caller's dynamically-scoped `root` matched the
argument, so no shipped path crashed — but a direct call under `set -u` read an
unbound `root`, and a caller with a different `root` would have released the wrong
fd. Fixed in v0.2.3 by putting the fd capture on its own line, with direct-call
and wrong-caller regression cells and a static assertion added to the gate. The
entry above is preserved as shipped; the defect is recorded in the issue tracker
and the Error dictionary rather than silently edited out. The "120 PASS" figure
is the gate record as drafted; the harness itself is still not a committed file
(#74), and an independent review of the published bytes re-verified the static
gate plus ~158 targeted cells and found this one defect.
<a id="v021"></a>
### v0.2.1 — 2026-12-26 · verification cache

v0.2.0 added the three clone modes and was tagged on 2026-12-25 (`7a88c42`).
This release adds the verification cache (#80): an unchanged repo reuses its last
successful verification record instead of re-hashing, and says **CACHED
VERIFICATION**. The scenario it exists for: a `.txt` list of already-cloned repos
where only one got a new commit — that one is fully checked, the rest reuse their
records and say so. The first run still checks everything (no records exist yet);
the speedup starts on run 2.

The record lives inside each repo's `.git/` (`.git/.passiveclone-verification`),
so it **dies with the object database**: delete the repo and the record goes with
it, and the next clone is fully checked. A root-level ledger was considered and
rejected — it would survive a `repo/` wipe, and a re-clone landing the same HEAD
would then claim "verified" about bytes that were never checked. The record must
not outlive the bytes it describes. The dotfile name matches the house marker
scheme (`.passiveclone-archive`, `.passiveclone.lock`). This path choice is
recorded here and in the [issue tracker](#issues) / [planned features](#planned)
so the rejected alternative is not silently forgotten.

A reused record is a **narrowed claim, never a fresh proof**. Reusing a check
never refreshes its date; when only one check re-runs today, only that check gets
today's date. A fresh copy of an old proof is still an old proof, so the expiry you
set always bounds the claim.

Added

**Verification cache (#80).** ON by default, savable. Per-check reuse keyed on
fingerprints: `git fsck` (refs + HEAD), `git lfs fsck` (the LFS OID inventory),
submodule fsck (the gitlink shas). A change invalidates only the check it
affects — new PR refs add git objects, not LFS payloads, so they invalidate
`fsck` (~1 s) but not `lfs fsck` (~49 min).

**Verification record.** `<repo>/.git/.passiveclone-verification`,
format-versioned (`format=1`), whitelist-parsed and never sourced (like the
config file), resolved via `git rev-parse --absolute-git-dir`. An unknown format
version, an unreadable record, or any odd line refuses reuse.

**Revalidation policy.** Optional record expiry (`indefinite` | `<n>d|h|m|s`,
built-in `indefinite`, loudly labelled) plus a reuse-count limit (`0` = no
limit). Both set → whichever trips first refuses the reuse. Month and year were
dropped so `m` unambiguously means minutes. There is no preset number.

**Thirteen new functions (201 → 214):** `cache_duration_valid`,
`cache_duration_secs`, `cache_expiry_label`, `cache_expiry_warning`,
`prompt_verify_cache`, `cache_fp`, `cache_capture_before`, `cache_record_path`,
`cache_collect`, `cache_record_read`, `cache_check_reusable`,
`cache_record_write`, `note_cached`.

**Three new preferences (10 → 13):** `default_verify_cache` (boolean, built-in
`true`), `default_cache_expiry` (`indefinite` | `<n>d|h|m|s`, built-in
`indefinite`), `default_cache_runs` (integer, built-in `0`). Each has its own
`load_config` validation branch; a missing key means built-in, so an older
config loads unchanged.

**`ask_verify [7]` verification cache submenu;** SAVE moved `[7]`→`[8]`. The hub
(1–8) and review (0–9) are unchanged; the cache nests inside verification
checks.

**Force-full this run** — ignore every record for this run only; a this-run
decision, never savable.

**`cksum` optional-tool probe** with `have_cksum` and an absent-note; without it
(or with an unreadable listing) the fingerprint is empty and every check runs
fresh.

**`it_cached` per-item array;** the summary gains a `verification_cache:` line
(settings + reused/fresh/refused counters) and a per-item CACHED VERIFICATION
block.

**Fail-closed refusal:** reuse is refused on no record, an unreadable record, an
unknown format version, a fingerprint mismatch, anything fetched into that
check's scope, materialization work this run, a changed device or clone mode, a
prior non-OK or SKIPPED verdict, a tripped age or reuse-count limit, cache off,
or force-full.

Changed

`ask_verify` gains a cache status line and `[7]`; SAVE moves to `[8]`; the help
text `1-7`→`1-8`. The #56 grep sweep was done for the renumber.

`context_line` gains `| cache ON/OFF`; the banner gains "a reused record is
CACHED VERIFICATION, never a fresh proof"; the directories panel names the record
path; review gains a no-key `verification cache` row; `log_run_plan` and
`process_item` carry the cache fields.

`materialize_binaries` sets `cache_work=true` on any repair pass; `process_item`
calls `cache_capture_before` and appends the cached reason; `update_existing`
compares refs+gitlink fingerprints before/after the fetch; `verify_item` does
per-check reuse and writes the record only when the overall verdict is OK.

`write_defaults` / `write_config` / `show_config_file` gain three legend lines;
the defaults value column widens `%-9s`→`%-12s` (fits `indefinite`).

The contract gains the reused-proof amendment; CACHED VERIFICATION is
distinguished from SKIPPED (cached narrows the claim in time, skipped in scope).

Kept

Every download behaviour, guard, verdict rule, redaction rule and read-only list.
The single apply-and-write point — the cache submenu writes only preferences
(through `save_default`), never routing, and the record lives in `.git/`, not the
config file. Decisions never savable (force-full is this-run-only). The four
independent checks and the never-toggleable pointer scan. The always-on checks —
the pointer truth scan, the HF stale-size check, the HEAD/commit-count/shallow
assertions, the metadata and the live remote HEAD comparison — are never cached.
No config key renamed; a missing key means built-in, so an older config loads
unchanged.

Docs

Contract amendment (a reused proof is a narrowed claim); new
[Verification cache](#verify-cache) section + toc entry; Configuration's 13 keys;
feature/issue rows #80 (cache) and #81 (UI reorg, planned after features — the
SAVE 7→8 move is an interim state recorded for that rework); error-dictionary
rows; CACHED VERIFICATION vs SKIPPED; design rules; lessons; known limits (a
reused record does not detect decay since its date); gate-harness v0.2.1 cells;
Development's 6-part assembly + 214 greps; the Versioning sentence; and the stale
"the draft" live-section wording fixed (v0.1.9 is tagged). Historical entries are
preserved with correction blockquotes, never silently rewritten. The dropped
PR-ref toggle is recorded as a future enhancement (per-check keying already does
the job). The record-path rationale is recorded in this entry and in the
issue/future table (the root-level ledger rejected).

Gate

`bash -n` silent; one shebang anywhere; one `main "$@"`; zero `fi#!`; zero `set -x`;
`write_config` exactly twice; `kind=$url_kind` 0; `type=$url_kind` 2;
`opt_verify_cache` present; 214 functions each defined once; `uniq -d` empty; ends
at `fi` with no trailing newline. Targeted cells: duration validation (accepts
`<n>d|h|m|s`, rejects month/year/zero/garbage); the three preferences' validation
branches; per-check reuse refusal (all triggers); honest dates (reuse never
refreshes a date); the record written only on overall OK; a check that returned OK
without proving (Xet, skipped submodules) recorded SKIPPED and never reused;
`ask_verify` `[7]`/`[8]` renumber with the hub/review unchanged. Manual: a first run
that checks everything and writes records, then a second run where only one repo
changed (that one fully checked, the rest CACHED VERIFICATION); an expiry or reuse
limit tripping and forcing a fresh check; force-full ignoring every record; a
deleted repo's record going with it; the three leak greps (#12). Tag only after the
gate passes; `git push --atomic origin main v0.2.1`.

Measured at gate time (fill from the assembled copy's gate output, do not guess —
#68): sha256 `<paste>`, bytes `<paste>`, lines `<paste>`, funcs 214.

**v0.2.1 measurement note.** The placeholders above were left when v0.2.1 was
tagged. Measured from the tagged content on 2026-12-27: sha256
`0ee44dbf3041a58c420d3303b43f222fcfa776e613b7978c2a9be6b924ac1a33`, bytes
208,039, lines 5,827, funcs 214.

Status

Gated and published.

<a id="v020"></a>
### v0.2.0 — 2026-12-25 · three clone modes: archive / standard / shallow

v0.1.9 shipped the nested-category, honest-exit, settings/help and
GitHub-discovery change set and was tagged on 2026-12-24; its entry preserves the
draft's gate record (the full gate was skipped by request for the draft). This
release builds on that content and adds a choice of how much of each repository
is fetched, without weakening the archive contract. The default mode, archive, is
byte-for-byte the v0.1.9 download behaviour. Two lesser modes are added and
labelled honestly: standard is stock git clone, shallow is the current commit only
and is explicitly NOT an archive.

Modes apply to new clones only. An existing full archive is never truncated by
shallow mode and never loses archived PR/MR refs under standard/shallow —
preservation keeps them in the fetch so `--prune` cannot delete them. Archive mode
still heals a shallow repo via the unshallow repair, and standard mode does the
same because full history is part of both promises. Upgrades heal; downgrades
refuse.

Materialization and verification run in every mode. The shallow assertion is
mode-aware, and the summary carries a `clone_mode:` line, so a narrowed claim is
never read as a full archive.

Added

**Clone mode preference (#79).** `default_clone_mode`, the 10th key, string-valued
`archive|standard|shallow`, built-in `archive`. A new validation branch (not the
boolean machinery), a wider defaults display column, hub `[8]` and review `[9]`
appended so no existing `[n]` hint moved, `(active)` markers, one save-timing
sentence, and a warning at the moment standard or shallow is chosen.

**archive mode:** unchanged v0.1.9 behaviour — smudge-off first clone, full history,
all branches + tags + PR/MR refs, local branch mirrors, materialization, four
checks.

**standard mode:** stock git clone ref scope — full history, all branches + tags, one
checkout; no PR/MR refs, no local branch mirrors.

**shallow mode:** `--depth 1` of the default branch only, still materialized and
verified, labelled NOT an archive; the screen states that on HF the weights
dominate, so shallow saves git history, not model bytes.

**`extra_refs_present()`:** detects already-archived PR/MR refs so standard/shallow
mode keeps them in the fetch (preservation), fail-closed toward preservation when
the ref listing is unreadable.

Changed

Modes apply to NEW clones only; an existing repo is never downgraded. shallow mode
meeting a full archive updates it with full history, never truncates; archive mode
still heals a shallow repo via the unshallow repair.

Verification is mode-aware: the shallow assertion is expected in shallow mode and
BAD in archive/standard; the metadata line, the item reason and a new `clone_mode:`
summary line scope the claim per mode. Materialization and the pointer scan stay on
in every mode — real bytes and proof are never optional by mode.

The banner guarantees line is per-mode; the context line and run plan carry clone
mode; the review table gains row `9` (clone mode), matching menu key `[9]`.

`update_existing` words the shallow rollover honestly (the previous tip is not in
the new shallow history) instead of calling it a fake-root; the gc line names the
rollover.

Kept

Every archive-mode behaviour, guard, verdict rule, redaction rule and read-only
list. The single apply-and-write point; decisions never savable; the four
independent checks and the never-toggleable pointer scan. No config key renamed; a
missing key means built-in, so an older config loads unchanged.

Gate

`bash -n` silent; one shebang anywhere; one `main "$@"`; zero `fi#!`; zero `set -x`;
`write_config` exactly twice; `kind=$url_kind` 0; `type=$url_kind` 2; 201 functions
each once; ends at `fi` with no trailing newline. Targeted cells: mode validation and
bad-value rejection; never-downgrade on a full repo under shallow; PR/MR-ref
preservation under standard; mode-aware shallow assertion both ways; `clone_mode`
summary line; additive hub/review numbering. Manual: a real fresh clone in each mode;
a shallow→archive heal; a standard update of an archive repo proving refs survive;
the three leak greps (#12). Tag only after the gate passes;
`git push --atomic origin main v0.2.0`.

Measured at gate time (fill from the assembled copy's gate output, do not guess —
#68): sha256 `417178d031d1019a8f96f061f09586c738a2ee2b5a50af6c71ceee2a3eb3dc60`,
bytes 189,874, lines 5,391, funcs 201.

**v0.2.1 measurement note.** The v0.2.0 release gate was skipped by request, so
these three figures were `<paste>` placeholders when v0.2.0 was tagged
(2026-12-25, `7a88c42`). They are filled here from the tagged v0.2.0 content,
measured 2026-12-26. The "at gate time" wording is preserved as drafted; the
measurement actually happened post-release.

Status

Gated and published.

<a id="v019"></a>
### v0.1.9 — 2026-12-24 · nested categories, honest exits, settings + help, GitHub login discovery, and the truth fixes

v0.1.8 wrote the project's history out in full. This release returns to the
runtime and makes several claims honest: the process exit code now carries the
batch verdict, categories can nest safely, a changed HF binary is not silently
kept, a network-blip clone retry is not labelled BAD, and a pasted credential URL
is not logged verbatim. It also adds the requested settings and help submenus and
fixes GitHub login discovery so `gh auth login` actually works.

Three documentation claims are corrected here too, because they were measured
against the published tags and found wrong (#68), because a file the README
described as tracked was never committed (#74), and because the documented README
structure gate counted its own prose and could never pass (#78).

This entry is a candidate draft. The gate was skipped by request; do not tag
until the assembled script passes the gate. The machine-derived candidate measured
181,748 bytes, 5,096 newlines, 196 functions, sha256
`00efe176e600918affc60bfbf9c90c3a3ea780b29a542b0f75d7aa1449d6e64d`.
The assembled copy has not been hash-verified in this draft.

Added

**Nested categories `[main/subfolder]` (#66).** `/` separates up to 4 levels;
each level is non-empty and uses `A–Z a–z 0–9 _ -`; total length remains ≤ 64.
Empty levels (`a//b`, `/a`, `a/`), `.` or `..` levels, dots and any other
character are refused — refusing is the fail-closed choice, so an empty level is
never silently collapsed. The rule lives in one function (`category_valid`), used
by the typed prompt, the file-header parser and `ask_category_again`, so the three
cannot diverge. The prompt and the Lists section both warn that renaming a
category re-downloads the repo: there is no relocation.

**Structural containment guard (#66).** The escapes-root check is no longer a
prefix test alone. `target_within_root` refuses an empty root, requires the
`$root/repo/` prefix, and walks the remaining components refusing `..`, `.` or
empty. It ships in the same commit as the category loosening it protects: the old
test was unreachable only because the category regex forbade `/` and `.`.

**Settings submenu (hub `[6]`) (#67).** After a batch, choose continue-to-hub or
exit-after-batch, with this-run and save-as-default variants. Exit is the new
default; continue restores the v0.1.5–v0.1.8 behaviour and can be saved. New
boolean preference `default_exit_after_batch` (the 9th), built-in `true`. It drops
into the existing boolean machinery — no new key family, no new validation
branch, no wider display column. A tri-state (hub / exit / ask each time) is noted
as a later enhancement.

**Help submenu (hub `[7]`) with a token tutorial (#77).** `gh auth login`,
`uvx hf auth login`, GitLab / Codeberg / Bitbucket / self-hosted tokens, and how to
verify a login worked. The README gains a matching [Help](#help) section, so the
guidance exists both inside the tool and in the document.

**GitHub token discovery (#76).** `GH_TOKEN` → `GITHUB_TOKEN` → `gh auth token` →
`~/.config/gh/hosts.yml`, exported so clone and API use it. Source, 3-char prefix
and length are logged; the value never is. Before this, GitHub read `GH_TOKEN`
only, so a `gh auth login` login — which writes gh's own config and the keyring and
registers a credential helper passiveclone disables — was invisible and GitHub ran
anonymously.

**Prune warning at the toggle (#72).** Every OFF choice on the HF / GitHub /
GitLab ref screens, this-run or saved, warns that the next update fetches heads
only with `--prune`, which deletes the PR/MR refs an earlier run archived. For a
closed PR whose fork is gone that ref may be the only surviving copy.

Issue rows #64–#78; the Help section; this changelog entry; retarget annotations
in every prior entry whose plan moved again.

Changed

`finish`: a quit carries the batch verdict (#65). A requested code of 0 exits
with the accumulated `run_exit`; quitting before any batch still exits 0 because
nothing was attempted. EOF (3) and interrupt (130) keep their own non-zero codes,
so they are never a false success either.

`end_batch` exits after a batch when the preference says so (#67), else returns
to the hub. The review screen gains a no-key `after batch` row so the behaviour is
visible in what you confirm.

Prompt answers and displayed URLs pass redaction (#69). `ask` logs the answered
line through `redact_secrets`; credential URLs are redacted in `parse_source_url`
refusals, the pre-flight table, the summary item lines, the dead-link list and the
target banner. The old claim that this was only a defence-in-depth gap was wrong:
a pasted `user:token@host` URL was logged verbatim before it was rejected.

HF updates refresh stale-size binaries (#70). After `reset --mixed`, each LFS
file's worktree size is compared against the size declared by the pointer in the
index; a mismatch is refreshed so materialization fetches the current bytes. The
pointer scan asks only "is this still a stub?" — old real bytes answer "no" and
passed, so with `lfs fsck` off a changed upstream binary was reported complete
while the archive held the previous version.

Clone retry inspects the partial it left (#71). A readable git repo switches to
the update path; a non-repo husk stops as NETWORK-SKIP with husk guidance. Before,
the retry cloned into the non-empty directory it had just created, hit
`destination path already exists`, and the generic classifier called that BAD — a
wifi blip recorded as a proven failure.

Custom-slot hosts are normalized (#73) — lowercased, spaces removed, empty
entries dropped, duplicates collapsed — at entry and on config load. A host
already routed elsewhere is refused at entry, naming that slot, instead of added
as an entry the first-match rule would ignore.

Three small truth fixes (#75). The review's input-source row shows the source
actually chosen instead of the static `single / paste / file`; an empty list file
returns to the input menu instead of ending the run (paste mode already behaved
that way); the unknown-key warning distinguishes a routing save, which regenerates
the file, from a defaults-only save, which copies routing lines verbatim.

Hub numbering is additive: `[1]`–`[5]` unchanged, `[6]` settings, `[7]` help.
No `[n]` hint moved, so no stale-hint sweep was needed (the #56 lesson).

Fixed

#65 — the exit code lied on quit. A real 17-target run wrote
`TOTALS: OK=15 BAD=2` and `EXIT CODE: 1` into the summary, then printed
`finished with exit code 0`. The summary was truthful; `$?` was not.

#66 — a category could not contain `/`, so nested subfolders were impossible.

#67 — no choice of what happens after a batch.

#69 — a pasted credential URL leaked into the log and the report.

#70 — an HF update could keep the previous version's binary and report OK.

#71 — a network blip during clone was labelled BAD on the retry.

#72 — turning extra refs off pruned archived PR/MR refs with no warning.

#73 — a capital letter in a custom slot silently broke routing.

#75 — three false or inconsistent labels.

#76 — `gh auth login` was invisible; GitHub ran anonymously.

#77 — no in-tool guidance for obtaining a token.

Kept

Every download behaviour not named above: smudge-off first clone on every host,
full-history fetch, unshallow repair, discovered default branch, local branch
mirroring, extra refs in the same fetch as heads, isolated submodules, the three
materialization strategies, the pinned snapshot fallback, fake-root repair. The four
independent verification checks and the never-toggleable pointer scan and local
assertions. Every guard, verdict rule and read-only list. Decisions never savable:
husk delete, pre-flight continue, review confirm, lock choice, quit confirmation.
Finalize order unchanged: validate → heal → lock → place logs → persist. The single
apply-and-write point (`finalize_routing`, one `write_config` call site) — the new
submenus write only preferences or nothing, never routing. No auto-delete except the
user-elected husk delete and re-materialization of a stale file.

Deferred

#64 (the three v0.1.8 wording errors) → 0.1.10. It was not in this change set, so
the affected phrases stay in the v0.1.8 entry and the LEGACY sections with a marker
pointing at the issue, rather than being silently rewritten.

#21 / #24 / #26 / #39 / #45 / #61 / #62 retargeted from 0.1.9 to 0.1.10 — this
release shipped the nested-category, honest-exit, settings/help and
GitHub-discovery change set instead, and nothing was dropped.

#48 independent summary routing (planned); #51 per-root config (parked).

New future work recorded: building and committing the permanent gate harness
(#74/#24), a tri-state after-batch preference (#67), and saved-login discovery for
GitLab / Codeberg / Bitbucket (#76).

Docs

#68 corrects three published numbers. The tags measure v0.1.6, v0.1.7 and
v0.1.8 at 170,459 bytes / 4,811 newlines / 184 functions, and the v0.1.6 base
hash is `183f7f164bc5e729cd84b0b92419a8ea392d57b046bc6bd9c342316be0f8172e`, not
`6f99af8f…`. Both readings are recorded and the tag-measured values are named
authoritative; there is no surviving record of what artifact produced the
published figures. The README's own v0.1.8 hash
(`f7b5b83b49d4fb09c42804bff1dff899e7cc6255bcfb2d6072f4d9b6a3a673ec`, 244,830 bytes,
3,956 newlines) was never pinned before and is now.

#74 corrects the tracked-file claim. The repo tracks exactly three files —
`passiveclone.sh`, `README.md`, `.gitignore` — and the allowlist would not permit a
fourth. `passiveclone-gate.sh` was never committed; per-release checks ran as
scratch scripts. The feature row no longer says `active`, the Development section
lists three files, and the in-depth section says plainly that it specifies an
intended tool.

#78 corrects the README structure gate. The patterns are anchored
(`^# passiveclone$`, `^<!-- CHANGELOG:BEGIN -->$`, `^<a id="v019"></a>$`) and
`<strong>` is counted as a real tag. Measured on v0.1.8: the unanchored
`^# passiveclone` matched 2 (the config example comment inside a fence),
`CHANGELOG:BEGIN` / `END` matched 3 each, the v018 anchor matched 3, and `<strong>`
matched 2 — all from the prose describing the check.

New [Help](#help) section + toc entry. Lists and Prompt 4 rewritten for nested
categories including the re-download hazard. Configuration documents the 9th
preference key and the load-time host normalization. Authentication rewritten
around the GitHub discovery chain. Verification gains the stale-size refresh and
its residual. Verdicts gains the quit-verdict rule and the retry-inspection rule.
Summary gains the `after_batch:` line. Known limits corrected for #69 and extended
for #70, #66, #67 and #76. Design rules and Lessons extended.

Retarget chains extended in v0.1.4, v0.1.5, v0.1.6, v0.1.7 and v0.1.8; the planned
tables and the Parked section moved to 0.1.10.

Gate

Skipped by request for this draft. Do not tag.

The machine-derived candidate passed: `bash -n` silent; one shebang anywhere; one
`main "$@"`; zero `fi#!`; zero `set -x`; `write_config` exactly twice;
`kind=$url_kind` = 0; `type=$url_kind` = 2; 196 functions, each defined exactly
once (184 + 12 new: `redact_one`, `normalize_host_list`, `prune_warning`,
`after_batch_label`, `prompt_settings`, `prompt_help`, `show_token_help`,
`hf_refresh_stale`, `target_within_root`, `gh_token_from_cli`,
`gh_token_from_hosts_file`, `resolve_github_token`).

Targeted cells passed: nested categories (`models/q4` and four levels accepted;
`a//b`, `/a`, `a/`, `a/../b`, `.`, `..`, five levels, 65 chars, `a.b`, `a b`
refused); containment (traversal, empty root and wrong prefix refused);
host normalization; credential-URL redaction; after-batch preference wiring and
both label states; and the quit exit code — `run_exit=0/1/2` with a requested 0
exits 0/1/2, while requested 3 and 130 keep their own codes.

A harness note worth keeping: the first attempt at the `finish` cells reported
failures because the harness skipped `init_logging`, so fds 3/4 did not exist and
`pause_logger` died under `set -e`. That was a harness defect, not a code defect;
on the real path all six cases pass.

Still manual before any tag: the assembled copy's sha256/byte/line counts; a
real HF update whose upstream binary changed (#70); an interrupted clone then a
retry (#71); flipping a ref switch off and re-running (#72); GitHub discovery on a
machine logged in via `gh auth login`, including a private repo (#76); a
mounted-drive run; and the three leak greps including the full-token grep (#12).

Status

Candidate draft; gate skipped by request; not tagged.

**v0.2.0 correction.** This entry was written as a candidate draft and its gate
record is preserved as drafted. The tag `v0.1.9` was subsequently pushed
(2026-12-24, `c7e2543`) with the one-line message "v0.1.9 - nested categories,
honest exits, settings + help, and GitHub login discovery". The "do not tag"
instruction and the "not tagged" status above describe the state at drafting
time, not the current remote.

<a id="v018"></a>
### v0.1.8 — 2026-12-21 · the legacy history, written out in full

v0.1.7 made the failures explainable. This release does the same for the
project's own past: the two terse LEGACY paragraphs become a sourced history.
#22 ("Legacy changelog is terse") has been open since v0.1.0 and retargeted four
times; it closes here.

**v0.1.9 correction (#64, still open).** "retargeted four" above undercounts: the
chain is five retargets after the initial park (0.1.1 → 0.1.3 → 0.1.5 → 0.1.6 →
0.1.7 → 0.1.8). v0.1.4's "Deferred to 0.1.5" restates the same target and is not a
sixth. The phrase is left as shipped and recorded as an issue rather than silently
edited; the fix is targeted at 0.1.10. Two sibling wording errors are recorded the
same way: byte-identity claimed from equal size alone (below, and in
[LEGACY — alpha](#legacy-alpha)), and "every hash prefix" in
[LEGACY — label decoder](#legacy-decoder) when six of 34 were checked.

**Documentation only.** `passiveclone.sh` is byte-identical to v0.1.7 — the same
170,459 bytes, the same 4,811 newlines, the same sha256
`d8256775a546fad5605f1086b32d130ca2646b9ccd787e6517dd7206cfe35b16`. No behaviour, no
menu, no key and no verdict changed.

**v0.1.9 correction (#68).** This entry originally published 170,464 bytes. The
tag measures 170,459. Both readings are recorded; the tag is authoritative. The
byte-identity claim itself was verified in v0.1.9 by comparing the two tagged
files directly, not inferred from equal size.

The evidence is the offline srcdl archive: seven documents (the pre-release
CHANGELOG and README, the private backup's `VERSION-MAP.txt` and
`ORIGINAL-TAGS.txt`, the public-release CHANGELOG and README, and the cancelled
rewrite's README) plus a full `ls -laR` of that archive. Every claim cites one of
them. Where they disagree, both readings are shown; where they are silent, the
gap is labelled instead of filled.

Added

**LEGACY — pre-history (#22).** The three ancestor tools that existed before
the monolith, none of which this README ever mentioned: `git-clone-bulk-hf`
(`git-clone-bulk-v4.sh`, 1,910 B), `hf-dl/models.sh` (277 B), and
`git-clone-bulk-hf-gh-npmjs-pypi` (`clone-v1.sh` → `clone-v22.sh`, 2,886 →
11,187 B). Their dates come from the tools' own log filenames
(`git-clone-bulk-v4-batch1_20261007-061010.log`,
`rsync-avcP-hf-dl_20261009-183949.log`), which is stronger evidence than a
directory mtime.

**LEGACY — label decoder.** One table mapping snapshot folder ↔ mined tag ↔
canonical archive tag ↔ ancient version string, plus the decode rule that
makes the folder names readable: a folder named "before X" / "fixing X"
describes the change that lands in the NEXT snapshot; "after X" folders
confirm it. Without that rule every folder label reads as an off-by-one.

**LEGACY — alpha, per version.** All 35 canonical tags (`v0.0.1`–`v0.0.35`)
with date, mined alias, source folder and what changed, grouped into the three
eras, followed by the public `v0.1.0` release with its
Added/Changed/Fixed/Removed/Privacy/Kept sections. Era III is no longer a
single sentence: the revamp's fifteen features and the layout change's ten
decisions are written out.

**LEGACY — beta, expanded.** The cancelled rewrite's contract, design rules,
parked list, skipped-by-decision list and its nine lessons, taken from its own
37,797-byte README — the only surviving narrative, because that folder contains
no `.git` at all (three files: `clone.sh`, `.gitignore`, `README.md`).

**Provenance and recorded conflicts.** A note naming each source document,
what was scrubbed on the way through, and the places where the sources
disagree or fall silent:

`v0.0.14` / `v0.0.15` carry two date semantics — `VERSION-MAP.txt` dates
a tag by its snapshot's file mtime (11-05, 11-07) while the hand-written
changelog and the Era I table date it by when the change was made (11-01,
11-05). Both are shown.

`v0.0.31` and `v0.0.35` differ the same way: the map says 11-20 and 11-22,
the Era III table says 11-21 and 11-23. The public changelog itself declares
`VERSION-MAP.txt` authoritative, so the map wins and the delta is recorded.

the `v0.0.6` prose references folder 05's label and admits the ordering
change is not visible in the filtered diff. That admission is kept verbatim
rather than replaced with an invented sorting change.

the release shrink 705,215 → 507,919 bytes (−197,296) is measured, not
attributed: privacy scrubbing and feature changes both happened, and no
surviving diff splits the two.

Three facts established from the archive listing alone, now recorded: the
final monolith's assembly is arithmetically provable (the eight staging
fragments sum to exactly 705,208 B; the assembled file is 705,215 B = 705,208
+ 7 joining newlines — eight parts, seven separators, no trailing newline, the
same convention passiveclone still uses); the fourteen `srcdl` snapshot
folders are ~7 distinct states, because the before/after pairs are
byte-identical in size (6=7=188,165; 8=9=302,166; 10=11=300,196;
12=13=521,748); and `timer.sh` disappears at the 2026-11-22 revamp — present
through folder 11, absent from folder 12.

**v0.1.9 correction (#64, still open).** "byte-identical in size" above claims
more than size can prove. The alpha changelog itself declares those pairs staging
snapshots, and the matching sizes corroborate that rather than prove it. The
phrase is left as shipped and recorded as an issue; the fix is targeted at 0.1.10.

Changed

Nothing in the script. In this README: #22 moves from planned to fixed in
v0.1.8; three feature rows added (legacy history expansion, legacy label
decoder, ancestor pre-history); the remaining planned items retargeted
0.1.8 → 0.1.9; the toc gains the two new LEGACY anchors; Versioning gains one
sentence; the gate harness records that a documentation release adds no
runtime cells; Development records that only `README.md` changed.

Every personal path and drive label in the quoted material is rendered
`<user>` / `<label>`, per the standing rule that no personal identifiers or
personal directories enter tracked files.

Fixed

Nothing in code. #22 was a documentation gap, and the sections above close it.
#61 and #62 remain open — they are runtime classifier changes, not documents.

Kept

Everything else byte-for-byte v0.1.7: every download behaviour, guard, verdict
rule, redaction rule and read-only list; the four independent verification
checks and the never-toggleable pointer scan and local assertions; the Error
dictionary and the `type=` log label; decisions never savable; lock timing;
the single apply-and-write point (`finalize_routing`, one `write_config` call
site). All 184 functions, each defined exactly once.

**v0.1.9 correction (#68).** This entry originally published "All 168 functions".
The tag defines 184, each exactly once. Both readings are recorded; the tag is
authoritative.

Deferred

#21/#24/#26/#39/#45/#61/#62 retargeted from 0.1.8 to 0.1.9, then to 0.1.10 in
v0.1.9 — v0.1.9 shipped the nested-category, honest-exit, settings/help and
GitHub-discovery change set instead, and nothing was dropped. #22 is the one
item from the original list that landed in v0.1.8.

#48 independent summary routing (planned); #51 per-root config (parked).

Docs

Four LEGACY sections (pre-history, label decoder, alpha, beta) replacing the two
terse paragraphs; toc entries and anchors; issue #22 closed; three feature rows;
planned-table retargets; gate-harness v0.1.8 note; Development docs-only note;
three lessons — one archive can carry two date semantics and both are true; a
cancelled project's README can be the only surviving history; provenance must
name its own scrubbing.

Gate

A documentation gate plus an unchanged-script proof. `sha256sum passiveclone.sh`
must equal v0.1.7's; `wc -c` = 170459 and `wc -l` = 4811; `bash -n` silent; the
occurrence counts unchanged (one shebang anywhere, one `main "$@"`, zero `fi#!`,
zero `set -x`, zero `opt_verify`, zero `ask_run_options`, zero `prompt_routing`,
zero `"routing menu"`, zero `apply_log_routing`, zero `prompt_log_location`, zero
`EXPECTED LOCATIONS`, `write_config` exactly twice, `kind=\$url_kind` = 0,
`type=\$url_kind` = 2); 184 functions each once. The v0.1.6 54 targeted cells
still pass — no behaviour changed. README structure: one `^# passiveclone`, one
`CHANGELOG:BEGIN`, one `CHANGELOG:END`, one `<a id="v018"></a>`, an even count of
`^```` , table rows intact on single lines, zero `<strong>`, and a line count that
grew rather than shrank. Every legacy claim must cite a tag, a commit, a dated
filename or a named document; every gap must be labelled. Tag only after the gate
passes; `git push --atomic origin main v0.1.8`.

**v0.1.9 corrections.** #68: the byte and function figures above are the
tag-measured values (170459 / 184), not the originally published 170464 / 168.
#78: the structure patterns as written here are unanchored and count this very
prose — `^# passiveclone` also matches the config example, and
`CHANGELOG:BEGIN`, the version anchor and `<strong>` all appear in the gate
description. Four of the seven assertions could never pass on the file that
shipped. v0.1.9 anchors them; see [The gate harness](#gate-harness).

Status

Gated and published.

<a id="v017"></a>
### v0.1.7 — 2026-12-20 · error dictionary, and the type= log label

v0.1.6 made the interaction navigable. This release makes the failures
explainable and the per-item log label honest. Two findings from a real
17-target run drove the dictionary: a stale `.git/index.lock` left by an earlier
crashed run made `reset` fail "File exists" and was labelled BAD (#61), and
`git lfs fsck` printed
`pointer: unexpectedGitObject … should have been a pointer but was not` for files
upstream committed as real blobs under an LFS attribute, also labelled BAD (#62).
Both are recoverable / upstream conditions, not proven corruption. The dictionary
now names them with the manual remedy. Their classifier fixes are code changes and
are planned for 0.1.8 — v0.1.7 documents them, it does not silently "fix" them.

The only code change is the length-preserving log-label rename `kind=` → `type=`
(2 sites). No download behaviour changed. No config key changed, so no migration
is needed.

Added

**Error dictionary (#63).** A message→cause→action lookup grouped by stage
(startup/environment, paths/routing, config, network/auth, clone/update,
materialization/LFS/Xet, verification, locks/husks, logging/interrupt,
packaging). Each row carries a Seen tag: observed (and where fixed),
anticipated (not yet seen), or benign-by-design. Benign rows say "not a
failure, do not fix it" so the table cannot talk you into deleting a good
archive; anticipated rows are labelled not-yet-observed so it never claims a
run that did not happen. Cross-linked from [Verdicts](#verdicts) and
[Repair guidance](#repair); toc entry added.

The dictionary documents #61 (stale `index.lock`: confirm no git process,
`rm` only that `.git/index.lock`, rerun single URL; never delete the repo) and
#62 (`unexpectedGitObject`: not corruption — fsck OK + HEAD==remote prove
it is upstream's own tree; do NOT re-download). Issue rows #61, #62, #63 added.

Changed

The per-item log label `kind=` is now `type=` in `add_item` and `process_item`
(2 sites). Internal `url_kind` / `it_kind` and every config key are unchanged; a
label rename never renames a key. The rename is length-preserving (4→4 chars,
2 occurrences), so the byte and line counts are unchanged from v0.1.6
(170,459 bytes / 4,811 newlines); the sha256 differs and is
`d8256775a546fad5605f1086b32d130ca2646b9ccd787e6517dd7206cfe35b16`. The v0.1.6 base
is `183f7f164bc5e729cd84b0b92419a8ea392d57b046bc6bd9c342316be0f8172e`.

The summary `settings:` line keeps the internal flag names (`github_pull=`,
`gitlab_mr=`); only the per-item log label changed. A log must stay comparable
across versions.

**v0.1.9 correction (#68).** This entry originally published 170,464 bytes and a
v0.1.6 base of `6f99af8f1c7894d1e6177a051b57c6359596feb6c594e8c8c8d7be6cfa570f70`,
with the sha256 "recomputed at gate time" rather than pinned. Measured from the
tags: 170,459 bytes, and the v0.1.6 base is `183f7f16…`. The v0.1.6→v0.1.7 diff was
verified in v0.1.9 to be exactly the two label lines, so the length-preserving
claim is true; only the published figures were wrong. Both readings are recorded
and the tag-measured values are authoritative. "Recomputed at gate time" is not a
pin — v0.1.9 pins the hashes.

Fixed

Nothing new. #61 and #62 remain open — they are documented in the dictionary
with their manual remedy; the classifier changes that would name them instead
of BAD are planned for 0.1.8. Until then they surface as BAD (fail-closed,
never a false success).

Kept

Everything else byte-for-byte v0.1.6 except the two label strings: every
download behaviour, guard, verdict rule, redaction rule and read-only list; the
four independent verification checks and the never-toggleable pointer scan and
local assertions; decisions never savable; lock timing (acquired when the
directory config is applied, idempotent re-acquire, held to exit, #52); the
single apply-and-write point (`finalize_routing`, one `write_config` call site).

Deferred / parked

#61 / #62 classifiers → 0.1.8.

#21/#22/#24/#26/#39/#45 retargeted from 0.1.7 to 0.1.8 — this release shipped the
dictionary and the label rename instead, and nothing was dropped.
(Retargeted again to 0.1.9 in v0.1.8, which shipped the legacy history
expansion and closed #22; then to 0.1.10 in v0.1.9, which shipped the
nested-category, honest-exit, settings/help and GitHub-discovery change set.
#61/#62 are still open.)

#48 independent summary routing (planned); #51 per-root config (parked).

Docs

Error dictionary section + toc entry + cross-links; issue rows #61–#63; feature
rows (Error dictionary, `type=` label); planned rows for the #61/#62 classifiers;
Development hash note (recompute after the rename) and the new greps; gate-harness
v0.1.7 note; two lessons (a label rename is not a key rename; a troubleshooting
dictionary is documentation, not a verdict).

Gate

`bash -n`; occurrence counts (one shebang anywhere, one `main "$@"`, zero `fi#!`,
zero `set -x`, zero `opt_verify`, zero `ask_run_options`, zero `prompt_routing`,
zero `"routing menu"`, zero `apply_log_routing`, zero `prompt_log_location`, zero
`EXPECTED LOCATIONS`, `write_config` exactly twice, `kind=\$url_kind` = 0 and
`type=\$url_kind` = 2); 184 functions each defined exactly once; 170,459 bytes /
4,811 newlines; sha256
`d8256775a546fad5605f1086b32d130ca2646b9ccd787e6517dd7206cfe35b16`.
The v0.1.6 54 targeted cells still pass (no behaviour change). Manual: one real run
confirming the per-item log reads `type=` and that a stale-lock /
unexpectedGitObject case matches the dictionary remedy; the three leak greps
including the full-token grep (#12). Tag only after the gate passes;
`git push --atomic origin main v0.1.7`.

**v0.1.9 correction (#68).** The figures above are the tag-measured values
(170,459 bytes, 184 functions), not the originally published 170,464 / 168.

Status

Gated and published.

<a id="v016"></a>
### v0.1.6 — 2026-12-19 · nested submenus, per-host checklist, diagnostics, one apply point

v0.1.5 put the interaction in one place. This release makes that place navigable,
and removes the last second write path. Nine review items drove it: diagnostics
buried among settings, three ref switches spread across the hub, a duplicate quit
key, horizontal option lists, a flat ten-option directory menu, a log screen that
was a wrapper around another screen, an overview that cost three screens of scroll
before every choice, and a failure button whose name promised more than it covered.

No download behaviour changed. Cloning, updating, materialization, the four
verification checks, the pointer scan, guards, verdicts and redaction are
byte-for-byte v0.1.5. No config key changed, so no migration is needed.

Added

**Diagnostics submenu (#57).** Hub `[5]`, review `[8]`: `[1]` show the overview
(cached hosts and tools, live directories panel), `[2]` refresh it, `[3]` why did
the last directory check fail? Refresh is labelled with its real side effects —
it re-runs the mandatory tool gate (a vanished tool ends the run, exit 3) and
re-registers the LFS/Xet filters, which on some builds writes global git config.
`[2]` now prints the refreshed snapshot instead of only saying "re-probed".

**Git references submenu.** Hub `[4]`, review `[4]`. One screen listing
`[1] Hugging Face - PR refs (pull request references)`,
`[2] GitHub - PR refs (pull request references)`,
`[3] GitLab - MR refs (merge request references)`, each with ON/OFF and
provenance. Each opens its own screen with `[0] back to git references`.

**Per-host checklist (#60).** `prompt_per_host` is a picker, not a gauntlet:
`[x]`/`[ ]` per known host with its current path and marker, `[1]`–`[6]` to open
one host. Before, reaching the sixth host meant pressing Enter five times.

**Clear a host.** The host screen gains `[2] clear it — use the default directory`.
Without it a host once routed could never return to the default.

**Grouped-host refusal (#55).** A host inside a multi-host slot is shown as
`(grouped in slot N)` and pressing it refuses to create a second slot, naming
the slot and pointing at custom host slots.

**Nested directory config.** `[1] download directory` and `[2] log directory`
open real submenus; `[8]` config file and `[9]` view/reset run-option defaults
stay at the parent. `[0]` names its real caller.

**`[Enter]` apply on every directory screen.** Directory config, download
directory, per-host directories, a single host, custom host slots and log
directory all offer the same `[Enter] apply this directory config`. It calls the
same `finalize_routing`, is idempotent, prints `DIRECTORY CONFIG CONFIRMED` and
unwinds to whoever opened directory config (`routing_apply_done`,
`apply_from_menu`, `routing_confirmed_block`).

**One live context line per menu (`context_line`).** `roots: default … | slots N | log <mode>`
with its marker, so the state that must agree with the markers is
never off-screen.

**`defaults` failure stage (#58).** `save_default` and `reset_all_defaults`
record it on a failed write, so diagnostics is no longer blind to a preference
that could not be persisted. The value stays this-run-only and the saved mirror
is untouched.

**`[0]` return from review (#53),** with an explicit discard notice in the label
and in the log: the prepared batch is discarded and nothing was downloaded.

**`---` group separators** inside prompts (24 of them), and every option list
vertical.

Changed

Hub renumbered: `[Enter]`, `[1]` directory config, `[2]` verification,
`[3]` submodules, `[4]` git references, `---`, `[5]` diagnostics, `[q]`.

Review renumbered and its path block renamed to `📂 DOWNLOAD PREVIEW`:
`[1]`–`[4]` as the hub, `---`, `[5]` category, `[6]` input source, `[7]`
view/reset run-option defaults, `---`, `[8]` diagnostics, `[0]` return, `[q]`.
The settings table's row numbers now match the menu keys; the log row has no
key and points at `[1]` → `[2]`.

Input source (#56) renamed to `📥 INPUT SOURCE — what should passiveclone download?`;
the duplicate `[4] quit` is gone; `[0]` returns to the real caller via a
back-label argument; `[Enter]` is explicitly labelled as having no action.

Log screen flattened. Modes and reset on one screen: `[1]` default,
`[2]` single, `[3]` perslot, `[4]` reset, `[0]` back, `[q]`. It prints the
current mode with its marker and the deduplicated destinations for the routing
as it stands right now.

Overview on demand (#59). The full hosts/tools/directories overview prints
once at startup — it is the mandatory tool gate's evidence — and then in
diagnostics. It was ~75 lines above every menu, so each choice cost about three
screens of scroll, worse with nesting.

`explain_last_failure` renamed to "why did the last directory check fail?"
and given a how-to-use block stating its scope: directory checks and config
writes, not individual repositories.

Custom slots and the defaults view lose their duplicate `[Enter] back` /
`[0] back` pair; `[Enter]` either applies or is labelled "same as [0]".

Labels: hosts panel and ref screens say PR refs / MR refs; no directory
label carries a trailing slash, so a directory is spelled one way everywhere.
Every stale `[n]` hint swept — quit confirmation, finalize refusal, config
view, routing display, overview snapshot line, diagnosis.

Removed

**`apply_log_routing` (#54).** A ~15-line partial copy of `finalize_routing`
that re-checked only log directories and skipped root validation, healing and
locking. It existed so review `[9]` could apply a log change immediately, and it
caused both #28 (moving the log onto itself) and #29 (writing the config after a
failed apply). v0.1.2 patched both instances; deleting the copy fixes the class.
`finalize_routing` is now the only apply-and-write path and `write_config` has
exactly one call site. The memory-rollback code goes with it, because nothing is
applied until finalize, which never writes on failure.

Review `[9]` log-location jump. Log routing is changed at directory config
`[2]` and is pending like every other routing change, applied at `[Enter]`.

The flat Download/Log groups in the directory menu, superseded by submenus.

Fixed

#53 — review had no return-to-main-menu, and leaving it discarded the
prepared batch with no notice.

#55 — typing a path for a host already inside a multi-host slot appended a
second slot; `root_for_host` returns the first match, so the new path was
silently ignored and one of the ten slots was burned.

#56 — duplicate action keys: `[4] quit` and `[q] quit` in the input menu with
no way back; `[Enter] back` and `[0] back` in custom slots and the defaults view.

#57 — diagnostics actions sat among settings, and refresh was unlabelled
despite re-running the tool gate and re-registering filters.

#58 — a failed preference write recorded no stage, so the diagnosis screen
could not explain it; and its name promised any "attempt".

#60 — the per-host screen asked all six hosts in sequence and offered no way
to clear one.

Kept

Every download behaviour, guard, verdict rule, redaction rule and read-only list.
Finalize order unchanged: validate → heal → lock → place logs → persist. The four
independent verification checks and the never-toggleable pointer scan and local
assertions. Decisions never savable: husk delete, pre-flight continue, review
confirm, lock choice, quit confirmation. Lock timing: acquired when the directory
config is applied, idempotent re-acquire, held to exit (#52).

All eight preference keys and every routing key are unchanged. The menu says
"GitHub - PR refs" while the stored key is still `default_github_pull_refs` and the
summary still prints `github_pull=`. A label rename never renames a key, and a log
must stay comparable across versions.

**v0.1.9 note.** The ninth preference, `default_exit_after_batch`, is added in
v0.1.9. It does not rename or migrate any v0.1.6 key; a missing key means
built-in, so an older config loads unchanged.

Docs

Issue rows #53–#60. #21/#22/#24/#26/#39/#45 retargeted from 0.1.6 to 0.1.7 — this
release shipped a UI-only change set instead, and nothing was dropped. (Retargeted
again to 0.1.8 in v0.1.7, which shipped the Error dictionary and the `type=` label;
then to 0.1.9 in v0.1.8, which shipped the legacy history and closed #22; then to
0.1.10 in v0.1.9, which shipped the nested-category, honest-exit, settings/help and
GitHub-discovery change set instead.)

New sections: Download directory and per-host paths, Log directory, Diagnostics, One
apply point. Prompt preview and Prompts 1/2/3/5 rewritten; Configuration,
Guards, Refused, Lock, Summary and Known limits updated for the new numbers and
the on-demand overview. Five design rules added or extended (one key one action,
vertical lists with `---`, a checklist shows the value actually used, one
apply-and-write point, reference material on demand while live state stays
visible). Five lessons added. Gate harness gains the v0.1.6 cells; Development
gains the new greps, the published hash and the enlarged function list.

Gate

`bash -n` on the assembled file; occurrence counts (one shebang anywhere, one
`main "$@"`, zero `fi#!`, zero `set -x`, zero `opt_verify`, zero `ask_run_options`,
zero `prompt_routing`, zero `"routing menu"`, zero `apply_log_routing`, zero
`prompt_log_location`, zero `EXPECTED LOCATIONS`, `write_config` appearing exactly
twice — definition plus one call site); 184 functions, each defined exactly once;
assembled sha256
`183f7f164bc5e729cd84b0b92419a8ea392d57b046bc6bd9c342316be0f8172e`,
170,459 bytes, 4,811 newlines.

54 targeted cells, all passing: shape rule and `(active)` after nesting;
`display_path`; per-host set, clear, grouped-host refusal (no duplicate slot,
`root_for_host` unchanged) and the 10-slot cap; log reset clearing mode, single
directory and every per-slot log directory; the `defaults` stage recorded with the
value kept this-run-only and the saved mirror untouched; `context_line` and its
`[NOT SAVED]` marker; diagnosis for `defaults` and for "nothing recorded"; git
references labels and diagnostics entries rendering; back-label routing for input
source and directory config; the download reset label; apply-from-a-nested-screen
unwinding with the config written; idempotent re-apply; a log-mode change applying
and persisting through the single path; the single `write_config` call site inside
`finalize_routing`; review rendering `DOWNLOAD PREVIEW`, returning 1 from `[0]`
and printing the discard notice; and the `---` separator count.

Manual: hub → directory config → download → per-host → host navigation and the
`[Enter]` unwind from each level; the log screen; diagnostics `[1]` / `[2]`; review
`[1]` / `[6]` / `[8]` re-entry and `[0]` discard; `q` with and without pending changes;
Ctrl+C mid-download must not prompt; one real scratch clone plus an up-to-date
rerun; a mounted-drive run; the three leak greps including the full-token grep
(#12). Tag only after the gate passes; `git push --atomic origin main v0.1.6`.

**v0.1.9 correction (#68).** This entry originally published 168 functions,
170,464 bytes and the base hash `6f99af8f…`. Measured from the tag: 184 functions,
170,459 bytes, and the hash above. Both readings are recorded; the tag is
authoritative. There is no surviving record of what artifact produced the
published figures.

Status

Gated and published.
<a id="v015"></a>
### v0.1.5 — 2026-12-19 · hub main menu, directory config split, and environment-failure honesty

v0.1.4 made the checks and the memory right. This release makes the interaction
one place and makes the tool honest about the machine. Two user reports drove
the correctness half: pressing SAVE on the verification screen exited the run
(#41), and a drive that vanished mid-batch produced more "BAD" archives and a
lost summary (#42–#44). The UI half lands now because a different submenu
overhaul is planned for 0.1.6.

No download behaviour changed. Cloning, updating, materialization, the four
verification checks, guards and redaction are untouched.

Added

**Hub main menu (#46).** The tool opens on one menu: `[Enter]` starts a batch,
`[1]` directory config, `[2]`–`[6]` the run-option screens, `[7]` refresh the
overview, `[8]` why did the last attempt fail?, `[q]` quit. After a batch it
returns to the hub instead of exiting, so a second batch in the same run is
one keystroke away.

**Cached overview.** Hosts and tools are probed once and cached, labelled
"overview snapshot checked at HH:MM"; `[7]` re-probes. The directories panel
renders live on every screen so its markers always match the menu. The whole
overview stays above every screen. (Changed in v0.1.6: printed once at startup
and then on demand in diagnostics — #59.)

**Directory config (#47)** replaces the routing prompt, split into a Download
group (`[1]` single, `[2]` per-host, `[3]` custom slots, `[4]` change default
for this run only, `[5]` reset) and a Log group (`[6]` log location, `[7]`
reset log), then `[8]` show config, `[9]` defaults, `[0]` back, `[q]` quit.
(Nested into real submenus in v0.1.6.)

**`(active)`** on the mode option that matches the current shape (#50),
derived by `routing_mode`: no slots → [1]; any slot with two or more hosts →
[3]; otherwise → [2]. `(this run only, will not be saved)` on `[4]`. Value
toggles keep ON/OFF + provenance; pure actions get nothing.

**One save-timing sentence per submenu (#49);** `<root>` placeholder labels;
`display_path` renders `~` on screen while canonical absolute paths stay in
code, config, locks and logs.

**`[0]` back in every submenu,** naming its real destination (hub, review, or
directory config) via a back-label argument.

**New verdict ENV-FAIL (4, exit 1) and status NOT-ATTEMPTED (exit 2).**
`failure_reason()` is the single place that words "environment, not corruption".

**`classify_local_io` (#43):** local EIO/EACCES/ENOENT/stale/read-only/
disconnected signatures → ENV-FAIL, consulted after access and before network,
excluding ssh `Permission denied (publickey/password)`.

**`root_alive` + per-target liveness (#42):** the root is re-checked before
every target (exists, dir, writable, mount point present, same device as
recorded at apply); a dead root stops the batch and marks the rest
NOT-ATTEMPTED.

**`write_report` writability check + state-dir fallback + relocation notice
(#44);** the body is staged to a temp file and copied, and mirrors are
writability-checked.

**Per-batch summary files:** `summary-<runid>-batch2.txt`, … so a second batch
never overwrites the first (`batch_seq`, `end_batch`).

**`log_run_plan`** emits the same RUN PLAN line without the old ask-everything
pass; `ensure_routing_applied` keeps the single write point.

**v0.1.9 note.** The hub gains `[6]` settings and `[7]` help, appended after the
existing entries so no `[n]` hint moves. The post-batch behaviour becomes a
setting: exit is the new default, and continue restores the v0.1.5 hub return.
`end_batch` still writes the per-batch summary and accumulates `run_exit`; when
the preference says exit it calls `finish "$code"` instead of returning.

**v0.2.0 note.** The hub gains `[8]` clone mode (archive / standard / shallow),
appended after `[7]` help so no `[n]` hint moves; review gains `[9]`. The
post-batch setting is unchanged.

Changed

`ask_run_options` removed; the hub reaches each option screen individually.

`prompt_routing` renamed `prompt_directory_config`; the menu renumbered and
every stale `[n]` hint swept (config view, diagnosis, pending notice, quit
confirmation, finish, and the config-file header comment now say "directory
config menu").

Review shows the overview on entry; `[1]` is directory config; jumps return to
review; `[Enter]` re-applies pending directory config before starting; row 1
and expected paths render `~`.

`combine_verdict` severity is BAD > ENV-FAIL > UNKNOWN > NETWORK > OK.

Clone/update retry loops break on ENV-FAIL; materialization aborts on ENV-FAIL
with no retry and no fallback; a submodule ENV-FAIL aborts the item.

`main` opens the hub; the overview is built once via brace-group capture (the
mechanism that lets `check_tools` set its globals while its output is cached).

`run_batch`/`run_single` end with `end_batch` (return to hub) rather than
`finish`; empty/page/no-viable paths return to the menu instead of exiting.

Fixed

**#41** — `save_default` captured `prev` in a same-line `local`
cross-reference. Bash expands all words before the builtin runs, so `set -u`
read an unbound `n` and killed the shell on SAVE; rollback would also restore
the wrong key. `prev` is now on its own line; rollback restores the correct
key and the this-run value is kept.

**#42** — the root was validated once at routing and never re-checked. After
the drive vanished, more targets were attempted against a dead path and
labelled BAD. Per-target liveness stops the batch; the rest are NOT-ATTEMPTED.

**#43** — local EIO/EACCES/ENOENT were classified BAD. A vanished disk is an
environment failure, not proven corruption; now ENV-FAIL, no retry.

**#44** — `write_report` swallowed its own mkdir failure and redirected into a
path that no longer existed, losing the summary; it only fell back when
`summary_file` was empty, not when it became unwritable. Now it verifies the
destination, falls back to the state dir, and announces the relocation.

Kept

Every download behaviour, guard, redaction rule and read-only list. Finalize
order unchanged: validate → heal → lock → place logs → persist. Routing is
still written only at directory-config `[Enter]` after every check passes,
with no override — the hub's `[Enter]` guides you there rather than adding a
second write point. The never-toggleable pointer truth scan and local assertions.
Decisions never savable: husk delete, pre-flight continue, review confirm,
lock choice, quit confirmation. Lock timing: acquired at directory-config
`[Enter]`, idempotent re-acquire, held to exit.

Deferred / parked / known limit

#48 independent summary routing (planned): giving the summary its own keys
would silently relocate summaries for `log_mode=single` users on first run.

#51 per-root config (parked): bootstrap paradox, fan-out ownership, a root
wipe erasing preferences, and machine-local paths on an external drive.

#52 (known limit): the root lock is held while idling at the hub.

#21/#22/#24/#26/#39 retargeted to 0.1.6; #45 stays 0.1.6. (Retargeted again to
0.1.7 in v0.1.6, which shipped a UI-only change set; then 0.1.8 in v0.1.7; then
0.1.9 in v0.1.8, which shipped the legacy history and closed #22; then 0.1.10 in
v0.1.9, which shipped the nested-category, honest-exit, settings/help and
GitHub-discovery change set instead.)

Stated limit: the local metadata assertions still report BAD if the disk
vanishes mid-verification (they discard stderr); the #42 gate prevents
reaching them on a dead root.

Docs

Issue rows #41–#52; retargets to 0.1.6. Prompt preview and Prompt 1 rewritten for
the hub + directory config; Prompt 2 and Prompt 5 updated; verdict/exit table
gains ENV-FAIL and NOT-ATTEMPTED; Configuration updated for the new numbers and
header; gate-harness gains the v0.1.5 cells; Development assembly now five parts
with the new greps; new design rules and lessons.

Gate

`bash -n`; occurrence counts (one shebang anywhere, one `main "$@"`, zero `fi#!`,
zero `set -x`, zero `opt_verify`, zero `ask_run_options`, zero `prompt_routing`,
zero `"routing menu"`); one definition per key function; the assembled sha256;
42 targeted cells (routing shape + active tag, display_path, root_alive,
combine/verdict/classify with ENV-FAIL incl. the publickey exclusion,
compute_exit with the new statuses, failure_reason wording, mark_not_attempted,
#41 rollback under set -u, #44 relocation, per-batch suffixes, brace-group global
propagation).

Manual: hub navigation and idempotent re-entry; marker↔overview consistency; the
suffix-removal grep; one real scratch clone plus an up-to-date rerun; a
mounted-drive run; `q` with and without pending changes; Ctrl+C mid-download
must not prompt; the three leak greps including the full-token grep (#12). Tag
only after the gate passes; `git push --atomic origin main v0.1.5`.

Status

Gated and published.

<a id="v014"></a>
### v0.1.4 — 2026-12-17 · four verification checks, and defaults that remember

v0.1.3 republished v0.1.2's script as one runnable copy. This release changes
what you can choose and what the tool remembers. Both changes came from
real runs, not speculation:

On a 951 GB archive, `git fsck` took 1 second and `git lfs fsck` took
49 minutes. The binary `full`/`quick` switch meant escaping the 49-minute
check also threw away the 1-second one (#36).

Every run re-asked five questions with no way to say "GitHub pull refs off,
always" (#35).

No download behaviour changed. Cloning, updating, materialization, verdicts,
guards and redaction are untouched.

Added

**Four independent verification checks, all ON by default:** `opt_fsck`
(`git fsck --no-dangling --full`), `opt_lfs_fsck` (`git lfs fsck`),
`opt_submodule_fsck` (recursive submodule fsck), `opt_remote_head` (one live
`ls-remote`). One looping screen shows each check's state, its provenance and
its cost side by side, so the trade is visible where the decision is made.
`[1]`–`[4]` flip a check for this run, `[5]` all ON, `[6]` all OFF, `[7]` save
the current four as the default, `[Enter]` accept.

**Derived verification label:** `full (4/4)`, `quick (0/4)`, `custom (n/4)`.
Computed from the four flags by `verify_label`, never stored — the flags are the
single source of truth and an old log still explains itself.

**Local metadata assertions split out and made unconditional.** Shallow state,
HEAD resolvable and commit count are free and are where a SHALLOW archive is
caught, so they always run. Only the network comparison is toggleable; with
`remote_head` off, verification makes zero network calls.

**Saved run-option defaults — eight preference keys** (`default_fsck`,
`default_lfs_fsck`, `default_submodule_fsck`, `default_remote_head`,
`default_submodules`, `default_hf_pr_refs`, `default_github_pull_refs`,
`default_gitlab_mr_refs`) resolved in three layers: built-in → saved → this-run.
Each prompt shows which layer the current value came from: `[saved default]`,
`[built-in default]` or `[this run only]`.

**"and SAVE as default" on every applicable prompt.** `[1]`/`[2]` remain
this-run-only; `[3]`/`[4]` choose and persist in one keystroke. The three ref
switches are already per-host, so "pull refs off for GitHub" needs no new
scoping — just save it.

**Defaults view and reset at routing `[9]`** (`show_defaults`, `prompt_defaults`):
all eight preferences with their layer and a plain-language description, plus
reset-all-to-built-in. No file editing is ever required.

**`write_defaults`** — copies the routing lines verbatim from disk and
replaces only `default_*` lines, so a preference save can never persist a path
that did not pass validation (the lesson of #29, applied to a new door).

**Config write lock** (`config_lock_acquire` / `config_lock_release`) — a brief
`flock` on `~/.config/passiveclone/.config.lock` around read-modify-write, with a
10-second wait, so two concurrent instances saving preferences cannot erase each
other. Without `flock` the write proceeds unlocked and the log says so.

**`save_default` with rollback** — on a failed write the previous saved value is
restored in the mirror and the value stays this-run-only, so a marker never
claims `[saved default]` for something that is not on disk.

**`join_path`, and `canonical_path` moved to the top of the script** so the
env-derived paths (`builtin_download_dir`, `config_dir`, `state_root`, the temp
base) are canonicalized at assignment (#37).

**All-off warning, three times:** on the verification screen, in `verify_item`,
and as a `POINTER PROOF ONLY` line in the summary naming what was not examined.

**Granular SKIPPED:** each disabled check is named individually in
`SKIPPED, NOT VERIFIED`, distinct from the Xet case, which is a different reason
for the same word.

**`classify_network` learns git-lfs's 5xx wording:** `from HTTP 5xx`,
`fatal error: server error`, `failed to fetch some objects` (#38).

**v0.1.9 note.** A ninth preference, `default_exit_after_batch`, is added in
v0.1.9. The eight keys above are unchanged; a missing key means built-in, so an
older config loads unchanged. The new key controls whether the process exits
after a batch or returns to the hub.

**v0.2.0 note.** A tenth preference, `default_clone_mode`, is added in v0.2.0 —
the first string-valued one (`archive|standard|shallow`, built-in `archive`),
with its own validation branch and a wider display column. The eight keys above
and the ninth are unchanged; a missing key means built-in, so an older config
loads unchanged.

Changed

`opt_verify` removed entirely. The four flags are the only verification
state; nothing reads a mode string any more.

The submodules and three extra-ref prompts gain `[3]`/`[4]` save variants and
display their provenance marker next to the current value.

The run plan, `process_item`'s run-options line and the summary `settings:` line
carry the derived label plus all eight flags, and a line stating whether the
values came from saved defaults or were built-in/this-run.

Review row 2 shows the derived label. When any check is off, a per-flag line
follows the table; when all four are off, an explicit warning does. `[2]` opens
the same four-check screen.

`write_config` also takes the config lock and re-emits the `default_*` block, so
a routing save cannot drop the preferences.

`load_config` parses `default_*` against the whitelist with `true|false`
validation. A bad value is ignored with a warning and the built-in is used; a
missing key means built-in, so an older config loads unchanged.

`routing_marker` now keys off `saved_download_dir` emptiness rather than
`config_present`, so a defaults-only config file does not mislabel the built-in
root as `[NOT SAVED]`.

`show_routing`, the directories panel and `show_config_file` all report whether
run-option defaults are saved, and document the `default_*` family.

`init_logging` and `adopt_orphan_paths` use the canonical env-derived roots.

Fixed

**#36 — verification granularity.** One switch for four checks whose costs
differ by three orders of magnitude. Split; each is independently toggleable
and savable, and the cheap history proof survives turning off the expensive
payload re-hash.

**#35 — no way to remember a run option.** Eight preferences now persist, with
visible provenance, an immediate truthful write, a view and a reset.

**#37 — env-derived paths were joined raw.** A trailing slash in `HOME`,
`XDG_CONFIG_HOME`, `XDG_STATE_HOME` or `TMPDIR` still produced `//` after #25.
Canonicalized at assignment, completing the single-source-of-truth rule.

**#38 — a CDN outage was mislabelled.** git-lfs prints
`Fatal error: Server error … from HTTP 502`; none of the old patterns matched,
so a 5xx that defeated every materialization strategy would have been reported
BAD rather than NETWORK-SKIP. Fail-closed, so never a false success — but a
wrong diagnosis that blamed the archive instead of the server.

Kept

Every download behaviour: smudge-off first clone on every host, full-history
fetch, unshallow repair, discovered default branch, HF `--mixed` vs generic
`--hard`, hash-compared updated-vs-current, extra refs in the same fetch,
isolated submodules, the three materialization strategies, the pinned snapshot
fallback. The never-toggleable pointer truth scan, and the local assertions — now
explicitly unconditional rather than incidentally always-on. The finalize order:
validate → heal → lock → place logs → persist. Routing is still written only at
`[Enter]` after every check passes, with no override. Every guard, verdict rule,
redaction rule, read-only list, `q`-quits-everywhere behaviour,
emoji-never-in-cells rule, and no-auto-delete except the user-elected husk delete.
Decisions are still never savable.

Won't do

Saving a decision as a default. "Always delete the husk", "always continue
past refused links", "always start without review" would each put an asterisk
on a rule that is currently clean. Preferences only (#35). Per-root option
defaults remain parked, not rejected: a fan-out run asks the questions once but
may write to several roots, so whose defaults win is unresolved.

Docs

Issue rows #35–#38 added; #21, #22, #24, #26 and #39 retargeted to 0.1.5.
Prompt preview and Prompt 2 rewritten for the four-check screen and the
save-as-default options; Prompt 1 gains `[9]`; Prompt 5 row 2 documented.
Verification section rewritten around four checks, the derived label, the
unconditional assertions and the all-off claim narrowing. Configuration rewritten
as two key families with two write timings, plus the config lock and the
"preference save never writes routing" invariant. Five design rules added or
extended; five lessons added. Known limits: all-four-off is allowed but loud;
defaults are global, not per-root; both locks need `flock`. Development gains the
mandatory assembly-verification step.

Gate

`bash -n`; occurrence counts (one shebang anywhere, one `main "$@"`, zero `fi#!`,
one definition per key function, no `opt_verify` remaining); byte/line sanity; the
scratch harness; targeted cells for the four flags and their individual SKIPPED
lists, the derived label at 4/0/n, zero network calls with `remote_head` off, the
local assertions still catching a shallow repo with everything off, defaults
resolution and bad-value rejection, `save_default` rollback, `reset_all_defaults`,
routing lines byte-identical after a preference save, and `join_path` / env
canonicalization.

Manual: the verification screen's flip → all-OFF → all-ON → save loop; `[3]`/`[4]`
on each of the four option prompts, then a fresh run confirming `[Enter]` keeps
the saved value; routing `[9]` view and reset; a preference save with an
unwritable config dir (announced, value stays this-run-only, marker honest); two
instances saving a preference concurrently; review `[2]` re-entry; `q` with and
without pending routing changes; Ctrl+C mid-download must not prompt; one clone
plus an up-to-date rerun with `lfs_fsck` off then on; the three leak greps. Tag
only after the gate passes; `git push --atomic origin main v0.1.4`.

Deferred to 0.1.5 (retargeted to 0.1.6 in v0.1.5, then 0.1.7 in v0.1.6, then 0.1.8 in v0.1.7, then 0.1.9 in v0.1.8 — except #22, which v0.1.8 shipped; then 0.1.10 in v0.1.9, which shipped the nested-category, honest-exit, settings/help and GitHub-discovery change set instead)

Mountedness proof + `/run/media` label requirement (#26), permanent derivation
and v0.1.4 cells in `passiveclone-gate.sh` (#24), readable 5xx failure lines
(#39), the clone progress bar (#21) and the legacy changelog expansion (#22).

Status

Gated and published.

<a id="v013"></a>
### v0.1.3 — 2026-12-17 · republish the v0.1.2 script as a single copy

A packaging fix, not a feature release. v0.1.2's published file could not run.
This release ships the intended v0.1.2 content as one copy, unchanged.

Fixed

**#40** — the published artifact was the whole script concatenated ~13 times
(1.8 MB instead of ~100 KB). The seams read `fi#!/usr/bin/env bash` with no
newline between copies. In bash a `#` only starts a comment when it begins a
word, so `fi#!/usr/bin/env` was a single ordinary word, not the reserved word
`fi`; the `if` never closed and `bash -n` failed with
`syntax error: unexpected end of file`. The file was not merely bloated — it
would not parse.

The gate had been run on the fragments, not the assembled file. Worse, the
static check as written was fooled: `grep -c '^#'` returned 1 on the broken
file, because every seam shebang sat mid-line. `grep -c 'main "\$@"'` returned
13 and `bash -n` failed outright — either would have caught it.

Changed

Nothing in the code. The script is byte-for-byte the intended v0.1.2 content:
routing state markers, `[7]` config view, `[8]` failure diagnosis,
save-or-discard on quit, path canonicalization, idempotent log placement, the
config provenance header, and the v0.1.1 `/run/media` mount-point fix.

The v0.1.2 tag was deliberately left on the broken commit. A new tag was
issued rather than moving a published one. Force-retagging would have changed
what "v0.1.2" means without telling anyone: git never overwrites an existing
local tag on a normal fetch, so everyone who already downloaded would keep the
broken copy in silence. A new tag is the only option that signals the change.
The no-retag rule is intact; this is a corrective release, not an exception.

Kept

Every behaviour, guard, verdict and log line of v0.1.2. No feature was added,
removed or altered by this release.

Docs

Issue #40 records the concatenation, the `fi#!` seam, why the file could not
parse, and why the line-anchored count missed it. A warning was added to the
v0.1.2 changelog entry and to the Status block: use v0.1.3 or later. Development
gains the mandatory assembly verification step: assemble, `bash -n`, count
occurrences anywhere, count function definitions, bound the size — in that order,
before any tag. One lesson added: a line-anchored count is not a duplication check.

Gate

`bash -n` on the assembled file; one shebang occurrence counted anywhere; one
`main "$@"`; zero `fi#!` seams; one definition of each key function; byte/line
sanity against the expected single-copy size; the v0.1.2 targeted cells
(`mount_point_of` across all prefixes, `canonical_path`, `normalize_routing` +
`unique_roots`, `place_log` re-entry); one real clone plus an up-to-date rerun;
the three leak greps. Tag only after the gate passes;
`git push --atomic origin main v0.1.3`.

Deferred

The feature set originally planned for 0.1.3 (saved run-option defaults and the
verification split) moved to v0.1.4; the cosmetic and documentation items
moved to 0.1.5. Nothing was dropped. The still-open items from those later
plans were retargeted again through 0.1.6, 0.1.7, 0.1.8 and 0.1.9; #22 shipped
in v0.1.8, and the remainder retargeted to 0.1.10 in v0.1.9.

Status

Gated and published.

<a id="v012"></a>
### v0.1.2 — 2026-12-16 · the config you can see

⚠️ The file published under this tag was malformed — the whole script
concatenated ~13 times, which would not parse (#40). The code described below
is correct, but download v0.1.3 or later to get it in runnable form. The
tag was deliberately left in place rather than moved.

v0.1.1 fixed the mount-point arithmetic. This release fixes what that bug
exposed: the saved configuration was invisible, the menu promised "saved" before
anything was written, quitting discarded changes silently, and two review jumps
could not re-confirm an unchanged routing. Nothing about downloading changed.

The governing principle added here: treat the user as if they know nothing. No
answer may be "edit the file" or "delete the file"; every state must be reachable,
explainable and reversible from the prompts alone.

Added

**Routing state markers.** Every line of the routing display now carries
`[saved]`, `[NOT SAVED]`, `[this run only]` or `[built-in default]`, computed
against a mirror of what is actually on disk (`remember_saved_routing`,
`routing_marker`, `slot_saved`). The header names the config path, or says it
does not exist yet and where it will be created. An unsaved-changes warning
appears whenever something is pending.

**`[7]` show the saved config file.** Prints the path, the numbered contents,
and a plain-language legend for every key; with no file it explains that
nothing has been saved yet and that `[Enter]` creates it. It also states that
the file is machine-local and that other users never see your paths.

**`[8]` why did the last attempt fail?** `finalize_routing` now records the
failing stage (`validate` / `layout` / `lock` / `logdir` / `config`) and root.
`[8]` prints them and re-runs the same read-only checks live — it creates
nothing. If the cause was fixed in the meantime it reports that the root passes
now and to press `[Enter]`. The diagnosis doubles as a re-check button.

**Save-or-discard on quit.** `q` asks first only when routing changes are
unsaved: `[Enter]` quit without saving, `[1]` save first then quit, `[2]` go
back to what you were doing, `[q]` quit without saving. `[1]` runs the full
check-and-build sequence before writing. If it fails, the reason is announced
and a second ask offers `[1]` return to the routing menu or `[Enter]` / `[q]` quit
anyway. A one-shot guard makes any nested `q` quit immediately, so the
confirmation can never recurse. Ctrl+C and EOF are never delayed by a prompt.

**Discard notice on every exit.** `finish` and the summary footer state when
unsaved routing changes were discarded and name the config file that was not
written.

**Config provenance header.** `write_config` writes a comment block: what wrote
it, the build id, the timestamp, a legend for every key, the machine-local
notice, and the fact that a save regenerates the file. `load_config` already
ignored `#` lines, so this is backward compatible.

**Drop warnings.** `load_config` counts comment lines and unknown keys and warns
that a save will not preserve them, instead of destroying them silently.

**`canonical_path` + `normalize_routing`.** Textual canonicalization (collapse
`//`, strip trailing `/`) applied at the two points where the table becomes
real: the end of `load_config` and the start of `finalize_routing` (and
`apply_log_routing` — removed in v0.1.6, #54). It deliberately does not resolve
`.` or `..`, so traversal still reaches the validator and is refused.

**`pending_notice`** after every mutating routing choice, stating that the
change is pending and what saves or discards it.

Changed

**Truthful labels.** `[1]` / `[2]` now read "saved when you press `[Enter]`",
`[4]` reads "never saved", `[6]` reads "reset to the built-in default", and
`[Enter]` names the whole sequence including SAVE.

`prompt_routing` no longer clears the pending flag on entry, so arriving from
review `[1]` preserves an unsaved change instead of silently reclassifying it.

`[4]` sets an explicit session-only flag, so "this run only" is distinguishable
from "saved" in the display instead of looking identical.

Review row 1 shows `[NOT SAVED]` when routing changes are pending.

`place_log` reports whether it moved the log, re-attached it where it already
was, or relocated it from a previous root (naming that root, because earlier log
lines point there).

Fixed

**#28** — `place_log` was not idempotent. It moved the log onto itself on
re-entry; GNU `mv` refuses that with exit 1, so review `[1]` → `[Enter]` looped
back to the routing menu forever and review `[9]` always printed "log location
not applied". A same-path guard makes re-entry a reported no-op.

**#29** — review `[9]` persisted a change that had failed to apply. It called
`write_config` regardless of `apply_log_routing`'s result — an accidental
force-save. It now writes only on success and restores the previous log mode
and directory in memory on failure. A failed `write_config` leaves the
pending flag set, so the quit prompt still knows something is unsaved.
(The whole second apply path was removed in v0.1.6 — #54.)

**#25** — one directory typed two ways became two roots. Paths were stored as
typed, so `/x` and `/x/` were distinct to `unique_roots`, and two `flock` opens
of the same lock file contend even inside one process — the run would be shown
its own PID as the owner. Canonicalization makes it one root and one lock.

**#27 / #33** — invisible state and silent discard. Covered by the markers,
labels, quit prompt and discard notice above.

**#30** — the config was anonymous and lossy. No header, no provenance, and
hand-added comments vanished on the next save with no warning.

Won't do

**#34** — an explicit "save anyway" for a routing that fails validation.
Considered and rejected. It would put an asterisk on the one rule that is
currently clean — never persist what could not be validated and built — and an
advanced escape hatch contradicts treating the user as knowing nothing. The real
need (a drive that is not plugged in yet) is answered by `[8]`, which says to
mount it and press `[Enter]`, and by `[6]`, which resets from the menu. Removing
#29's accidental force-save and refusing to add a deliberate one is one coherent
decision.

Kept

Every download behaviour, verdict, guard order, redaction rule and log line
outside the routing/config area. The finalize order is unchanged:
validate → heal → lock → place logs → persist. Per-run options (verification,
submodules, extra refs) were still asked every run and still never persisted, so
`q` at those prompts never asked about saving. (Superseded in v0.1.4: run options
can now be saved as defaults — preferences only, never decisions.) No
auto-deletion except the user-elected husk delete; read-only lists; `q` means quit
everywhere; emoji never inside table cells; nothing written beside the script.

Docs

Issue rows #23–#34 added; #21/#22 retargeted to 0.1.3 (later moved to 0.1.5).
Status section simplified. Prompt preview and Prompt 1 rewritten for the new
menu, markers and quit flow; Configuration rewritten around "you never need to
touch this file". Four design rules added and fail-closed extended to persistence.
Six lessons added, including the off-by-N and the accidental force-save. Known
limits: mountedness-vs-existence and tmpfs, config regeneration, machine-local
config. The trailing-slash limit is removed because it is fixed.

Gate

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
plus an up-to-date rerun; the three leak greps.

The gate was run on the fragments, not on the assembled file — which is how the
malformed artifact shipped (#40). v0.1.3 makes assembly verification mandatory.

Deferred

Mountedness proof + `/run/media` label requirement (#26), permanent derivation
cells in `passiveclone-gate.sh` (#24), the clone progress bar (#21) and the legacy
changelog expansion (#22) — all ultimately retargeted to 0.1.5; #22 shipped in
v0.1.8. The still-open items were retargeted again through 0.1.6, 0.1.7, 0.1.8 and
0.1.9, then to 0.1.10 in v0.1.9. #24 now also depends on #74: the permanent harness
file itself was never committed, so building it precedes folding cells into it.

Status

Code gated; published artifact malformed — use v0.1.3 or later.

<a id="v011"></a>
### v0.1.1 — 2026-12-16 · correct `/run/media` mount-point derivation

A one-line bugfix release. On a systemd desktop, external drives mount under
`/run/media/<user>/<label>` — the exact path shape the mount-point guard got
wrong, so the two-disk workflow (GitHub on the internal disk, Hugging Face on the
external drive) was refused at the routing prompt even with the drive mounted.

Fixed

`mount_point_of` derived `/run/media/run/media` for every `/run/media` path.
The branch hardcoded the `/run/media/` prefix but reused the array indices of
the `/media` branch. `IFS='/' read -r -a c` keeps the leading empty field, so
for `/run/media/<user>/<label>/<sub>` the elements are
`c[0]="" c[1]=run c[2]=media c[3]=<user> c[4]=<label> c[5]=<sub>`: the printed
mount point was built from `run` and `media` instead of the user and label.
The branch now uses `c[3]` / `c[4]` with a `${#c[@]} -ge 5` field-count guard, so
`/run/media/<user>/<label>/<sub>` resolves to `/run/media/<user>/<label>`, and
the mount point itself resolves to itself. A path with no label falls back to
the unchanged path, exactly as before.

The refusal hit existing directories too, not just creation. `validate_path_common`
runs the mount check for every `/media`, `/mnt` and `/run/media` path, present or
absent, so a mounted, writable, already-populated external drive was refused with
"the mount point is missing" — a diagnosis that blamed the machine for the
guard's own arithmetic.

Suggestions and `mkdir` advice for `/run/media` were unreachable.
`suggest_download_dirs` uses the same derivation: the advice loop skipped every
candidate whose mount point did not exist, and the validated-alternatives loop
refused them all. Both work again with no change to that function — one
derivation, one fix, three call sites healed.

`/media/<label>` and `/mnt/<label>` were correct and are untouched. Their
`'/%s/%s'` format string already consumes the `media`/`mnt` component, which is
why the copied indices happened to work there and nowhere else.

Changed

Nothing else. One line of behaviour changed; no prompt, verdict, guard order,
routing rule, config key or log line was altered.

Kept

Every path guard, the fail-closed finalize order, recognition tiers,
ownership/writability checks, per-root locking, husk menu, repair guidance,
redaction, env-only tokens, scrubbed `.git/config`, smudge-off first clone, the
never-toggleable pointer scan, read-only lists, `q` quits everywhere, and no
auto-deletion. The safety property itself: a missing mount point is still refused
and passiveclone still never creates a mount point. Only the derivation was wrong;
the rule was right.

Docs

Issue #23 records the bug and its blast radius; #24 records that no gate cell
asserted the `/run/media` derivation, which is why it shipped. Two gaps found
while fixing it were documented rather than silently patched: #25 trailing
slashes making one directory two roots (fixed in v0.1.2), and #26
existence-vs-mountedness plus `/run/media/<user>` on tmpfs (planned). Guards
section spells out the three derived shapes; two new lessons.

Gate

`bash -n`; the static checks; the scratch harness; a targeted `mount_point_of`
assertion over `/run/media/<user>/<label>/<sub>`, `/run/media/<user>/<label>`,
`/media/<label>/<sub>`, `/mnt/<label>/<sub>/<deep>` and a non-mount path; a real
udisks-mounted drive run — existing folder adopted, missing subfolder created on
the mounted drive, unmounted label refused with nothing created; one clone into
the external-drive slot in quick mode plus an up-to-date rerun that still
verifies; internal-disk root still validated and `~/Documents` still refused; the
three leak greps including the full-token grep.

Status

Gated and published.

<a id="v010"></a>
### v0.1.0 — 2026-12-16 · layout self-healing, host routing, log routing, safe concurrency

The complete, gated v0 scope. This release makes the layout survive any deletion,
lets one run fan out to several disks by host, lets two instances run safely at
once, and turns the old crash dead-ends into guided choices.

Added

**Layout self-healing.** `ensure_layout(dir)` is the single owner of the layout
invariant: it creates `repo/`, `.log/`, `.summary/` with `mkdir -p`, writes both
markers, checks every exit code, and is idempotent. Deleting any part — `repo/`,
`.log/`, `.summary/`, any two, all three, or the whole root — is rebuilt at the
identical path on the next run. Healing creates; it never removes.

**Root marker.** `<root>/.passiveclone-archive` is now the authoritative identity
proof, living outside the deletable `repo/`. The repo marker is still written
(dual markers) for legacy recognition of v0.0.1–v0.0.3 archives and to rescue a
deleted root marker. Both are existence-only; contents are informational and
never parsed or sourced. `stamp_marker` writes and checks each.

**Mount-point-scoped never-create.** `mount_point_of` derives the mount point
from the prefix (`/run/media/<user>/<label>`, `/media/<label>`, `/mnt/<label>`).
A missing mount point is refused (an unmounted drive); a mounted drive with a
missing subfolder is created; a download dir that is the missing mount point is
refused. The safety property is preserved exactly; only its scope is corrected.
(The `/run/media` derivation itself was wrong until v0.1.1 — see #23.)

**Recognition tiers.** `download_dir_state` returns `ready` (root marker),
`legacy` (repo marker), `empty`, `missing`, `inferred` (passiveclone-named logs
but no marker), or `unrecognised`. Positive evidence of ownership, never
"non-empty means ours".

**Inferred-directory guidance.** `inferred_guidance` refuses to auto-adopt an
inferred directory (fail-closed) and prints a deep explanation plus two
deliberate remedies (touch the root marker, or empty/move the contents). A fresh
marker is fully equivalent to a deleted one.

**Ownership + writability guard.** `check_ownership` requires `-O` AND `-w` on
the target or its nearest existing parent before any heal/create, naming the
owner, your user, the `ls -ld` line, and the remedies.

**Host routing.** A routing table maps hosts to roots: a default root plus up to
10 mix-and-match slots (`prompt_routing`, `prompt_per_host`,
`prompt_custom_slots`, `root_for_host`, `unique_roots`). Modes: one path for all
hosts, per-host paths, or custom slots. Unassigned hosts fall back to the
default. One run can fan out to two disks; two instances reading the same table
split by host with no per-instance state.

**Log routing.** `logdir_for_root` + `prompt_log_location` give three modes
(default / single / perslot). `place_log` moves the temp log to the primary
destination and mirrors the full log identically to every destination
(multi-`tee`), preserving verbose-from-line-one in each. The summary is mirrored
too. Review `[9]` changes it right before download via `apply_log_routing`.
(Both the review jump and `apply_log_routing` were removed in v0.1.6 — #54.)

**Per-root concurrency lock.** `lock_root` / `acquire_all_locks` hold a kernel
`flock` on `<root>/.passiveclone.lock` (PID + start + runid written inside). A
second instance on the same root is notified and offered wait / take turns,
choose another directory, or quit. The first instance is never interrupted; the
kernel auto-releases on exit or death, so there are no stale locks.

**Review `[8]` input source.** Re-select single / paste / file from the review
screen; it re-runs pre-flight with fresh probes. (Renumbered `[6]` in v0.1.6.)

**Husk menu.** `husk_menu` replaces the old "non-empty non-repo folder refused"
dead-end with rename-aside / delete-folder / re-attach / skip. Re-attach does
`git init` + remote add, then the normal fetch + force-reset, reusing existing
bytes. Delete is the one user-elected, announced, single-repo exception to
never-auto-delete.

**Repair guidance.** `print_repair_guidance` is called when `git fsck` or
`lfs fsck` proves corruption: it names the corrupt objects from the fsck output
and prints safest-first exact commands plus irreparable advice. Detection only;
nothing is auto-repaired or auto-deleted.

**Multi-key configuration.** `write_config` / `load_config` persist and
whitelist-parse `download_dir`, `slotN_dir`, `slotN_hosts`, `slotN_logdir`,
`log_mode`, `log_dir`. Never sourced; unknown keys reported and ignored; atomic
temp+rename; written only after the routing is validated and built.

**Per-item root.** `it_root` records each item's routed root; the
target-escapes-root guard now checks against that root, not a single global.

**Gate harness.** New optional `passiveclone-gate.sh`: a scratch-only runner
that sources the real functions (main not run) and automates the static checks,
the internal-disk deletion matrix, the guards, routing and the lock, printing
PASS/FAIL per cell. Mounted-drive, archive-adoption, network and leak cells stay
manual and are listed as MANUAL.

**v0.1.9 correction (#74).** The gate harness was described here and in the
feature table as a shipped optional file, but `passiveclone-gate.sh` was never
committed. The repository tracks only `passiveclone.sh`, `README.md` and
`.gitignore`; per-release checks ran as scratch scripts. v0.1.9 corrects the
tracked-file claim and makes building the permanent harness a planned
enhancement. The automatable cells described above were real checks, but not a
committed runner.

**README overhaul.** Detailed table of contents; feature table with an
introduced-in column and planned/parked rows; issue tracker; supported-OS table;
prompt preview with jump links; explicit anchors; bracketed host homepage links;
verbose changelogs for v0.0.1–v0.1.0; an in-depth gate-harness section.

Changed

GitHub pull refs and GitLab MR refs are ON by default (HF pr refs already were).
The per-run skip toggles stay and the cost warning is kept.

The directory prompt became the routing prompt. `[Enter]` now validates, heals,
locks, places logs and persists.

Fail-closed finalize order. `finalize_routing` validates every root, then
heals, then locks, then places logs, then persists — a directory that could not
be built is never saved. This also fixes the old reset asymmetry.

`relocate_log` was reduced to moving the log. Creation moved into
`ensure_layout`; placement/mirroring into `place_log`.

Summary footer now reports active roots and log mode; the summary is mirrored to
every log destination. Tool overview adds `flock`. Versioning paragraph declares
v0.1.0 the complete, gated v0 scope.

Fixed

Wiping `repo/` was refused as "unrecognised" because the identity proof lived
inside the deleted folder. A deleted download folder on a mounted HDD could not be
recreated because any missing path under a mount root was refused. The reset
choice cleared the saved config before validating the new directory. Concurrent
instances fought over the single saved default. Two instances writing the same
directory raced on git's index. A power-loss husk was a dead-end refusal. fsck
reported corruption with no way forward.

Removed

The single-key-only config limitation; the blanket "never create any missing path
under a mount root" rule (narrowed to the mount point); the "attach mode is not
part of v0" refusal.

Kept

Every existing path guard; fail-closed verdicts; the never-toggleable pointer
scan; redaction on captured streams; env-only tokens; scrubbed `.git/config`;
credential-URL rejection; smudge-off first clone on every host; HF mixed reset vs
generic hard reset; hash-compared updated-vs-current; extra refs in the same fetch
as heads; read-only list files; `q` quits everywhere; emoji never inside table
cells; nothing written beside the script; no auto-deletion except the user-elected
husk delete.

Docs

New top-level table of contents, feature table, issue tracker, OS table, prompt
preview, changelog jump list, bracketed host links, explicit anchors. Verbose
changelog entries for v0.0.1–v0.0.4 and v0.1.0. In-depth gate-harness section;
planned-features table. v0.0.4 status flipped to "Gated and published" under the
assume-published convention.

Parked to 0.1.1 (later retargeted to 0.1.5, then 0.1.7, then 0.1.8, then 0.1.9, then 0.1.10 in v0.1.9 for the progress bar; the legacy changelog expansion shipped in v0.1.8)

Clone progress bar — git's native percentage progress already streams; a rendered
bar must not touch the redaction/tee pipeline. Legacy changelog expansion (shipped
in v0.1.8).

Known limits added

The concurrency lock needs `flock`; deleting `.log/` mid-run loses that run's log;
worktree-only bit-rot remains invisible; self-hosted GitLab still does not fetch
MR refs.

Gate

The v0.1.0 gate suite: `bash -n` + single-main + shebang-only static checks; the
scratch gate harness; manual mounted-drive creation and real-HDD wipe; adoption of
the existing multi-TB archive in quick mode with zero bytes re-downloaded;
`~/Documents` still refused; one GitHub repo cloned then up-to-date and still
verified; and the three leak greps including the full-token grep. Tag only after
the gate passes; `git push --atomic origin main v0.1.0`.

Status

Gated and published.

<a id="v004"></a>
### v0.0.4 — 2026-12-14 · standalone script, worktree warning

Removed

The code-folder concept. `code_folder_overlap()` and its refusal are gone.
`passiveclone.sh` reads nothing from its own directory, so where the script lives
has no bearing on where archives go. The concept had outlived its reason: it was
real when the archive lived beside the script, but once the script became
standalone it was only a constraint on the user.

Changed

Overlap is now a warning about a git worktree, the real hazard.
`git_worktree_at()` asks `git rev-parse --show-toplevel` at the nearest existing
directory: if it answers, the worktree is named, the cost is explained, and the
run proceeds; if it does not answer, nothing is printed.

Alternative-directory suggestions are anchored to the path you tried, not the
script's location. Drive labels compare against the refused path's device.
Suggestions are offered on the refusals where they help.

Dashboard and summary say `script location` instead of "code folder (untouched)".
`stat` joins the optional-tool overview row.

Kept

`script_dir` and the git-derived build identity remain as information. A standalone
copy reports `build: unknown`. "Nothing is ever written next to the script" is
unchanged. Every other guard untouched.

Docs

New Get it section. "Development (code folder)" reframed as Development.

Status

Gated and published.

<a id="v003"></a>
### v0.0.3 — 2026-12-14 · actionable overlap refusal

Added

The code-folder overlap refusal named which direction the overlap ran and stated
why the guard existed. Up to three alternative download directories, each
re-checked against `validate_path_common` and the overlap guard before being
printed. A drive label per alternative from comparing device numbers. The exact
`mkdir -p -- '<path>'` command for a missing removable path, printed as advice. A
fallback line when no alternative could be validated.

Changed

The archive-recognition rule moved into one function used by both the validator
and the suggestion list, so advice and guard could never disagree. The suggestion
helper saved and restored `validated_root`.

Fixed

A guard placed before a branch had made that branch unreachable: candidates were
filtered through the full validator, which refuses missing removable paths, so
the `mkdir` advice meant for exactly those paths could never print. Validated
candidates and advice became two separate lists.

Status

Gated and published. Superseded in part by v0.0.4, which removed the overlap
refusal itself; the drive labels, `mkdir` advice and shared recognition rule
survive.

<a id="v002"></a>
### v0.0.2 — 2026-12-14 · interaction overhaul and log-placement fix

Added

Review-before-download screen: every setting plus every expected archive path in
one place. Persisted default download directory with three choices, stored in
`~/.config/passiveclone/config`, whitelist-parsed, never sourced, written
atomically. Brief explanations at every option prompt. Per-target banner and
footer with elapsed time, verdict and full path. `[q]` quits from every prompt,
always saving the log and summary.

Changed

All prompts use numbered options with explicit `[Enter]` and `[q]`. Hosts, tools,
directories and settings render as bordered ASCII tables; emoji appear in titles
and verdicts only. Terminology: "base" → "download directory", `report_summary` →
"summary", "run log" → "log". Separator lines between prompts and around every
target.

Fixed

`.log` and `.report_summary` were created in the code folder at startup and again
in the default directory before any choice was made; the log now starts in the run
temp directory and moves on selection. `git xet install --skip-repo` fails on
git-xet 0.2.1; the tool gate falls back and states which path worked. Every HF
update deleted and re-fetched `origin/pr/*` because `--prune` matched the whole
destination; extra refs now ride in the same fetch. Pre-flight labelled a
nonexistent GitHub repo as an auth problem. The git clone URL was rebuilt from the
folder host, turning `localhost:3000` into `localhost_3000`. `auth_used` was
assigned inside a command substitution, so the log claimed "anonymous" on
authenticated fetches. The pointer scan treated an unreadable file as materialized.

Status

Gated and published.

<a id="v001"></a>
### v0.0.1 — 2026-12-14 · first gated downloader core

First working passiveclone: the full downloader core, written from scratch in six
batches against the legacy monolith's mechanics.

Startup: banner, hosts/tools/directories overview, mandatory tool gate with install
hints, directory prompt with log relocation, five per-run option prompts, verbose
logging from line one, report on every exit.

URL pipeline: pure parameter-expansion trimming, query/fragment removal, scheme and
credential rejection, traversal refusal, browser-segment stripping, host
normalization, and separate git-URL / folder builders.

Hosts: GitHub, Hugging Face, GitLab, Codeberg, Bitbucket, ModelScope, self-hosted
and generic http(s). Creator expansion with per-host APIs, private-inclusive
listing where the token allows it, paging caps and order-preserving dedupe,
confirmed before any download.

Clone / update: smudge-off first clone on every host, full-history fetch, unshallow
repair, discovered default branch, local branch mirroring, optional extra refs,
isolated submodule handling, HF mixed reset vs generic hard reset, fake-root repair.

Materialization: lfs pull → forced re-smudge → pinned HF snapshot fallback, proven
by the pure-bash pointer truth detector.

Verification: quick/full split, `git fsck --no-dangling --full`, exit-separated
`lfs fsck`, recursive submodule fsck, metadata with a live `ls-remote` HEAD
comparison. Skipped is never "verified". (The binary quick/full switch was replaced
by four independent checks in v0.1.4 — #36.)

Auth: env + saved HF login chain, whoami check, redaction on captured streams,
origin scrubbed after each repo, credential URLs rejected.

Reporting: per-item status/action/category/URL/commits/size/full path, creator
aggregates, dead-link list with line numbers, honest exit codes, interrupt leaves
the partial on disk.

Gate

Gated with 12 real runs: a tiny GitHub repo (new, then update), a small HF LFS repo
(quick then full), a 3.3 GB HF model under a category header, an 8-repo creator
expansion, a repo with ~250 submodules (correctly reported BAD when upstream
submodules were unreachable), a dead-link refusal, ModelScope URL mapping and
interrupt, and argument / non-TTY refusals.

Status

Gated and published.

<!-- CHANGELOG:END -->
<a id="legacy-prehistory"></a>
## LEGACY — pre-history: the three ancestor tools

Before the monolith there were three separate scripts. This README never mentioned
them; #22 asked for the full history, so they are recorded here. Every date below
comes from the tool's own log filename, which carries `YYYYMMDD-HHMMSS` — stronger
evidence than a directory mtime, which a copy can change.

| Ancestor|Script|Size|First provable run|What it was|
| ---|---|---|---|---|
| git-clone-bulk-hf|`git-clone-bulk-v4.sh`|1,910 B|2026-10-07 (`…batch1_20261007-061010.log`)|batch-list git cloner; six batch lists plus a redo list, each with its own clone log and a matching `rsync -avcP` log|
| hf-dl|`models.sh`|277 B|2026-10-09 (`rsync-avcP-hf-dl_20261009-183949.log`)|a 277-byte wrapper driving a Hugging Face download plus rsync; four rsync logs, Oct 9–11, each 600–850 KB|
| git-clone-bulk-hf-gh-npmjs-pypi|`clone-v1.sh` … `clone-v22.sh`|2,886 → 11,187 B|2026-10-14 → 2026-10-21 (file mtimes)|the multi-host attempt: 22 numbered versions in eight days, adding GitHub, npm and PyPI to the git/HF base|

`hf-src/models/` holds a byte-identical copy of `models.sh` (277 B) and `models.txt`
(3,134 B), staged on 2026-10-25 ahead of the merge. That staging is the bridge into
Era I: the same day, `1. git-src/01` appears.

Two honest limits. The `clone-v1…v22` dates are mtimes, not filename dates, so they
are weaker than the two log-derived dates. And no changelog survives for any of the
three: what each version changed is not recorded, only that it existed and how
large it was. Nothing is inferred here beyond size, name and date.

<a id="legacy-decoder"></a>
## LEGACY — label decoder

Four naming systems describe one lineage. `VERSION-MAP.txt` in the private archive
is authoritative — the public release changelog says so in its own words.

| System|Shape|Where it lives|
| ---|---|---|
| canonical archive tag|`v0.0.1` … `v0.0.35`|`srcdl-private [commits backup]/srcdl-0.0.x.git` refs/tags, and `VERSION-MAP.txt`|
| mined tag (alias)|`v0.0.1` – `v0.0.20`, `v0.1.1` – `v0.1.10`, `v0.2.0`, `v0.2.1` (+ `-before`)|`ORIGINAL-TAGS.txt`, and the mined repo's packed-refs|
| snapshot folder|`1. git-src/01…20`, `2. srcdl/1…14`|`_before-srcdl/deprecated/`, three copies|
| ancient in-script string|`3.0-merged`, `3.1-integrity`, `3.1.1-integrity`|old logs only|

Ancient strings map to exactly three points:

| Ancient string|Mined tag|Canonical tag|
| ---|---|---|
| `3.0-merged`|v0.1.6|v0.0.26|
| `3.1-integrity`|v0.1.8|v0.0.28|
| `3.1.1-integrity`|v0.1.10|v0.0.30|

`3.0-merged` was first stamped at v0.0.26, but the merge itself is v0.0.21.
The string is not the event.

### The decode rule — without it every folder label reads as an off-by-one

A folder named "before X" / "fixing X" describes the change that lands in the
NEXT snapshot; "after X" folders confirm it.

So tag `v0.0.N` = folder `N`'s content, while the folder's name announces
`N+1`. Worked examples, all verified against the folder list:

`03. before-xet` → Xet support lands in `04` → v0.0.4 is "Xet support added".
`04. before fix submodules not found` → the submodule fix lands in `05`.
`16. before fixing hf git xet` → the `git xet checkout` removal lands in `17`.
`20. before combine git and hf src` → the merge lands in `2. srcdl/1` = v0.0.21.
`11. before revamp` → the revamp lands in `12` = v0.0.32; folder 11 itself is
tagged `v0.2.0-before` and is byte-identical to v0.0.30.
`13. before fix concorruncy` (sic — the folder name is misspelled in the archive)
→ the concurrency fix lands in `14` = v0.0.34.

`_` subtrees inside the snapshots are AI draft candidates. They are provenance
only, never timeline entries — the alpha changelog states this explicitly, and
the mining hash-deduped them.

### Counts that reconcile

20 (git-src) + 10 (srcdl 1–10) + 4 (`v0.2.0`, `v0.2.0-before`, `v0.2.1`,
`v0.2.1-before`) = **34 mined tags**, exactly the number `ORIGINAL-TAGS.txt` lists
and exactly the "34 pre-v0.3.0 snapshots" the alpha README claims. Adding
`v0.0.35` (the live v0.3.0 commit, no history folder) gives **35 canonical tags**.

Spot-checks: every hash prefix in `VERSION-MAP.txt` matches the full hash in
`ORIGINAL-TAGS.txt`, and a loose object of that name exists in the mined repo —
e.g. `51b2b38353…` (v0.0.1), `d7c4f8c8fb…` (v0.0.21 = mined v0.1.1),
`686ccb3044…` (v0.0.32 = mined v0.2.0), `109846c5d2…` (v0.0.34 = mined v0.2.1),
`aaf0ecc1bb…` (v0.0.35, in the before 0.1.0 repo).

**v0.1.9 correction (#64, still open).** "every hash prefix" above contradicts
the heading it sits under. Six of the 34 were checked — v0.0.1, v0.0.21, v0.0.31,
v0.0.32, v0.0.33, v0.0.34 — plus v0.0.35 in the separate before 0.1.0 repo. A
spot-check is not a full check. The phrase is left as shipped and recorded as an
issue rather than silently edited; the fix (either soften the wording to "six of
the 34, not all", or check all 34 and say so) is targeted at 0.1.10.

<a id="legacy-alpha"></a>
## LEGACY — alpha: the srcdl monolith (`0.1.0-alpha`)

The ~7000-line Bash monolith archived GitHub, HF, GitLab, Codeberg, Bitbucket,
self-hosted hosts, npm and PyPI with flags, a timer/supervisor, per-destination
locks and internal VCS commands. Its three golden rules — fail closed, never lie
in the summary, never leak a token — are passiveclone's design rules, inherited
verbatim. Superseded; mechanics reference only. Expanded in v0.1.8 (#22).

"Perfect" meant: all commits/branches/tags (never shallow, never a fake local root
commit), all real file bytes (never 130-byte LFS/Xet pointer stubs), zero local
commits, zero modified tracked files. That definition is passiveclone's contract
today, unchanged.

### Era I — the git cloner (v0.0.1–v0.0.20, private)

Source: `VERSION-MAP.txt` (tag, commit, date, folder) + the alpha `CHANGELOG.md`
(what changed). Dates are the map's, which match the snapshot `clone.sh` mtimes.

| Tag|Date|Mined alias|Milestone|
| ---|---|---|---|
| v0.0.1|2026-10-25|v0.0.1|first saved snapshot: list-driven cloner/updater, LFS pull, per-run log, end-of-run summary arrays (updated / up-to-date / skipped / errors)|
| v0.0.2|2026-10-25|v0.0.2|layout settled: `log/` and `git/` beside the script (was `../log`); −87 dead lines|
| v0.0.3|2026-10-27|v0.0.3|`--recurse-submodules`; PIPESTATUS captures git's real exit code; run clock; `timer.sh` first appears|
| v0.0.4|2026-10-27|v0.0.4|Xet support: `git xet install` + `git xet checkout` in both paths|
| v0.0.5|2026-10-28|v0.0.5|submodule fix: drop `--recurse-submodules`, update separately to protect the main repo; old lines kept commented for learning|
| v0.0.6|2026-10-29|v0.0.6|Codeberg SSH→HTTPS `insteadOf` rewrite; token/config groundwork for creator listings|
| v0.0.7|2026-10-29|v0.0.7|creator/org expansion: `process_creator()` with an embedded Python heredoc, paginated platform APIs; SELF_HOSTED_DOMAIN/TYPE/TOKEN|
| v0.0.8|2026-10-30|v0.0.8|self-hosted routing fix: npm/pypi URLs excluded from the git route|
| v0.0.9|2026-10-30|v0.0.9|rebase fix: detect divergent/reconcile/CONFLICT/fatal, then wipe and re-clone for an exact copy|
| v0.0.10|2026-11-01|v0.0.10|split errors: `[ERRORS FIXED AUTOMATICALLY VIA RE-CLONE]` vs `[UNFIXED / PERSISTENT ERRORS]`; `format_timestamp()` introduced|
| v0.0.11|2026-11-01|v0.0.11|date-format fix: start timestamp pre-formatted for the banner|
| v0.0.12|2026-11-01|v0.0.12|prompt-header fix: SCRIPT_DIR / LOG_DIR / GIT_WORKSPACE / LOG_FILE / CHANGELOG_FILE moved above the banner so startup lands in the log|
| v0.0.13|2026-11-01|v0.0.13|divergent fix: `fetch --all --prune --tags` + `reset --hard origin/<branch>` replaces `pull`|
| v0.0.14|2026-11-05 ⚠|v0.0.14|updated-reporting fix: classify via a custom `STATUS: UP_TO_DATE` tag — `git reset` never prints "Already up to date.", so the old grep misreported every update|
| v0.0.15|2026-11-07 ⚠|v0.0.15|scan local folder: `remote_missing_list` from captured fetch output detects vanished/private remotes for repos that already exist locally|
| v0.0.16|2026-11-07|v0.0.16|local-scan fix: `remote_missing` split into cloned (local backup exists) vs uncloned; empty husk folder removed|
| v0.0.17|2026-11-09|v0.0.17|`git xet checkout` commented out in both paths — git-xet has no such subcommand; it works as an LFS transfer agent automatically|
| v0.0.18|2026-11-14|v0.0.18|raw-error fix: full output on failure instead of `grep\|head\|xargs` truncation; introduced the HF `blob:none` clone branch|
| v0.0.19|2026-11-14|v0.0.19|hfclone fix: dropped `--filter=blob:none` for HF; standard clone restored|
| v0.0.20|2026-11-14|v0.0.20|the fork point: staged as `git-src/` + `hf-src/` (byte-identical copies) ahead of the merge; HF attach path gains `git fetch --all --tags`|

⚠ Two dates carry two semantics. `VERSION-MAP.txt` dates a tag by its
snapshot's file mtime (v0.0.14 = 11-05, v0.0.15 = 11-07). The alpha `CHANGELOG.md`
and the public Era I table date it by when the change was made (11-01 and 11-05).
Both are shown; neither is wrong — they measure different events. The map is
authoritative for the tag.

One prose gap is preserved rather than filled: the v0.0.6 entry references folder
05's label ("before sort ascending") and states outright that the ordering change
itself is not visible in the filtered signal. No sorting change is invented here.

### Era II — the merged archiver (v0.0.21–v0.0.30, private)

| Tag|Date|Mined alias|Milestone|
| ---|---|---|---|
| v0.0.21|2026-11-14|v0.1.1|THE MERGE — git-src + hf-src into one script with dual positional lists (`GIT_LIST_FILE` / `HF_LIST_FILE`)|
| v0.0.22|2026-11-14|v0.1.2|txt selection (`none` sentinel, per-list guards) + git identity (`user.name` / `email`) for the HF attach path; LFS fetch/pull ordering|
| v0.0.23|2026-11-15|v0.1.3|the condemned workaround: local `git lfs track` + commit to dodge LFS timeouts|
| v0.0.24|2026-11-15|v0.1.4|HF clone attempt (glm5.3): `materialize_hf_files()`, `hf_repo_type_from_path()`, smudge-off reset for HF|
| v0.0.25|2026-11-15|v0.1.5|HF pipeline rewrite (qwen4-max-preview): smudge-off clone → materialize LFS/Xet → prove no pointers → pinned snapshot fallback; ten `HF_*` switches, PR refs, local branch mirroring, `detect_default_branch`, `ensure_full_history`|
| v0.0.26|2026-11-16|v0.1.6|HF login + bug bundle; first stamped `3.0-merged`|
| v0.0.27|2026-11-16|v0.1.7|staging snapshot — byte-identical to v0.0.26, saved before the fsck work|
| v0.0.28|2026-11-19|v0.1.8|integrity release (`3.1-integrity`)|
| v0.0.29|2026-11-19|v0.1.9|staging snapshot — byte-identical to v0.0.28, saved before the error-bit fix|
| v0.0.30|2026-11-20|v0.1.10|shard-accounting fix (`3.1.1-integrity`)|

**v0.0.23 — why it is condemned.** It replaced `git lfs fetch --all` with a local
`git lfs track` + commit. That rewrote `.gitattributes` and invented a commit that
does not exist upstream. Both are permanent anti-regression warnings, and both are
in passiveclone's Never list today.

**v0.0.26 — the login bundle.** Token resolution chain (env →
`huggingface_hub.get_token` → token files → `stored_tokens`), whoami auth check,
per-repo access probe, secret redaction in every stream, token scrubbed from
`.git/config`. Plus the pure-bash pointer detector with a fail-closed count, the
Python-block selftest, a central temp dir with an EXIT trap, the `tee` flush fix,
list resolution beside the script, `safe_rm_rf`, and the Bash 4 guard.

**v0.0.28 — the integrity release.** Proves bytes are *correct*, not merely
present: `git fsck`, `git lfs fsck`, commit-graph and multi-pack-index verify,
optional deep `verify-pack`, submodule fsck, a working-tree verifier
(`quick|size|hash`), the HF crucial-file check (weights, config, tokenizer, every
shard in `*.index.json`), and npm/PyPI structure + registry-digest proofs before
extraction. It established the convention every verifier still obeys:
`0` proven OK · `1` proven bad · `3` UNKNOWN — never silently `0`.

**v0.0.30 — the shard-accounting fix.** Three perfectly intact Gemma repos were
flagged `"truncated"` because the aggregate check compared on-disk *file* sizes
against `metadata.total_size`, which counts *tensor bytes only*. The false deltas
were pure header overhead: **+137,504 / +160,496 / +3,337,544 bytes** — positive,
and a fraction of a percent. Real truncation makes the sum *smaller*, by megabytes.
`hf_safetensors_tensor_bytes()` sums declared tensor lengths so like is compared
with like; mixed (`.bin` / `.pt`) indexes skip the aggregate; `CRIT_SEEN`
de-duplicates shard validation; `rc=3` (UNKNOWN) is finally counted instead of
ignored. Nothing else changed.

### Era III — revamp, then two disks (v0.0.31–v0.0.35, private)

| Tag|Date|Mined alias|Milestone|
| ---|---|---|---|
| v0.0.31|2026-11-20 ⚠|v0.2.0-before|staging snapshot = v0.0.30 content|
| v0.0.32|2026-11-22|v0.2.0|the revamp — 15 features + extras, delivered in 7 parts|
| v0.0.33|2026-11-22|v0.2.1-before|staging snapshot = v0.0.32 content|
| v0.0.34|2026-11-22|v0.2.1|per-workspace state & lock (bug fix)|
| v0.0.35|2026-11-22 ⚠|— (v0.3.0)|one code folder, per-list destinations, internal git VCS|

⚠ The public Era III table dates v0.0.31 as 11-21 and v0.0.35 as 11-23;
`VERSION-MAP.txt` says 11-20 and 11-22. The map wins; the delta is recorded.

**v0.0.32 — the revamp, F01–F15.** Configurable list syntax (`./clone.sh hf` =
hf.txt; one alias map; multiple lists per run; literal file paths; `none`
deprecated) · no args = usage error + quick help + interactive prompt, *exit 64
under cron* · `log/changelog.txt` → `report_summary.txt` beside the script,
migrated once · `--skip-fsck/-sf` skips .git checks only, `--skip-verify/-sv` skips
all, `--fast` / `--deep` presets, *skipped reported SKIPPED never verified* ·
richer errors (phase, exit code, cause, redacted raw tail, fix hint) and `-v` ·
quick help at every run start plus `--help/--lists/--version/--changelog` ·
workspace `git/` → `repo/` (instant rename, nothing re-downloaded) · decoration
lines around every target (index, elapsed time, honest verdict) · summary split
NEWLY DOWNLOADED / UPDATED / ALREADY UP TO DATE · network failures skip the repo
with *0 retries*, their own category and exit 3, plus a circuit breaker and optional
`--retry-network` · retries 2–3 print a `[PREVIOUS FAILURE]` block · timer.sh
embedded (`-t X`, wall-clock aligned, per-cycle logs) · the prompt also asks timer
interval and skip-fsck · these notes, printable via `--changelog` · version rebase
onto the history-folder numbering.

Extras: `--timer-start/stop/status/pause/resume` (no `pkill`, ever),
`--dry-run`, `--force`, `--timer-cycles`, graceful Ctrl+C (second press aborts).

**v0.0.34 — per-workspace state & lock.** v0.0.32 kept ONE state dir per *user*,
so two archive folders shared lock/pid/stop/pause: the second folder refused to
start, and worse, `--timer-stop` in one folder could stop the *other's* timer.
State became `${XDG_RUNTIME_DIR:-/tmp}/srcdl-<uid>/<folder>-<8-char path hash>/`.
Added `workspace_id_for()`, `state_paths_rebind()`, `state_reload()`,
`--timer-status=all` / `--instances`, `--workspace=PATH`; the lock records its
workspace and the busy check runs before the prompt. Two runs in the *same* folder
stay serialized on purpose.

**v0.0.35 — one code folder, per-list destinations, internal git (D01–D10).**
One code folder holds clone.sh, lists, `log/`, docs and `.git`, and *never* the
archive; the archive root is chosen per list at runtime · per-list destinations
(git on the internal disk, hf on the external) · `-d DIR` overrides every list this
run, `--dest-<key>=DIR` overrides one, `--set-dest` saves, `--show-dest` prints;
precedence `-d` > `--dest-<key>` > `srcdl.conf` > built-in · `srcdl.conf` is plain
key=value, whitelist-parsed, *never sourced*, gitignored · `.srcdl-archive`
marker; a non-empty folder without one is refused; a missing path under
`/run/media|/media|/mnt` is *refused, never created* (that is what an unmounted
drive looks like) · *adopt, never move*: a legacy `repo/` is renamed only within
one filesystem · state/lock/summary/log are per *DESTINATION*, not per code
folder · startup prints destinations above the changelog, then asks to change one ·
internal version control: `.git` beside clone.sh, allowlist `.gitignore`, explicit
pathspecs only, read + commit only, `--vcs-*` commands · the full `CHANGELOG.md`
printed at startup (`--no-startup-history` to suppress).

The four fail-open holes, found while wiring v0.0.35 and all closed:

`safe_rm_rf` refused nothing when the workspace was unbound —
`"$GIT_WORKSPACE"/*` degenerated to `/*`.
The disk check silently skipped.
npm/PyPI paths bypassed the pipeline guards.
A pasted token survived `scrub_remote_token` in the git path.

Hole 1 is the literal ancestor of passiveclone's rule "an empty variable in a guard
means unknown, refuse". Three of the four came from one refactor — the alpha
changelog's own summary: "Making the workspace a placeholder turned a delete guard
into 'match everything', a disk check into a no-op, and a repo path into a write at
the filesystem root."

### The public release — `v0.1.0`, 2026-11-25 (now `0.1.0-alpha`)

Source: the staging repo's `CHANGELOG.md` and `README.md`, and its `.git` tag
`v0.1.0`. This release is outside the 35-tag mined lineage: the public repo's
history begins here with a single commit and a generic author.

**Added.** Category groups — the list file is the map: a `# Name` header routes
every following URL into `<destination>/<Name>/<domain>/<owner>/<repo>`, npm and
PyPI included. Folders follow the map: move a link to another group and the folder
moves on the next run, an instant same-filesystem rename, zero bytes transferred.
Fail-closed relocation: a repo found in two places is never merged or guessed —
warn and leave every copy intact; empty old group directories cleaned with `rmdir`
only. `--no-categories` / `SRCDL_CATEGORY_DIRS=false` maps everything back to the
root the same way. Group paths appear in banners, live status and summaries; dedupe
and network-retry memory carry the group; creator expansions inherit their line's
group.

Naming rules were deliberately permissive: `#` and surrounding whitespace
stripped; characters outside `A-Za-z0-9 . _ - + & ( ) ,` and space → `_`; capped at
64; a bare `#` returns to the root; `# ----` decoration ignored; a blank line keeps
the current group; a URL listed twice ends up in its last group.
passiveclone tightened this to `A–Z a–z 0–9 _ -` only — a deliberate contract
change, not an oversight.

**v0.1.9 note (#66).** That tightening is now deliberately partly loosened:
`/` is accepted as a level separator so `[models/q4]` makes subfolders, up to
4 levels, total still ≤ 64. The per-level character class is unchanged, empty
levels and `.`/`..` are refused, and the escapes-root guard was hardened to
structural containment in the same commit. The folder-follows-map relocation
described above was not restored — it is parked, so renaming a category
re-downloads the repo. This is a decision, not drift.

**Changed.** Default destinations `git → ~/Downloads/git-src`,
`hf → ~/Downloads/hf-src` (other keys `~/Downloads/<key>-src`); the override chain
and every destination guard unchanged. `--changelog` prints `CHANGELOG.md` — one
source of truth, no embedded copy that could drift. `--version` prints a single
string.

**Fixed.** `--vcs-log -p` (bare form) parses instead of falling through to "unknown
option". `--vcs-init` seed probe uses `git -C <seed> rev-parse` and rebuilds the
index from the allowlist only; seeding is opt-in, so a fresh clone can never import
someone else's history by accident.

**Removed.** All in-script version prose, feature-number tags, "before fixing…"
snippets and commented-out dead implementations. The legacy internal version tag.

**Privacy.** Author name and personal paths removed from the banner, help,
examples and docs; generic paths only.

**Kept, deliberately.** Learning notes, example commands, coverage matrices, the
three golden rules and every anti-regression warning. The changelog's own line for
it: "Pruning removed cruft, never knowledge."

**Sharing.** `git archive HEAD` exports only the four tracked files — no `.git`, no
authors, no target lists, no machine-local config, no logs. The recipient runs
`--vcs-init` to start their own history.

### Two measurements worth keeping

**Verification cost, measured on the alpha.** 7 repos, zero bytes downloaded,
still 1h 27m 23s. 1,815 GiB on disk, ~900 GiB of LFS payloads re-hashed →
~180 MB/s = sequential USB read speed. The run is one long disk read: faster
hashing and parallel repos will not help, because one spindle is one read head.
This is a different measurement from passiveclone's later 951 GB / 49-minute
`lfs fsck` figure (#36). Both are real; neither replaces the other.

**The lock lesson, applied three times** — the alpha README's own words, and
sharper than a one-line rule: v0.2.0 named the lock after the USER (two folders
collided); v0.2.1 after the CODE FOLDER (right while the archive lived beside
the code); v0.3.0 after the DESTINATION (right now that they are separate).
Every layout change demands the same question: what exactly can concurrency
corrupt?

### The paste hazard, and why the detector is pure bash

`[SELFTEST] ❌ embedded Python block does not compile` meant the file lost its
indentation in a copy/paste. Bash ignores indentation; Python does not, and
`process_creator()` held the one multi-line heredoc. The closing `PYEOF` must be at
column 0, and `bash -n` cannot catch this — to bash the heredoc is just a
string. Restore the file as a file (tar/USB/scp), never paste it; verify with
`./clone.sh -n hf | grep SELFTEST`.

Why it mattered: the old Python pointer detector died with `IndentationError`,
printed nothing, the caller coerced `""` → `0`, and the script announced
"✅ All large files materialized" while every safetensors was a 130-byte stub.
Hence the pure-bash detector, the fail-closed `-1`, and the startup selftest — all
three carried into passiveclone unchanged.

The alpha's Troubleshooting section is also the direct ancestor of the
[Error dictionary](#errors): gated HF repos (exit 2 = human action needed, nothing
broken), `🌐 NETWORK SKIPPED` (nothing deleted, nothing broken, retried next run),
`summed tensor bytes != metadata.total_size` (if FSCK, LFS-FSCK and WORKTREE all
passed, the bytes are provably upstream's — an upstream index inconsistency,
re-downloading cannot fix it), and corruption (`git fsck` detects, it does not
repair; partial salvage `git unpack-objects -r < .git/objects/pack/pack-*.pack`).

### Provenance, and what is recorded rather than resolved

**Sources.** Seven documents from the offline archive: the pre-release
`CHANGELOG.md` (11,511 B) and `README.md` (9,218 B); the private backup's
`VERSION-MAP.txt` (4,068 B) and `ORIGINAL-TAGS.txt` (1,658 B); the public release's
`CHANGELOG.md` (11,754 B) and `README.md` (13,314 B); and the cancelled rewrite's
`README.md` (37,797 B). Plus a full `ls -laR` of the archive.

**How the lineage was reconstructed.** From the snapshot folders via
`mine_history.sh`: one commit per mainline snapshot in natural order, dated from
file mtime, tagged in the mined repo. Prose comes from filtered per-step diffs plus
the script's own "before fixing…" comments. `_` draft trees were hash-deduped for
provenance only. From v0.3.0 onward the live history lives in `.git` beside
clone.sh, seeded from those tags. 33 per-step diffs survive in `mining/diffs/`.

Four facts established from the listing alone:

The assembly is arithmetically provable. The eight `staging/code/` fragments
sum to exactly 705,208 B; the assembled `clone.sh` is 705,215 B =
705,208 + 7 joining newlines. Eight parts, seven separators, no trailing newline
— the same convention passiveclone still uses.
The fourteen `srcdl` folders are ~7 distinct states. The before/after pairs
are identical in size: 6=7=188,165; 8=9=302,166; 10=11=300,196; 12=13=521,748.
They are one artifact photographed twice around one change event.
`timer.sh` disappears at the 2026-11-22 revamp. Present (1,722 B) through
folder 11, absent from folder 12.
Three copies of the snapshot history exist (`deprecated/git-src` +
`deprecated/srcdl`, `deprecated/history/`, `staging/hist/history/`). The
`deprecated/` copies carry the target lists; the `staging/hist/history` copies
are scripts only. This section cites the folder names and the map, not any one
copy's directory mtimes, which a copy changes.

**v0.1.9 correction (#64, still open).** The second bullet claims more than size
can prove: identical size is not identical bytes. The alpha changelog itself
declares these staging snapshots ("v0.1.7 — staging snapshot. Byte-identical to
v0.1.6 … No code change." and "v0.1.9 — staging snapshot. Byte-identical to
v0.1.8 … No code change."), and the matching sizes corroborate that rather than
prove it. The phrase is left as shipped and recorded as an issue; the fix is
targeted at 0.1.10.

Recorded, not resolved:

The two date semantics for v0.0.14 / v0.0.15, and the v0.0.31 / v0.0.35 deltas
(above). The map is authoritative; both readings are shown.
The v0.0.6 ordering change is not visible in the filtered diff. The alpha
changelog says so; no change is invented.
The release shrink is measured, not attributed. 705,215 → 507,919 B
(−197,296). Privacy scrubbing and feature changes both happened; no
surviving diff splits the two, so no percentage is claimed for either.
Two private-DB generations exist: `private_db_1.sh` (7,178 B, 11-24) and
`private_db_2.sh` (11,391 B, 11-25). The public release's `private_db.sh` is
11,391 B — generation 2. Their contents are private target lists and are
deliberately not reproduced.

Every personal path and drive label in the quoted material is rendered `<user>`
/ `<label>`, per the standing rule that no personal identifiers or personal
directories enter tracked files.

The full alpha changelog and label decoder live in the legacy archive; labels there
are documentation only, never retagged.

<a id="legacy-beta"></a>
## LEGACY — beta: the cancelled clean rewrite (`0.1.0-beta`)

A prompt-only, comment-free Bash rewrite of the monolith. Cancelled before
shipping or gating. Superseded by passiveclone, which keeps its proven mechanics
and changes the contract. Expanded in v0.1.8 (#22).

**What survives, and what does not.** The folder holds exactly three files:
`clone.sh` (65,242 B, 2026-12-13 15:52), `.gitignore` (38 B, 12-12) and `README.md`
(37,797 B, 12-13 01:56). There is **no `.git` at all** — confirmed by the listing.
Its own changelog block is a placeholder: "(regenerate on demand from
`git log --date=short --pretty='- %ad %s'`; subjects and dates only — the 'why' lives in
Lessons above; no post-commit hooks)". So **no per-commit beta history exists**.
The README is the primary source, and the design discussion that led to the
cancellation is not in the archive. That gap is stated, not filled.

The dates give one clean, provable handoff: the beta's last file is 2026-12-13;
passiveclone v0.0.1 is 2026-12-14.

### Its contract

`./clone.sh` — no flags, no arguments, no config file. Prompts in order:

Location (default base `~/Downloads/srcdl`, Enter or `c` to choose; three fixed
subdirs `repo/`, `log/`, `report_summary/` created under any base; one base per run)
Input (`[1]` single URL · `[2]` paste, empty line ends · `[3]` path to a `.txt`
list · `[4]` quit)
Category (Enter = none)
Pre-flight report + gate if problems were found
destination confirm showing full paths before anything downloads.

Requires an interactive terminal (cron/pipes exit 3), `git` and `git-lfs`.
`git-xet` optional; `curl` or `python3` for creator expansion. Public
repositories only; URLs with embedded credentials rejected.

Layout `<base>/repo/[<category>/]<host>/<owner>/<repo>/`,
`<base>/log/srcdl-<runid>.log`, `<base>/report_summary/summary-<runid>.txt`, with
`runid` = `YYYYmmdd-HHMMSS-$$` shared so they correlate. Both written on every exit
— success, failure, quit, refusal, Ctrl+C — and kept forever.

Guards: absolute paths only; no `..`; never `/`, `$HOME` or system paths;
too-shallow refused; **overlap with the code folder asks for explicit
confirmation**; missing paths under `/media`, `/mnt`, `/run/media` refused, never
created. The repo root carries `.srcdl-archive`; a non-empty root without one is
refused. Each archive carries a tiny provenance file inside its `.git/` (`url=` and
`written=` only, **never a tracked file**).

Verdicts `0` OK / `1` BAD / `2` NETWORK-SKIP / `3` UNKNOWN; unknown is never
success; a skipped check is SKIPPED, never verified. Retries are verdict-aware: a
proven failure (404, auth) stops immediately with zero retries; network/unknown
retry (3 attempts, 5 s sleep; generic-host LFS 2). Dead links never reach the clone
stage. Exit `0` all verified · `1` anything failed/incomplete · `2` anything
unknown or network-skipped · `3` environment/usage refusal · `130` interrupted.

### Its design rules — the direct seed of passiveclone's

No comments in clone.sh except the shebang; `"# xet version"` is a string literal
and `${var#...}` is syntax, so **never strip comments with sed** · no personal
identifiers in tracked files · no version constant; versions live in git tags and
the README · fail closed: an unreadable inventory is `-1`, never `0` · never lie:
pointer stubs mean INCOMPLETE, no local commits ever · never leak a token:
credential URLs rejected, credential helpers disabled, `GIT_TERMINAL_PROMPT=0` ·
list files read-only; no per-folder config or state files · 100% commit history: no
`--depth`, no blob filters, no `--single-branch`, no `--mirror`; shallow repos
repaired with `fetch --unshallow --tags` · binaries: current checkout only,
historical revisions parked · clone order smudge-off → materialize → pointer proof
→ pinned snapshot fallback (exact HEAD sha) → prove again; smudge-off on every host
for the first clone, updates keep real filters · HF updates `reset --mixed` (never
`--hard`: it re-pointers every binary), generic updates `reset --hard` deliberately
· the truth detector is pure bash over `git ls-files -s -z` into a temp file,
gitlinks and symlinks skipped, missing files pending, at most 64 bytes read per file
· submodules run separately; network failure is a SKIP, other failure means
incomplete; recursive fsck verifies gitlinks · **no `| tee` around orchestrator
logic that appends arrays** — logging uses `exec > >(tee ...)` so the main shell
keeps its arrays · no Python heredocs; single-line `python3 -c` with argv only ·
plain bash `read` only · gate every change: `bash -n clone.sh`, then a real prompt
run.

### Parked, and skipped by decision

Parked: auth (including the ModelScope oauth2 shape) as future work; historical LFS
revisions opt-in; worktree check tiers, commit-graph/multi-pack verify, timer,
internal VCS, npm/PyPI, report rotation — all "until the core is proven".

Skipped by decision (a category passiveclone inherits): dead-link
auto-commenting, because lists stay untouched; and move detection/auto-rewrite,
because a repo you move to another category folder is re-downloaded on the next run
unless you edit the list yourself.

### Its nine lessons

The beta README's hand-written Lessons block is where passiveclone's Lessons
section begins. Verbatim in substance: a Python verifier lost indentation, printed
nothing, `""` became `0`, and the script claimed success over a tree of stubs →
pure bash with a fail-closed `-1` · process substitution swallows exit status, so
`done < <(git ls-files ...)` fails open → inventory to a temp file, exit checked ·
`git lfs ls-files | grep -c .` fails open the same way → capture the listing and its
exit status separately · inverting clone/materialize order invents fake local root
commits · `xargs` trims quotes, so an apostrophe in a URL killed it → parameter
expansion only · `git status` is not a verifier (clean filter + stat cache) and
`git fsck --connectivity-only` is not a verifier (skips blob contents) ·
verdict-returning functions must be called `fn || v=$?`, never `v=$(fn)` · after
redirecting output through `tee`, a TTY check must test the saved original fd, not
fd 1 · in bash arithmetic an empty string compares equal to 0, so validate numeric
strings before `-eq`.

### What passiveclone changed, and why

The beta was public-only by design. passiveclone keeps its mechanics and changes
the contract: auth/private repos moved from "future work" into v0 (saved-login
chain, redaction, per-host tokens, scrub) · startup dashboard (hosts / tools /
directories) added · mandatory tool gate with install hints, refuse-before-download
· every feature asked per run (verification, submodules, HF PR, GitHub PR, GitLab MR)
· hidden `.log/` + `.summary/` under the download directory (collision-proof) ·
creator expansion confirms counts before downloading · legacy markers and migration
dropped — fresh archives only.

### Provenance — the chain, and its own disclosure

The beta README carries the entire alpha history inside it, as embedded LEGACY
README and LEGACY CHANGELOG sections. That is how the alpha record reached
passiveclone. It states exactly what it changed on the way through:

"Preserved as-is except: alpha relabeling, fingerprint scrubbing (distro/WM →
generic Linux, timezone offsets → date-only), and markdown structure repair."

That single sentence is what makes the copy trustworthy — a reader can tell
distortion from damage. It is also why the alpha's `+08:00` mtime note survives in
the pre-release changelog but appears as date-only in the beta's copy. Any history
that passes through a rewrite owes the same disclosure, and this section gives it.

Its git history, where it exists, is the beta changelog; preserved as history, never
shipped, never retagged. Here it does not exist, and that is recorded rather than
papered over.