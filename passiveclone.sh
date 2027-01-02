#!/usr/bin/env bash
set -euo pipefail
if [ -z "${BASH_VERSINFO:-}" ] || [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
printf 'FATAL: passiveclone requires Bash 4 or newer
' >&2
exit 3
fi
if [[ -z ${HOME:-} ]]; then
printf 'FATAL: HOME is not set; refusing to guess a download directory
' >&2
exit 3
fi
canonical_path(){
local p=$1
if [[ $p != /* ]]; then printf '%s' "$p"; return 0; fi
while [[ $p == *//* ]]; do p=${p//\/\//\/}; done
while [[ $p == */ && $p != "/" ]]; do p=${p%/}; done
printf '%s' "$p"
}
join_path(){
local a b
a=$(canonical_path "$1")
b=$2
if [[ $a == "/" ]]; then printf '/%s' "$b"; else printf '%s/%s' "$a" "$b"; fi
}
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
build_id=$(git -C "$script_dir" describe --tags --always --dirty 2>/dev/null || printf 'unknown')
builtin_download_dir=$(join_path "$HOME" "Downloads/passiveclone")
config_dir=$(join_path "${XDG_CONFIG_HOME:-$HOME/.config}" "passiveclone")
config_file=$config_dir/config
config_lock_file=$config_dir/.config.lock
retry_file=$config_dir/retry-urls
state_root=$(join_path "${XDG_STATE_HOME:-$HOME/.local/state}" "passiveclone")
tmp_base=$(canonical_path "${TMPDIR:-/tmp}")
saved_download_dir=""
config_present=false
declare -a saved_slot_dir=() saved_slot_hosts=() saved_slot_logdir=() saved_slot_summarydir=()
saved_log_mode=default
saved_log_single_dir=""
saved_summary_mode=follow-log
saved_summary_single_dir=""
routing_session_only=false
quit_confirm_active=false
routing_confirmed=false
routing_apply_done=false
run_exit=0
batch_seq=0
last_failed_root=""
last_failed_stage=""
opt_fsck=true
opt_lfs_fsck=true
opt_submodule_fsck=true
opt_remote_head=true
opt_submodules=true
opt_hf_pr_refs=true
opt_github_pull_refs=true
opt_gitlab_mr_refs=true
opt_exit_after_batch=true
opt_clone_mode=archive
opt_verify_cache=true
opt_cache_expiry=indefinite
opt_cache_runs=0
opt_worktree_hash=true
declare -A saved_default=()
defaults_present=false
runid=$(date +%Y%m%d-%H%M%S)-$$
start_stamp=$(date '+%Y-%m-%d %H:%M:%S')
start_epoch=$(date +%s)
archive_marker=.passiveclone-archive
lock_file_name=.passiveclone.lock
cache_record_name=.passiveclone-verification
cache_format=2
verdict_ok=0
verdict_bad=1
verdict_network=2
verdict_unknown=3
verdict_env=4
download_dir=""
repo_root=""
log_dir=""
summary_dir=""
log_file=""
summary_file=""
tee_pid=""
overview_hosts_file=""
overview_tools_file=""
overview_checked_at=""
tmp_root=""
report_written=false
batch_open=false
retry_count=0
current_target=""
current_clean_url=""
current_index=-1
refusal_seen=false
validated_root=""
prompt_category_result=""
input_source_label=""
preflight_text=""
default_branch=""
update_moved=false
auth_used=false
auth_helper_ready=false
v_commits="-"
v_size="-"
have_git_lfs=false
have_git_xet=false
have_hf_route=false
hf_route_name=""
have_curl=false
have_python3=false
have_cksum=false
have_sha256=false
sha256_tool=""
route_default_dir=""
log_mode=default
log_single_dir=""
summary_mode=follow-log
summary_single_dir=""
declare -a slot_dir=() slot_hosts=() slot_logdir=() slot_summarydir=()
declare -a log_dests=() summary_dests=()
declare -a active_roots=()
declare -A root_lock_fd=()
declare -A root_device=()
declare -A root_repo=()
declare -A cache_rec=()
cache_work=false
cache_refs_fp=""
cache_lfs_fp=""
cache_link_fp=""
cache_artifact_fp=""
cache_head=""
cache_device=""
cache_reused=0
cache_fresh=0
cache_refused=0
log_line(){
if [[ $* == *$'\n'* ]]; then
printf '%s ' "$(date '+%H:%M:%S')"
printf '%s\n' "$*" | redact_secrets
else
redact_line "$*"
printf '%s %s\n' "$(date '+%H:%M:%S')" "$REDACTED_LINE"
fi
}
log_plain(){
if [[ $* == *$'\n'* ]]; then
printf '%s\n' "$*" | redact_secrets
else
redact_line "$*"
printf '%s\n' "$REDACTED_LINE"
fi
}
blank(){ printf '
'; }
sep(){ printf '%s
' "--------------------------------------------------------------------------------"; }
sep_double(){ printf '%s
' "================================================================================"; }
log_section(){ blank; sep_double; redact_line "$*"; printf '%s
' "$REDACTED_LINE"; sep_double; }
clip(){
local s=$1 n=$2
if [[ ${#s} -gt $n ]]; then
printf '%s' "${s:0:n-3}..."
else
printf '%s' "$s"
fi
}
format_secs(){
local t=${1:-0} h m s
[[ $t =~ ^[0-9]+$ ]] || t=0
h=$((t/3600)); m=$(((t%3600)/60)); s=$((t%60))
if [[ $h -gt 0 ]]; then printf '%dh %02dm %02ds' "$h" "$m" "$s"
elif [[ $m -gt 0 ]]; then printf '%dm %02ds' "$m" "$s"
else printf '%ds' "$s"; fi
}
format_runtime(){
local t=${1:-0} d h m s
[[ $t =~ ^[0-9]+$ ]] || t=0
d=$((t/86400)); h=$(((t%86400)/3600)); m=$(((t%3600)/60)); s=$((t%60))
printf '%dd %dh %dm %ds' "$d" "$h" "$m" "$s"
}
verdict_emoji(){
case ${1:-} in
OK) printf '✅' ;;
BAD) printf '❌' ;;
NETWORK-SKIP) printf '🌐' ;;
UNKNOWN) printf '❓' ;;
SKIPPED) printf '⏭️' ;;
PARTIAL) printf '⚠️' ;;
ENV-FAIL) printf '🔌' ;;
NOT-ATTEMPTED) printf '⏸️' ;;
*) printf '•' ;;
esac
}
tbl_rule(){
local spec=$1 w out="+"
local -a ws=()
IFS=',' read -r -a ws <<< "$spec"
for w in "${ws[@]}"; do
out+=$(printf '%*s' "$((w+2))" '' | tr ' ' '-')
out+="+"
done
printf '%s
' "$out"
}
hrow(){ printf '| %-20s | %-7s | %-11s | %-40s |
' "$1" "$2" "$3" "$4"; }
trow(){ printf '| %-14s | %-9s | %-52s |
' "$1" "$2" "$3"; }
drow(){ printf '| %-24s | %-58s |
' "$1" "$2"; }
srow(){ printf '| %-4s | %-26s | %-50s |
' "$1" "$2" "$3"; }
trim_whitespace(){
local s=$1
s=${s//$'\r'/}
s=${s#"${s%%[![:space:]]*}"}
s=${s%"${s##*[![:space:]]}"}
printf '%s' "$s"
}
ask(){
local ask_var=$1 ask_text=$2 ask_ans
while :; do
blank
printf '%s
' "$ask_text"
printf '> '
if ! IFS= read -r ask_ans; then
log_line "input stream closed (EOF) at a prompt; refusing to hang"
finish 3
fi
ask_ans=$(trim_whitespace "$ask_ans")
case ${ask_ans,,} in
q|quit|exit)
if [[ $routing_dirty == true && $quit_confirm_active != true ]]; then
if confirm_quit_with_pending; then continue; fi
fi
log_line "quit requested at a prompt; saving log and summary"
finish 0 ;;
esac
log_line "answered: $(redact_one "${ask_ans:-<Enter>}")"
printf -v "$ask_var" '%s' "$ask_ans"
return 0
done
}
confirm_quit_with_pending(){
local a
quit_confirm_active=true
blank
sep
log_line "⚠️ YOU HAVE UNSAVED ROUTING CHANGES"
log_line "  default : $route_default_dir"
log_line "  slots   : ${#slot_dir[@]} | log mode: $log_mode"
log_line "  nothing has been written to: $config_file"
ask a "[Enter] quit WITHOUT saving (your changes are discarded)
[1] save first, then quit (runs the checks; it may fail)
[2] go back to what you were doing (do not quit)
[q] quit WITHOUT saving"
case $a in
1)
if finalize_routing; then
log_line "routing saved before quitting"
quit_confirm_active=false
log_line "quit requested at a prompt; saving log and summary"
finish 0
fi
blank
sep
log_line "❌ THE SAVE FAILED: nothing was written to $config_file"
log_line "   stage: ${last_failed_stage:-unknown} | root: ${last_failed_root:-<none>}"
log_line "   the full reason is printed above; main menu [5] diagnostics [3] re-checks it live"
ask a "The save failed. What now?
[1] return to directory config (stay in passiveclone and fix it)
[Enter] quit anyway WITHOUT saving
[q] quit anyway WITHOUT saving"
case $a in
1)
prompt_directory_config "main menu"
quit_confirm_active=false
return 0 ;;
*)
quit_confirm_active=false
log_line "quit requested at a prompt; saving log and summary"
finish 0 ;;
esac ;;
2)
quit_confirm_active=false
log_line "quit cancelled; returning to the previous prompt"
return 0 ;;
*)
quit_confirm_active=false
log_line "quit requested at a prompt; saving log and summary"
finish 0 ;;
esac
}
pending_notice(){
if [[ $routing_dirty == true ]]; then
log_line "routing change is PENDING: press [Enter] at directory config to check, build and SAVE it; [q] discards it (you will be asked first)"
else
log_line "no pending change to save"
fi
return 0
}
http_filename_from_line(){
local s=$1 u cand="" re_fn re_q re_url
re_fn='[Ff][Ii][Ll][Ee][Nn][Aa][Mm][Ee](%3[Dd]|=)(%22|%27|["'"'"'])?([A-Za-z0-9._~+%-]+)'
re_q='[Ff][Ii][Ll][Ee][Nn][Aa][Mm][Ee](%3[Dd]|=)([^&[:space:]"'"'"'<>]+)'
re_url='https?://[^[:space:]"'"'"'<>]+'
if [[ $s =~ $re_fn ]]; then
cand=${BASH_REMATCH[3]}
elif [[ $s =~ $re_q ]]; then
cand=${BASH_REMATCH[2]}
elif [[ $s =~ $re_url ]]; then
u=${BASH_REMATCH[0]}
u=${u%%\?*}
u=${u%%#*}
if [[ $u =~ /([^/]+)$ ]]; then cand=${BASH_REMATCH[1]}; fi
fi
if [[ -z $cand ]]; then cand="remote file"; fi
cand=${cand//%20/_}
cand=${cand//[^A-Za-z0-9._~+-]/_}
cand=${cand:0:120}
printf '%s' "$cand"
}
redact_line(){
local line=$1 t oldnocase old new replaced status fn
local -a secrets=()
local qre='([?&])(access_token|refresh_token|id_token|oauth_token|private_token|authorization|auth|signature|sig|api_key|apikey|x-amz-signature|x-amz-credential|x-amz-security-token|x-goog-signature|x-goog-credential|token|password|passwd|secret|client_secret|sessionid|session)=[^*&[:space:]"'"'"'<>#][^&[:space:]"'"'"'<>#]*'
local hre='((authorization|proxy-authorization|private-token|x-auth-token|x-api-key|x-access-token|cookie|set-cookie):[[:space:]]*)[^"'"'"'[:cntrl:]]+'
REDACTED_LINE=""
oldnocase=$(shopt -p nocasematch 2>/dev/null || true)
shopt -s nocasematch
for t in "${HF_TOKEN:-}" "${HUGGING_FACE_HUB_TOKEN:-}" "${GH_TOKEN:-}" "${GITHUB_TOKEN:-}" "${GITLAB_TOKEN:-}" "${CODEBERG_TOKEN:-}" "${BITBUCKET_TOKEN:-}" "${SELF_HOSTED_TOKEN:-}"; do
if [[ ${#t} -ge 8 ]]; then secrets+=("$t"); fi
done
for t in ${secrets[@]+"${secrets[@]}"}; do
line=${line//"$t"/***REDACTED_TOKEN***}
done
if [[ ${#line} -gt 200 && $line == *"://"* ]]; then
local re5a='(fatal error: server error|batch response|http/[0-9.]+[[:space:]]|http[[:space:]]|from http|returned error|http status|status code|status|server error)[^0-9]{0,40}(5[0-9][0-9])'
local re5b='(5[0-9][0-9])[[:space:]]+(bad gateway|service unavailable|gateway timeout|internal server error)'
if [[ $line =~ $re5a ]]; then
status=${BASH_REMATCH[2]}
fn=$(http_filename_from_line "$line")
line="HTTP $status failure: $fn (signed URL summarised)"
elif [[ $line =~ $re5b ]]; then
status=${BASH_REMATCH[1]}
fn=$(http_filename_from_line "$line")
line="HTTP $status failure: $fn (signed URL summarised)"
fi
fi
while [[ $line =~ ://[^/@[:space:]]+:[^/@[:space:]]+@ ]]; do
old=${BASH_REMATCH[0]}
replaced=${line/"$old"/://***@}
if [[ $replaced == "$line" ]]; then break; fi
line=$replaced
done
while [[ $line =~ ://[A-Za-z0-9_.-]{20,}@ ]]; do
old=${BASH_REMATCH[0]}
replaced=${line/"$old"/://***@}
if [[ $replaced == "$line" ]]; then break; fi
line=$replaced
done
while [[ $line =~ (gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|hf_[A-Za-z0-9]{20,}|glpat-[A-Za-z0-9_-]{20,}) ]]; do
old=${BASH_REMATCH[1]}
replaced=${line/"$old"/***REDACTED_TOKEN***}
if [[ $replaced == "$line" ]]; then break; fi
line=$replaced
done
while [[ $line =~ $qre ]]; do
old=${BASH_REMATCH[0]}
new="${BASH_REMATCH[1]}${BASH_REMATCH[2]}=***REDACTED***"
replaced=${line/"$old"/"$new"}
if [[ $replaced == "$line" ]]; then break; fi
line=$replaced
done
while [[ $line =~ $hre ]]; do
old=${BASH_REMATCH[0]}
new="${BASH_REMATCH[2]}: ***REDACTED***"
replaced=${line/"$old"/"$new"}
if [[ $replaced == "$line" ]]; then break; fi
line=$replaced
done
while [[ $line =~ (bearer[[:space:]]+)[A-Za-z0-9._~+/=-]{8,} ]]; do
old=${BASH_REMATCH[0]}
new="${BASH_REMATCH[1]}***REDACTED***"
replaced=${line/"$old"/"$new"}
if [[ $replaced == "$line" ]]; then break; fi
line=$replaced
done
REDACTED_LINE=$line
if [[ -n $oldnocase ]]; then eval "$oldnocase" 2>/dev/null || true; else shopt -u nocasematch 2>/dev/null || true; fi
return 0
}
redact_secrets(){
local line
while IFS= read -r line || [[ -n $line ]]; do
redact_line "$line"
printf '%s\n' "$REDACTED_LINE"
done
}
redact_one(){
redact_line "$1"
printf '%s\n' "$REDACTED_LINE"
}
run_logged_capture(){
local out=$1
shift
local rc=0
"$@" 2>&1 | redact_secrets | tee -- "$out" || rc=${PIPESTATUS[0]}
return "$rc"
}
run_clone_capture(){
local out=$1
shift
local rc=0 line re pct filled empty bar pad lbl bar_active=false
if [[ ! -t 3 ]]; then
run_logged_capture "$out" "$@"
return $?
fi
re='^((remote: )?((Counting|Compressing|Receiving|Resolving|Updating|Filtering|Enumerating|Writing) [A-Za-z]+)):?[[:space:]]+([0-9]{1,3})%'
"$@" 2>&1 | redact_secrets | tee -- "$out" | tr '\r' '\n' | {
while IFS= read -r line; do
if [[ $line =~ $re ]]; then
pct=${BASH_REMATCH[5]}
lbl=${BASH_REMATCH[3]//[^A-Za-z0-9 ._-]/}
if [[ $pct =~ ^[0-9]{1,3}$ ]] && (( 10#$pct <= 100 )); then
pct=$((10#$pct))
filled=$((pct*20/100))
empty=$((20-filled))
printf -v bar '%*s' "$filled" ''
bar=${bar// /#}
printf -v pad '%*s' "$empty" ''
bar="${bar}${pad}"
bar=${bar// /-}
redact_line "Cloning [$bar] ${pct}% $lbl"
printf '\r%s' "$REDACTED_LINE" >&3
bar_active=true
continue
fi
fi
if [[ $bar_active == true ]]; then
printf '\n' >&3
bar_active=false
fi
printf '%s\n' "$line"
done
if [[ $bar_active == true ]]; then printf '\n' >&3; fi
} || rc=${PIPESTATUS[0]}
return "$rc"
}
new_temp(){ mktemp "$tmp_root/f.XXXXXXXX"; }
cleanup_tmp(){
if [[ -n $tmp_root && -d $tmp_root ]]; then
if [[ -n $log_file && $log_file == "$tmp_root"/* ]]; then
return 0
fi
rm -rf -- "$tmp_root"
fi
}
init_logging(){
if ! tmp_root=$(mktemp -d "$(join_path "$tmp_base" "passiveclone.XXXXXXXX")"); then
printf 'FATAL: cannot create a temp directory
' >&2
exit 3
fi
log_file=$tmp_root/passiveclone-$runid.log
summary_file=""
exec 3>&1 4>&2
exec > >(tee -a -- "$log_file") 2>&1
tee_pid=$!
}
pause_logger(){
if [[ -n $tee_pid ]]; then
exec 1>&3 2>&4
wait "$tee_pid" 2>/dev/null || true
tee_pid=""
fi
}
resume_logger(){
local d
local -a files=()
if [[ ${#log_dests[@]} -gt 0 ]]; then
for d in "${log_dests[@]}"; do files+=("$d/.log/passiveclone-$runid.log"); done
exec > >(tee -a -- "${files[@]}") 2>&1
else
exec > >(tee -a -- "$log_file") 2>&1
fi
tee_pid=$!
}
place_log(){
local primary=$1 d dest prev moved=true
shift
dest=$primary/.log/passiveclone-$runid.log
prev=$log_file
if [[ $prev == "$dest" ]]; then moved=false; fi
pause_logger
if ! mkdir -p -- "$primary/.log"; then
resume_logger
log_line "refuse: cannot create .log under: $primary"
return 1
fi
if [[ $moved == true ]]; then
if ! mv -- "$log_file" "$dest"; then
resume_logger
log_line "refuse: cannot move the log into: $primary"
return 1
fi
fi
log_dests=("$primary")
for d in "$@"; do
if [[ $d == "$primary" ]]; then continue; fi
if mkdir -p -- "$d/.log" 2>/dev/null; then
cp -- "$dest" "$d/.log/passiveclone-$runid.log" 2>/dev/null || true
log_dests+=("$d")
fi
done
log_dir=$primary/.log
log_file=$dest
resume_logger
if [[ $moved == true ]]; then
log_line "log placed at: $log_file (every earlier line preserved; nothing lost)"
if [[ -n $tmp_root && $prev != "$tmp_root"/* ]]; then
log_line "log relocated from: $prev (earlier lines in this log name that path; that copy is no longer updated)"
fi
else
log_line "log already at its destination: $log_file (re-confirmed; nothing moved, nothing lost)"
fi
if [[ ${#log_dests[@]} -gt 1 ]]; then
log_line "log is mirrored to ${#log_dests[@]} destinations (verbose-from-line-one kept intact in each)"
for d in "${log_dests[@]}"; do log_line "  mirror: $d/.log/passiveclone-$runid.log"; done
fi
return 0
}
place_summary_dests(){
local primary=$1 d
shift
summary_dests=()
if [[ -z $primary ]]; then
log_line "refuse: no summary destination was derived"
return 1
fi
if ! mkdir -p -- "$primary/.summary"; then
log_line "refuse: cannot create .summary under: $primary"
return 1
fi
summary_dests=("$primary")
for d in "$@"; do
if [[ $d == "$primary" ]]; then continue; fi
if mkdir -p -- "$d/.summary" 2>/dev/null; then
summary_dests+=("$d")
else
log_line "note: summary mirror skipped (cannot create): $d/.summary"
fi
done
summary_dir=$primary/.summary
summary_file=$summary_dir/summary-$runid.txt
if [[ ${#summary_dests[@]} -gt 1 ]]; then
log_line "summary is mirrored to ${#summary_dests[@]} destinations"
for d in "${summary_dests[@]}"; do log_line "  summary mirror: $d/.summary/summary-$runid.txt"; done
fi
return 0
}
adopt_orphan_paths(){
local root=$state_root
pause_logger
if mkdir -p -- "$root/.log" "$root/.summary" 2>/dev/null; then
if mv -- "$log_file" "$root/.log/passiveclone-$runid.log" 2>/dev/null; then
log_dir=$root/.log
summary_dir=$root/.summary
log_file=$root/.log/passiveclone-$runid.log
summary_file=$summary_dir/summary-$runid.txt
log_dests=("$root")
summary_dests=("$root")
resume_logger
log_line "no download directory was chosen this run"
log_line "log and summary kept at: $root (nothing is ever written next to the script)"
return 0
fi
fi
resume_logger
log_line "WARNING: cannot create the fallback directory: $root"
log_line "the log stays at: $log_file"
summary_dir=$tmp_root
summary_file=$tmp_root/summary-$runid.txt
summary_dests=()
return 0
}
dir_nonempty(){ [[ -n $(ls -A -- "$1" 2>/dev/null) ]]; }
normalize_routing(){
local i n
route_default_dir=$(canonical_path "$route_default_dir")
log_single_dir=$(canonical_path "$log_single_dir")
summary_single_dir=$(canonical_path "$summary_single_dir")
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
slot_dir[i]=$(canonical_path "${slot_dir[i]}")
slot_logdir[i]=$(canonical_path "${slot_logdir[i]:-}")
slot_summarydir[i]=$(canonical_path "${slot_summarydir[i]:-}")
done
return 0
}
validate_path_common(){
local root=$1 comp canonical="" depth=0 mp=""
local -a comps=()
validated_root=""
if [[ $root != /* ]]; then
log_line "refuse: the download directory must be an absolute path: $root"
return 1
fi
IFS='/' read -r -a comps <<< "$root"
for comp in ${comps[@]+"${comps[@]}"}; do
if [[ -z $comp ]]; then continue; fi
if [[ $comp == ".." || $comp == "." ]]; then
log_line "refuse: the path contains a traversal component: $root"
return 1
fi
canonical=$canonical/$comp
depth=$((depth+1))
done
if [[ -z $canonical ]]; then canonical="/"; fi
case $canonical in
/run/media/*) : ;;
/|"$HOME")
log_line "refuse: protected path: $canonical"
return 1 ;;
/etc|/usr|/var|/opt|/srv|/tmp|/dev|/proc|/sys|/boot|/bin|/sbin|/lib|/root|/etc/*|/usr/*|/var/*|/opt/*|/srv/*|/tmp/*|/dev/*|/proc/*|/sys/*|/boot/*|/bin/*|/sbin/*|/lib/*|/root/*|/run/*)
log_line "refuse: inside a system directory: $canonical"
return 1 ;;
esac
if [[ $depth -lt 3 ]]; then
log_line "refuse: path too shallow (need at least three components): $canonical"
return 1
fi
if [[ $canonical == /run/media/* ]]; then
local -a rmc=()
local rmc_count=0 rmcomp
IFS='/' read -r -a rmc <<< "$canonical"
for rmcomp in ${rmc[@]+"${rmc[@]}"}; do if [[ -n $rmcomp ]]; then rmc_count=$((rmc_count+1)); fi; done
if [[ $rmc_count -lt 4 ]]; then
log_line "refuse: /run/media paths require a drive label: /run/media/<user>/<label>[/...] (got: $canonical)"
log_line "a missing label is not a drive; choose /run/media/<user>/<label>/... only after the drive is mounted"
return 1
fi
fi
case $canonical in
/media/*|/mnt/*|/run/media/*)
mp=$(mount_point_of "$canonical")
if [[ ! -d $mp ]]; then
log_line "refuse: the mount point is missing: $mp"
log_line "this is exactly what an UNMOUNTED drive looks like; passiveclone never creates a mount point"
log_line "mount the drive first, then rerun; the subfolder you chose will be created on the mounted drive"
return 1
fi
if ! path_is_mountpoint "$mp"; then
log_line "refuse: no filesystem is mounted on the mount point: $mp"
log_line "the directory exists on the root filesystem, but mountedness is not proven; passiveclone refuses"
log_line "mount the drive (or check /proc/self/mountinfo/findmnt), then rerun; never creates a mount point"
return 1
fi
if [[ $canonical == "$mp" && ! -d $canonical ]]; then
log_line "refuse: the download directory IS the mount point and it is missing: $canonical"
return 1
fi ;;
esac
if [[ -e $canonical && ! -d $canonical ]]; then
log_line "refuse: exists and is not a directory: $canonical"
return 1
fi
validated_root=$canonical
return 0
}
mount_point_of(){
local p=$1
local -a c=()
IFS='/' read -r -a c <<< "$p"
case $p in
/run/media/*)
if [[ ${#c[@]} -ge 5 ]]; then printf '/run/media/%s/%s' "${c[3]}" "${c[4]}"; else printf '%s' "$p"; fi ;;
/media/*|/mnt/*)
if [[ ${#c[@]} -ge 3 ]]; then printf '/%s/%s' "${c[1]}" "${c[2]}"; else printf '%s' "$p"; fi ;;
*) printf '%s' "$p" ;;
esac
}
path_device(){ stat -c %d -- "$1" 2>/dev/null || printf ''; }
path_is_mountpoint(){
local p=$1 esc line f1 f2 f3 f4 mnt rest out=""
if [[ -z $p || ! -d $p ]]; then return 1; fi
esc=${p//\\/\\134}
esc=${esc// /\\040}
esc=${esc//$'\t'/\\011}
esc=${esc//$'\n'/\\012}
esc=${esc//$'\r'/\\015}
if [[ -r /proc/self/mountinfo ]]; then
while IFS=' ' read -r f1 f2 f3 f4 mnt rest; do
if [[ ${mnt:-} == "$esc" || ${mnt:-} == "$p" ]]; then return 0; fi
done < /proc/self/mountinfo 2>/dev/null || true
fi
if command -v findmnt >/dev/null 2>&1; then
out=$(findmnt -n -o TARGET --mountpoint "$p" 2>/dev/null) || out=""
if [[ -n $out ]]; then return 0; fi
fi
if command -v mount >/dev/null 2>&1; then
if mount 2>/dev/null | grep -Fq " on $p "; then return 0; fi
if mount 2>/dev/null | grep -Fq " on $esc "; then return 0; fi
fi
return 1
}
path_is_removable(){
case $1 in
/media/*|/mnt/*|/run/media/*) return 0 ;;
esac
return 1
}
nearest_existing_dir(){
local p=$1
while [[ -n $p && $p != "/" && ! -d $p ]]; do p=${p%/*}; done
if [[ -z $p ]]; then p="/"; fi
printf '%s' "$p"
}
check_ownership(){
local target=$1 anchor owner me
anchor=$target
if [[ ! -d $anchor ]]; then anchor=$(nearest_existing_dir "$target"); fi
me=$(id -un 2>/dev/null) || me="uid $(id -u)"
if [[ ! -O $anchor ]]; then
owner=$(stat -c %U -- "$anchor" 2>/dev/null) || owner="unknown"
log_line "refuse: you do not OWN the directory (or its nearest existing parent): $anchor"
log_line "  owner: $owner | you: $me"
log_line "  $(ls -ld -- "$anchor" 2>/dev/null)"
log_line "  healing never writes markers into a directory you do not own"
log_line "  remedy: choose a directory you own, or: sudo chown -R $me '$anchor'  (advice only; never run by passiveclone)"
return 1
fi
if [[ ! -w $anchor ]]; then
log_line "refuse: the directory is not WRITABLE by you: $anchor"
log_line "  $(ls -ld -- "$anchor" 2>/dev/null)"
log_line "  remedy: choose a writable directory, or fix its permissions yourself"
return 1
fi
return 0
}
git_worktree_at(){
local p=$1 anchor top=""
anchor=$(nearest_existing_dir "$p")
top=$(git -C "$anchor" rev-parse --show-toplevel 2>/dev/null) || top=""
printf '%s' "$top"
}
has_passiveclone_logs(){
local p=$1 f
for f in "$p/.log/passiveclone-"*.log "$p/.summary/summary-"*.txt; do
if [[ -f $f ]]; then return 0; fi
done
return 1
}
download_dir_state(){
local p=$1
if [[ ! -d $p ]]; then
printf 'missing'
return 0
fi
if ! dir_nonempty "$p"; then
printf 'empty'
return 0
fi
if [[ -f $p/$archive_marker ]]; then
printf 'ready'
return 0
fi
if [[ -f $p/repo/$archive_marker ]]; then
printf 'legacy'
return 0
fi
if has_passiveclone_logs "$p"; then
printf 'inferred'
return 0
fi
printf 'unrecognised'
return 0
}
stamp_marker(){
local m=$1
if [[ -f $m ]]; then return 0; fi
if ! printf 'passiveclone-archive
created=%s
' "$(date '+%Y-%m-%d %H:%M:%S')" > "$m"; then
log_line "refuse: cannot write the archive marker: $m"
return 1
fi
log_line "wrote archive marker: $m"
return 0
}
ensure_layout(){
local dir=$1
if [[ ! -d $dir/repo || ! -d $dir/.log || ! -d $dir/.summary ]]; then
if ! mkdir -p -- "$dir/repo" "$dir/.log" "$dir/.summary"; then
log_line "refuse: cannot create the layout under: $dir"
return 1
fi
log_line "layout ensured (healed anything missing): $dir/{repo,.log,.summary}"
fi
if ! stamp_marker "$dir/$archive_marker"; then return 1; fi
if ! stamp_marker "$dir/repo/$archive_marker"; then return 1; fi
return 0
}
suggest_download_dirs(){
local refused=$1 saved_root=$validated_root
local parent c rp cparent anchor dev_ref dev_c label state st shown=0 adv=0
local -a cands=()
declare -A seen_cand=()
declare -A seen_adv=()
parent=${refused%/*}
cands+=("${refused}-archive")
cands+=("$refused/passiveclone")
if [[ -n $parent && $parent != "/" ]]; then
cands+=("$parent/passiveclone-archive")
fi
cands+=("$builtin_download_dir")
anchor=$(nearest_existing_dir "$refused")
dev_ref=$(path_device "$anchor")
blank
log_plain "  alternatives derived from the path you tried (each re-checked against the same guards):"
for c in ${cands[@]+"${cands[@]}"}; do
if [[ $c == "$refused" ]]; then continue; fi
if [[ -n ${seen_cand[$c]:-} ]]; then continue; fi
seen_cand[$c]=1
if ! validate_path_common "$c" >/dev/null 2>&1; then continue; fi
rp=$validated_root
st=$(download_dir_state "$rp")
if [[ $st == "unrecognised" || $st == "inferred" ]]; then continue; fi
dev_c=$(path_device "$rp")
if [[ -n $dev_ref && -n $dev_c && $dev_ref == "$dev_c" ]]; then
label="same drive as the path you tried"
elif [[ -n $dev_ref && -n $dev_c ]]; then
label="DIFFERENT drive from the path you tried"
else
label="drive unknown (stat could not read it)"
fi
if [[ -d $rp ]]; then
state="exists, ready to use"
else
state="missing; passiveclone will create it after validation"
fi
log_plain "    $rp"
log_plain "      $label | $state"
shown=$((shown+1))
if [[ $shown -ge 3 ]]; then break; fi
done
for c in ${cands[@]+"${cands[@]}"}; do
if [[ $c == "$refused" ]]; then continue; fi
if [[ -n ${seen_adv[$c]:-} ]]; then continue; fi
seen_adv[$c]=1
if ! path_is_removable "$c"; then continue; fi
if [[ -e $c ]]; then continue; fi
cparent=${c%/*}
if [[ ! -d $cparent ]]; then continue; fi
if ! path_is_mountpoint "$(mount_point_of "$c")"; then continue; fi
if [[ $adv -eq 0 ]]; then
blank
log_plain "  advice only (the mount point must exist; passiveclone creates the subfolder, never the mount point):"
fi
dev_c=$(path_device "$cparent")
if [[ -n $dev_ref && -n $dev_c && $dev_ref == "$dev_c" ]]; then
label="same drive as the path you tried"
elif [[ -n $dev_ref && -n $dev_c ]]; then
label="DIFFERENT drive from the path you tried"
else
label="drive unknown (stat could not read it)"
fi
log_plain "    mkdir -p -- '$c'"
log_plain "      then choose it again | $label"
adv=$((adv+1))
if [[ $adv -ge 2 ]]; then break; fi
done
if [[ $shown -eq 0 && $adv -eq 0 ]]; then
log_plain "    no alternative could be offered automatically"
log_plain "    choose an empty directory, or one that carries $archive_marker"
fi
validated_root=$saved_root
return 0
}
inferred_guidance(){
local dir=$1
blank
log_line "This directory is NON-EMPTY and carries NO archive marker, but it holds passiveclone-named"
log_line "log/summary files. That is strong evidence it was yours, yet it is NOT proof, so passiveclone"
log_line "refuses to adopt it automatically (fail-closed: it could be a folder that merely looks similar)."
log_line "Nothing was deleted or changed. The old marker's bytes are never needed: a marker is existence-only,"
log_line "its contents are informational, so a FRESH marker at the same path is fully equivalent."
log_line "Choose ONE deliberate remedy, then rerun:"
log_line "  (a) it really is yours  ->  touch '$dir/$archive_marker'   (assert ownership; healing rebuilds the rest)"
log_line "  (b) you are unsure      ->  move its contents aside or empty it yourself; an empty dir is adopted fresh"
}
validate_download_dir(){
local root=$1 st wt
if ! validate_path_common "$root"; then
return 1
fi
if ! check_ownership "$validated_root"; then
return 1
fi
st=$(download_dir_state "$validated_root")
case $st in
unrecognised)
log_line "refuse: non-empty directory is not a passiveclone download directory (no marker, no passiveclone logs): $validated_root"
log_line "choose an empty directory, or one that carries $archive_marker"
suggest_download_dirs "$validated_root"
return 1 ;;
inferred)
inferred_guidance "$validated_root"
suggest_download_dirs "$validated_root"
return 1 ;;
esac
wt=$(git_worktree_at "$validated_root")
if [[ -n $wt ]]; then
log_line "NOTE: this download directory sits inside a git worktree: $wt"
log_line "      archives inside a worktree make git status walk them and risk git add -A staging them"
log_line "      proceeding anyway; an allowlist .gitignore in that repo is your second defence"
fi
return 0
}
lock_owner_pid=""
config_lock_fd=""
declare -a default_order=(fsck lfs_fsck submodule_fsck remote_head submodules hf_pr_refs github_pull_refs gitlab_mr_refs exit_after_batch clone_mode verify_cache cache_expiry cache_runs worktree_hash)
declare -A default_var=() default_builtin=() default_label=()
default_var[fsck]=opt_fsck
default_var[lfs_fsck]=opt_lfs_fsck
default_var[submodule_fsck]=opt_submodule_fsck
default_var[remote_head]=opt_remote_head
default_var[submodules]=opt_submodules
default_var[hf_pr_refs]=opt_hf_pr_refs
default_var[github_pull_refs]=opt_github_pull_refs
default_var[gitlab_mr_refs]=opt_gitlab_mr_refs
default_var[exit_after_batch]=opt_exit_after_batch
default_var[clone_mode]=opt_clone_mode
default_var[verify_cache]=opt_verify_cache
default_var[cache_expiry]=opt_cache_expiry
default_var[cache_runs]=opt_cache_runs
default_var[worktree_hash]=opt_worktree_hash
default_builtin[fsck]=true
default_builtin[lfs_fsck]=true
default_builtin[submodule_fsck]=true
default_builtin[remote_head]=true
default_builtin[submodules]=true
default_builtin[hf_pr_refs]=true
default_builtin[github_pull_refs]=true
default_builtin[gitlab_mr_refs]=true
default_builtin[exit_after_batch]=true
default_builtin[clone_mode]=archive
default_builtin[verify_cache]=true
default_builtin[cache_expiry]=indefinite
default_builtin[cache_runs]=0
default_builtin[worktree_hash]=true
default_label[fsck]="git fsck: history and objects"
default_label[lfs_fsck]="git lfs fsck: re-hash every stored binary"
default_label[submodule_fsck]="submodule fsck: recursive gitlink objects"
default_label[remote_head]="live remote HEAD comparison (one ls-remote)"
default_label[submodules]="fetch submodules recursively"
default_label[hf_pr_refs]="Hugging Face refs/pr/*"
default_label[github_pull_refs]="GitHub refs/pull/*/head"
default_label[gitlab_mr_refs]="GitLab refs/merge-requests/*/head"
default_label[exit_after_batch]="exit after a batch (off = return to the main menu)"
default_label[clone_mode]="clone mode: archive | standard | shallow"
default_label[verify_cache]="verification cache: reuse unchanged records"
default_label[cache_expiry]="verification record expiry: indefinite | <n>d|h|m|s"
default_label[cache_runs]="verification record reuse limit (0 = no limit)"
default_label[worktree_hash]="worktree hash tier: SHA-256 every checkout file (never cached)"
lock_root(){
local root=$1 fd lock_path
lock_path=$root/$lock_file_name
lock_owner_pid=""
if [[ -L $lock_path || ( -e $lock_path && ! -f $lock_path ) ]]; then
log_line "refuse: root lock path is a symlink or not a regular file: $lock_path"
return 2
fi
if ! exec {fd}<>"$lock_path"; then
log_line "refuse: cannot open the lock file under: $root"
return 2
fi
if [[ -L $lock_path || ( -e $lock_path && ! -f $lock_path ) ]]; then
exec {fd}>&- 2>/dev/null || true
log_line "refuse: root lock path is a symlink or not a regular file: $lock_path"
return 2
fi
if flock -n "$fd"; then
local trunc_path=""
if [[ -e /proc/self/fd/$fd ]]; then
trunc_path=/proc/self/fd/$fd
elif [[ -e /dev/fd/$fd ]]; then
trunc_path=/dev/fd/$fd
fi
if [[ -n $trunc_path ]]; then
if ! : > "$trunc_path" 2>/dev/null; then
log_line "WARNING: could not truncate stale lock metadata: $lock_path"
fi
elif ! : > "$lock_path" 2>/dev/null; then
log_line "WARNING: could not truncate stale lock metadata: $lock_path"
fi
printf 'pid=%s
started=%s
runid=%s
' "$$" "$start_stamp" "$runid" >&"$fd"
root_lock_fd[$root]=$fd
return 0
fi
lock_owner_pid=$(sed -n 's/^pid=//p' "$root/$lock_file_name" 2>/dev/null | head -n 1) || lock_owner_pid=""
exec {fd}>&-
return 1
}
release_root_lock(){
local root=$1
local fd=${root_lock_fd[$root]:-}
if [[ -n $fd ]]; then
exec {fd}>&- || true
fi
unset "root_lock_fd[$root]"
return 0
}
release_all_root_locks(){
local root
for root in ${root_lock_fd[@]+"${!root_lock_fd[@]}"}; do
release_root_lock "$root"
done
active_roots=()
return 0
}
config_lock_acquire(){
local fd
if [[ -L $config_lock_file || ( -e $config_lock_file && ! -f $config_lock_file ) ]]; then
log_line "refuse: config lock path is a symlink or not a regular file: $config_lock_file"
return 1
fi
if ! command -v flock >/dev/null 2>&1; then
log_line "note: flock is absent; the config write is not locked against another instance"
return 0
fi
if ! exec {fd}>>"$config_lock_file"; then
log_line "cannot open the config lock file: $config_lock_file"
return 1
fi
if [[ -L $config_lock_file || ( -e $config_lock_file && ! -f $config_lock_file ) ]]; then
exec {fd}>&- 2>/dev/null || true
log_line "refuse: config lock path is a symlink or not a regular file: $config_lock_file"
return 1
fi
if ! flock -w 10 "$fd"; then
exec {fd}>&-
log_line "another instance is writing the config; waited 10s and gave up"
return 1
fi
config_lock_fd=$fd
return 0
}
config_lock_release(){
if [[ -n ${config_lock_fd:-} ]]; then
exec {config_lock_fd}>&-
config_lock_fd=""
fi
return 0
}
default_value(){
local n=$1 v
v=${default_var[$n]}
printf '%s' "${!v}"
}
default_set(){
local n=$1 val=$2 v
v=${default_var[$n]}
printf -v "$v" '%s' "$val"
}
default_marker(){
local n=$1 cur
cur=$(default_value "$n")
if [[ -n ${saved_default[$n]:-} ]]; then
if [[ ${saved_default[$n]} == "$cur" ]]; then printf '[saved default]'; else printf '[this run only]'; fi
return 0
fi
if [[ $cur == "${default_builtin[$n]}" ]]; then printf '[built-in default]'; else printf '[this run only]'; fi
}
apply_saved_defaults(){
local n
for n in "${default_order[@]}"; do
if [[ -n ${saved_default[$n]:-} ]]; then default_set "$n" "${saved_default[$n]}"; fi
done
return 0
}
remember_saved_defaults(){
local n
defaults_present=false
for n in "${default_order[@]}"; do
if [[ -n ${saved_default[$n]:-} ]]; then defaults_present=true; fi
done
return 0
}
save_default(){
local n=$1 val=$2
local prev=${saved_default[$n]:-}
default_set "$n" "$val"
saved_default[$n]=$val
if write_defaults; then
log_line "SAVED as default: $n=$val — written to the config file now; future runs start with it"
else
if [[ -n $prev ]]; then saved_default[$n]=$prev; else unset "saved_default[$n]"; fi
remember_saved_defaults
last_failed_stage=defaults
last_failed_root=""
log_line "this value is used for THIS RUN ONLY; it was NOT saved (reason above)"
fi
return 0
}
reset_all_defaults(){
local n
for n in "${default_order[@]}"; do
unset "saved_default[$n]"
default_set "$n" "${default_builtin[$n]}"
done
if write_defaults; then
defaults_present=false
log_line "all run-option defaults reset to the built-in values and saved"
else
last_failed_stage=defaults
last_failed_root=""
log_line "reset applies to THIS RUN ONLY; the config file could NOT be written (reason above)"
fi
return 0
}
write_defaults(){
local tmp line k n kept=0
if ! mkdir -p -- "$config_dir"; then
log_line "cannot create the config directory: $config_dir"
return 1
fi
if [[ -L $config_file || ( -e $config_file && ! -f $config_file ) ]]; then
log_line "refuse: config path is a symlink or not a regular file: $config_file"
return 1
fi
if ! config_lock_acquire; then
log_line "cannot lock the config file for writing: $config_lock_file"
return 1
fi
if [[ -L $config_file || ( -e $config_file && ! -f $config_file ) ]]; then
config_lock_release
log_line "refuse: config path changed to a symlink or non-regular file: $config_file"
return 1
fi
if ! tmp=$(mktemp -- "$config_dir/.config.tmp.XXXXXXXX" 2>/dev/null); then
config_lock_release
log_line "cannot create a temporary config file beside: $config_file"
return 1
fi
chmod 0600 -- "$tmp" 2>/dev/null || true
{
printf '# passiveclone configuration (machine-local state, not part of the script)
'
printf '# written by passiveclone build %s at %s
' "$build_id" "$(date '+%Y-%m-%d %H:%M:%S')"
printf '# you never need to edit this file by hand: every key is set from the menus
'
printf '# a save regenerates the whole file; comments and unknown keys are not preserved
'
printf '# routing keys are written ONLY by the directory config menu, after every directory check passes
'
printf '# default_* keys are run-option preferences, written the moment you save them
'
printf '# download_dir : root for every host not assigned to a slot
'
printf '# slotN_dir    : root for slot N (1-10)
'
printf '# slotN_hosts  : comma-separated hosts assigned to slot N
'
printf '# slotN_logdir : optional log directory for slot N (perslot mode)
'
printf '# slotN_summarydir : optional summary directory for slot N (perslot mode)
'
printf '# log_mode     : default | single | perslot
'
printf '# log_dir      : custom log directory when log_mode=single
'
printf '# summary_mode : follow-log | default | single | perslot
'
printf '# summary_dir  : custom summary base directory when summary_mode=single
'
printf '# default_<option> : true|false saved default for a run option
'
printf '# default_clone_mode : archive | standard | shallow saved clone mode
'
printf '# default_verify_cache : true|false verification cache (reuse unchanged records)
'
printf '# default_cache_expiry : indefinite | <n>d|h|m|s record age limit
'
printf '# default_cache_runs : integer reuse-count limit (0 = no limit)
'
if [[ -f $config_file && ! -L $config_file ]]; then
while IFS= read -r line || [[ -n $line ]]; do
line=$(trim_whitespace "$line")
if [[ -z $line || $line == \#* ]]; then continue; fi
if [[ $line != *=* ]]; then continue; fi
k=$(trim_whitespace "${line%%=*}")
case $k in
default_*) continue ;;
esac
printf '%s
' "$line"
kept=$((kept+1))
done < "$config_file"
fi
for n in "${default_order[@]}"; do
if [[ -n ${saved_default[$n]:-} ]]; then printf 'default_%s=%s
' "$n" "${saved_default[$n]}"; fi
done
} > "$tmp" || { rm -f -- "$tmp"; config_lock_release; log_line "cannot write the config file: $tmp"; return 1; }
if [[ -L $config_file || ( -e $config_file && ! -f $config_file ) ]]; then
rm -f -- "$tmp"
config_lock_release
log_line "refuse: config path changed to a symlink or non-regular file before install: $config_file"
return 1
fi
if ! mv -fT -- "$tmp" "$config_file"; then
rm -f -- "$tmp"
config_lock_release
log_line "cannot install the config file: $config_file"
return 1
fi
remember_saved_defaults
config_lock_release
log_line "defaults written to: $config_file (routing lines preserved verbatim: $kept)"
return 0
}
show_defaults(){
local n
blank
sep
log_plain "⚙️ SAVED RUN-OPTION DEFAULTS — what [Enter] keeps on future runs"
log_plain "  file: $config_file"
blank
for n in "${default_order[@]}"; do
printf '  %-18s %-12s %-19s %s
' "$n" "$(default_value "$n")" "$(default_marker "$n")" "${default_label[$n]}"
done
blank
log_plain "  [saved default]    this exact value is in the config file"
log_plain "  [built-in default] nothing saved for this option; the script's own value is in use"
log_plain "  [this run only]    changed for this run; it differs from the saved/built-in value"
log_plain "  Set or change one at its own prompt, using the 'and SAVE as default' options."
log_plain "  Preferences are written the moment you save them. Routing is different: it is"
log_plain "  written only after every directory check passes, because a path can fail a check."
sep
return 0
}
prompt_defaults(){
local a back=${1:-directory config}
while :; do
show_defaults
ask a "[Enter] back to $back (same as [0])
---
[1] reset ALL run-option defaults to the built-in values (and save)
---
[0] back to $back
[q] quit"
case $a in
"") return 0 ;;
0) return 0 ;;
1) reset_all_defaults ;;
*) log_line "please press Enter, 0, 1 or q" ;;
esac
done
}
normalize_host_list(){
local s=$1 out="" h
local -a hs=()
s=${s,,}
s=${s// /}
IFS=',' read -r -a hs <<< "$s"
for h in ${hs[@]+"${hs[@]}"}; do
h=$(trim_whitespace "$h")
if [[ -z $h ]]; then continue; fi
if [[ ,${out}, == *",$h,"* ]]; then continue; fi
out=${out:+$out,}$h
done
printf '%s' "$out"
}
root_for_host(){
local host=$1 i n
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
if [[ ,${slot_hosts[i]}, == *",$host,"* ]]; then
printf '%s' "${slot_dir[i]}"
return 0
fi
done
printf '%s' "$route_default_dir"
}
logdir_for_root(){
local root=$1 i n
case $log_mode in
single) printf '%s' "$log_single_dir"; return 0 ;;
perslot)
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
if [[ ${slot_dir[i]} == "$root" && -n ${slot_logdir[i]:-} ]]; then
printf '%s' "${slot_logdir[i]}"
return 0
fi
done
printf '%s' "$root"
return 0 ;;
*) printf '%s' "$root"; return 0 ;;
esac
}
summarydir_for_root(){
local root=$1 i n
case $summary_mode in
follow-log) logdir_for_root "$root"; return 0 ;;
default) printf '%s' "$root"; return 0 ;;
single) printf '%s' "$summary_single_dir"; return 0 ;;
perslot)
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
if [[ ${slot_dir[i]} == "$root" && -n ${slot_summarydir[i]:-} ]]; then
printf '%s' "${slot_summarydir[i]}"
return 0
fi
done
printf '%s' "$root"
return 0 ;;
*) printf '%s' "$root"; return 0 ;;
esac
}
summary_routing_label(){
case $summary_mode in
follow-log) printf 'follow-log (summary follows the log destinations; legacy behaviour)' ;;
default) printf 'default (each download root keeps its own .summary)' ;;
single) printf 'single (%s/.summary)' "$(display_path "$summary_single_dir")" ;;
perslot) printf 'perslot (per-slot summary directories where set; otherwise the root)' ;;
*) printf '%s' "$summary_mode" ;;
esac
return 0
}
remember_saved_routing(){
local i n
config_present=true
saved_download_dir=$route_default_dir
saved_slot_dir=(); saved_slot_hosts=(); saved_slot_logdir=(); saved_slot_summarydir=()
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
saved_slot_dir+=("${slot_dir[i]}")
saved_slot_hosts+=("${slot_hosts[i]}")
saved_slot_logdir+=("${slot_logdir[i]:-}")
saved_slot_summarydir+=("${slot_summarydir[i]:-}")
done
saved_log_mode=$log_mode
saved_log_single_dir=$log_single_dir
saved_summary_mode=$summary_mode
saved_summary_single_dir=$summary_single_dir
return 0
}
slot_saved(){
local d=$1 h=$2 ld=$3 sd=${4:-} i n
n=${#saved_slot_dir[@]}
for (( i=0; i<n; i++ )); do
if [[ ${saved_slot_dir[i]} == "$d" && ${saved_slot_hosts[i]} == "$h" && ${saved_slot_logdir[i]:-} == "$ld" && ${saved_slot_summarydir[i]:-} == "$sd" ]]; then
return 0
fi
done
return 1
}
routing_marker(){
local cur=$1 saved=$2
if [[ -n $saved && $cur == "$saved" ]]; then printf '[saved]'; return 0; fi
if [[ $routing_dirty == true ]]; then printf '[NOT SAVED]'; return 0; fi
if [[ -z $saved ]]; then printf '[built-in default]'; return 0; fi
printf '[NOT SAVED]'
}
write_config(){
local tmp i n
if ! mkdir -p -- "$config_dir"; then
log_line "cannot create the config directory: $config_dir"
return 1
fi
if [[ -L $config_file || ( -e $config_file && ! -f $config_file ) ]]; then
log_line "refuse: config path is a symlink or not a regular file: $config_file"
return 1
fi
if ! config_lock_acquire; then
log_line "cannot lock the config file for writing: $config_lock_file"
return 1
fi
if [[ -L $config_file || ( -e $config_file && ! -f $config_file ) ]]; then
config_lock_release
log_line "refuse: config path changed to a symlink or non-regular file: $config_file"
return 1
fi
if ! tmp=$(mktemp -- "$config_dir/.config.tmp.XXXXXXXX" 2>/dev/null); then
config_lock_release
log_line "cannot create a temporary config file beside: $config_file"
return 1
fi
chmod 0600 -- "$tmp" 2>/dev/null || true
{
printf '# passiveclone configuration (machine-local state, not part of the script)
'
printf '# written by passiveclone build %s at %s
' "$build_id" "$(date '+%Y-%m-%d %H:%M:%S')"
printf '# you never need to edit this file by hand: every key is set from the menus
'
printf '# a save regenerates the whole file; comments and unknown keys are not preserved
'
printf '# routing keys are written ONLY by the directory config menu, after every directory check passes
'
printf '# default_* keys are run-option preferences, written the moment you save them
'
printf '# download_dir : root for every host not assigned to a slot
'
printf '# slotN_dir    : root for slot N (1-10)
'
printf '# slotN_hosts  : comma-separated hosts assigned to slot N
'
printf '# slotN_logdir : optional log directory for slot N (perslot mode)
'
printf '# slotN_summarydir : optional summary directory for slot N (perslot mode)
'
printf '# log_mode     : default | single | perslot
'
printf '# log_dir      : custom log directory when log_mode=single
'
printf '# summary_mode : follow-log | default | single | perslot
'
printf '# summary_dir  : custom summary base directory when summary_mode=single
'
printf '# default_<option> : true|false saved default for a run option
'
printf '# default_clone_mode : archive | standard | shallow saved clone mode
'
printf '# default_verify_cache : true|false verification cache (reuse unchanged records)
'
printf '# default_cache_expiry : indefinite | <n>d|h|m|s record age limit
'
printf '# default_cache_runs : integer reuse-count limit (0 = no limit)
'
printf 'download_dir=%s
' "$route_default_dir"
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
printf 'slot%d_dir=%s
' "$((i+1))" "${slot_dir[i]}"
printf 'slot%d_hosts=%s
' "$((i+1))" "${slot_hosts[i]}"
if [[ -n ${slot_logdir[i]:-} ]]; then printf 'slot%d_logdir=%s
' "$((i+1))" "${slot_logdir[i]}"; fi
done
printf 'log_mode=%s
' "$log_mode"
if [[ -n $log_single_dir ]]; then printf 'log_dir=%s
' "$log_single_dir"; fi
printf 'summary_mode=%s
' "$summary_mode"
if [[ -n $summary_single_dir ]]; then printf 'summary_dir=%s
' "$summary_single_dir"; fi
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
if [[ -n ${slot_summarydir[i]:-} ]]; then printf 'slot%d_summarydir=%s
' "$((i+1))" "${slot_summarydir[i]}"; fi
done
for i in "${default_order[@]}"; do
if [[ -n ${saved_default[$i]:-} ]]; then printf 'default_%s=%s
' "$i" "${saved_default[$i]}"; fi
done
} > "$tmp" || { rm -f -- "$tmp"; config_lock_release; log_line "cannot write the config file: $tmp"; return 1; }
if [[ -L $config_file || ( -e $config_file && ! -f $config_file ) ]]; then
rm -f -- "$tmp"
config_lock_release
log_line "refuse: config path changed to a symlink or non-regular file before install: $config_file"
return 1
fi
if ! mv -fT -- "$tmp" "$config_file"; then
rm -f -- "$tmp"
config_lock_release
log_line "cannot install the config file: $config_file"
return 1
fi
remember_saved_routing
config_lock_release
log_line "saved routing: default=$route_default_dir | slots=${#slot_dir[@]} | log_mode=$log_mode | summary_mode=$summary_mode"
log_line "config file: $config_file"
return 0
}
load_config(){
saved_download_dir=""
route_default_dir=""
slot_dir=(); slot_hosts=(); slot_logdir=(); slot_summarydir=()
log_mode=default
log_single_dir=""
summary_mode=follow-log
summary_single_dir=""
config_present=false
saved_slot_dir=(); saved_slot_hosts=(); saved_slot_logdir=(); saved_slot_summarydir=()
saved_log_mode=default
saved_log_single_dir=""
saved_summary_mode=follow-log
saved_summary_single_dir=""
saved_default=()
defaults_present=false
if [[ ! -f $config_file ]]; then
log_line "config: none yet ($config_file); using the built-in defaults"
route_default_dir=$builtin_download_dir
return 0
fi
local line k v k2 idx dropped_c=0 dropped_k=0
declare -A sd=() sh=() sl=() ss=()
while IFS= read -r line || [[ -n $line ]]; do
line=$(trim_whitespace "$line")
if [[ -z $line ]]; then continue; fi
if [[ $line == \#* ]]; then dropped_c=$((dropped_c+1)); continue; fi
if [[ $line != *=* ]]; then continue; fi
k=$(trim_whitespace "${line%%=*}")
v=$(trim_whitespace "${line#*=}")
v=${v%\"}; v=${v#\"}
v=${v/#\~/$HOME}
case $k in
download_dir) saved_download_dir=$v ;;
log_mode) case $v in default|single|perslot) log_mode=$v ;; *) log_line "config: ignoring bad log_mode '$v'" ;; esac ;;
log_dir) log_single_dir=$v ;;
summary_mode) case $v in follow-log|default|single|perslot) summary_mode=$v ;; *) log_line "config: ignoring bad summary_mode '$v' (expected follow-log|default|single|perslot); follow-log is used" ;; esac ;;
summary_dir) summary_single_dir=$v ;;
slot*_dir) idx=${k#slot}; idx=${idx%_dir}; if is_number "$idx" && [[ $idx -ge 1 && $idx -le 10 ]]; then sd[$idx]=$v; fi ;;
slot*_hosts) idx=${k#slot}; idx=${idx%_hosts}; if is_number "$idx" && [[ $idx -ge 1 && $idx -le 10 ]]; then sh[$idx]=$(normalize_host_list "$v"); fi ;;
slot*_logdir) idx=${k#slot}; idx=${idx%_logdir}; if is_number "$idx" && [[ $idx -ge 1 && $idx -le 10 ]]; then sl[$idx]=$v; fi ;;
slot*_summarydir) idx=${k#slot}; idx=${idx%_summarydir}; if is_number "$idx" && [[ $idx -ge 1 && $idx -le 10 ]]; then ss[$idx]=$v; fi ;;
default_*)
k2=${k#default_}
case $k2 in
clone_mode)
case $v in
archive|standard|shallow) saved_default[$k2]=$v ;;
*) log_line "config: ignoring bad default_clone_mode '$v' (expected archive|standard|shallow); the built-in default is used" ;;
esac ;;
verify_cache)
case $v in
true|false) saved_default[$k2]=$v ;;
*) log_line "config: ignoring bad default_verify_cache '$v' (expected true|false); the built-in default is used" ;;
esac ;;
cache_expiry)
if [[ $v == "indefinite" ]] || cache_duration_valid "$v"; then
saved_default[$k2]=$v
else
log_line "config: ignoring bad default_cache_expiry '$v' (expected indefinite or <n>d|h|m|s); the built-in default is used"
fi ;;
cache_runs)
if is_number "$v"; then
saved_default[$k2]=$v
else
log_line "config: ignoring bad default_cache_runs '$v' (expected a non-negative integer, 0 = no limit); the built-in default is used"
fi ;;
fsck|lfs_fsck|submodule_fsck|remote_head|submodules|hf_pr_refs|github_pull_refs|gitlab_mr_refs|exit_after_batch|worktree_hash)
case $v in
true|false) saved_default[$k2]=$v ;;
*) log_line "config: ignoring bad default_$k2 '$v' (expected true|false); the built-in default is used" ;;
esac ;;
*) dropped_k=$((dropped_k+1)); log_line "config: ignoring unknown key '$k' (whitelist-parsed, never sourced)" ;;
esac ;;
*) dropped_k=$((dropped_k+1)); log_line "config: ignoring unknown key '$k' (whitelist-parsed, never sourced)" ;;
esac
done < "$config_file"
if [[ -n $saved_download_dir && $saved_download_dir != /* ]]; then
log_line "config: saved download_dir is not absolute; ignoring it"
saved_download_dir=""
fi
route_default_dir=${saved_download_dir:-$builtin_download_dir}
local i
for i in $(seq 1 10); do
if [[ -n ${sd[$i]:-} && -n ${sh[$i]:-} ]]; then
slot_dir+=("${sd[$i]}")
slot_hosts+=("${sh[$i]}")
slot_logdir+=("${sl[$i]:-}")
slot_summarydir+=("${ss[$i]:-}")
fi
done
normalize_routing
remember_saved_routing
apply_saved_defaults
remember_saved_defaults
log_line "config: saved default = $route_default_dir | slots=${#slot_dir[@]} | log_mode=$log_mode | summary_mode=$summary_mode"
if [[ $defaults_present == true ]]; then
log_line "config: saved run-option defaults applied (asked every run; Enter keeps them)"
for i in "${default_order[@]}"; do
if [[ -n ${saved_default[$i]:-} ]]; then log_line "  default_$i=${saved_default[$i]}"; fi
done
else
log_line "config: no saved run-option defaults; every option starts at its built-in value"
fi
if [[ $dropped_k -gt 0 ]]; then
log_line "note: $dropped_k unknown key(s) are ignored; a routing save regenerates the file without them (a defaults-only save copies them verbatim)"
fi
if [[ $dropped_c -gt 0 ]]; then
log_line "note: $dropped_c comment line(s) are ignored, and a save will NOT preserve them (the file is regenerated)"
fi
return 0
}
print_banner(){
log_section "🚀 passiveclone — prompt-only full-history git cloner"
log_line "build: $build_id | runid: $runid | started: $start_stamp"
log_plain "Guarantees are per clone mode: archive = full history + all refs + real bytes; standard = stock git clone; shallow = latest commit only."
log_plain "Fail closed: unknown is never success; a skipped check is SKIPPED, never verified."
log_plain "Verification cache: a reused record is CACHED VERIFICATION, never a fresh proof."
log_plain "Verdicts: OK / BAD / NETWORK-SKIP / UNKNOWN. Your list files are read-only."
log_plain "Every prompt accepts [q] to quit gracefully; the log and summary are always saved."
log_plain "Routing changes are saved only when you confirm them; quitting with unsaved changes asks first."
log_plain "Run-option defaults are saved the moment you choose an 'and SAVE as default' option."
log_line "log (temporary until you choose a download directory): $log_file"
}
require_tty(){
if [[ ! -t 0 || ! -t 3 ]]; then
log_line "FATAL: passiveclone is prompt-only and needs an interactive terminal"
log_line "cron, pipes and other non-interactive use are refused by design (no read will ever block)"
finish 3
fi
}
print_hosts_panel(){
log_section "🌐 SUPPORTED HOSTS"
tbl_rule "20,7,11,40"
hrow "HOST" "CLONE" "CREATOR" "NOTES"
tbl_rule "20,7,11,40"
hrow "github.com" "yes" "yes" "LFS; PR refs ON by default"
hrow "huggingface.co" "yes" "yes" "LFS + Xet + snapshot fallback; PR refs on"
hrow "gitlab.com" "yes" "yes" "MR refs ON by default"
hrow "codeberg.org" "yes" "yes" "Gitea/Forgejo API shape"
hrow "bitbucket.org" "yes" "yes" "cursor pagination"
hrow "modelscope.cn / .ai" "yes" "UNSUPPORTED" "browser URL != git URL; LFS, no Xet"
hrow "self-hosted/custom" "yes" "if API" "Gitea/Forgejo/GitLab shapes"
hrow "any other git host" "yes" "if API" "generic http(s) clone pipeline"
hrow "npmjs.com" "PLANNED" "PLANNED" "parked: package routes come later"
hrow "pypi.org" "PLANNED" "PLANNED" "parked: package routes come later"
tbl_rule "20,7,11,40"
log_plain "self-hosted: export SELF_HOSTED_DOMAIN / SELF_HOSTED_TYPE (gitea|forgejo|gitlab) / SELF_HOSTED_TOKEN"
log_plain "private repos: log in outside passiveclone first (gh auth login, uvx hf auth login) or export host tokens"
}
check_tools(){
local -a missing=()
local t
log_section "🧰 TOOL CHECK"
log_plain "Cloner tools are mandatory. Verification needs no extra install: fsck ships inside git,"
log_plain "and lfs fsck ships inside git-lfs. Each verification check is a per-run choice, not an install."
blank
tbl_rule "14,9,52"
trow "TOOL" "STATUS" "VERSION / DETAIL"
tbl_rule "14,9,52"
if command -v git >/dev/null 2>&1; then
trow "git" "OK" "$(clip "$(git --version 2>/dev/null | head -n 1)" 52)"
else
trow "git" "MISSING" "required for everything"
missing+=("git")
fi
if command -v git >/dev/null 2>&1 && git lfs version >/dev/null 2>&1; then
have_git_lfs=true
trow "git-lfs" "OK" "$(clip "$(git lfs version 2>/dev/null | head -n 1)" 52)"
else
trow "git-lfs" "MISSING" "required: LFS bytes + lfs fsck"
missing+=("git-lfs")
fi
if command -v git-xet >/dev/null 2>&1 || { command -v git >/dev/null 2>&1 && git xet version >/dev/null 2>&1; }; then
have_git_xet=true
trow "git-xet" "OK" "$(clip "$(git-xet --version 2>/dev/null | head -n 1 || git xet version 2>/dev/null | head -n 1)" 52)"
else
trow "git-xet" "MISSING" "required: Hugging Face Xet repos"
missing+=("git-xet")
fi
if command -v hf >/dev/null 2>&1; then
have_hf_route=true; hf_route_name=hf
elif command -v huggingface-cli >/dev/null 2>&1; then
have_hf_route=true; hf_route_name=huggingface-cli
elif command -v uvx >/dev/null 2>&1; then
have_hf_route=true; hf_route_name="uvx hf"
elif command -v python3 >/dev/null 2>&1 && python3 -I -c 'import huggingface_hub' >/dev/null 2>&1; then
have_hf_route=true; hf_route_name="python3 huggingface_hub"
fi
if [[ $have_hf_route == true ]]; then
trow "HF download" "OK" "$(clip "route: $hf_route_name (snapshot fallback)" 52)"
else
trow "HF download" "MISSING" "need hf / huggingface-cli / uvx / python3+hub"
missing+=("hf-route")
fi
if command -v curl >/dev/null 2>&1; then
have_curl=true
trow "curl" "OK" "$(clip "$(curl --version 2>/dev/null | head -n 1)" 52)"
else
trow "curl" "missing" "optional if python3 is present"
fi
if command -v python3 >/dev/null 2>&1; then
have_python3=true
trow "python3" "OK" "$(clip "$(python3 --version 2>&1 | head -n 1)" 52)"
else
trow "python3" "missing" "optional if curl is present"
fi
if [[ $have_curl != true && $have_python3 != true ]]; then
trow "creator list" "MISSING" "need curl OR python3 for API listing"
missing+=("curl-or-python3")
fi
for t in realpath df du stat flock; do
if command -v "$t" >/dev/null 2>&1; then
trow "$t" "OK" "path guards / disk overview / sizes / drive labels / concurrency lock"
else
trow "$t" "missing" "optional; some overview cells will say unknown"
fi
done
if command -v cksum >/dev/null 2>&1; then
have_cksum=true
trow "cksum" "OK" "verification cache fingerprints (reuse of unchanged records)"
else
trow "cksum" "missing" "optional; no fingerprints possible, every check runs fresh"
fi
have_sha256=false
sha256_tool=""
if command -v sha256sum >/dev/null 2>&1; then
have_sha256=true; sha256_tool=sha256sum
elif command -v shasum >/dev/null 2>&1; then
have_sha256=true; sha256_tool=shasum
elif command -v openssl >/dev/null 2>&1; then
have_sha256=true; sha256_tool=openssl
elif [[ $have_python3 == true ]]; then
have_sha256=true; sha256_tool=python3
fi
if [[ $have_sha256 == true ]]; then
trow "sha256" "OK" "worktree hash tier / HF stale-payload proof ($sha256_tool)"
else
trow "sha256" "missing" "optional; worktree hash tier reports UNKNOWN and HF stale-payload refresh still runs"
fi
tbl_rule "14,9,52"
if [[ ${#missing[@]} -gt 0 ]]; then
blank
log_line "❌ REFUSE: mandatory cloner tools missing: ${missing[*]}"
log_plain "  git      : apt install git | dnf install git | pacman -S git"
log_plain "  git-lfs  : install the git-lfs package, then: git lfs install --skip-repo"
log_plain "  git-xet  : install the git-xet package (see HF docs), then: git xet install"
log_plain "  HF route : install uv (provides uvx), or: python3 -m pip install -U huggingface_hub"
log_plain "  listing  : install curl or python3"
log_line "nothing was downloaded; install the tools above and rerun passiveclone"
return 1
fi
blank
log_line "tool check is side-effect-free: LFS/Xet filters are registered per repository, never in global git config"
export GIT_TERMINAL_PROMPT=0
export GIT_ASKPASS=echo
unset SSH_ASKPASS 2>/dev/null || true
export HF_HUB_DISABLE_TELEMETRY=1
log_line "✅ all cloner tools present: every supported git host is READY"
return 0
}
sha256_file(){
local f=$1 out=""
if [[ $have_sha256 != true || -z $sha256_tool ]]; then return 1; fi
if [[ ! -f $f || ! -r $f ]]; then return 1; fi
case $sha256_tool in
sha256sum) out=$(sha256sum -- "$f" 2>/dev/null | awk '{print $1}') || return 1 ;;
shasum) out=$(shasum -a 256 -- "$f" 2>/dev/null | awk '{print $1}') || return 1 ;;
openssl) out=$(openssl dgst -sha256 -- "$f" 2>/dev/null | awk '{print $NF}') || return 1 ;;
python3) out=$(python3 -I -c 'import hashlib,sys
h=hashlib.sha256()
with open(sys.argv[1],"rb") as fh:
 for chunk in iter(lambda: fh.read(1048576), b""):
  h.update(chunk)
print(h.hexdigest())' "$f" 2>/dev/null) || return 1 ;;
*) return 1 ;;
esac
out=${out,,}
if [[ ! $out =~ ^[0-9a-f]{64}$ ]]; then return 1; fi
printf '%s' "$out"
return 0
}
print_dirs_panel(){
local cand=${route_default_dir:-$builtin_download_dir}
local free="" i n cstat dstat
log_section "📁 DIRECTORIES"
tbl_rule "24,58"
drow "WHAT" "WHERE"
tbl_rule "24,58"
drow "script location" "$(clip "$script_dir" 58)"
drow "build identity" "$(clip "$build_id" 58)"
drow "built-in default" "$(clip "$builtin_download_dir" 58)"
drow "default download root" "$(clip "$cand" 58)"
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
drow "  slot $((i+1)) hosts" "$(clip "${slot_hosts[i]}" 58)"
drow "  slot $((i+1)) dir" "$(clip "${slot_dir[i]}" 58)"
done
drow "log mode" "$log_mode"
drow "config file" "$(clip "$config_file" 58)"
if [[ $config_present == true ]]; then
cstat="exists; routing below was read from it"
else
cstat="no saved routing yet; built-in default in use"
fi
drow "  config status" "$(clip "$cstat" 58)"
if [[ $defaults_present == true ]]; then
dstat="saved; run options start from them"
else
dstat="none saved; every run option starts built-in"
fi
drow "  run-option defaults" "$(clip "$dstat" 58)"
drow "  archives" "$(clip "$cand/repo/[<category>/]<host>/<owner>/<repo>/" 58)"
drow "  log" "$(clip "$cand/.log/passiveclone-$runid.log" 58)"
drow "  summary" "$(clip "$cand/.summary/summary-$runid.txt" 58)"
drow "  verification record" "$(clip "<repo>/.git/$cache_record_name (inside each repo)" 58)"
if [[ -d $cand ]]; then
free=$(df -BG --output=avail -- "$cand" 2>/dev/null | tail -n 1 | tr -dc '0-9') || free=""
if [[ -n $free ]]; then
drow "  free space" "${free} GB"
else
drow "  free space" "unknown (df could not read it)"
fi
drow "  status" "$(download_dir_state "$cand")"
else
drow "  free space" "unknown (directory does not exist yet)"
drow "  status" "missing (created only after validation)"
fi
tbl_rule "24,58"
log_plain "Nothing is created until you confirm routing at the next prompt."
log_plain "The config file is machine-local state: it is never part of the script and never shared."
}
declare -a known_hosts=(github.com huggingface.co gitlab.com codeberg.org bitbucket.org modelscope.cn)
display_path(){
local p=$1
if [[ $p == "$HOME" ]]; then printf '~'; return 0; fi
if [[ $p == "$HOME"/* ]]; then printf '~/%s' "${p#"$HOME"/}"; return 0; fi
printf '%s' "$p"
}
routing_mode(){
local i n
n=${#slot_dir[@]}
if [[ $n -eq 0 ]]; then printf '1'; return 0; fi
for (( i=0; i<n; i++ )); do
if [[ ${slot_hosts[i]} == *,* ]]; then printf '3'; return 0; fi
done
printf '2'
}
active_tag(){
if [[ $(routing_mode) == "$1" ]]; then printf ' (active)'; fi
}
show_routing(){
local i n mark smark lmark savedlog="" savedsum=""
blank
sep_double
log_plain "📁 DIRECTORY CONFIG — which directory each host downloads into"
sep
if [[ $routing_session_only == true ]]; then
mark="[this run only]"
else
mark=$(routing_marker "$route_default_dir" "$saved_download_dir")
fi
log_plain "  default (all unassigned hosts): $(display_path "$route_default_dir")   $mark"
n=${#slot_dir[@]}
if [[ $n -eq 0 ]]; then
log_plain "  host slots: none (every host uses the default)"
else
for (( i=0; i<n; i++ )); do
if [[ $config_present == true ]] && slot_saved "${slot_dir[i]}" "${slot_hosts[i]}" "${slot_logdir[i]:-}" "${slot_summarydir[i]:-}"; then
smark="[saved]"
else
smark="[NOT SAVED]"
fi
log_plain "  slot $((i+1)): [${slot_hosts[i]}] -> $(display_path "${slot_dir[i]}")   $smark"
if [[ -n ${slot_logdir[i]:-} ]]; then
log_plain "             log dir: $(display_path "${slot_logdir[i]}")"
fi
if [[ -n ${slot_summarydir[i]:-} ]]; then
log_plain "             summary dir: $(display_path "${slot_summarydir[i]}")"
fi
done
fi
if [[ $config_present == true ]]; then savedlog="$saved_log_mode|$saved_log_single_dir"; fi
lmark=$(routing_marker "$log_mode|$log_single_dir" "$savedlog")
log_plain "  log mode: $log_mode   $lmark"
if [[ $config_present == true ]]; then savedsum="$saved_summary_mode|$saved_summary_single_dir"; fi
smark=$(routing_marker "$summary_mode|$summary_single_dir" "$savedsum")
log_plain "  summary mode: $summary_mode   $smark"
log_plain "    summary routing: $(summary_routing_label)"
if [[ $defaults_present == true ]]; then
log_plain "  run-option defaults: saved (see [9])"
else
log_plain "  run-option defaults: none saved (see [9])"
fi
if [[ -f $config_file ]]; then
log_plain "  saved in: $config_file"
else
log_plain "  no config file yet; it will be created at: $config_file"
fi
if [[ $routing_dirty == true ]]; then
log_plain "  ⚠️ UNAPPLIED CHANGES: written ONLY when you press [Enter] here and every check passes."
else
log_plain "  directory changes are written ONLY when you press [Enter] here and every check passes."
fi
log_plain "  archives: <root>/repo/[<category>/]<host>/<owner>/<repo>/"
}

show_config_file(){
local n=0 line
blank
sep
log_plain "📄 SAVED CONFIGURATION — machine-local state, never part of the script"
log_plain "  file: $config_file"
blank
if [[ ! -f $config_file ]]; then
log_plain "  there is NO config file yet: nothing has been saved on this machine."
log_plain "  routing is written when you press [Enter] at directory config and every check passes."
log_plain "  a run-option default is written the moment you choose 'and SAVE as default'."
log_plain "  until then passiveclone uses the built-in default: $builtin_download_dir"
else
while IFS= read -r line || [[ -n $line ]]; do
n=$((n+1))
printf '%4d  %s
' "$n" "$line"
done < "$config_file"
blank
log_plain "  keys: download_dir = root for unassigned hosts"
log_plain "        slotN_dir / slotN_hosts / slotN_logdir / slotN_summarydir = routing slot N (1-10)"
log_plain "        log_mode = default | single | perslot   |   log_dir = custom log dir (single mode)"
log_plain "        summary_mode = follow-log | default | single | perslot   |   summary_dir = custom summary dir (single mode)"
log_plain "        default_<option> = true|false saved run-option default (see [9] for the list)"
log_plain "        default_clone_mode = archive | standard | shallow saved clone mode (see [8] at the main menu)"
log_plain "        default_verify_cache = true|false verification cache: reuse an unchanged record (see verification checks [7])"
log_plain "        default_cache_expiry = indefinite | <n>d|h|m|s how old a record may be and still be reused"
log_plain "        default_cache_runs = integer how many times one record may be reused (0 = no limit)"
log_plain "  a routing save regenerates the whole file: comments and unknown keys are not preserved."
log_plain "  a defaults save copies the routing lines verbatim; it never writes an unvalidated path."
fi
blank
log_plain "  You never need to edit or delete this file by hand: everything is set from the menus,"
log_plain "  download directory [5] resets download directories, log directory [4] resets the log location, summary directory [3] resets summary routing, and [9] here resets run-option defaults. This file belongs to THIS machine"
log_plain "  and THIS user; nobody who downloads passiveclone ever sees your paths."
sep
return 0
}
explain_last_failure(){
blank
sep
log_plain "🔎 WHY THE LAST DIRECTORY CHECK FAILED"
log_plain "  how to use this: press [Enter] at directory config to run the checks. When one fails,"
log_plain "  the failing stage and root are recorded here. Fix the cause (mount the drive, choose"
log_plain "  another directory, wait for the other instance), then read this again: for a refused"
log_plain "  path it re-runs the SAME checks live and tells you whether it passes now. It creates"
log_plain "  nothing. It covers directory checks and config writes only — a failed download is"
log_plain "  explained in the summary report, not here."
blank
if [[ -z $last_failed_stage ]]; then
log_plain "  no failure has been recorded in this run yet."
sep
return 0
fi
log_plain "  stage : $last_failed_stage"
log_plain "  root  : ${last_failed_root:-<not a directory check>}"
blank
case $last_failed_stage in
validate)
log_plain "  re-running the SAME checks now (read-only: this creates nothing):"
blank
if validate_download_dir "$last_failed_root"; then
blank
log_plain "  ✅ this root PASSES now. Press [Enter] at directory config to use it."
else
blank
log_plain "  ❌ still refused; the reason is printed above."
log_plain "     unmounted drive: mount it first — passiveclone never creates a mount point."
log_plain "     wrong directory: directory config [1] download directory, then [1] or [2] to choose"
log_plain "     another path, or [5] there to reset to the built-in default."
fi ;;
layout)
log_plain "  the directory passed the checks but its layout could not be created."
log_plain "  check free space, permissions, and that the drive is still mounted." ;;
lock)
log_plain "  another passiveclone instance owns this root; the first run is never interrupted."
log_plain "  wait for it, or route this run somewhere else at download directory [1] or [3]." ;;
logdir)
log_plain "  a log directory failed the same path checks, or the log could not be placed."
log_plain "  change it at directory config [2] log directory, or change the download root." ;;
summarydir)
log_plain "  a summary directory failed the same path checks, or the summary could not be placed."
log_plain "  change it at directory config [3] summary directory, or change the download root." ;;
config)
log_plain "  the routing worked, but the config file could not be written: $config_file"
log_plain "  check that this directory exists and is writable by you: $config_dir" ;;
defaults)
log_plain "  a run-option default could not be written: $config_file"
log_plain "  the value is used for THIS RUN ONLY. Check that this directory is writable: $config_dir" ;;
*)
log_plain "  no detailed stage recorded; press [Enter] at directory config to run the checks again." ;;
esac
sep
return 0
}
prompt_log_dirs(){
local a p k d ld savedlog lmark
local -a roots=()
declare -A seenld=()
while :; do
blank
sep
log_plain "📝 LOG DIRECTORY — where the verbose log is written"
log_plain "  default : .log inside each download root (every root self-describing)"
log_plain "  single  : one custom directory holds the whole run's log"
log_plain "  perslot : each host slot may name its own log directory (set it at download directory [3])"
log_plain "  The full log is mirrored identically to every destination (verbose-from-line-one kept)."
log_plain "  Summary routing is configured separately at directory config [3] summary directory."
savedlog=""
if [[ $config_present == true ]]; then savedlog="$saved_log_mode|$saved_log_single_dir"; fi
lmark=$(routing_marker "$log_mode|$log_single_dir" "$savedlog")
log_plain "  current mode: $log_mode   $lmark"
log_plain "  destinations for the routing as it stands right now:"
mapfile -t roots < <(unique_roots)
for d in "${roots[@]}"; do
ld=$(logdir_for_root "$d")
if [[ -z ${seenld[$ld]:-} ]]; then
seenld[$ld]=1
log_plain "    $(display_path "$ld")/.log"
fi
done
log_plain "  SAVE TIMING: a change here is checked, built and SAVED only when you press [Enter]."
ask a "[Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
---
[1] default  (log inside each download root)
[2] single   (one custom directory holds this run's log)
[3] perslot  (each host slot may name its own log directory)
[4] reset log location to <root>/.log
---
[0] back to directory config
[q] quit"
case $a in
"") if apply_from_menu; then return 0; fi ;;
0) return 0 ;;
1) log_mode=default; routing_dirty=true; routing_session_only=false ;;
2)
ask p "Custom log directory (absolute path, ~ expanded):"
p=${p/#\~/$HOME}
if [[ -z $p ]]; then log_line "empty path; log mode unchanged"; continue; fi
log_single_dir=$p; log_mode=single; routing_dirty=true; routing_session_only=false ;;
3) log_mode=perslot; routing_dirty=true; routing_session_only=false
log_line "perslot: set a log dir per slot at download directory [3] custom host slots (Enter in a slot keeps it inside the root)" ;;
4)
log_mode=default; log_single_dir=""
for k in ${slot_logdir[@]+"${!slot_logdir[@]}"}; do slot_logdir[k]=""; done
routing_dirty=true; routing_session_only=false
log_line "log routing reset: every root keeps its log inside itself" ;;
*) log_line "please press Enter, or type 0, 1, 2, 3, 4 or q"; continue ;;
esac
log_line "log mode this run: $log_mode"
pending_notice
done
}
prompt_summary_dirs(){
local a p k d sd savedsum smark
local -a roots=()
declare -A seensd=()
while :; do
blank
sep
log_plain "🧾 SUMMARY DIRECTORY — where the summary report is written"
log_plain "  follow-log : summary follows the log destinations (legacy default; mixed with log routing)"
log_plain "  default    : .summary inside each download root (independent of log routing)"
log_plain "  single     : one custom directory holds the run's summaries"
log_plain "  perslot    : each host slot may name its own summary directory (set it at download directory [3])"
log_plain "  Summaries are mirrored identically to every summary destination."
savedsum=""
if [[ $config_present == true ]]; then savedsum="$saved_summary_mode|$saved_summary_single_dir"; fi
smark=$(routing_marker "$summary_mode|$summary_single_dir" "$savedsum")
log_plain "  current mode: $summary_mode   $smark"
log_plain "  summary destinations for the routing as it stands right now:"
mapfile -t roots < <(unique_roots)
for d in "${roots[@]}"; do
sd=$(summarydir_for_root "$d")
if [[ -z ${seensd[$sd]:-} ]]; then
seensd[$sd]=1
log_plain "    $(display_path "$sd")/.summary"
fi
done
log_plain "  SAVE TIMING: a change here is checked, built and SAVED only when you press [Enter]."
ask a "[Enter] apply this directory config (check, build, lock, place summaries, SAVE if changed)
---
[1] follow-log  (summary follows log routing; legacy behaviour)
[2] default     (summary inside each download root, independent of log routing)
[3] single      (one custom directory holds this run's summaries)
[4] perslot     (each host slot may name its own summary directory)
[5] reset summary routing to follow-log (legacy default)
---
[0] back to directory config
[q] quit"
case $a in
"") if apply_from_menu; then return 0; fi ;;
0) return 0 ;;
1) summary_mode=follow-log; routing_dirty=true; routing_session_only=false ;;
2) summary_mode=default; routing_dirty=true; routing_session_only=false ;;
3)
ask p "Custom summary directory (absolute path, ~ expanded):"
p=${p/#\~/$HOME}
if [[ -z $p ]]; then log_line "empty path; summary mode unchanged"; continue; fi
summary_single_dir=$p; summary_mode=single; routing_dirty=true; routing_session_only=false ;;
4) summary_mode=perslot; routing_dirty=true; routing_session_only=false
log_line "perslot: set a summary dir per slot at download directory [3] custom host slots (Enter in a slot keeps it inside the root)" ;;
5)
summary_mode=follow-log; summary_single_dir=""
for k in ${slot_summarydir[@]+"${!slot_summarydir[@]}"}; do slot_summarydir[k]=""; done
routing_dirty=true; routing_session_only=false
log_line "summary routing reset: summaries follow the log destinations again (legacy default)" ;;
*) log_line "please press Enter, or type 0, 1, 2, 3, 4, 5 or q"; continue ;;
esac
log_line "summary mode this run: $summary_mode"
pending_notice
done
}

prompt_custom_slots(){
local a p h idx i n conflict hh i2
local -a host_parts=()
while :; do
blank
sep
log_plain "🎰 CUSTOM HOST SLOTS (up to 10) — group one or more hosts into one directory"
n=${#slot_dir[@]}
if [[ $n -eq 0 ]]; then log_plain "  no slots yet"; else
for (( i=0; i<n; i++ )); do log_plain "  slot $((i+1)): [${slot_hosts[i]}] -> $(display_path "${slot_dir[i]}")${slot_summarydir[i]:+ | summary $(display_path "${slot_summarydir[i]}")}"; done
fi
log_plain "  a host may sit in only one slot: the first matching slot always wins"
log_plain "  hosts are lowercased and trimmed; a host already routed elsewhere is refused, naming that slot"
log_plain "  SAVE TIMING: a slot changed here is checked, built and SAVED only when you press [Enter]."
ask a "[Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
---
[1] add a slot
[2] remove a slot
[3] set a slot's log directory
[4] set a slot's summary directory
---
[0] back to download directory
[q] quit"
case $a in
"") if apply_from_menu; then return 0; fi ;;
0) return 0 ;;
1)
if [[ $n -ge 10 ]]; then log_line "maximum of 10 slots reached"; continue; fi
ask p "Directory for this slot (absolute path, ~ expanded):"
p=${p/#\~/$HOME}
if [[ -z $p ]]; then log_line "empty path; slot not added"; continue; fi
ask h "Hosts for this slot (comma-separated, e.g. huggingface.co,modelscope.cn):"
h=$(normalize_host_list "$h")
if [[ -z $h ]]; then log_line "no hosts given; slot not added"; continue; fi
conflict=""
IFS=',' read -r -a host_parts <<< "$h"
for hh in ${host_parts[@]+"${host_parts[@]}"}; do
for (( i2=0; i2<n; i2++ )); do
if [[ ,${slot_hosts[i2]}, == *",$hh,"* ]]; then conflict+="slot $((i2+1)):$hh "; fi
done
done
if [[ -n $conflict ]]; then
log_line "refuse: host already routed elsewhere (first matching slot wins): $conflict"
log_line "remove it from that slot first, then add it here"
continue
fi
slot_dir+=("$p"); slot_hosts+=("$h"); slot_logdir+=(""); slot_summarydir+=("")
routing_dirty=true; routing_session_only=false
log_line "slot added: [$h] -> $p" ;;
2)
ask idx "Remove which slot number? (1-$n)"
if is_number "$idx" && [[ $idx -ge 1 && $idx -le $n ]]; then
idx=$((idx-1))
slot_dir=("${slot_dir[@]:0:idx}" "${slot_dir[@]:idx+1}")
slot_hosts=("${slot_hosts[@]:0:idx}" "${slot_hosts[@]:idx+1}")
slot_logdir=("${slot_logdir[@]:0:idx}" "${slot_logdir[@]:idx+1}")
slot_summarydir=("${slot_summarydir[@]:0:idx}" "${slot_summarydir[@]:idx+1}")
routing_dirty=true; routing_session_only=false
log_line "slot removed"
else log_line "invalid slot number"; fi ;;
3)
ask idx "Set log dir for which slot number? (1-$n)"
if is_number "$idx" && [[ $idx -ge 1 && $idx -le $n ]]; then
idx=$((idx-1))
ask p "Log directory for slot $((idx+1)) (Enter = inside the slot root):"
p=${p/#\~/$HOME}
slot_logdir[idx]=$p
routing_dirty=true; routing_session_only=false
log_line "slot $((idx+1)) log dir: ${p:-<inside root>}"
else log_line "invalid slot number"; fi ;;
4)
ask idx "Set summary dir for which slot number? (1-$n)"
if is_number "$idx" && [[ $idx -ge 1 && $idx -le $n ]]; then
idx=$((idx-1))
ask p "Summary directory for slot $((idx+1)) (Enter = inside the slot root):"
p=${p/#\~/$HOME}
slot_summarydir[idx]=$p
routing_dirty=true; routing_session_only=false
log_line "slot $((idx+1)) summary dir: ${p:-<inside root>}"
else log_line "invalid slot number"; fi ;;
*) log_line "please press Enter, or type 0, 1, 2, 3, 4 or q" ;;
esac
done
}
prompt_per_host(){
local a h p i n idx found grouped mark cur
while :; do
blank
sep_double
log_plain "🗂️ PER-HOST DIRECTORIES — one directory per host; anything not set uses the default"
sep
log_plain "  default directory: $(display_path "$route_default_dir")   $(routing_marker "$route_default_dir" "$saved_download_dir")"
log_plain "  hosts not listed here (self-hosted, or any other git host) are routed at custom host slots [3]"
log_plain "  SAVE TIMING: a path chosen here is checked, built and SAVED only when you press [Enter]."
blank
idx=0
for h in "${known_hosts[@]}"; do
idx=$((idx+1))
found=-1; grouped=-1; n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
if [[ ${slot_hosts[i]} == "$h" ]]; then found=$i; break; fi
if [[ ,${slot_hosts[i]}, == *",$h,"* ]]; then grouped=$i; fi
done
if [[ $found -ge 0 ]]; then
mark="[NOT SAVED]"
if [[ $config_present == true ]] && slot_saved "${slot_dir[found]}" "${slot_hosts[found]}" "${slot_logdir[found]:-}" "${slot_summarydir[found]:-}"; then mark="[saved]"; fi
printf '  [%d] [x] %-16s -> %s   %s
' "$idx" "$h" "$(display_path "${slot_dir[found]}")" "$mark"
elif [[ $grouped -ge 0 ]]; then
printf '  [%d] [x] %-16s -> %s   (grouped in slot %d)
' "$idx" "$h" "$(display_path "${slot_dir[grouped]}")" "$((grouped+1))"
else
printf '  [%d] [ ] %-16s -> %s   (default)
' "$idx" "$h" "$(display_path "$route_default_dir")"
fi
done
ask a "[Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
---
[1]-[6] set or clear that host's directory
---
[0] back to download directory
[q] quit"
if [[ $a == "0" ]]; then return 0; fi
if [[ -z $a ]]; then if apply_from_menu; then return 0; fi; continue; fi
if ! is_number "$a" || [[ $a -lt 1 || $a -gt ${#known_hosts[@]} ]]; then
log_line "please press Enter, a number 1-${#known_hosts[@]}, 0 or q"
continue
fi
h=${known_hosts[a-1]}
found=-1; grouped=-1; n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
if [[ ${slot_hosts[i]} == "$h" ]]; then found=$i; break; fi
if [[ ,${slot_hosts[i]}, == *",$h,"* ]]; then grouped=$i; fi
done
if [[ $grouped -ge 0 ]]; then
blank
sep
log_line "refuse: $h is grouped in slot $((grouped+1)) [${slot_hosts[grouped]}] -> ${slot_dir[grouped]}"
log_line "a second slot for the same host would be ignored: the first matching slot always wins"
log_line "edit that slot at download directory [3] custom host slots, or remove $h from it first"
sep
continue
fi
if [[ $found -ge 0 ]]; then cur=$(display_path "${slot_dir[found]}"); else cur="$(display_path "$route_default_dir")   (default)"; fi
ask a "🗂️ $h
current : $cur
default : $(display_path "$route_default_dir")
---
[Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
---
[1] set or change the directory for this host
[2] clear it — use the default directory
---
[0] back to per-host directories
[q] quit"
case $a in
0) continue ;;
"") if apply_from_menu; then return 0; fi ;;
1)
ask p "Directory for $h (absolute path, ~ expanded; Enter keeps it unchanged):"
p=${p/#\~/$HOME}; p=$(trim_whitespace "$p")
if [[ -z $p ]]; then log_line "empty path; $h unchanged"; continue; fi
if [[ $found -ge 0 ]]; then
slot_dir[found]=$p
else
if [[ $n -ge 10 ]]; then log_line "10-slot limit reached; $h stays at the default"; continue; fi
slot_dir+=("$p"); slot_hosts+=("$h"); slot_logdir+=(""); slot_summarydir+=("")
fi
routing_dirty=true; routing_session_only=false
log_line "$h -> $p"
pending_notice ;;
2)
if [[ $found -ge 0 ]]; then
slot_dir=("${slot_dir[@]:0:found}" "${slot_dir[@]:found+1}")
slot_hosts=("${slot_hosts[@]:0:found}" "${slot_hosts[@]:found+1}")
slot_logdir=("${slot_logdir[@]:0:found}" "${slot_logdir[@]:found+1}")
slot_summarydir=("${slot_summarydir[@]:0:found}" "${slot_summarydir[@]:found+1}")
routing_dirty=true; routing_session_only=false
log_line "$h cleared; it uses the default directory again"
pending_notice
else
log_line "$h already uses the default directory; nothing to clear"
fi ;;
*) log_line "please press Enter, 0, 1, 2 or q" ;;
esac
done
}
unique_roots(){
local i n r
local -a out=()
declare -A seen=()
out+=("$route_default_dir"); seen[$route_default_dir]=1
n=${#slot_dir[@]}
for (( i=0; i<n; i++ )); do
r=${slot_dir[i]}
if [[ -z ${seen[$r]:-} ]]; then out+=("$r"); seen[$r]=1; fi
done
printf '%s
' "${out[@]}"
}
acquire_all_locks(){
local root rc choice waited contended
local -a roots=()
mapfile -t roots < <(unique_roots | LC_ALL=C sort)
local need_reset=false
if [[ ${#root_lock_fd[@]} -eq ${#roots[@]} && ${#roots[@]} -gt 0 ]]; then
for root in "${roots[@]}"; do
if [[ -z ${root_lock_fd[$root]:-} ]]; then need_reset=true; break; fi
done
else
need_reset=true
fi
if [[ $need_reset == true ]]; then release_all_root_locks; fi
while :; do
contended=""
for root in "${roots[@]}"; do
if [[ -n ${root_lock_fd[$root]:-} ]]; then continue; fi
rc=0
lock_root "$root" || rc=$?
if [[ $rc -eq 0 ]]; then
log_line "lock acquired: $root (pid $$; kernel releases it automatically on exit or death)"
continue
fi
last_failed_root=$root
if [[ $rc -eq 2 ]]; then release_all_root_locks; return 1; fi
contended=$root
break
done
if [[ -z $contended ]]; then
active_roots=("${roots[@]}")
return 0
fi
release_all_root_locks
while :; do
blank
log_line "⚠️ another passiveclone run owns this directory: $contended"
log_line "   owner PID: ${lock_owner_pid:-unknown} (the first run is NEVER interrupted)"
ask choice "[Enter] wait / take turns (poll until the other run finishes; q quits the wait)
[1] choose another directory (back to routing)
[2] quit now (log and summary saved)
[q] quit"
case $choice in
"")
log_line "waiting for the lock on $contended (press q to stop waiting)"
waited=0
while :; do
rc=0
lock_root "$contended" || rc=$?
if [[ $rc -eq 0 ]]; then
log_line "lock acquired after waiting ${waited}s: $contended"
break
fi
if [[ $rc -eq 2 ]]; then release_all_root_locks; return 1; fi
if [[ $waited -ge 3600 ]]; then log_line "waited an hour; returning to routing"; release_all_root_locks; return 1; fi
sleep 3; waited=$((waited+3))
done
break ;;
1) release_all_root_locks; return 1 ;;
2) finish 0 ;;
*) log_line "please press Enter, 1, 2 or q" ;;
esac
done
done
}
finalize_routing(){
local root ld sd
local -a roots=() dests=() sdests=()
declare -A seend=() seensd=()
release_all_root_locks
normalize_routing
mapfile -t roots < <(unique_roots | LC_ALL=C sort)
for root in "${roots[@]}"; do
if ! validate_download_dir "$root"; then
last_failed_root=$root; last_failed_stage=validate
log_line "routing not applied: fix the directory above; main menu [5] diagnostics [3] explains why, or [q] quits"
return 1
fi
done
for root in "${roots[@]}"; do
ld=$(logdir_for_root "$root")
if [[ -z ${seend[$ld]:-} ]]; then
if ! validate_path_common "$ld"; then
last_failed_root=$ld; last_failed_stage=logdir
return 1
fi
if ! check_ownership "$validated_root"; then
last_failed_root=$validated_root; last_failed_stage=logdir
return 1
fi
dests+=("$ld"); seend[$ld]=1
fi
sd=$(summarydir_for_root "$root")
if [[ -z ${seensd[$sd]:-} ]]; then
if ! validate_path_common "$sd"; then
last_failed_root=$sd; last_failed_stage=summarydir
return 1
fi
if ! check_ownership "$validated_root"; then
last_failed_root=$validated_root; last_failed_stage=summarydir
return 1
fi
sdests+=("$sd"); seensd[$sd]=1
fi
done
for root in "${roots[@]}"; do
if [[ ! -d $root ]]; then
if ! mkdir -p -- "$root"; then
last_failed_root=$root; last_failed_stage=layout
log_line "routing not applied: cannot create download root: $root"
return 1
fi
fi
done
if ! acquire_all_locks; then
last_failed_stage=lock
return 1
fi
for root in "${roots[@]}"; do
if ! ensure_layout "$root"; then
last_failed_root=$root; last_failed_stage=layout
release_all_root_locks
return 1
fi
root_repo[$root]=$root/repo
root_device[$root]=$(path_device "$root")
done
if ! place_log "${dests[@]}"; then
last_failed_stage=logdir
release_all_root_locks
return 1
fi
if ! place_summary_dests "${sdests[@]}"; then
last_failed_stage=summarydir
release_all_root_locks
return 1
fi
if [[ $routing_dirty == true ]]; then
if ! write_config; then
last_failed_stage=config
release_all_root_locks
return 1
fi
routing_dirty=false
routing_session_only=false
fi
last_failed_root=""
last_failed_stage=""
download_dir=$route_default_dir
repo_root=$download_dir/repo
routing_confirmed=true
log_line "ROUTING FOR THIS RUN: default=$download_dir | roots=${#roots[@]} | log destinations=${#log_dests[@]} | summary destinations=${#summary_dests[@]}"
return 0
}
routing_confirmed_block(){
blank
sep
log_line "DIRECTORY CONFIG CONFIRMED"
log_line "default root : $download_dir"
log_line "log          : $log_file"
log_line "summary      : $summary_file"
sep
}
apply_from_menu(){
if finalize_routing; then
routing_confirmed_block
routing_apply_done=true
return 0
fi
return 1
}
context_line(){
local mark
if [[ $routing_session_only == true ]]; then
mark="[this run only]"
else
mark=$(routing_marker "$route_default_dir" "$saved_download_dir")
fi
log_plain "  roots: default $(display_path "$route_default_dir") | slots ${#slot_dir[@]} | log $log_mode | summary $summary_mode | clone $opt_clone_mode | cache $(onoff "$opt_verify_cache")   $mark"
}
prompt_download_dirs(){
local a p
while :; do
show_routing
blank
log_plain "  <root> = each download root listed above; ~ = your home directory"
ask a "[Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
---
[1] single path for all hosts$(active_tag 1)
[2] separate path per host (one host per directory)$(active_tag 2)
[3] custom host slots (group one or more hosts per path), up to 10$(active_tag 3)
[4] change default directory (this run only, will not be saved)
[5] reset download directories to default: $(display_path "$builtin_download_dir")
---
[0] back to directory config
[q] quit"
case $a in
"") if apply_from_menu; then return 0; fi ;;
0) return 0 ;;
1)
ask p "Directory for ALL hosts (absolute path, ~ expanded):"
p=${p/#\~/$HOME}; p=$(trim_whitespace "$p")
if [[ -z $p ]]; then log_line "empty path; unchanged"; continue; fi
route_default_dir=$p; slot_dir=(); slot_hosts=(); slot_logdir=(); slot_summarydir=()
routing_dirty=true; routing_session_only=false
pending_notice ;;
2) prompt_per_host
if [[ $routing_apply_done == true ]]; then return 0; fi
pending_notice ;;
3) prompt_custom_slots
if [[ $routing_apply_done == true ]]; then return 0; fi
pending_notice ;;
4)
ask p "Default directory for THIS RUN ONLY (absolute path, ~ expanded):"
p=${p/#\~/$HOME}; p=$(trim_whitespace "$p")
if [[ -z $p ]]; then log_line "empty path; unchanged"; continue; fi
route_default_dir=$p; slot_dir=(); slot_hosts=(); slot_logdir=(); slot_summarydir=()
routing_dirty=false; routing_session_only=true
log_line "this default is for THIS RUN ONLY; it is never written to the config file" ;;
5)
route_default_dir=$builtin_download_dir; slot_dir=(); slot_hosts=(); slot_logdir=(); slot_summarydir=()
routing_dirty=true; routing_session_only=false
pending_notice ;;
*) log_line "please press Enter, or type 0-5 or q" ;;
esac
done
}
prompt_directory_config(){
local choice back=${1:-main menu}
routing_apply_done=false
while :; do
show_routing
blank
log_plain "  <root> = each download root listed above; ~ = your home directory"
log_plain "  SAVE TIMING: directory changes are checked, built and SAVED only when you press [Enter] here."
ask choice "[Enter] apply this directory config (check, build, lock, place logs, SAVE if changed)
---
[1] download directory
[2] log directory
[3] summary directory
---
[8] show the saved config file (path + contents)
[9] view/reset run-option defaults
[0] back to $back
[q] quit"
case $choice in
"") if apply_from_menu; then return 0; fi ;;
1) prompt_download_dirs
if [[ $routing_apply_done == true ]]; then return 0; fi ;;
2) prompt_log_dirs
if [[ $routing_apply_done == true ]]; then return 0; fi ;;
3) prompt_summary_dirs
if [[ $routing_apply_done == true ]]; then return 0; fi ;;
8) show_config_file ;;
9) prompt_defaults "directory config" ;;
0) return 0 ;;
*) log_line "please press Enter, or type 0, 1, 2, 3, 8, 9 or q" ;;
esac
done
}
verify_label(){
local n=0
if [[ $opt_fsck == true ]]; then n=$((n+1)); fi
if [[ $opt_lfs_fsck == true ]]; then n=$((n+1)); fi
if [[ $opt_submodule_fsck == true ]]; then n=$((n+1)); fi
if [[ $opt_remote_head == true ]]; then n=$((n+1)); fi
if [[ $opt_worktree_hash == true ]]; then n=$((n+1)); fi
case $n in
5) printf 'full (5/5)' ;;
0) printf 'quick (0/5)' ;;
*) printf 'custom (%s/5)' "$n" ;;
esac
return 0
}
onoff(){
if [[ ${1:-} == true ]]; then printf 'ON'; else printf 'OFF'; fi
}
ask_verify(){
local a back=${1:-main menu}
while :; do
blank
sep_double
log_plain "🧪 VERIFICATION CHECKS — five independent checks; all ON by default"
sep
printf '  [1] %-32s %-3s %-19s %s
' "git fsck (history + objects)" "$(onoff "$opt_fsck")" "$(default_marker fsck)" "cost: seconds"
printf '  [2] %-32s %-3s %-19s %s
' "git lfs fsck (payload hashes)" "$(onoff "$opt_lfs_fsck")" "$(default_marker lfs_fsck)" "cost: re-reads EVERY stored binary"
printf '  [3] %-32s %-3s %-19s %s
' "submodule fsck (recursive)" "$(onoff "$opt_submodule_fsck")" "$(default_marker submodule_fsck)" "cost: scales with submodule count"
printf '  [4] %-32s %-3s %-19s %s
' "live remote HEAD comparison" "$(onoff "$opt_remote_head")" "$(default_marker remote_head)" "cost: one ls-remote; needs network"
printf '  [9] %-32s %-3s %-19s %s
' "worktree hash (checkout bytes)" "$(onoff "$opt_worktree_hash")" "$(default_marker worktree_hash)" "cost: hashes every checkout file; never cached"
blank
log_plain "  always ON, never toggleable: the pointer truth scan and the local assertions"
log_plain "  (shallow state, HEAD resolvable, commit count). They are free, and they are"
log_plain "  where a SHALLOW archive is caught in archive/standard mode; shallow mode expects depth 1."
log_plain "  [2] is the expensive one: on a 951 GB archive it took 49 minutes while [1] took"
log_plain "  1 second. Turn OFF only what you do not want to pay for."
if [[ $opt_submodules != true ]]; then
log_plain "  note: submodules are skipped this run, so [3] has nothing to examine."
fi
if [[ $opt_fsck != true && $opt_lfs_fsck != true && $opt_submodule_fsck != true && $opt_remote_head != true && $opt_worktree_hash != true ]]; then
log_plain "  ⚠️ ALL FIVE OFF: only the pointer proof will run. History, payloads, gitlinks,"
log_plain "     checkout bytes and the live remote will NOT be examined. That is reported, never hidden."
fi
log_plain "  current selection: $(verify_label)"
log_plain "  verification cache: $(onoff "$opt_verify_cache") $(default_marker verify_cache) | record expiry: $(cache_expiry_label "$opt_cache_expiry") | reuse limit: $opt_cache_runs (0 = no limit)   [7] opens it"
ask a "[Enter] accept these checks for this run
[1]-[4] flip that check (this run only)
[5] all ON
[6] all OFF
[7] verification cache (reuse unchanged records; expiry and reuse limits)
[8] SAVE these five as the default for future runs
[9] flip worktree hash (this run only)
[0] back to $back
[q] quit"
case $a in
0) return 0 ;;
"") log_line "verification this run: $(verify_label)"; return 0 ;;
1) if [[ $opt_fsck == true ]]; then opt_fsck=false; else opt_fsck=true; fi ;;
2) if [[ $opt_lfs_fsck == true ]]; then opt_lfs_fsck=false; else opt_lfs_fsck=true; fi ;;
3) if [[ $opt_submodule_fsck == true ]]; then opt_submodule_fsck=false; else opt_submodule_fsck=true; fi ;;
4) if [[ $opt_remote_head == true ]]; then opt_remote_head=false; else opt_remote_head=true; fi ;;
5) opt_fsck=true; opt_lfs_fsck=true; opt_submodule_fsck=true; opt_remote_head=true; opt_worktree_hash=true ;;
6) opt_fsck=false; opt_lfs_fsck=false; opt_submodule_fsck=false; opt_remote_head=false; opt_worktree_hash=false ;;
7) prompt_verify_cache "verification checks" ;;
8)
save_default fsck "$opt_fsck"
save_default lfs_fsck "$opt_lfs_fsck"
save_default submodule_fsck "$opt_submodule_fsck"
save_default remote_head "$opt_remote_head"
save_default worktree_hash "$opt_worktree_hash" ;;
9) if [[ $opt_worktree_hash == true ]]; then opt_worktree_hash=false; else opt_worktree_hash=true; fi ;;
*) log_line "please press Enter, or type 1-9 or q" ;;
esac
done
}
cache_duration_valid(){
local v=${1:-} n
[[ $v =~ ^([1-9][0-9]*)([dhms])$ ]] || return 1
if [[ ${BASH_REMATCH[1]} -gt 999999999 ]]; then return 1; fi
return 0
}
cache_duration_secs(){
local v=${1:-} n u
if [[ $v == "indefinite" ]]; then printf '0'; return 0; fi
if ! cache_duration_valid "$v"; then printf ''; return 1; fi
n=${v%[dhms]}
u=${v: -1}
case $u in
d) printf '%s' "$((n*86400))" ;;
h) printf '%s' "$((n*3600))" ;;
m) printf '%s' "$((n*60))" ;;
s) printf '%s' "$n" ;;
esac
return 0
}
cache_expiry_label(){
local v=${1:-} secs
if [[ $v == "indefinite" ]]; then printf 'indefinite (records never expire by age)'; return 0; fi
secs=$(cache_duration_secs "$v") || secs=""
if [[ -z $secs ]]; then printf 'unknown'; return 0; fi
printf '%s (%s seconds)' "$v" "$secs"
}
cache_expiry_warning(){
log_line "⚠️ expiry is INDEFINITE: a verification record never expires by age."
log_line "   a reused record is CACHED VERIFICATION, not a fresh proof: it cannot detect"
log_line "   decay that happened after its date. An expiry or a reuse-count limit is the"
log_line "   only bound on that risk; with neither, a record may be reused forever."
return 0
}
prompt_verify_cache(){
local a v back=${1:-verification checks}
while :; do
blank
sep_double
log_plain "🧾 VERIFICATION CACHE — reuse an unchanged repo's last verification record"
sep
context_line
log_plain "  a record lives at <repo>/.git/$cache_record_name: these exact bytes passed these checks on this date."
log_plain "  an unchanged repo reuses its record and says CACHED VERIFICATION; a changed repo is checked fresh."
log_plain "  the record dies with the repo's .git: delete the repo and the next clone is fully checked."
log_plain "  always fresh, never cached: pointer truth scan, worktree hash tier, HF stale-payload check,"
log_plain "  HEAD/commit-count/shallow assertions, metadata and the live remote HEAD comparison."
log_plain "  reusable per check: git fsck (refs + HEAD), git lfs fsck (LFS OID inventory), submodule fsck (gitlinks)."
log_plain "  worktree hash reads every checkout file and is NEVER cached even when the cache is ON."
log_plain "  when in doubt the check runs: no record, unreadable record, changed fingerprints, anything fetched,"
log_plain "  repair work this run, different device or clone mode, a prior non-OK or SKIPPED verdict, a tripped"
log_plain "  limit, cache OFF, or force-full below. No cksum means no fingerprints, so every check runs fresh."
log_plain "  cache: $(onoff "$opt_verify_cache")   $(default_marker verify_cache)"
log_plain "  record expiry: $(cache_expiry_label "$opt_cache_expiry")   $(default_marker cache_expiry)"
log_plain "  reuse-count limit: $opt_cache_runs (0 = no limit)   $(default_marker cache_runs)"
log_plain "  force full verification this run: $(onoff "$cache_force")   (this run only, will not be saved)"
if [[ $opt_cache_expiry == "indefinite" ]]; then
log_plain "  ⚠️ INDEFINITE: records never expire by age; a reused record cannot detect decay since its date."
fi
if [[ $opt_cache_expiry != "indefinite" && $opt_cache_runs != "0" ]]; then
log_plain "  both limits set: whichever trips first refuses the reuse."
fi
log_plain "  SAVE TIMING: a default is written the moment you choose an 'and SAVE as default' option."
ask a "[Enter] back to $back (same as [0])
---
[1] cache ON (this run only)
[2] cache OFF (this run only)
[3] cache ON, and SAVE as default
[4] cache OFF, and SAVE as default
[5] force full verification this run (ignore every record; this run only, will not be saved)
[6] set record expiry (type a number + d/h/m/s, or indefinite)
[7] set reuse-count limit (type an integer; 0 = no limit)
---
[0] back to $back
[q] quit"
case $a in
""|0) return 0 ;;
1) opt_verify_cache=true ;;
2) opt_verify_cache=false ;;
3) save_default verify_cache true ;;
4) save_default verify_cache false ;;
5)
if [[ $cache_force == true ]]; then
log_line "force-full is already set for this run; every enabled check runs fresh"
else
cache_force=true
log_line "force-full THIS RUN: every enabled check runs fresh; no record is reused (this run only, will not be saved)"
fi ;;
6)
ask v "Record expiry: type a positive number plus a unit — d (days), h (hours), m (minutes), s (seconds) — or indefinite.
There is no preset number. [Enter] keeps the current value: $opt_cache_expiry"
if [[ -z $v ]]; then
log_line "expiry unchanged: $opt_cache_expiry"
elif [[ $v == "indefinite" ]]; then
save_default cache_expiry indefinite
cache_expiry_warning
elif cache_duration_valid "$v"; then
save_default cache_expiry "$v"
log_line "record expiry: older than $v ($(cache_duration_secs "$v") seconds) refuses reuse; the check runs fresh"
else
log_line "refused: '$v' is not a valid expiry (a positive number + d/h/m/s, or indefinite); expiry unchanged: $opt_cache_expiry"
fi ;;
7)
ask v "Reuse-count limit: how many times one record may be reused before the check runs fresh again.
Type an integer (0 = no limit). [Enter] keeps the current value: $opt_cache_runs"
if [[ -z $v ]]; then
log_line "reuse-count limit unchanged: $opt_cache_runs"
elif is_number "$v"; then
save_default cache_runs "$v"
if [[ $v == "0" ]]; then
log_line "reuse-count limit: no limit (0)"
else
log_line "reuse-count limit: after $v reuse(s) the check runs fresh again"
fi
else
log_line "refused: '$v' is not a non-negative integer; reuse-count limit unchanged: $opt_cache_runs"
fi ;;
*) log_line "please press Enter, or type 0-7 or q"; continue ;;
esac
log_line "verification cache this run: $(onoff "$opt_verify_cache") | expiry: $opt_cache_expiry | reuse limit: $opt_cache_runs | force-full: $cache_force"
done
}
ask_submodules(){
local a back=${1:-main menu}
while :; do
blank
sep_double
log_plain "🧩 SUBMODULES — repositories nested inside the repository"
sep
log_plain "  A repo with a .gitmodules file points at other repos (vendor libraries, grammars)."
log_plain "  Without them the checkout has empty folders where that code should be."
log_plain "  yes : run submodule update --init --recursive. A broken submodule cannot take the"
log_plain "        main repo down, but the archive is reported INCOMPLETE if one fails."
log_plain "  no  : skip them this run. Reported SKIPPED, never 'complete'. Faster on repos with"
log_plain "        hundreds of submodules, some of which may be dead upstream."
ask a "[Enter] keep current: $opt_submodules   $(default_marker submodules)
[1] yes  (fetch submodules) — this run only
[2] no   (skip this run) — this run only
[3] yes, and SAVE as default
[4] no,  and SAVE as default
[0] back to $back
[q] quit"
case $a in
"") return 0 ;;
0) return 0 ;;
1) opt_submodules=true ;;
2) opt_submodules=false ;;
3) save_default submodules true ;;
4) save_default submodules false ;;
*) log_line "please press Enter, or type 0-4 or q"; continue ;;
esac
log_line "submodules this run: $opt_submodules"
return 0
done
}
prune_warning(){
log_line "⚠️ turning this OFF means the next update fetches heads only with --prune,"
log_line "   which DELETES the PR/MR refs an earlier run archived here. For a closed PR"
log_line "   whose fork is gone, that ref may be the only surviving copy of the code."
log_line "   passiveclone never re-downloads a deleted ref automatically."
}
ask_hf_pr_refs(){
local a back=${1:-git references}
while :; do
blank
sep_double
log_plain "🤗 HUGGING FACE PR REFS — refs/pr/*"
sep
log_plain "  HF keeps community pull requests ('add GGUF quant', 'fix tokenizer config') as hidden"
log_plain "  git refs. A normal clone never fetches them, and they are often the only place that"
log_plain "  code exists. HF repos usually have a handful, so fetching them is cheap."
log_plain "  A repo with zero PRs answers with \"fatal: expected 'acknowledgments'\" — that is"
log_plain "  normal and is reported as a notice, never as a failure."
log_plain "  This switch affects huggingface.co only; it is already per-host."
ask a "[Enter] keep current: $opt_hf_pr_refs   $(default_marker hf_pr_refs)
[1] yes  (fetch HF pr refs) — this run only
[2] no   (skip this run) — this run only
[3] yes, and SAVE as default
[4] no,  and SAVE as default
[0] back to $back
[q] quit"
case $a in
"") return 0 ;;
0) return 0 ;;
1) opt_hf_pr_refs=true ;;
2) opt_hf_pr_refs=false; prune_warning ;;
3) save_default hf_pr_refs true ;;
4) save_default hf_pr_refs false; prune_warning ;;
*) log_line "please press Enter, or type 0-4 or q"; continue ;;
esac
log_line "HF pr refs this run: $opt_hf_pr_refs"
return 0
done
}
ask_github_pull_refs(){
local a back=${1:-git references}
while :; do
blank
sep_double
log_plain "🐙 GITHUB PR REFS — refs/pull/*/head"
sep
log_plain "  Every GitHub pull request, including closed and unmerged ones, is kept as a hidden"
log_plain "  ref. For a closed PR whose fork was deleted, that ref is the ONLY surviving copy of"
log_plain "  the code. Only /head is fetched, never /merge (auto-generated test merges)."
log_plain "  ON by default. Warning: popular projects have tens of thousands of PRs; fork PRs"
log_plain "  carry objects that exist nowhere else, so size and time can multiply enormously."
log_plain "  This switch affects github.com only; it is already per-host."
ask a "[Enter] keep current: $opt_github_pull_refs   $(default_marker github_pull_refs)
[1] yes  (fetch pull refs — can be enormous) — this run only
[2] no   (skip this run) — this run only
[3] yes, and SAVE as default
[4] no,  and SAVE as default
[0] back to $back
[q] quit"
case $a in
"") return 0 ;;
0) return 0 ;;
1) opt_github_pull_refs=true ;;
2) opt_github_pull_refs=false; prune_warning ;;
3) save_default github_pull_refs true ;;
4) save_default github_pull_refs false; prune_warning ;;
*) log_line "please press Enter, or type 0-4 or q"; continue ;;
esac
log_line "GitHub pull refs this run: $opt_github_pull_refs"
return 0
done
}
ask_gitlab_mr_refs(){
local a back=${1:-git references}
while :; do
blank
sep_double
log_plain "🦊 GITLAB MR REFS — refs/merge-requests/*/head"
sep
log_plain "  The GitLab equivalent of GitHub pull refs: every merge request, merged or not."
log_plain "  Same benefit (unmerged work survives) and same warning (enormous on big projects)."
log_plain "  ON by default. Note: only gitlab.com fetches MR refs; self-hosted GitLab does not."
log_plain "  This switch affects gitlab.com only; it is already per-host."
ask a "[Enter] keep current: $opt_gitlab_mr_refs   $(default_marker gitlab_mr_refs)
[1] yes  (fetch merge-request refs — can be enormous) — this run only
[2] no   (skip this run) — this run only
[3] yes, and SAVE as default
[4] no,  and SAVE as default
[0] back to $back
[q] quit"
case $a in
"") return 0 ;;
0) return 0 ;;
1) opt_gitlab_mr_refs=true ;;
2) opt_gitlab_mr_refs=false; prune_warning ;;
3) save_default gitlab_mr_refs true ;;
4) save_default gitlab_mr_refs false; prune_warning ;;
*) log_line "please press Enter, or type 0-4 or q"; continue ;;
esac
log_line "GitLab MR refs this run: $opt_gitlab_mr_refs"
return 0
done
}
prompt_git_refs(){
local a back=${1:-main menu}
while :; do
blank
sep_double
log_plain "🔗 GIT REFERENCES — hidden pull/merge request refs, per host"
sep
context_line
log_plain "  each option opens its own screen, where the choice is made and can be saved"
log_plain "  SAVE TIMING: a run-option default is written the moment you choose 'and SAVE as default'."
log_plain "  these switches are already per-host: huggingface.co, github.com and gitlab.com only."
ask a "[Enter] back to $back (same as [0])
---
[1] Hugging Face - PR refs (pull request references)   $(onoff "$opt_hf_pr_refs")   $(default_marker hf_pr_refs)
[2] GitHub - PR refs (pull request references)         $(onoff "$opt_github_pull_refs")   $(default_marker github_pull_refs)
[3] GitLab - MR refs (merge request references)        $(onoff "$opt_gitlab_mr_refs")   $(default_marker gitlab_mr_refs)
---
[0] back to $back
[q] quit"
case $a in
""|0) return 0 ;;
1) ask_hf_pr_refs "git references" ;;
2) ask_github_pull_refs "git references" ;;
3) ask_gitlab_mr_refs "git references" ;;
*) log_line "please press Enter, or type 0, 1, 2, 3 or q" ;;
esac
done
}
after_batch_label(){
if [[ $opt_exit_after_batch == true ]]; then printf 'exit'; else printf 'continue (return to the main menu)'; fi
}
prompt_settings(){
local a back=${1:-main menu}
while :; do
blank
sep_double
log_plain "⚙️ SETTINGS — what happens after a batch finishes"
sep
context_line
log_plain "  [1] continue : return to the main menu after a batch (change a setting, run again)"
log_plain "  [2] exit     : leave passiveclone when the batch finishes (the default)"
log_plain "  current: $(after_batch_label)   $(default_marker exit_after_batch)"
log_plain "  exiting after a batch releases the download-root lock sooner;"
log_plain "  continuing keeps the lock and lets you flip a check and rerun one repo cheaply."
log_plain "  SAVE TIMING: a run-option default is written the moment you choose 'and SAVE as default'."
ask a "[Enter] keep current: $(after_batch_label)
---
[1] continue after a batch (this run only)
[2] exit after a batch (this run only)
[3] continue, and SAVE as default
[4] exit, and SAVE as default
---
[0] back to $back
[q] quit"
case $a in
""|0) return 0 ;;
1) opt_exit_after_batch=false ;;
2) opt_exit_after_batch=true ;;
3) save_default exit_after_batch false ;;
4) save_default exit_after_batch true ;;
*) log_line "please press Enter, or type 0-4 or q"; continue ;;
esac
log_line "after a batch this run: $(after_batch_label)"
done
}
clone_mode_label(){
case ${1:-} in
archive) printf 'archive (full history + all refs + real bytes, verified)' ;;
standard) printf 'standard (stock git clone: full history, branches + tags; no PR/MR refs)' ;;
shallow) printf 'shallow (latest commit of the default branch only; NOT an archive)' ;;
*) printf 'unknown' ;;
esac
}
clone_mode_active(){
if [[ $opt_clone_mode == "$1" ]]; then printf ' (active)'; fi
}
clone_mode_warning(){
case ${1:-} in
standard)
log_line "standard mode: new clones fetch stock git refs only (no PR/MR refs, no local branch mirrors)."
log_line "existing archives are NEVER downgraded: full history and archived PR/MR refs are preserved on update." ;;
shallow)
log_line "⚠️ shallow mode is NOT an archive: new clones fetch only the latest commit of the default branch."
log_line "   history, other branches and PR/MR refs are absent; completing them later requires upstream to still exist."
log_line "   existing full archives are NEVER truncated: they update with full history (never downgrade)."
log_line "   on HF repos the weights dominate: shallow saves git history, not model bytes." ;;
esac
return 0
}
prompt_clone_mode(){
local a back=${1:-main menu}
while :; do
blank
sep_double
log_plain "🧬 CLONE MODE — how much of each repository is fetched"
sep
context_line
log_plain "  [1] archive  : full history, all branches + tags + PR/MR refs, local branch mirrors, real bytes, verified$(clone_mode_active archive)"
log_plain "  [2] standard : stock git clone — full history, all branches + tags, one checkout; no PR/MR refs, no branch mirrors$(clone_mode_active standard)"
log_plain "  [3] shallow  : latest commit of the default branch only (--depth 1); NOT an archive$(clone_mode_active shallow)"
log_plain "  current: $opt_clone_mode   $(default_marker clone_mode)"
log_plain "  materialization and verification run in EVERY mode: real bytes and proof are never optional by mode."
log_plain "  modes apply to NEW clones only: an existing repo is never downgraded (history and archived refs are preserved;"
log_plain "  archive mode heals a shallow repo, shallow mode never truncates a full one)."
log_plain "  SAVE TIMING: a run-option default is written the moment you choose 'and SAVE as default'."
ask a "[Enter] keep current: $opt_clone_mode
---
[1] archive (this run only)
[2] standard (this run only)
[3] shallow (this run only)
[4] archive, and SAVE as default
[5] standard, and SAVE as default
[6] shallow, and SAVE as default
---
[0] back to $back
[q] quit"
case $a in
""|0) return 0 ;;
1) opt_clone_mode=archive ;;
2) opt_clone_mode=standard; clone_mode_warning standard ;;
3) opt_clone_mode=shallow; clone_mode_warning shallow ;;
4) save_default clone_mode archive ;;
5) save_default clone_mode standard; clone_mode_warning standard ;;
6) save_default clone_mode shallow; clone_mode_warning shallow ;;
*) log_line "please press Enter, or type 0-6 or q"; continue ;;
esac
log_line "clone mode this run: $opt_clone_mode ($(clone_mode_label "$opt_clone_mode"))"
done
}
prompt_help(){
local a back=${1:-main menu}
while :; do
blank
sep_double
log_plain "📚 HELP — how to do things passiveclone deliberately does not do for you"
sep
context_line
log_plain "  passiveclone never asks for a password or a token. You log in ONCE, outside"
log_plain "  passiveclone, and it discovers the saved login on the next run."
ask a "[Enter] open the token tutorial (same as [1])
---
[1] token — how to log in / get a token for each host
---
[0] back to $back
[q] quit"
case $a in
""|1) show_token_help ;;
0) return 0 ;;
*) log_line "please press Enter, or type 0, 1 or q" ;;
esac
done
}
show_token_help(){
local a
blank
sep_double
log_plain "🔑 TOKEN TUTORIAL — log in outside passiveclone, then rerun it"
sep
log_plain "Run these in your normal terminal, NOT inside passiveclone. Then start passiveclone"
log_plain "again: the AUTHENTICATION section at startup tells you which login it found."
blank
log_plain "GITHUB"
log_plain "  gh auth login          # GitHub CLI; saves a login passiveclone discovers"
log_plain "  gh auth token          # prints the token it saved (proof the login exists)"
log_plain "  without the gh CLI: create a personal access token (Settings -> Developer settings)"
log_plain "  and export it:  export GH_TOKEN=<token>   (repo scope for private repos)"
blank
log_plain "HUGGING FACE"
log_plain "  uvx hf auth login      # saves a login passiveclone discovers automatically"
log_plain "  or:  export HF_TOKEN=<token>"
log_plain "  gated models ALSO need the licence accepted on the model page in your browser."
blank
log_plain "GITLAB"
log_plain "  export GITLAB_TOKEN=<token with read_repository>"
blank
log_plain "CODEBERG / GITEA / FORGEJO"
log_plain "  export CODEBERG_TOKEN=<access token>   (Settings -> Applications)"
blank
log_plain "BITBUCKET"
log_plain "  export BITBUCKET_TOKEN=<repository access token or app password>"
blank
log_plain "SELF-HOSTED"
log_plain "  export SELF_HOSTED_DOMAIN=<host>  SELF_HOSTED_TYPE=gitea|forgejo|gitlab  SELF_HOSTED_TOKEN=<token>"
blank
log_plain "HOW TO CHECK IT WORKED"
log_plain "  startup AUTHENTICATION names the source and the length only — never the value or any prefix."
log_plain "  GitHub: paste your own profile URL; the log prints 'GitHub authenticated as: <login>'."
log_plain "  Hugging Face: startup prints 'HF token verified: authenticated as <name>'."
log_plain "  Definitive test: a PRIVATE repo clones. Anonymously it is refused (404/401)."
blank
log_plain "passiveclone rejects URLs with user:token@ in them, keeps tokens out of .git/config,"
log_plain "and redacts them from every captured stream."
sep_double
ask a "[Enter] back to help (same as [0])
[0] back to help
[q] quit"
return 0
}
declare -a git_rewrite_args=() smudge_off_args=()
declare -a it_line=() it_url=() it_cat=() it_kind=() it_status=() it_action=() it_reason=() it_verdict=()
declare -a it_giturl=() it_folder=() it_key=() it_target=() it_commits=() it_size=() it_src=()
declare -a it_host=() it_scheme=() it_cname=() it_cscope=() it_skipped=() it_root=() it_cached=() it_refused=()
declare -A seen_key=()
url_scheme=""
url_authority=""
url_host=""
url_port=""
url_folder_host=""
url_git_path=""
url_folder_path=""
url_kind=""
url_hf_id=""
url_hf_type=""
url_is_creator=false
url_creator=""
url_scope=""
is_number(){ [[ ${1:-} =~ ^[0-9]+$ ]]; }
verdict_name(){
case ${1:-} in
0) printf 'OK' ;;
1) printf 'BAD' ;;
2) printf 'NETWORK-SKIP' ;;
4) printf 'ENV-FAIL' ;;
*) printf 'UNKNOWN' ;;
esac
}
combine_verdict(){
local a=${1:-0} b=${2:-0}
if [[ $a == "$verdict_bad" || $b == "$verdict_bad" ]]; then
printf '%s' "$verdict_bad"
elif [[ $a == "$verdict_env" || $b == "$verdict_env" ]]; then
printf '%s' "$verdict_env"
elif [[ $a == "$verdict_unknown" || $b == "$verdict_unknown" ]]; then
printf '%s' "$verdict_unknown"
elif [[ $a == "$verdict_network" || $b == "$verdict_network" ]]; then
printf '%s' "$verdict_network"
else
printf '%s' "$verdict_ok"
fi
}
classify_local_io(){
local out=$1
if grep -Eiq 'input/output error|i/o error|stale file handle|read-only file system|transport endpoint is not connected|structure needs cleaning' -- "$out" 2>/dev/null; then
printf 'LOCALIO'; return 0
fi
if grep -Eiq 'no such file or directory|permission denied' -- "$out" 2>/dev/null; then
if grep -Eiq 'permission denied \(publickey|permission denied, please try again|permission denied \(password|keyboard-interactive' -- "$out" 2>/dev/null; then
printf ''; return 0
fi
printf 'LOCALIO'; return 0
fi
printf ''
}
failure_reason(){
printf 'environment failure (disk, permissions or path), not corruption: %s' "${1:-local I/O error}"
}
classify_access(){
local out=$1
if grep -Eiq 'access to (model|dataset|space).*restricted|you must have access to it|must be authenticated to access|awaiting approval|pending approval|is a gated repo|gated repo|restricted repository|agree and access' -- "$out" 2>/dev/null; then
printf 'GATED'; return 0
fi
if grep -Eiq 'repository not found|repo not found|entry not found|does not exist|404 not found|returned error: 404|http/[0-9.]+ 404' -- "$out" 2>/dev/null; then
printf 'MISSING'; return 0
fi
if grep -Eiq 'could not read username|terminal prompts disabled|authentication failed|invalid username or (password|token)|returned error: 401|401 unauthorized|bad credentials|invalid token|access denied|returned error: 403|403 forbidden' -- "$out" 2>/dev/null; then
printf 'AUTH'; return 0
fi
printf ''
}
classify_network(){
local out=$1
if grep -Eiq 'could not resolve host|name or service not known|temporary failure in name resolution|getaddrinfo|no address associated with hostname|failed to connect|connection refused|connection timed out|connection reset by peer|network is unreachable|no route to host|operation timed out|connection closed by remote host' -- "$out" 2>/dev/null; then
printf 'NETWORK'; return 0
fi
if grep -Eiq 'ssl certificate problem|ssl_error|openssl ssl_connect|gnutls_handshake|tls handshake|curl: *\((6|7|28|35|52|56|60|92)\)|rpc failed|remote end hung up unexpectedly|early eof|fetch-pack: unexpected disconnect|recv failure|send failure' -- "$out" 2>/dev/null; then
printf 'NETWORK'; return 0
fi
if grep -Eiq 'returned error: 50[0-9]|http/[0-9.]+ 50[0-9]|from http 5[0-9][0-9]|fatal error: server error|failed to fetch some objects|502 bad gateway|503 service|504 gateway|internal server error' -- "$out" 2>/dev/null; then
printf 'NETWORK'; return 0
fi
if grep -Eiq 'eai_again|enotfound|econnreset|etimedout|econnrefused|readtimeouterror|newconnectionerror|max retries exceeded|connectionerror|read timed out|cannot connect to host|urlopen error|http error 5[0-9][0-9]' -- "$out" 2>/dev/null; then
printf 'NETWORK'; return 0
fi
printf ''
}
classify_failure(){
local rc=${1:-1} out=$2 kind
if is_number "$rc"; then
if [[ $rc -eq 124 || $rc -eq 137 ]]; then
return "$verdict_unknown"
fi
fi
if grep -Eiq "index\.lock|another git process|unable to create [^ ]*\.lock" -- "$out" 2>/dev/null; then
log_line "RECOVERABLE LOCAL STATE (not corruption): a stale git index.lock blocked the operation"
log_line "  remedy: confirm no git process is running (pgrep -af git), then remove ONLY the .git/index.lock"
log_line "  file git named above and rerun; passiveclone never deletes it or the repository for you"
return "$verdict_env"
fi
kind=$(classify_access "$out")
if [[ -n $kind ]]; then refusal_seen=true; return "$verdict_bad"; fi
kind=$(classify_local_io "$out")
if [[ -n $kind ]]; then return "$verdict_env"; fi
kind=$(classify_network "$out")
if [[ -n $kind ]]; then return "$verdict_network"; fi
return "$verdict_bad"
}
init_git_args(){
local auth_helper=""
auth_helper_ready=false
if ! auth_helper=$(new_temp); then
log_line "WARNING: cannot create the git credential helper; authenticated hosts will fail closed"
auth_helper=""
fi
if [[ -n $auth_helper ]]; then
if cat > "$auth_helper" <<'PC_GIT_CRED_HELPER'
#!/bin/sh
# passiveclone git credential helper: secrets come from exported env vars only.
[ "${1:-}" = "get" ] || exit 0
proto=""
host=""
while IFS= read -r line; do
case $line in
protocol=*) proto=${line#*=} ;;
host=*) host=${line#*=} ;;
esac
done
[ "${proto:-}" = "https" ] || exit 0
host=$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]')
case $host in *:*) host=${host%%:*} ;; esac
host=${host%.}
case $host in
www.github.com) host=github.com ;;
www.huggingface.co) host=huggingface.co ;;
www.gitlab.com) host=gitlab.com ;;
www.codeberg.org) host=codeberg.org ;;
www.bitbucket.org) host=bitbucket.org ;;
esac
sd=$(printf '%s' "${SELF_HOSTED_DOMAIN:-}" | tr '[:upper:]' '[:lower:]')
sd=${sd%%:*}
user=""
pass=""
case $host in
huggingface.co)
if [ -n "${HF_TOKEN:-}" ]; then user=user; pass=$HF_TOKEN; fi ;;
github.com)
if [ -n "${GH_TOKEN:-}" ]; then user=$GH_TOKEN; pass=""; fi ;;
codeberg.org)
if [ -n "${CODEBERG_TOKEN:-}" ]; then user=$CODEBERG_TOKEN; pass=""; fi ;;
gitlab.com)
if [ -n "${GITLAB_TOKEN:-}" ]; then user=oauth2; pass=$GITLAB_TOKEN; fi ;;
bitbucket.org)
if [ -n "${BITBUCKET_TOKEN:-}" ]; then user=x-token-auth; pass=$BITBUCKET_TOKEN; fi ;;
*)
if [ -n "$sd" ] && [ "$host" = "$sd" ] && [ -n "${SELF_HOSTED_TOKEN:-}" ]; then
if [ "${SELF_HOSTED_TYPE:-gitea}" = "gitlab" ]; then user=oauth2; pass=$SELF_HOSTED_TOKEN; else user=$SELF_HOSTED_TOKEN; pass=""; fi
fi ;;
esac
[ -n "$user" ] || exit 0
printf 'username=%s\npassword=%s\n' "$user" "$pass"
PC_GIT_CRED_HELPER
then
if ! chmod 0700 -- "$auth_helper" 2>/dev/null; then
log_line "WARNING: cannot make the git credential helper executable; authenticated hosts will fail closed"
rm -f -- "$auth_helper"
auth_helper=""
fi
else
log_line "WARNING: cannot write the git credential helper; authenticated hosts will fail closed"
rm -f -- "$auth_helper"
auth_helper=""
fi
fi
git_rewrite_args=(
-c credential.helper=
-c core.autocrlf=false
-c advice.detachedHead=false
-c "url.https://github.com/.insteadOf=git@github.com:"
-c "url.https://github.com/.insteadOf=ssh://git@github.com/"
-c "url.https://codeberg.org/.insteadOf=git@codeberg.org:"
-c "url.https://codeberg.org/.insteadOf=ssh://git@codeberg.org/"
-c "url.https://gitlab.com/.insteadOf=git@gitlab.com:"
-c "url.https://gitlab.com/.insteadOf=ssh://git@gitlab.com/"
-c "url.https://bitbucket.org/.insteadOf=git@bitbucket.org:"
-c "url.https://bitbucket.org/.insteadOf=ssh://git@bitbucket.org/"
)
if [[ -n $auth_helper ]]; then
git_rewrite_args+=(-c "credential.helper=$auth_helper")
auth_helper_ready=true
fi
if [[ -n ${SELF_HOSTED_DOMAIN:-} ]]; then
git_rewrite_args+=(-c "url.https://$SELF_HOSTED_DOMAIN/.insteadOf=git@$SELF_HOSTED_DOMAIN:")
git_rewrite_args+=(-c "url.https://$SELF_HOSTED_DOMAIN/.insteadOf=ssh://git@$SELF_HOSTED_DOMAIN/")
log_line "self-hosted SSH->HTTPS rewrite added for: $SELF_HOSTED_DOMAIN"
fi
smudge_off_args=(
-c filter.lfs.process=
-c filter.lfs.smudge=cat
-c filter.lfs.required=false
-c filter.xet.process=
-c filter.xet.smudge=cat
-c filter.xet.required=false
)
log_line "git config is per-command only: credential helper isolated, autocrlf off, SSH->HTTPS rewrites, smudge-off array ready"
}
strict_authority(){
local authority=$1 hostpart="" port="" num label
local -a labels=()
auth_host=""; auth_port=""; auth_error=""
if [[ -z $authority ]]; then auth_error="empty host"; return 1; fi
if [[ $authority == *[[:cntrl:][:space:]\\]* ]]; then auth_error="authority contains control, whitespace or backslash characters"; return 1; fi
if [[ $authority == *@* ]]; then auth_error="embedded credentials"; return 1; fi
if [[ $authority == *\[* || $authority == *\]* ]]; then auth_error="bracketed or IPv6 authority is not supported"; return 1; fi
if [[ $authority == *:* ]]; then
if [[ $authority == *:*:* ]]; then auth_error="multiple colons in authority or malformed port"; return 1; fi
hostpart=${authority%%:*}
port=${authority#*:}
if [[ -z $port || ! $port =~ ^[0-9]+$ ]]; then auth_error="port is not numeric"; return 1; fi
while [[ ${#port} -gt 1 && $port == 0* ]]; do port=${port#0}; done
if [[ ${#port} -gt 5 ]]; then auth_error="port is out of range"; return 1; fi
num=$((10#$port))
if [[ $num -lt 1 || $num -gt 65535 ]]; then auth_error="port is out of range"; return 1; fi
port=$num
else
hostpart=$authority
fi
if [[ -z $hostpart ]]; then auth_error="empty host"; return 1; fi
if [[ ${#hostpart} -gt 253 ]]; then auth_error="host name is too long"; return 1; fi
if [[ $hostpart == *..* || $hostpart == .* || $hostpart == *. || $hostpart == -* || $hostpart == *- ]]; then auth_error="malformed host name"; return 1; fi
if [[ ! $hostpart =~ ^[A-Za-z0-9.-]+$ ]]; then auth_error="host contains unsupported characters"; return 1; fi
IFS='.' read -r -a labels <<< "$hostpart"
for label in ${labels[@]+"${labels[@]}"}; do
if [[ -z $label || ${#label} -gt 63 || $label == -* || $label == *- ]]; then auth_error="malformed host name"; return 1; fi
done
auth_host=${hostpart,,}
auth_port=$port
return 0
}
parse_source_url(){
local raw=$1 u schemeless authority path seg hostonly port last i m
local -a parts=() segs=() kept=() gitparts=()
url_scheme="https"; url_authority=""; url_host=""; url_port=""; url_folder_host=""
url_git_path=""; url_folder_path=""; url_kind="generic"; url_hf_id=""; url_hf_type=""
url_is_creator=false; url_creator=""; url_scope="all"
u=$(trim_whitespace "$raw")
if [[ -z $u ]]; then
log_line "reject: empty URL"
return 1
fi
if [[ $u == *[[:space:][:cntrl:]]* || $u == *\\* ]]; then
log_line "reject: URL contains whitespace, control or backslash characters: $(redact_one "$raw")"
return 1
fi
u=${u%%\?*}
u=${u%%#*}
while [[ $u == */ ]]; do u=${u%/}; done
local orig_scheme
if [[ $u == *"://"* ]]; then
url_scheme=${u%%://*}
url_scheme=${url_scheme,,}
case $url_scheme in
http|https) : ;;
*)
log_line "reject: only http(s) is supported (ssh/git/other schemes refused): $(redact_one "$raw")"
return 1 ;;
esac
schemeless=${u#*://}
else
schemeless=$u
log_line "note: URL has no scheme; assuming https: $(redact_one "$raw")"
fi
orig_scheme=$url_scheme
authority=${schemeless%%/*}
if [[ $authority == *@* ]]; then
log_line "reject: URL carries embedded credentials; passiveclone reads tokens from the environment or a saved login only"
return 1
fi
if [[ -z $authority ]]; then
log_line "reject: URL has no host: $(redact_one "$raw")"
return 1
fi
if ! strict_authority "$authority"; then
log_line "reject: malformed URL authority ($auth_error): $(redact_one "$raw")"
return 1
fi
if [[ $schemeless == "$authority" ]]; then
log_line "reject: URL has no path: $(redact_one "$raw")"
return 1
fi
hostonly=$auth_host
port=$auth_port
case $hostonly in
www.github.com) hostonly="github.com" ;;
www.huggingface.co|hf.co|www.hf.co) hostonly="huggingface.co" ;;
www.gitlab.com) hostonly="gitlab.com" ;;
www.codeberg.org) hostonly="codeberg.org" ;;
www.bitbucket.org) hostonly="bitbucket.org" ;;
www.modelscope.cn|www.modelscope.ai|modelscope.ai) hostonly="modelscope.cn" ;;
esac
if [[ -n $port && ( ( $orig_scheme == "http" && $port == "80" ) || ( $orig_scheme == "https" && $port == "443" ) ) ]]; then port=""; fi
url_host=$hostonly
case $url_host in
github.com|huggingface.co|gitlab.com|codeberg.org|bitbucket.org|modelscope.cn)
if [[ $url_scheme == "http" ]]; then
url_scheme=https
log_line "note: plaintext http:// upgraded to https:// for known host $url_host: $(redact_one "$raw")"
fi ;;
*)
if [[ $url_scheme == "http" ]] && host_token_present "$url_host"; then
log_line "reject: plaintext http:// refused for a host with a configured token (use https:// or unset the token for anonymous access): $(redact_one "$raw")"
return 1
fi ;;
esac
if [[ -n $port && ( ( $url_scheme == "https" && $port == "443" ) || ( $url_scheme == "http" && $port == "80" ) ) ]]; then port=""; fi
if [[ -n $port ]]; then
url_port=:$port
url_folder_host=${hostonly}_${port}
else
url_folder_host=$hostonly
fi
url_authority=${hostonly}${url_port}
path=${schemeless#*/}
while [[ $path == */ ]]; do path=${path%/}; done
if [[ $path == *.git ]]; then path=${path%.git}; fi
if [[ -z $path ]]; then
log_line "reject: URL has no repository path: $(redact_one "$raw")"
return 1
fi
IFS='/' read -r -a parts <<< "$path"
for seg in ${parts[@]+"${parts[@]}"}; do
if [[ -z $seg ]]; then continue; fi
if [[ $seg == ".." || $seg == "." ]]; then
log_line "reject: path traversal component in URL (refused before any path is built): $(redact_one "$raw")"
return 1
fi
segs+=("$seg")
done
m=${#segs[@]}
for (( i=0; i<m; i++ )); do
seg=${segs[i]}
if [[ ${#kept[@]} -ge 2 ]]; then
case $seg in
-|tree|blob|raw|commits|commit|resolve|src|branch)
if (( i+1 < m )); then
log_line "url: browser path stripped at '$seg' (a repo literally named '$seg' survives when nothing follows)"
break
fi ;;
issues|pulls|pull|releases|tags|branches|wiki|activity|compare|settings|actions|security|forks|network)
log_line "url: repository tab page stripped at '$seg'"
break ;;
esac
if [[ $url_host == "modelscope.cn" ]]; then
case $seg in
file|view|files|summary)
log_line "url: ModelScope page segment stripped at '$seg'"
break ;;
esac
fi
fi
kept+=("$seg")
done
if [[ ${#kept[@]} -eq 0 ]]; then
log_line "reject: URL has no repository path after normalization: $(redact_one "$raw")"
return 1
fi
last=$(( ${#kept[@]} - 1 ))
if [[ ${kept[last]} == *.git ]]; then kept[last]=${kept[last]%.git}; fi
if [[ $url_host == "huggingface.co" ]]; then
case ${kept[0]} in
collections|docs|blog|tasks|settings|organizations|login|join|new|pricing|chat|papers|posts)
url_kind="page"
log_line "url: non-repository Hugging Face page (will be recorded as SKIPPED): $(redact_one "$raw")"
return 0 ;;
esac
fi
if [[ ${#kept[@]} -eq 1 ]]; then
url_is_creator=true
url_creator=${kept[0]}
url_scope="all"
url_kind="creator"
return 0
fi
if [[ $url_host == "huggingface.co" && ${#kept[@]} -eq 2 ]]; then
if [[ ${kept[0]} == "datasets" || ${kept[0]} == "spaces" ]]; then
url_is_creator=true
url_creator=${kept[1]}
url_scope=${kept[0]}
url_kind="creator"
return 0
fi
fi
if [[ $url_host == "modelscope.cn" && ${#kept[@]} -eq 2 ]]; then
if [[ ${kept[0]} == "models" || ${kept[0]} == "datasets" ]]; then
url_is_creator=true
url_creator=${kept[1]}
url_scope=${kept[0]}
url_kind="creator"
return 0
fi
fi
gitparts=(${kept[@]+"${kept[@]}"})
if [[ $url_host == "modelscope.cn" ]]; then
if [[ ${kept[0]} == "models" ]]; then
url_kind="model"
gitparts=("${kept[@]:1}")
elif [[ ${kept[0]} == "datasets" ]]; then
url_kind="dataset"
fi
if [[ ${#gitparts[@]} -lt 2 ]]; then
log_line "reject: ModelScope URL needs owner/name after models|datasets: $(redact_one "$raw")"
return 1
fi
elif [[ $url_host == "huggingface.co" ]]; then
if [[ ${kept[0]} == "datasets" ]]; then
url_kind="dataset"; url_hf_type="dataset"
elif [[ ${kept[0]} == "spaces" ]]; then
url_kind="space"; url_hf_type="space"
else
url_kind="model"; url_hf_type="model"
fi
if [[ $url_hf_type != "model" && ${#kept[@]} -lt 3 ]]; then
log_line "reject: Hugging Face datasets/spaces URL needs owner/name: $(redact_one "$raw")"
return 1
fi
fi
if [[ ${#gitparts[@]} -lt 2 ]]; then
log_line "reject: need at least owner/repo: $(redact_one "$raw")"
return 1
fi
url_git_path=$(IFS=/; printf '%s' "${gitparts[*]}")
url_folder_path=$(IFS=/; printf '%s' "${kept[*]}")
if [[ $url_host == "huggingface.co" ]]; then
url_hf_id=${url_folder_path#datasets/}
url_hf_id=${url_hf_id#spaces/}
fi
return 0
}
build_git_url(){
case $url_host in
modelscope.cn)
printf 'https://www.modelscope.cn/%s.git' "$url_git_path"
return 0 ;;
esac
printf '%s://%s/%s.git' "$url_scheme" "$url_authority" "$url_git_path"
}
build_folder_path(){ printf '%s/%s' "$url_folder_host" "$url_folder_path"; }
category_fix(){
local s=$1
s=$(trim_whitespace "$s")
s=${s// /_}
printf '%s' "$s"
}
category_valid(){
local s=$1 seg depth=0
local -a segs=()
if [[ ${#s} -lt 1 || ${#s} -gt 64 ]]; then return 1; fi
if [[ $s == /* || $s == */ ]]; then return 1; fi
IFS='/' read -r -a segs <<< "$s"
for seg in ${segs[@]+"${segs[@]}"}; do
if [[ -z $seg ]]; then return 1; fi
if [[ $seg == "." || $seg == ".." ]]; then return 1; fi
if [[ ! $seg =~ ^[A-Za-z0-9_-]+$ ]]; then return 1; fi
depth=$((depth+1))
done
if [[ $depth -lt 1 || $depth -gt 4 ]]; then return 1; fi
return 0
}
prompt_category(){
local answer fixed
prompt_category_result=""
while :; do
log_plain "  ⚠️ renaming a category does NOT move an existing archive: the old copy is"
log_plain "     orphaned and the repo is downloaded again at the new path (no relocation)."
ask answer "🏷️ CATEGORY (folder levels above the host folder)
[Enter] no category
[type a name] 1-64 chars total, A-Z a-z 0-9 _ - only; spaces become _
[type a/b] / makes subfolders: up to 4 levels, each level non-empty
[q] quit"
if [[ -z $answer ]]; then
prompt_category_result=""
return 0
fi
fixed=$(category_fix "$answer")
if [[ $fixed != "$answer" ]]; then
log_line "category spaces replaced with _: '$answer' -> '$fixed'"
fi
if category_valid "$fixed"; then
prompt_category_result=$fixed
return 0
fi
log_line "category rule: 1-64 chars total, A-Z a-z 0-9 _ - per level; / separates up to 4 levels"
log_line "refused: empty levels (a//b, /a, a/), '.' or '..' levels, dots and other characters"
done
}
ask_category_again(){
local i
prompt_category
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ -z ${it_cat[i]} ]]; then
it_cat[i]=$prompt_category_result
if [[ ${it_kind[i]} == "repo" ]] && parse_source_url "${it_url[i]}"; then
it_key[i]="${it_cat[i]}|$url_host|$url_folder_path"
fi
fi
done
build_targets
log_line "category applied to every line without a [category] header: ${prompt_category_result:-<none>}"
return 0
}
reset_items(){
it_line=(); it_url=(); it_cat=(); it_kind=(); it_status=(); it_action=(); it_reason=(); it_verdict=()
it_giturl=(); it_folder=(); it_key=(); it_target=(); it_commits=(); it_size=(); it_src=()
it_host=(); it_scheme=(); it_cname=(); it_cscope=(); it_skipped=(); it_root=(); it_cached=(); it_refused=()
seen_key=()
}
add_item(){
local url=$1 cat=$2 lno=$3 csrc=$4
local idx=${#it_url[@]}
it_line[idx]=$lno
it_url[idx]=$url
it_cat[idx]=$cat
it_src[idx]=$csrc
it_action[idx]="not-attempted"
it_status[idx]="SKIPPED"
it_commits[idx]="-"
it_size[idx]="-"
it_target[idx]=""
it_root[idx]=""
it_giturl[idx]=""
it_key[idx]=""
it_folder[idx]=""
it_host[idx]=""
it_scheme[idx]=""
it_cname[idx]=""
it_cscope[idx]=""
it_skipped[idx]=""
it_cached[idx]=""
it_refused[idx]=false
if parse_source_url "$url"; then
it_host[idx]=$url_host
it_scheme[idx]=$url_scheme
if [[ $url_kind == "page" ]]; then
it_kind[idx]="page"
it_verdict[idx]=$verdict_ok
it_status[idx]="SKIPPED"
it_action[idx]="skipped"
it_reason[idx]="not a repository page"
it_refused[idx]=true
elif [[ $url_is_creator == true ]]; then
it_kind[idx]="creator"
it_verdict[idx]=$verdict_ok
it_reason[idx]="creator listing (expands at pre-flight)"
it_cname[idx]=$url_creator
it_cscope[idx]=$url_scope
else
it_kind[idx]="repo"
it_verdict[idx]=$verdict_ok
it_reason[idx]="parsed"
it_giturl[idx]=$(build_git_url)
it_folder[idx]=$(build_folder_path)
it_key[idx]="$cat|$url_host|$url_folder_path"
log_line "parsed line $lno: host=$url_host type=$url_kind"
log_line "  git URL : $(redact_one "${it_giturl[idx]}")"
log_line "  folder  : ${it_folder[idx]}"
fi
else
it_kind[idx]="repo"
it_verdict[idx]=$verdict_bad
it_status[idx]="BAD"
it_action[idx]="failed"
it_reason[idx]="INVALID URL (see log)"
it_refused[idx]=true
fi
return 0
}
parse_input_stream(){
local src=$1 line trimmed ctext fixed lno=0 b
local -a badcats=()
local curcat=""
declare -A seen_header=()
while IFS= read -r line || [[ -n $line ]]; do
lno=$((lno+1))
trimmed=$(trim_whitespace "$line")
if [[ -z $trimmed ]]; then continue; fi
if [[ $trimmed == \#* ]]; then continue; fi
if [[ $trimmed == \[*\] ]]; then
ctext=${trimmed#\[}
ctext=${ctext%\]}
fixed=$(category_fix "$ctext")
if ! category_valid "$fixed"; then
badcats+=("line $lno: [$ctext]")
continue
fi
if [[ $fixed != "$ctext" ]]; then
log_line "category spaces replaced with _: '$ctext' -> '$fixed' (line $lno)"
fi
if [[ -n ${seen_header[$fixed]:-} ]]; then
log_line "note: duplicate category header [$fixed] merges with the earlier one (line $lno)"
fi
seen_header[$fixed]=1
curcat=$fixed
log_line "category now: [$curcat] (line $lno)"
continue
fi
add_item "$trimmed" "$curcat" "$lno" ""
done < "$src"
if [[ ${#badcats[@]} -gt 0 ]]; then
log_line "REFUSE WHOLE INPUT: invalid category headers; nothing will be downloaded"
for b in "${badcats[@]}"; do
log_line "  $b"
done
log_line "category rule: 1-64 chars total, A-Z a-z 0-9 _ - per level; / separates up to 4 levels"
log_line "refused: empty levels (a//b, /a, a/), '.' or '..' levels, dots and other characters"
reset_items
return 1
fi
return 0
}
dedupe_items(){
local i k first
declare -A hostfirst=()
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} != "repo" ]]; then continue; fi
if [[ ${it_verdict[i]} -ne $verdict_ok ]]; then continue; fi
k=${it_key[i]}
if [[ -n ${seen_key[$k]:-} ]]; then
first=${seen_key[$k]}
log_line "duplicate collapse: line ${it_line[i]} covered by line $first (same category, host and repo)"
it_status[i]="SKIPPED"
it_action[i]="skipped"
it_reason[i]="duplicate of line $first"
it_refused[i]=true
it_key[i]=""
continue
fi
seen_key[$k]=$i
if [[ -z ${hostfirst[${it_folder[i]}]:-} ]]; then
hostfirst[${it_folder[i]}]=${it_cat[i]}
elif [[ ${hostfirst[${it_folder[i]}]} != "${it_cat[i]}" ]]; then
log_line "note: same repo under two categories = two separate archives: ${it_folder[i]}"
fi
done
return 0
}
build_targets(){
local i r
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} == "repo" && -n ${it_folder[i]} ]]; then
r=$(root_for_host "${it_host[i]}")
it_root[i]=$r
it_target[i]="$r/repo/${it_cat[i]:+${it_cat[i]}/}${it_folder[i]}"
fi
done
return 0
}
probe_item(){
local idx=$1 out rc=0 v=0 clean kind
clean=${it_giturl[idx]}
out=$(new_temp)
log_line "pre-flight probe (transfers nothing): git ls-remote $(redact_one "$clean") HEAD"
run_logged_capture "$out" git "${git_rewrite_args[@]}" ls-remote -- "$clean" HEAD || rc=$?
if [[ $rc -eq 0 ]]; then
it_reason[idx]="probe OK"
log_line "probe OK: $(redact_one "$clean")"
return 0
fi
classify_failure "$rc" "$out" || v=$?
if [[ $v == "$verdict_env" ]]; then
it_verdict[idx]=$verdict_env
it_status[idx]="ENV-FAIL"
it_action[idx]="not-attempted"
it_reason[idx]=$(failure_reason "pre-flight probe could not read the local environment")
log_line "probe ENV-FAIL (exit $rc): local environment, not a dead link"
return 0
fi
if [[ $v == "$verdict_network" || $v == "$verdict_unknown" ]]; then
it_verdict[idx]=$verdict_unknown
it_reason[idx]="probe network/unknown; clone will still be attempted"
log_line "probe UNKNOWN (exit $rc); a wifi blip never pre-emptively kills a link: $(redact_one "$clean")"
return 0
fi
kind=$(classify_access "$out")
it_verdict[idx]=$verdict_bad
it_status[idx]="BAD"
it_action[idx]="not-attempted"
it_refused[idx]=true
if [[ $kind == "MISSING" ]]; then
it_reason[idx]="DEAD (proven not-found); skipped, comment it out manually"
log_line "probe DEAD: $(redact_one "$clean")"
elif [[ $kind == "AUTH" || $kind == "GATED" ]]; then
it_reason[idx]="DEAD or NO ACCESS; fix: $(access_hint "${it_host[idx]}")"
log_line "probe refused (exit $rc, $kind): $(redact_one "$clean")"
log_line "note: GitHub and GitLab answer 401/403 for a repo that does not exist too, so a missing repo and a private repo look identical here"
else
it_reason[idx]="probe refused (${kind:-other}); zero retries"
log_line "probe BAD (exit $rc, ${kind:-unclassified}): $(redact_one "$clean")"
fi
return 0
}
preflight(){
local i problems=0 answer vn
log_section "🔎 PRE-FLIGHT (parse -> expand creators -> dedupe -> probe)"
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} == "creator" ]]; then
expand_creator "$i"
fi
done
dedupe_items
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} == "repo" && -z ${it_src[i]} && ${it_verdict[i]} -eq $verdict_ok && -n ${it_key[i]} ]]; then
probe_item "$i"
fi
done
build_targets
local table=""
table+="PRE-FLIGHT REPORT:"$'
'
table+="LINE  VERDICT  REASON  URL"$'
'
for i in ${it_url[@]+"${!it_url[@]}"}; do
vn=$(verdict_name "${it_verdict[i]}")
if [[ ${it_kind[i]} == "creator" || ${it_kind[i]} == "page" ]]; then vn=${it_status[i]}; fi
table+="${it_line[i]}  $vn  ${it_reason[i]}  $(redact_one "${it_url[i]}")"$'
'
if [[ ${it_kind[i]} == "repo" && ${it_verdict[i]} -ne $verdict_ok && ${it_action[i]} != "skipped" ]]; then
problems=$((problems+1))
fi
if [[ ${it_kind[i]} == "creator" && ${it_action[i]} != "expanded" && ${it_status[i]} != "SKIPPED" ]]; then
problems=$((problems+1))
fi
done
preflight_text=$table
log_plain "$table"
if [[ $problems -gt 0 ]]; then
log_line "⚠️ problems found: $problems (dead or refused links are never downloaded)"
ask answer "[Enter] continue with the viable links only
[q] quit without downloading"
fi
return 0
}
is_git_repo(){ git -C "$1" rev-parse --git-dir >/dev/null 2>&1; }
path_is_lfs_managed(){
local repo=$1 rel=$2 field path="" attr="" val="" status="" count=0
while IFS= read -r -d '' field; do
case $count in
0) path=$field ;;
1) attr=$field ;;
2) val=$field ;;
3) status=$field ;;
*) return 2 ;;
esac
count=$((count+1))
done < <(git -C "$repo" check-attr -z filter -- "$rel" 2>/dev/null; printf 'RC=%s\0' "$?")
if [[ $count -ne 4 || $status != "RC=0" || $path != "$rel" || $attr != "filter" ]]; then return 2; fi
case ${val,,} in
lfs|xet) return 0 ;;
*) return 1 ;;
esac
}
pointer_scan(){
local repo=$1 inv entry mode rel file sig count=0 attr_rc=0
local -a pending=()
inv=$(new_temp)
if ! git -C "$repo" ls-files -s -z > "$inv" 2>/dev/null; then
printf -- '-1
'
return "$verdict_unknown"
fi
while IFS= read -r -d '' entry; do
mode=${entry%% *}
rel=${entry#*$'\t'}
if [[ -z $rel ]]; then continue; fi
case $mode in
160000|120000) continue ;;
esac
file=$repo/$rel
if [[ ! -f $file || ! -r $file ]]; then
count=$((count+1))
pending+=("$rel")
continue
fi
sig=""
IFS= read -r -n 64 sig < "$file" 2>/dev/null || true
case $sig in
"version https://git-lfs.github.com/spec/v1"*|"# xet version"*)
attr_rc=0
path_is_lfs_managed "$repo" "$rel" || attr_rc=$?
if [[ $attr_rc -eq 0 || $attr_rc -eq 2 ]]; then
count=$((count+1))
pending+=("$rel")
fi ;;
esac
done < "$inv"
printf '%s
' "$count"
for rel in ${pending[@]+"${pending[@]}"}; do
printf 'POINTER\t%s
' "$rel"
done
if [[ $count -eq 0 ]]; then return "$verdict_ok"; fi
return "$verdict_bad"
}
scan_count(){
local first=${1%%$'
'*}
if [[ $first == "-1" ]]; then
printf -- '-1'
elif is_number "$first"; then
printf '%s' "$first"
else
printf -- '-1'
fi
}
register_local_filters(){
local repo=$1 rc=0
git -C "$repo" lfs install --local >/dev/null 2>&1 || rc=$?
if [[ $rc -ne 0 ]]; then
log_line "WARNING: git lfs install --local failed (exit $rc); re-smudge may not work"
fi
if [[ $have_git_xet == true ]]; then
git -C "$repo" xet install --local >/dev/null 2>&1 || log_line "note: git-xet local registration reported an issue (the filter may already be registered; global config is never written)"
fi
return 0
}
clone_fresh(){
local clean=$1 target=$2 host=$3 out rc=0 v=0
local -a mode_args=()
out=$(new_temp)
if host_token_present "$host"; then
if [[ $auth_helper_ready == true ]]; then
auth_used=true
else
auth_used=false
log_line "WARNING: token configured for $host but the git credential helper is unavailable; fetch will fail closed"
fi
else
auth_used=false
fi
case $opt_clone_mode in
archive) mode_args=(--no-single-branch); log_line "clone: archive mode - smudge OFF, full history, all branches and tags" ;;
standard) log_line "clone: standard mode - smudge OFF, stock git clone ref scope (full history, branches and tags; no PR/MR refs)" ;;
shallow) mode_args=(--depth 1); log_line "clone: shallow mode - smudge OFF, latest commit of the default branch only (--depth 1, single branch); NOT an archive" ;;
esac
log_line "clone URL (clean form): $(redact_one "$clean")"
log_line "authenticated fetch: $auth_used (credential helper; token never in URL or argv)"
log_line "clone target: $target"
log_line "git's progress streams below through the redaction filter; an interactive terminal also gets a rendered bar (never bypasses redaction)"
run_clone_capture "$out" env GIT_LFS_SKIP_SMUDGE=1 git "${git_rewrite_args[@]}" "${smudge_off_args[@]}" \
clone ${mode_args[@]+"${mode_args[@]}"} --verbose --progress -- "$clean" "$target" || rc=$?
if [[ $rc -ne 0 ]]; then
classify_failure "$rc" "$out" || v=$?
log_line "clone failed (exit $rc): $(verdict_name "$v")"
log_line "any partial files are LEFT on disk at: $target (passiveclone never auto-deletes an archive)"
return "$v"
fi
if ! git -C "$target" rev-parse --verify HEAD >/dev/null 2>&1; then
log_line "clone exited 0 but HEAD does not resolve: BAD (an empty husk is not success)"
return "$verdict_bad"
fi
if [[ $opt_clone_mode == shallow ]]; then
log_line "clone complete: depth-1 history present (current commit only), binaries are still pointers at this stage"
else
log_line "clone complete: full history present, binaries are still pointers at this stage"
fi
return "$verdict_ok"
}
discover_default_branch(){
local repo=$1 sym listing first
default_branch=""
if sym=$(git -C "$repo" symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null); then
default_branch=${sym#refs/remotes/origin/}
fi
if [[ -z $default_branch ]]; then
if ! git -C "$repo" "${git_rewrite_args[@]}" remote set-head origin --auto >/dev/null 2>&1; then
log_line "note: remote set-head --auto failed; trying ls-remote --symref origin HEAD"
fi
if sym=$(git -C "$repo" symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null); then
default_branch=${sym#refs/remotes/origin/}
fi
fi
if [[ -z $default_branch ]]; then
listing=$(new_temp)
if git -C "$repo" "${git_rewrite_args[@]}" ls-remote --symref origin HEAD > "$listing" 2>/dev/null; then
while IFS= read -r first; do
case $first in
ref:*$'\t'HEAD)
first=${first#ref: }
first=${first%%$'\t'*}
case $first in
refs/heads/?*) default_branch=${first#refs/heads/} ;;
esac
break ;;
esac
done < "$listing"
fi
fi
if [[ -z $default_branch ]]; then
log_line "default-branch discovery failed at every step (origin/HEAD unset, set-head failed, ls-remote --symref gave no HEAD): branch UNKNOWN (fail closed, no guessed fallback)"
return 1
fi
log_line "discovered default branch: $default_branch (from origin/HEAD or remote symref; never hardcoded)"
return 0
}
extra_refspec_for_host(){
local host=$1
case $host in
huggingface.co)
if [[ $opt_hf_pr_refs == true ]]; then printf '%s' '+refs/pr/*:refs/remotes/origin/pr/*'; fi ;;
github.com)
if [[ $opt_github_pull_refs == true ]]; then printf '%s' '+refs/pull/*/head:refs/remotes/origin/pull/*'; fi ;;
gitlab.com)
if [[ $opt_gitlab_mr_refs == true ]]; then printf '%s' '+refs/merge-requests/*/head:refs/remotes/origin/mr/*'; fi ;;
esac
return 0
}
extra_refs_present(){
local repo=$1 host=$2 ns="" found
case $host in
huggingface.co) ns=pr ;;
github.com) ns=pull ;;
gitlab.com) ns=mr ;;
*) return 0 ;;
esac
if ! found=$(git -C "$repo" for-each-ref --count=1 --format='%(refname)' "refs/remotes/origin/$ns" 2>/dev/null); then
return 2
fi
if [[ -n $found ]]; then
case $host in
huggingface.co) printf '%s' '+refs/pr/*:refs/remotes/origin/pr/*' ;;
github.com) printf '%s' '+refs/pull/*/head:refs/remotes/origin/pull/*' ;;
gitlab.com) printf '%s' '+refs/merge-requests/*/head:refs/remotes/origin/mr/*' ;;
esac
fi
return 0
}
history_sync(){
local repo=$1 host=$2 out rc=0 v=0 shallow listing b current spec made=0 preserve=""
local -a specs=()
out=$(new_temp)
spec=$(extra_refspec_for_host "$host")
if [[ $opt_clone_mode != archive ]]; then
spec=""
fi
shallow=$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null) || shallow=""
if [[ $shallow != "true" && $shallow != "false" ]]; then
log_line "shallow state unreadable: UNKNOWN (never assumed false)"
return "$verdict_unknown"
fi
if [[ $opt_clone_mode == shallow && $shallow == "true" ]]; then
if ! discover_default_branch "$repo"; then
log_line "shallow history sync: default branch UNKNOWN (fail closed; no fetch attempted)"
return "$verdict_unknown"
fi
if ! git -C "$repo" rev-parse --verify --quiet "refs/remotes/origin/$default_branch" >/dev/null 2>&1; then
log_line "discovered default branch has no remote ref: BAD"
return "$verdict_bad"
fi
log_line "history sync (shallow): fetch --depth 1 --prune origin +refs/heads/$default_branch:refs/remotes/origin/$default_branch"
log_line "shallow mode: current commit only; the previous tip becomes unreachable (this is NOT a full-history archive)"
rc=0
run_logged_capture "$out" env GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" "${git_rewrite_args[@]}" fetch --depth 1 --prune origin "+refs/heads/$default_branch:refs/remotes/origin/$default_branch" || rc=$?
if [[ $rc -ne 0 ]]; then
classify_failure "$rc" "$out" || v=$?
log_line "shallow history fetch failed (exit $rc): $(verdict_name "$v")"
return "$v"
fi
shallow=$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null) || shallow=""
if [[ $shallow != "true" ]]; then
log_line "shallow state after fetch is not shallow: UNKNOWN (fail closed)"
return "$verdict_unknown"
fi
return "$verdict_ok"
fi
if [[ $opt_clone_mode == shallow && $shallow == "false" ]]; then
log_line "shallow mode applies to NEW clones only: this repo already has full history; updating without truncation (never downgrade)"
fi
if [[ $opt_clone_mode != archive && -z $spec ]]; then
if ! preserve=$(extra_refs_present "$repo" "$host"); then
log_line "extra refs: ref listing failed; ref state UNKNOWN (fail closed)"
return "$verdict_unknown"
fi
if [[ -n $preserve ]]; then
spec=$preserve
log_line "preservation: this repo already carries PR/MR refs for $host; keeping them in the fetch (standard/shallow mode never deletes archived refs)"
fi
fi
specs=('+refs/heads/*:refs/remotes/origin/*')
if [[ -n $spec ]]; then
specs+=("$spec")
log_line "history sync: fetch --prune --tags origin (heads + tags + the extra refs enabled this run)"
log_line "extra refs in the same fetch: $spec (one fetch keeps --prune from deleting them)"
else
log_line "history sync: fetch --prune --tags origin +refs/heads/*:refs/remotes/origin/*"
log_line "extra refs: none enabled for this host this run"
case $host in
huggingface.co|github.com|gitlab.com)
if [[ $opt_clone_mode == archive ]]; then
log_line "note: --prune also removes pr/pull/mr refs an earlier run archived with extras enabled"
fi ;;
esac
fi
run_logged_capture "$out" env GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" "${git_rewrite_args[@]}" \
fetch --prune --tags origin "${specs[@]}" || rc=$?
if [[ $rc -ne 0 && ${#specs[@]} -gt 1 ]]; then
if grep -q "expected 'acknowledgments'" -- "$out" 2>/dev/null || grep -Eqi 'no such ref|couldn.t find remote ref|no matching refs' -- "$out" 2>/dev/null; then
log_line "extra refs: the remote has none (normal for an empty PR/MR set) - NOTICE, not a failure"
log_line "retrying the fetch with heads and tags only"
rc=0
run_logged_capture "$out" env GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" "${git_rewrite_args[@]}" \
fetch --prune --tags origin '+refs/heads/*:refs/remotes/origin/*' || rc=$?
fi
fi
if [[ $rc -ne 0 ]]; then
classify_failure "$rc" "$out" || v=$?
log_line "history fetch failed (exit $rc): $(verdict_name "$v")"
return "$v"
fi
shallow=$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null) || shallow=""
if [[ $shallow != "true" && $shallow != "false" ]]; then
log_line "shallow state unreadable: UNKNOWN (never assumed false)"
return "$verdict_unknown"
fi
if [[ $shallow == "true" ]]; then
log_line "shallow repository detected: fetch --unshallow --tags (before any integrity check)"
rc=0
run_logged_capture "$out" git -C "$repo" "${git_rewrite_args[@]}" fetch --unshallow --tags origin || rc=$?
if [[ $rc -ne 0 ]]; then
classify_failure "$rc" "$out" || v=$?
log_line "unshallow failed (exit $rc): $(verdict_name "$v"); history is still SHALLOW"
return "$v"
fi
shallow=$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null) || shallow=""
if [[ $shallow != "false" ]]; then
log_line "still shallow after unshallow: BAD"
return "$verdict_bad"
fi
log_line "unshallow complete: full history restored"
fi
if ! discover_default_branch "$repo"; then
log_line "history sync: default branch UNKNOWN (fail closed; no branch sync attempted)"
return "$verdict_unknown"
fi
if ! git -C "$repo" rev-parse --verify --quiet "refs/remotes/origin/$default_branch" >/dev/null 2>&1; then
log_line "discovered default branch has no remote ref: BAD"
return "$verdict_bad"
fi
if [[ $opt_clone_mode == archive ]]; then
current=$(git -C "$repo" symbolic-ref --short -q HEAD 2>/dev/null) || current=""
listing=$(new_temp)
if ! git -C "$repo" for-each-ref --format='%(refname:strip=3)' refs/remotes/origin > "$listing" 2>/dev/null; then
log_line "remote branch listing failed: UNKNOWN"
return "$verdict_unknown"
fi
while IFS= read -r b; do
case $b in
""|HEAD|pr/*|pull/*|mr/*) continue ;;
esac
if [[ $b == "$current" ]]; then continue; fi
if git -C "$repo" branch --force "$b" "refs/remotes/origin/$b" >/dev/null 2>&1; then
made=$((made+1))
else
log_line "WARNING: could not create local branch $b"
fi
done < "$listing"
log_line "local branches created/refreshed for offline browsing: $made"
else
log_line "local branch mirroring: archive mode only; skipped in $opt_clone_mode mode (existing local branches are never deleted)"
fi
return "$verdict_ok"
}
hf_refresh_stale(){
local repo=$1 listing rel ptr pl want_size want_oid got got_sha n=0 nohash=0 unreadable=0 skipped=0 absent=0
listing=$(new_temp)
if ! git -C "$repo" lfs ls-files -n > "$listing" 2>/dev/null; then
log_line "stale-payload check: LFS listing unreadable; the pointer scan and enabled checks still run"
return 0
fi
while IFS= read -r rel; do
if [[ -z $rel ]]; then continue; fi
if [[ ! -f $repo/$rel || -L $repo/$rel ]]; then
absent=$((absent+1))
continue
fi
if ! ptr=$(git -C "$repo" cat-file blob ":$rel" 2>/dev/null); then
unreadable=$((unreadable+1))
continue
fi
case $ptr in
"version https://git-lfs.github.com/spec/v1"*) : ;;
*) skipped=$((skipped+1)); continue ;;
esac
want_size=""
want_oid=""
while IFS= read -r pl; do
case $pl in
"oid sha256:"*) want_oid=${pl#oid sha256:} ;;
"size "*) want_size=${pl#size } ;;
esac
done < <(printf '%s\n' "$ptr")
if ! is_number "$want_size" || [[ ! $want_oid =~ ^[0-9a-f]{64}$ ]]; then
skipped=$((skipped+1))
continue
fi
if ! got=$(stat -c %s -- "$repo/$rel" 2>/dev/null); then
unreadable=$((unreadable+1))
continue
fi
if [[ $got != "$want_size" ]]; then
n=$((n+1))
log_line "stale-size: '$rel' is $got bytes but this checkout declares $want_size - refreshing it"
rm -f -- "$repo/$rel"
continue
fi
if [[ $have_sha256 != true ]]; then
nohash=$((nohash+1))
continue
fi
if ! got_sha=$(sha256_file "$repo/$rel"); then
unreadable=$((unreadable+1))
log_line "stale-content: cannot SHA-256 the materialized '$rel' (unreadable file or hashing tool failed); content staleness is UNPROVEN for this file"
continue
fi
if [[ $got_sha != "$want_oid" ]]; then
n=$((n+1))
log_line "stale-hash: '$rel' matches the declared size $want_size but its SHA-256 $got_sha differs from the pointer oid $want_oid - refreshing it"
rm -f -- "$repo/$rel"
fi
done < "$listing"
if [[ $n -gt 0 ]]; then
log_line "stale-payload check: $n file(s) held an older version's bytes (declared size or SHA-256 differed); removed so materialization fetches the current ones"
fi
if [[ $nohash -gt 0 ]]; then
log_line "stale-payload check: SHA-256 tool unavailable; matched size for $nohash file(s) but could NOT compare content (same-size stale payloads may remain) - never cached"
fi
if [[ $unreadable -gt 0 ]]; then
log_line "stale-payload check: $unreadable file(s) could not be read or hashed; content staleness UNPROVEN for them"
fi
if [[ $skipped -gt 0 ]]; then
log_line "stale-payload check: $skipped LFS-listed path(s) had no parseable git-lfs pointer size+oid (Xet or non-pointer object); skipped honestly, not proven fresh"
fi
if [[ $absent -gt 0 ]]; then
log_line "stale-payload check: $absent LFS-listed path(s) are absent or not regular materialized files in the checkout; nothing to compare yet (materialization and verification still decide)"
fi
if [[ $n -eq 0 && $nohash -eq 0 && $unreadable -eq 0 && $skipped -eq 0 && $absent -eq 0 ]]; then
log_line "stale-payload check: every LFS file matches the declared size and SHA-256 oid"
fi
return 0
}
cache_changed=true
cache_before_refs=""
cache_before_links=""
cache_fp(){
if [[ $have_cksum != true ]]; then printf ''; return 1; fi
local out
out=$(cksum 2>/dev/null) || { printf ''; return 1; }
if [[ -z $out ]]; then printf ''; return 1; fi
printf '%s' "$out"
return 0
}
cache_capture_before(){
local repo=$1 ctmp
cache_work=false
cache_changed=true
cache_before_refs=""
cache_before_links=""
cache_before_device=""
if ! is_git_repo "$repo"; then return 0; fi
cache_before_device=$(path_device "$repo")
ctmp=$(new_temp)
if { git -C "$repo" for-each-ref --format='%(refname) %(objectname)' && git -C "$repo" rev-parse HEAD; } > "$ctmp" 2>/dev/null; then
cache_before_refs=$(cache_fp < "$ctmp") || cache_before_refs=""
fi
if git -C "$repo" ls-files -s > "$ctmp" 2>/dev/null; then
grep '^160000 ' "$ctmp" > "$ctmp.l" 2>/dev/null || true
cache_before_links=$(cache_fp < "$ctmp.l") || cache_before_links=""
fi
return 0
}
update_existing(){
local repo=$1 clean=$2 host=$3 rc=0 v=0 rev_before rev_after current repaired=false after_refs after_links ctmp reset_out
update_moved=false
log_line "update: origin URL kept clean; credentials are supplied only by the git credential helper"
if ! git -C "$repo" remote set-url origin "$clean"; then
log_line "could not set origin URL: BAD"
return "$verdict_bad"
fi
rev_before=$(git -C "$repo" rev-parse HEAD 2>/dev/null) || rev_before=""
history_sync "$repo" "$host" || v=$?
if [[ $v -ne $verdict_ok ]]; then return "$v"; fi
if [[ -z $rev_before ]] || ! git -C "$repo" merge-base "$rev_before" "refs/remotes/origin/$default_branch" >/dev/null 2>&1; then
repaired=true
if [[ $opt_clone_mode == shallow ]]; then
log_line "shallow rollover: the previous tip is not in the new shallow history; resetting to the current upstream tip"
else
log_line "fake-root detected: local history shares no merge-base with upstream; resetting to real upstream"
fi
fi
rev_before=$(git -C "$repo" rev-parse HEAD 2>/dev/null) || rev_before=""
rc=0
reset_out=$(new_temp)
if [[ $host == "huggingface.co" ]]; then
log_line "reset --mixed (moves HEAD + index, leaves already-downloaded binaries alone)"
run_logged_capture "$reset_out" env GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" "${git_rewrite_args[@]}" reset --mixed "refs/remotes/origin/$default_branch" || rc=$?
else
log_line "reset --hard (deliberate force-sync to upstream)"
run_logged_capture "$reset_out" env GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" "${git_rewrite_args[@]}" reset --hard "refs/remotes/origin/$default_branch" || rc=$?
fi
if [[ $rc -ne 0 ]]; then
v=0
classify_failure "$rc" "$reset_out" || v=$?
log_line "reset failed (exit $rc): $(verdict_name "$v") (never reported as up-to-date)"
return "$v"
fi
current=$(git -C "$repo" symbolic-ref --short -q HEAD 2>/dev/null) || current=""
if [[ -n $current ]]; then
if [[ $current != "$default_branch" ]]; then
git -C "$repo" branch -M "$default_branch" >/dev/null 2>&1 || log_line "WARNING: branch rename to $default_branch failed"
fi
else
git -C "$repo" branch --force "$default_branch" "refs/remotes/origin/$default_branch" >/dev/null 2>&1 || true
git -C "$repo" symbolic-ref HEAD "refs/heads/$default_branch" >/dev/null 2>&1 || true
git -C "$repo" "${git_rewrite_args[@]}" reset --mixed "refs/remotes/origin/$default_branch" >/dev/null 2>&1 || true
log_line "detached HEAD attached to local branch $default_branch without touching the working tree"
fi
git -C "$repo" branch --set-upstream-to="origin/$default_branch" "$default_branch" >/dev/null 2>&1 || true
if [[ $host != "huggingface.co" ]]; then
log_line "note: tracked files were force-synced by reset --hard; binaries are re-materialized next"
else
log_line "note: no blanket worktree rewrite on HF (that would re-copy every binary); missing/stub files are restored by materialization"
fi
rc=0
git -C "$repo" clean -fd -e .cache >/dev/null 2>&1 || rc=$?
if [[ $rc -ne 0 ]]; then
log_line "WARNING: git clean reported an issue (exit $rc); extra untracked files may remain"
fi
if [[ $host == "huggingface.co" ]]; then
hf_refresh_stale "$repo"
fi
if [[ $repaired == true ]]; then
git -C "$repo" reflog expire --expire=now --all >/dev/null 2>&1 || true
git -C "$repo" gc --prune=now --quiet >/dev/null 2>&1 || true
if [[ $opt_clone_mode == shallow ]]; then
log_line "shallow rollover: unreachable objects expired and pruned (the old tip is gone by design in shallow mode)"
else
log_line "REPAIRED: fake local objects expired and pruned (reported as repaired, never as a re-download)"
fi
fi
rev_after=$(git -C "$repo" rev-parse HEAD 2>/dev/null) || rev_after=""
if [[ -n $rev_before && -n $rev_after && $rev_before != "$rev_after" ]]; then
update_moved=true
log_line "commit comparison: $rev_before -> $rev_after (UPDATED)"
else
log_line "commit comparison: HEAD unchanged at ${rev_after:-unknown} (UP-TO-DATE; enabled checks still run)"
fi
after_refs=""
after_links=""
ctmp=$(new_temp)
if { git -C "$repo" for-each-ref --format='%(refname) %(objectname)' && git -C "$repo" rev-parse HEAD; } > "$ctmp" 2>/dev/null; then
after_refs=$(cache_fp < "$ctmp") || after_refs=""
fi
if git -C "$repo" ls-files -s > "$ctmp" 2>/dev/null; then
grep '^160000 ' "$ctmp" > "$ctmp.l" 2>/dev/null || true
after_links=$(cache_fp < "$ctmp.l") || after_links=""
fi
if [[ -n $cache_before_refs && -n $after_refs && $cache_before_refs == "$after_refs" && -n $cache_before_links && -n $after_links && $cache_before_links == "$after_links" ]]; then
cache_changed=false
log_line "verification cache: refs and gitlinks unchanged by the fetch (per-check reuse may be considered)"
else
cache_changed=true
log_line "verification cache: refs or gitlinks changed (or unreadable) this run; the affected checks run fresh"
fi
return "$verdict_ok"
}
husk_action=""
husk_menu(){
local target=$1 a
husk_action=""
blank
sep
log_line "⚠️ this folder has files but NO readable git history (a crash can leave such a husk): $target"
log_line "passiveclone will not silently delete it. Choose what to do:"
ask a "[1] rename it aside to <name>.broken-<timestamp>, then fresh clone (nothing destroyed)
[2] DELETE this whole repo folder (files + .git), then fresh clone (you elect this; announced)
[3] keep the files and re-attach (git init + fetch + force-reset; reuses existing bytes)
[Enter] skip this repo (report BAD, touch nothing)
[q] quit"
case $a in
1) husk_action=rename ;;
2) husk_action=delete ;;
3) husk_action=attach ;;
"") husk_action=skip ;;
*) husk_action=skip ;;
esac
return 0
}
integrate_submodules(){
local repo=$1 out rc=0 v=0
if [[ ! -f $repo/.gitmodules ]]; then
log_line "submodules: none declared in this checkout"
return "$verdict_ok"
fi
if [[ $opt_submodules != true ]]; then
log_line "submodules SKIPPED by user this run (.gitmodules exists) - the archive is NOT complete without them"
return "$verdict_ok"
fi
log_line "submodules: update --init --recursive (separate step; cannot take the main repo down)"
out=$(new_temp)
run_logged_capture "$out" git -C "$repo" "${git_rewrite_args[@]}" submodule update --init --recursive || rc=$?
if [[ $rc -ne 0 ]]; then
classify_failure "$rc" "$out" || v=$?
if [[ $v == "$verdict_env" ]]; then
log_line "submodule update hit a local environment failure: ENV-FAIL, not corruption; aborting"
return "$verdict_env"
fi
if [[ $v == "$verdict_network" ]]; then
log_line "submodule update hit the network: NETWORK-SKIP, retry next run"
return "$verdict_network"
fi
log_line "submodule update failed (exit $rc): BAD, continuing to materialization and verification"
return "$verdict_bad"
fi
log_line "submodules: recursive update complete"
return "$verdict_ok"
}
strategy_lfs_pull(){
local repo=$1 out=$2 rc=0 v=0
log_line "materialization strategy 1: git lfs pull with smudge explicitly ON"
run_logged_capture "$out" env GIT_LFS_SKIP_SMUDGE=0 git -C "$repo" "${git_rewrite_args[@]}" lfs pull origin || rc=$?
if [[ $rc -eq 0 ]]; then return "$verdict_ok"; fi
log_line "git lfs pull exit code $rc"
classify_failure "$rc" "$out" || v=$?
return "$v"
}
strategy_resmudge(){
local repo=$1 report=$2 line rel rc fails=0 src bak restore_rc
log_line "materialization strategy 2: forced re-smudge (backup + restore from index; the only way to trigger the Xet agent)"
while IFS= read -r line; do
if [[ $line != POINTER$'\t'* ]]; then continue; fi
rel=${line#POINTER$'\t'}
if [[ -z $rel ]]; then continue; fi
src=$repo/$rel
bak=""
if [[ -f $src ]]; then
if ! bak=$(new_temp); then
fails=$((fails+1))
log_line "re-smudge skipped '$rel': cannot create a backup; existing file left untouched"
continue
fi
if ! cp -p -- "$src" "$bak" 2>/dev/null; then
rm -f -- "$bak"
fails=$((fails+1))
log_line "re-smudge skipped '$rel': could not back up existing file; left untouched"
continue
fi
fi
if ! rm -f -- "$src"; then
if [[ -n $bak ]]; then rm -f -- "$bak"; fi
fails=$((fails+1))
log_line "re-smudge could not remove '$rel' before restore; it stays counted as pending"
continue
fi
rc=0
env GIT_LFS_SKIP_SMUDGE=0 git -C "$repo" "${git_rewrite_args[@]}" checkout -- "$rel" || rc=$?
if [[ $rc -ne 0 ]]; then
if [[ -n $bak ]]; then
restore_rc=0
cp -p -- "$bak" "$src" || restore_rc=$?
if [[ $restore_rc -ne 0 ]]; then
log_line "WARNING: re-smudge could not restore '$rel' or its backup $bak; original bytes preserved there"
else
rm -f -- "$bak"
fi
else
rm -f -- "$src" || log_line "WARNING: re-smudge could not remove partial '$rel' after a failed checkout"
log_line "re-smudge could not restore missing '$rel' (exit $rc)"
fi
fails=$((fails+1))
log_line "re-smudge could not restore '$rel' (exit $rc); it stays counted as pending"
else
if [[ -n $bak ]]; then rm -f -- "$bak"; fi
fi
done <<< "$report"
if [[ $fails -gt 0 ]]; then log_line "re-smudge failures: $fails"; fi
return 0
}
hide_fallback_cache(){
local repo=$1 gitdir exclude
gitdir=$(git -C "$repo" rev-parse --absolute-git-dir 2>/dev/null) || gitdir=""
if [[ -z $gitdir ]]; then
log_line "WARNING: cannot resolve the git dir; download cache not excluded"
return 0
fi
mkdir -p -- "$gitdir/info" 2>/dev/null || true
exclude=$gitdir/info/exclude
touch -- "$exclude" 2>/dev/null || true
if ! grep -qxF '.cache/' -- "$exclude" 2>/dev/null; then
printf '.cache/
' >> "$exclude" 2>/dev/null || log_line "WARNING: could not write the local exclude file"
fi
log_line "download cache hidden via the repo's LOCAL exclude file (never a tracked ignore file)"
return 0
}
snapshot_fallback(){
local repo=$1 target=$2 sha="" out rc=0 report count tool
local -a rev_args=() type_args=()
sha=$(git -C "$repo" rev-parse HEAD 2>/dev/null) || sha=""
if [[ -z $sha ]]; then
log_line "HEAD unresolvable: the revision argument is OMITTED entirely (an empty one aborts the CLI)"
else
rev_args=(--revision "$sha")
log_line "snapshot fallback pinned to the exact cloned HEAD: $sha"
fi
if [[ -n $url_hf_type && $url_hf_type != "model" ]]; then type_args=(--repo-type "$url_hf_type"); fi
hide_fallback_cache "$repo"
out=$(new_temp)
for tool in hf huggingface-cli; do
if command -v "$tool" >/dev/null 2>&1; then
log_line "materialization strategy 3: snapshot fallback via $tool download"
rc=0
run_logged_capture "$out" "$tool" download "$url_hf_id" --local-dir "$target" ${rev_args[@]+"${rev_args[@]}"} ${type_args[@]+"${type_args[@]}"} --max-workers 8 || rc=$?
log_line "$tool download exit code $rc"
if [[ $rc -eq 0 ]]; then
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then return "$verdict_ok"; fi
fi
fi
done
if command -v uvx >/dev/null 2>&1; then
log_line "snapshot fallback via uvx hf download"
rc=0
run_logged_capture "$out" uvx hf download "$url_hf_id" --local-dir "$target" ${rev_args[@]+"${rev_args[@]}"} ${type_args[@]+"${type_args[@]}"} --max-workers 8 || rc=$?
log_line "uvx hf download exit code $rc"
if [[ $rc -eq 0 ]]; then
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then return "$verdict_ok"; fi
fi
log_line "snapshot fallback via uvx --from huggingface_hub hf download"
rc=0
run_logged_capture "$out" uvx --from huggingface_hub hf download "$url_hf_id" --local-dir "$target" ${rev_args[@]+"${rev_args[@]}"} ${type_args[@]+"${type_args[@]}"} --max-workers 8 || rc=$?
log_line "uvx --from huggingface_hub download exit code $rc"
if [[ $rc -eq 0 ]]; then
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then return "$verdict_ok"; fi
fi
fi
if command -v python3 >/dev/null 2>&1; then
log_line "snapshot fallback via single-line python3 snapshot_download"
rc=0
run_logged_capture "$out" python3 -I -c 'import sys; from huggingface_hub import snapshot_download; rid,ld,rev,rt=sys.argv[1:5]; snapshot_download(repo_id=rid, local_dir=ld, revision=(rev or None), repo_type=(rt or None), max_workers=8)' "$url_hf_id" "$target" "$sha" "$url_hf_type" || rc=$?
log_line "python3 snapshot_download exit code $rc"
if [[ $rc -eq 0 ]]; then
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then return "$verdict_ok"; fi
fi
log_line "retrying snapshot_download WITHOUT the worker-count argument (some builds reject it)"
rc=0
run_logged_capture "$out" python3 -I -c 'import sys; from huggingface_hub import snapshot_download; rid,ld,rev,rt=sys.argv[1:5]; snapshot_download(repo_id=rid, local_dir=ld, revision=(rev or None), repo_type=(rt or None))' "$url_hf_id" "$target" "$sha" "$url_hf_type" || rc=$?
log_line "python3 snapshot_download (no max_workers) exit code $rc"
if [[ $rc -eq 0 ]]; then
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then return "$verdict_ok"; fi
fi
fi
return "$verdict_bad"
}
materialize_binaries(){
local repo=$1 target=$2 host=$3 attempts=2 attempt=1 report count pull_v=0 lastout line rel kind shown=0
local net_seen=false
if [[ $host == "huggingface.co" ]]; then attempts=3; fi
lastout=$(new_temp)
register_local_filters "$repo"
while [[ $attempt -le $attempts ]]; do
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then
log_line "materialization proof: 0 pending files (pass $attempt)"
return "$verdict_ok"
fi
if [[ $count == "-1" ]]; then
log_line "truth detector UNKNOWN: inventory unreadable; retries and fallback still run (never read as 0)"
else
log_line "pass $attempt/$attempts: $count pointer/missing file(s) pending"
fi
pull_v=0
cache_work=true
strategy_lfs_pull "$repo" "$lastout" || pull_v=$?
if [[ $pull_v == "$verdict_env" ]]; then
log_line "materialization hit a local environment failure: ENV-FAIL; aborting, no retry, no fallback"
return "$verdict_env"
fi
kind=$(classify_access "$lastout")
if [[ -n $kind ]]; then
refusal_seen=true
log_line "materialization refused by the host ($kind): zero retries - $(access_hint "$host")"
return "$verdict_bad"
fi
if [[ -n $(classify_network "$lastout") ]]; then net_seen=true; fi
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then
log_line "materialization proof: 0 pending after git lfs pull"
return "$verdict_ok"
fi
cache_work=true
strategy_resmudge "$repo" "$report"
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then
log_line "materialization proof: 0 pending after forced re-smudge"
return "$verdict_ok"
fi
attempt=$((attempt+1))
if [[ $attempt -le $attempts ]]; then
log_line "sleeping 5s before the next materialization pass"
sleep 5
fi
done
if [[ $host == "huggingface.co" ]]; then
cache_work=true
snapshot_fallback "$repo" "$target" || true
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
if [[ $count == "0" ]]; then
log_line "materialization proof: 0 pending after the pinned snapshot fallback"
return "$verdict_ok"
fi
else
log_line "no snapshot fallback exists for this host (that API is Hugging Face only); reporting honestly"
fi
if [[ $count == "-1" ]]; then
log_line "FINAL materialization verdict UNKNOWN: the inventory could not be read"
return "$verdict_unknown"
fi
if [[ $net_seen == true ]]; then
log_line "FINAL materialization verdict NETWORK-SKIP: nothing is broken, retry next run"
return "$verdict_network"
fi
log_line "FINAL materialization verdict BAD: $count file(s) still pointers or missing - this archive is INCOMPLETE"
while IFS= read -r line; do
if [[ $line == POINTER$'\t'* ]]; then
rel=${line#POINTER$'\t'}
log_line "  still pending: $rel"
shown=$((shown+1))
if [[ $shown -ge 20 ]]; then
log_line "  (further pending paths suppressed in the log; the count above is complete)"
break
fi
fi
done <<< "$report"
return "$verdict_bad"
}
resolve_physical_path(){
local p=$1 anc tail="" base resolved
if command -v realpath >/dev/null 2>&1; then
realpath -m -- "$p" 2>/dev/null
return $?
fi
if command -v readlink >/dev/null 2>&1 && readlink -m / >/dev/null 2>&1; then
readlink -m -- "$p" 2>/dev/null
return $?
fi
anc=$p
while [[ $anc != "/" && ! -e $anc ]]; do
if [[ -L $anc ]]; then return 1; fi
base=${anc##*/}
tail="/$base$tail"
anc=${anc%/*}
if [[ -z $anc ]]; then anc="/"; fi
done
if [[ ! -d $anc ]]; then return 1; fi
resolved=$(cd -P -- "$anc" 2>/dev/null && pwd -P) || return 1
printf '%s%s' "${resolved%/}" "$tail"
return 0
}
target_within_root(){
local target=$1 root=$2 rest comp root_real target_real
local -a comps=()
if [[ -z $root || -z $target ]]; then return 1; fi
if [[ $target != "$root/repo/"* ]]; then return 1; fi
rest=${target#"$root/repo/"}
if [[ -z $rest ]]; then return 1; fi
IFS='/' read -r -a comps <<< "$rest"
for comp in ${comps[@]+"${comps[@]}"}; do
if [[ -z $comp || $comp == "." || $comp == ".." ]]; then return 1; fi
done
root_real=$(resolve_physical_path "$root") || return 1
target_real=$(resolve_physical_path "$target") || return 1
if [[ -z $root_real || -z $target_real ]]; then return 1; fi
if [[ $target_real != "${root_real%/}/repo/"* ]]; then return 1; fi
return 0
}
process_item(){
local idx=$1 clean target host state v=0 attempt sub_bad=false root aside
if ! parse_source_url "${it_url[idx]}"; then
it_status[idx]="BAD"; it_action[idx]="failed"; it_reason[idx]="URL rejected at process time"
it_refused[idx]=true
return 1
fi
host=$url_host
clean=$(build_git_url)
current_clean_url=$clean
target=${it_target[idx]}
root=${it_root[idx]}
current_target=$target
current_index=$idx
refusal_seen=false
cache_capture_before "$target"
log_line "host=$host type=$url_kind category=${it_cat[idx]:-<none>} root=$root"
log_line "git URL (clean): $(redact_one "$clean")"
log_line "destination: $target"
log_line "run options: verify=$(verify_label) fsck=$opt_fsck lfs_fsck=$opt_lfs_fsck submodule_fsck=$opt_submodule_fsck remote_head=$opt_remote_head worktree_hash=$opt_worktree_hash submodules=$opt_submodules hf_pr=$opt_hf_pr_refs github_pull=$opt_github_pull_refs gitlab_mr=$opt_gitlab_mr_refs exit_after_batch=$opt_exit_after_batch clone_mode=$opt_clone_mode verify_cache=$opt_verify_cache cache_expiry=$opt_cache_expiry cache_runs=$opt_cache_runs cache_force=$cache_force"
if ! target_within_root "$target" "$root"; then
log_line "refuse: resolved target escapes the repo root"
it_status[idx]="BAD"; it_action[idx]="failed"; it_reason[idx]="target escapes repo root"
it_refused[idx]=true
current_target=""; current_index=-1
return 1
fi
if [[ -e $target && ! -d $target ]]; then
log_line "refuse: target exists and is not a directory"
it_status[idx]="BAD"; it_action[idx]="failed"; it_reason[idx]="target is not a directory"
it_refused[idx]=true
current_target=""; current_index=-1
return 1
fi
if is_git_repo "$target"; then
state="update"
log_line "start state: git history exists -> UPDATE (detected with rev-parse, not by testing .git)"
elif [[ -d $target ]] && dir_nonempty "$target"; then
husk_menu "$target"
case $husk_action in
rename)
aside="$target.broken-$(date +%Y%m%d-%H%M%S)"
local husk_n=1
while [[ -e $aside || -L $aside ]]; do
aside="$target.broken-$(date +%Y%m%d-%H%M%S)-$husk_n"
husk_n=$((husk_n+1))
done
if mv -- "$target" "$aside"; then
log_line "husk renamed aside (nothing destroyed): $aside"
state="clone"
else
log_line "could not rename the husk: BAD"
it_status[idx]="BAD"; it_action[idx]="failed"; it_reason[idx]="husk rename failed"
current_target=""; current_index=-1; return 1
fi ;;
delete)
log_line "USER ELECTED deletion of this one repo folder (files + .git): $target"
if rm -rf -- "$target"; then
log_line "deleted by explicit choice; fresh clone follows"
state="clone"
else
log_line "could not delete the folder: BAD"
it_status[idx]="BAD"; it_action[idx]="failed"; it_reason[idx]="husk delete failed"
current_target=""; current_index=-1; return 1
fi ;;
attach)
log_line "re-attach: git init + remote add, then fetch + force-reset (existing bytes reused)"
if git -C "$target" init -q >/dev/null 2>&1 && git -C "$target" remote add origin "$clean" >/dev/null 2>&1; then
state="update"
else
log_line "could not init/attach the husk: BAD"
it_status[idx]="BAD"; it_action[idx]="failed"; it_reason[idx]="husk attach failed"
current_target=""; current_index=-1; return 1
fi ;;
*)
log_line "husk left untouched by choice; reported BAD (attach/rename/delete were offered)"
it_status[idx]="BAD"; it_action[idx]="failed"; it_reason[idx]="non-empty non-repo folder; user skipped"
it_refused[idx]=true
current_target=""; current_index=-1; return 1 ;;
esac
else
state="clone"
log_line "start state: nothing there -> CLONE"
fi
if [[ $state == "clone" ]]; then
mkdir -p -- "$(dirname -- "$target")" 2>/dev/null || true
attempt=1
while :; do
v=0
clone_fresh "$clean" "$target" "$host" || v=$?
if [[ $v == "$verdict_ok" ]]; then break; fi
if [[ $v == "$verdict_bad" || $v == "$verdict_env" ]]; then break; fi
if is_git_repo "$target"; then
log_line "clone left a readable git repo behind; switching to the UPDATE path instead of cloning into a non-empty directory"
state="update"
break
fi
if [[ -d $target ]] && dir_nonempty "$target"; then
log_line "clone left a partial folder with no readable history; a retry would fail 'destination path already exists'"
log_line "stopping retries: NETWORK-SKIP (nothing broken). Rerun to get the husk menu (rename / delete / re-attach)"
v=$verdict_network
break
fi
if [[ $attempt -ge 3 ]]; then break; fi
log_line "clone retry $attempt/3 in 5s (network/unknown only; access failures never retry)"
sleep 5
attempt=$((attempt+1))
done
if [[ $v -ne $verdict_ok && $state != "update" ]]; then
if [[ $refusal_seen == true ]]; then it_refused[idx]=true; fi
it_status[idx]=$(verdict_name "$v"); it_action[idx]="failed"; it_reason[idx]="clone failed"
scrub_remote_token "$target" "$clean"
current_target=""; current_index=-1
return 1
fi
if [[ $state == "clone" ]]; then
v=0
history_sync "$target" "$host" || v=$?
if [[ $v -ne $verdict_ok ]]; then
if [[ $refusal_seen == true ]]; then it_refused[idx]=true; fi
it_status[idx]=$(verdict_name "$v"); it_action[idx]="failed"; it_reason[idx]="history sync failed after clone"
scrub_remote_token "$target" "$clean"
current_target=""; current_index=-1
return 1
fi
it_action[idx]="new"
fi
fi
if [[ $state == "update" ]]; then
attempt=1
while :; do
v=0
update_existing "$target" "$clean" "$host" || v=$?
if [[ $v == "$verdict_ok" ]]; then break; fi
if [[ $v == "$verdict_bad" || $v == "$verdict_env" ]]; then break; fi
if [[ $attempt -ge 3 ]]; then break; fi
log_line "update retry $attempt/3 in 5s"
sleep 5
attempt=$((attempt+1))
done
if [[ $v -ne $verdict_ok ]]; then
if [[ $refusal_seen == true ]]; then it_refused[idx]=true; fi
it_status[idx]=$(verdict_name "$v"); it_action[idx]="failed"; it_reason[idx]="update/history sync failed"
scrub_remote_token "$target" "$clean"
current_target=""; current_index=-1
return 1
fi
if [[ $update_moved == true ]]; then
it_action[idx]="updated"
else
it_action[idx]="current"
fi
fi
v=0
integrate_submodules "$target" || v=$?
if [[ $v == "$verdict_env" ]]; then
if [[ $refusal_seen == true ]]; then it_refused[idx]=true; fi
it_status[idx]="ENV-FAIL"; it_action[idx]="failed"; it_reason[idx]=$(failure_reason "submodule update")
scrub_remote_token "$target" "$clean"
current_target=""; current_index=-1
return 1
fi
if [[ $v == "$verdict_network" ]]; then
if [[ $refusal_seen == true ]]; then it_refused[idx]=true; fi
it_status[idx]="NETWORK-SKIP"; it_action[idx]="failed"; it_reason[idx]="submodule fetch hit the network; retry next run"
scrub_remote_token "$target" "$clean"
current_target=""; current_index=-1
return 1
fi
if [[ $v -ne $verdict_ok ]]; then sub_bad=true; fi
if [[ $opt_submodules != true && -f $target/.gitmodules ]]; then
it_skipped[idx]="${it_skipped[idx]:+${it_skipped[idx]}, }submodules"
fi
v=0
materialize_binaries "$target" "$target" "$host" || v=$?
if [[ $v -ne $verdict_ok ]]; then
if [[ $refusal_seen == true ]]; then it_refused[idx]=true; fi
it_status[idx]=$(verdict_name "$v"); it_action[idx]="failed"; it_reason[idx]="binaries not fully materialized"
scrub_remote_token "$target" "$clean"
current_target=""; current_index=-1
return 1
fi
v=0
v_commits="-"; v_size="-"
verify_item "$target" "$host" || v=$?
if [[ $sub_bad == true ]]; then
v=$(combine_verdict "$v" "$verdict_bad")
it_reason[idx]="submodule update failed; archive incomplete"
fi
scrub_remote_token "$target" "$clean"
if [[ $refusal_seen == true ]]; then it_refused[idx]=true; fi
it_commits[idx]=$v_commits
it_size[idx]=$v_size
it_status[idx]=$(verdict_name "$v")
if [[ $v == "$verdict_ok" ]]; then
if [[ -n ${it_skipped[idx]} ]]; then
it_reason[idx]="passed enabled checks; SKIPPED: ${it_skipped[idx]}"
else
it_reason[idx]="verified complete"
fi
if [[ $opt_clone_mode != archive ]]; then
it_reason[idx]="${it_reason[idx]} ($opt_clone_mode mode scope; not a full-history archive)"
fi
if [[ -n ${it_cached[idx]} ]]; then
it_reason[idx]="${it_reason[idx]}; CACHED VERIFICATION: ${it_cached[idx]}"
fi
elif [[ -z ${it_reason[idx]} || ${it_reason[idx]} == "parsed" || ${it_reason[idx]} == "probe OK" ]]; then
it_reason[idx]="verification did not prove completeness"
fi
current_target=""; current_index=-1
if [[ $v == "$verdict_ok" ]]; then return 0; fi
return 1
}
note_skipped(){
local i=${current_index:-}
if is_number "$i"; then
it_skipped[i]="${it_skipped[i]:+${it_skipped[i]}, }$1"
fi
return 0
}
mark_check_skipped(){
if [[ -n ${1:-} ]]; then cache_skip_check[$1]=true; fi
return 0
}
repo_uses_xet(){
local repo=$1
if git -C "$repo" grep -q -I -e 'filter[[:space:]]*=[[:space:]]*xet' HEAD -- '*.gitattributes' 2>/dev/null; then
return 0
fi
return 1
}
print_repair_guidance(){
local repo=$1 what=$2
blank
log_line "🛠️ REPAIR GUIDANCE (passiveclone detects; it does not auto-repair or auto-delete): $what"
log_line "  archive: $repo"
log_line "  Nothing was changed. Options, safest first:"
log_line "  1) rerun passiveclone on the same directory: the update path re-fetches missing objects"
log_line "     and re-materializes missing payloads; a healthy upstream usually heals this for free."
log_line "  2) if it persists, move the corrupt object store aside yourself and re-fetch, e.g.:"
log_line "       mv '$repo/.git' '$repo/.git.corrupt-TIMESTAMP'   (then rerun; fresh clone re-attaches)"
log_line "  3) for a single corrupt LFS payload, delete just that object under .git/lfs/objects and rerun"
log_line "     (lfs pull re-downloads only the missing OID)."
log_line "  If upstream is gone or the object is irreparable, keep what verifies OK; the archive is PARTIAL."
log_line "  passiveclone never deletes your archive automatically; deletion only happens when YOU elect it."
}
verify_worktree_hash(){
local repo=$1 inv attr_in attr_out entry mode rest sha stage rel p a val fval lfs_blob want_oid want_size got got_sha idx_sha hashes_file oid_n size_n
local ptr_bad=false first_line=true
local n_paths=0 n_attr=0 verified=0 mismatch=0 missing=0 unreadable=0 invalid_ptr=0 unsupported=0 xet_skip=0 gitlinks=0 i
local -a modes=() shas=() paths=() batch_paths=() batch_shas=() weird_paths=() weird_shas=() hashes=() attr_paths=() attr_vals=()
if [[ $have_sha256 != true || -z $sha256_tool ]]; then
log_line "worktree hash: UNKNOWN (no SHA-256 hashing tool available; checkout bytes cannot be proven) - never cached"
return "$verdict_unknown"
fi
inv=$(new_temp) || { log_line "worktree hash: UNKNOWN (cannot create a temp file)"; return "$verdict_unknown"; }
if ! git -C "$repo" ls-files -s -z > "$inv" 2>/dev/null; then
log_line "worktree hash: UNKNOWN (index listing unreadable); fail closed"
return "$verdict_unknown"
fi
while IFS= read -r -d '' entry; do
if [[ $entry != *" "* || $entry != *$'\t'* ]]; then
log_line "worktree hash: UNKNOWN (malformed index entry); fail closed"
return "$verdict_unknown"
fi
mode=${entry%% *}
rest=${entry#* }
if [[ $rest != *" "* ]]; then
log_line "worktree hash: UNKNOWN (malformed index entry); fail closed"
return "$verdict_unknown"
fi
sha=${rest%% *}
rest=${rest#* }
stage=${rest%%$'\t'*}
rel=${rest#*$'\t'}
if [[ -z $rel || ! $sha =~ ^[0-9a-f]{40,64}$ || ! $stage =~ ^[0-3]$ ]]; then
log_line "worktree hash: UNKNOWN (malformed index entry); fail closed"
return "$verdict_unknown"
fi
if [[ $stage != "0" ]]; then
log_line "worktree hash: BAD (index has an unmerged entry at stage $stage for '$rel'; checkout cannot be compared to a clean index)"
return "$verdict_bad"
fi
modes+=("$mode")
shas+=("$sha")
paths+=("$rel")
done < "$inv"
n_paths=${#paths[@]}
if [[ $n_paths -eq 0 ]]; then
log_line "worktree hash: OK (index tracks no files; nothing to hash)"
return "$verdict_ok"
fi
attr_in=$(new_temp) || { log_line "worktree hash: UNKNOWN (cannot create a temp file)"; return "$verdict_unknown"; }
attr_out=$(new_temp) || { log_line "worktree hash: UNKNOWN (cannot create a temp file)"; return "$verdict_unknown"; }
for rel in "${paths[@]}"; do printf '%s\0' "$rel"; done > "$attr_in" || { log_line "worktree hash: UNKNOWN (cannot stage attribute query); fail closed"; return "$verdict_unknown"; }
if ! git -C "$repo" check-attr -z --stdin filter < "$attr_in" > "$attr_out" 2>/dev/null; then
log_line "worktree hash: UNKNOWN (git check-attr failed; cannot distinguish LFS/Xet-managed files); fail closed"
return "$verdict_unknown"
fi
while IFS= read -r -d '' p && IFS= read -r -d '' a && IFS= read -r -d '' val; do
if [[ $a != "filter" ]]; then
log_line "worktree hash: UNKNOWN (unexpected git check-attr output); fail closed"
return "$verdict_unknown"
fi
attr_paths+=("$p")
attr_vals+=("$val")
n_attr=$((n_attr+1))
done < "$attr_out"
if [[ $n_attr -ne $n_paths ]]; then
log_line "worktree hash: UNKNOWN (git check-attr returned $n_attr records for $n_paths indexed paths); fail closed"
return "$verdict_unknown"
fi
for (( i=0; i<n_paths; i++ )); do
if [[ ${attr_paths[i]} != "${paths[i]}" ]]; then
log_line "worktree hash: UNKNOWN (git check-attr returned an unexpected path order); fail closed"
return "$verdict_unknown"
fi
mode=${modes[i]}
idx_sha=${shas[i]}
rel=${paths[i]}
fval=${attr_vals[i]:-unspecified}
case $mode in
160000)
gitlinks=$((gitlinks+1))
continue ;;
120000)
if [[ ! -e $repo/$rel && ! -L $repo/$rel ]]; then
missing=$((missing+1))
if [[ $missing -le 20 ]]; then log_line "worktree hash: missing tracked symlink '$rel'"; fi
continue
fi
if [[ ! -L $repo/$rel ]]; then
mismatch=$((mismatch+1))
if [[ $mismatch -le 20 ]]; then log_line "worktree hash: type mismatch '$rel' (index says symlink; checkout is not a symlink)"; fi
continue
fi
if ! readlink -n -- "$repo/$rel" > "$attr_in" 2>/dev/null; then
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: cannot read symlink target of '$rel'"; fi
continue
fi
if ! got_sha=$(git -C "$repo" hash-object --no-filters --stdin < "$attr_in" 2>/dev/null); then
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: cannot hash symlink target of '$rel'"; fi
continue
fi
if [[ $got_sha != "$idx_sha" ]]; then
mismatch=$((mismatch+1))
if [[ $mismatch -le 20 ]]; then log_line "worktree hash: BAD symlink '$rel' target blob $got_sha differs from index blob $idx_sha"; fi
else
verified=$((verified+1))
fi
continue ;;
100644|100755)
;;
*)
log_line "worktree hash: UNKNOWN (unsupported index mode $mode for '$rel'); fail closed"
return "$verdict_unknown" ;;
esac
if [[ ! -e $repo/$rel && ! -L $repo/$rel ]]; then
missing=$((missing+1))
if [[ $missing -le 20 ]]; then log_line "worktree hash: missing tracked file '$rel'"; fi
continue
fi
if [[ -L $repo/$rel || ! -f $repo/$rel ]]; then
mismatch=$((mismatch+1))
if [[ $mismatch -le 20 ]]; then log_line "worktree hash: type mismatch '$rel' (index says regular file; checkout is a symlink or non-regular)"; fi
continue
fi
if [[ ! -r $repo/$rel ]]; then
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: unreadable tracked file '$rel'"; fi
continue
fi
case ${fval,,} in
xet)
xet_skip=$((xet_skip+1))
continue ;;
lfs)
if ! lfs_blob=$(git -C "$repo" cat-file blob "$idx_sha" 2>/dev/null); then
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: cannot read index blob $idx_sha for LFS-managed '$rel'"; fi
continue
fi
case $lfs_blob in
"# xet version"*)
xet_skip=$((xet_skip+1))
continue ;;
"version https://git-lfs.github.com/spec/v1"*)
want_oid=""
want_size=""
oid_n=0
size_n=0
ptr_bad=false
first_line=true
while IFS= read -r p || [[ -n $p ]]; do
p=${p%$'\r'}
if [[ $first_line == true ]]; then
first_line=false
if [[ $p != "version https://git-lfs.github.com/spec/v1" ]]; then ptr_bad=true; break; fi
continue
fi
case $p in
"oid sha256:"*)
if [[ $oid_n -gt 0 ]]; then ptr_bad=true; break; fi
p=${p#oid sha256:}
if [[ ! $p =~ ^[0-9a-f]{64}$ ]]; then ptr_bad=true; break; fi
want_oid=$p
oid_n=$((oid_n+1)) ;;
"size "*)
if [[ $size_n -gt 0 ]]; then ptr_bad=true; break; fi
p=${p#size }
if [[ ! $p =~ ^(0|[1-9][0-9]*)$ ]]; then ptr_bad=true; break; fi
want_size=$p
size_n=$((size_n+1)) ;;
ext-*)
if [[ ! $p =~ ^ext-[a-z0-9][a-z0-9.-]*\ [^[:cntrl:]]+$ ]]; then ptr_bad=true; break; fi ;;
*)
ptr_bad=true; break ;;
esac
done <<< "$lfs_blob"
if [[ $ptr_bad == true || $oid_n -ne 1 || $size_n -ne 1 ]]; then
invalid_ptr=$((invalid_ptr+1))
if [[ $invalid_ptr -le 20 ]]; then log_line "worktree hash: BAD malformed LFS pointer for '$rel' (invalid fields, duplicate oid/size, or missing oid sha256/size); fail closed"; fi
continue
fi
if ! got=$(stat -c %s -- "$repo/$rel" 2>/dev/null); then
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: cannot stat materialized LFS file '$rel'"; fi
continue
fi
if ! got_sha=$(sha256_file "$repo/$rel"); then
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: cannot SHA-256 materialized LFS file '$rel' (unreadable or tool failure)"; fi
continue
fi
if [[ $got != "$want_size" || $got_sha != "$want_oid" ]]; then
mismatch=$((mismatch+1))
if [[ $mismatch -le 20 ]]; then log_line "worktree hash: BAD LFS file '$rel' (size $got vs pointer $want_size; sha256 $got_sha vs pointer $want_oid)"; fi
else
verified=$((verified+1))
fi
continue ;;
*)
invalid_ptr=$((invalid_ptr+1))
if [[ $invalid_ptr -le 20 ]]; then log_line "worktree hash: BAD malformed LFS pointer for '$rel' (blob is not a valid git-lfs pointer); fail closed"; fi
continue ;;
esac ;;
unspecified|unset|set)
;;
*)
unsupported=$((unsupported+1))
if [[ $unsupported -le 20 ]]; then log_line "worktree hash: UNKNOWN unsupported filter attribute '$fval' on '$rel'; fail closed"; fi
continue ;;
esac
if [[ $rel == *$'\n'* ]]; then
weird_paths+=("$rel")
weird_shas+=("$idx_sha")
else
batch_paths+=("$rel")
batch_shas+=("$idx_sha")
fi
done
hashes_file=$(new_temp) || { log_line "worktree hash: UNKNOWN (cannot create a temp file)"; return "$verdict_unknown"; }
if [[ ${#batch_paths[@]} -gt 0 ]]; then
if ! printf '%s\n' "${batch_paths[@]}" > "$attr_in" 2>/dev/null; then
log_line "worktree hash: UNKNOWN (cannot stage file list for hashing); fail closed"
return "$verdict_unknown"
fi
if git -C "$repo" hash-object --no-filters --stdin-paths < "$attr_in" > "$hashes_file" 2>/dev/null; then
mapfile -t hashes < "$hashes_file"
if [[ ${#hashes[@]} -eq ${#batch_paths[@]} ]]; then
for (( i=0; i<${#batch_paths[@]}; i++ )); do
rel=${batch_paths[i]}
got_sha=${hashes[i]}
if [[ $got_sha != "${batch_shas[i]}" ]]; then
mismatch=$((mismatch+1))
if [[ $mismatch -le 20 ]]; then log_line "worktree hash: BAD '$rel' blob $got_sha differs from index blob ${batch_shas[i]}"; fi
else
verified=$((verified+1))
fi
done
hashes=()
else
log_line "worktree hash: batch hash count mismatch; retrying regular files individually to name the reason"
for (( i=0; i<${#batch_paths[@]}; i++ )); do
rel=${batch_paths[i]}
idx_sha=${batch_shas[i]}
if ! got_sha=$(git -C "$repo" hash-object --no-filters -- "$rel" 2>/dev/null); then
if [[ ! -e $repo/$rel && ! -L $repo/$rel ]]; then
missing=$((missing+1))
if [[ $missing -le 20 ]]; then log_line "worktree hash: missing tracked file '$rel' (disappeared during hashing)"; fi
else
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: unreadable tracked file '$rel' (hash-object failed)"; fi
fi
continue
fi
if [[ $got_sha != "$idx_sha" ]]; then
mismatch=$((mismatch+1))
if [[ $mismatch -le 20 ]]; then log_line "worktree hash: BAD '$rel' blob $got_sha differs from index blob $idx_sha"; fi
else
verified=$((verified+1))
fi
done
fi
else
log_line "worktree hash: batch hash-object failed; retrying regular files individually to name the reason"
for (( i=0; i<${#batch_paths[@]}; i++ )); do
rel=${batch_paths[i]}
idx_sha=${batch_shas[i]}
if ! got_sha=$(git -C "$repo" hash-object --no-filters -- "$rel" 2>/dev/null); then
if [[ ! -e $repo/$rel && ! -L $repo/$rel ]]; then
missing=$((missing+1))
if [[ $missing -le 20 ]]; then log_line "worktree hash: missing tracked file '$rel'"; fi
else
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: unreadable tracked file '$rel' (hash-object failed)"; fi
fi
continue
fi
if [[ $got_sha != "$idx_sha" ]]; then
mismatch=$((mismatch+1))
if [[ $mismatch -le 20 ]]; then log_line "worktree hash: BAD '$rel' blob $got_sha differs from index blob $idx_sha"; fi
else
verified=$((verified+1))
fi
done
fi
fi
if [[ ${#weird_paths[@]} -gt 0 ]]; then
for (( i=0; i<${#weird_paths[@]}; i++ )); do
rel=${weird_paths[i]}
idx_sha=${weird_shas[i]}
if ! got_sha=$(git -C "$repo" hash-object --no-filters -- "$rel" 2>/dev/null); then
if [[ ! -e $repo/$rel && ! -L $repo/$rel ]]; then
missing=$((missing+1))
if [[ $missing -le 20 ]]; then log_line "worktree hash: missing tracked file (newline path)"; fi
else
unreadable=$((unreadable+1))
if [[ $unreadable -le 20 ]]; then log_line "worktree hash: unreadable tracked file (newline path)"; fi
fi
continue
fi
if [[ $got_sha != "$idx_sha" ]]; then
mismatch=$((mismatch+1))
if [[ $mismatch -le 20 ]]; then log_line "worktree hash: BAD tracked file (newline path) blob $got_sha differs from index blob $idx_sha"; fi
else
verified=$((verified+1))
fi
done
fi
if [[ $xet_skip -gt 0 ]]; then
log_line "worktree hash: $xet_skip Xet-managed file(s) skipped honestly (Xet bytes cannot be proven against a git-lfs pointer oid)"
note_skipped "worktree hash (Xet payloads not SHA-256-checkable)"
fi
if [[ $mismatch -gt 0 || $missing -gt 0 || $invalid_ptr -gt 0 ]]; then
log_line "worktree hash: BAD (verified $verified; mismatch $mismatch; missing $missing; invalid-payload-pointer $invalid_ptr; unreadable $unreadable; xet-skipped $xet_skip; gitlinks-skipped $gitlinks)"
return "$verdict_bad"
fi
if [[ $unreadable -gt 0 || $unsupported -gt 0 ]]; then
log_line "worktree hash: UNKNOWN (verified $verified; unreadable $unreadable; unsupported-filter $unsupported; xet-skipped $xet_skip) - fail closed"
return "$verdict_unknown"
fi
log_line "worktree hash: OK ($verified checkout file(s) match index blob hashes or LFS pointer SHA-256; gitlinks-skipped $gitlinks; xet-skipped $xet_skip)"
return "$verdict_ok"
}
verify_object_database(){
local repo=$1 out rc=0 worst=$verdict_ok v=0 cg midx cg_path midx_path
out=$(new_temp)
log_line "verification: git fsck --no-dangling --full (never --connectivity-only, which cannot see blob contents)"
run_logged_capture "$out" git -C "$repo" "${git_rewrite_args[@]}" fsck --no-dangling --full || rc=$?
if [[ $rc -eq 0 ]]; then
if grep -Eiq '^warning' -- "$out" 2>/dev/null; then
log_line "note: fsck warnings describe odd-but-real upstream objects; informational, never repaired"
fi
log_line "object database: OK (every object matches its own hash)"
worst=$verdict_ok
elif [[ $rc -eq 124 || $rc -eq 137 ]]; then
log_line "object database: UNKNOWN (killed with exit $rc; a kill is never a verdict)"
worst=$verdict_unknown
elif [[ -n $(classify_local_io "$out") ]]; then
log_line "object database: ENV-FAIL (local I/O error, not proven corruption)"
worst=$verdict_env
elif grep -Eiq '^(error|fatal)|missing (blob|tree|commit|tag)|corrupt|checksum mismatch|hash mismatch|inflate:|unable to (read|open)|bad (object|pack|signature)|invalid sha1' -- "$out" 2>/dev/null; then
log_line "object database: BAD. fsck detects, it does not repair."
grep -Ei 'missing (blob|tree|commit|tag)|corrupt|bad (object|pack)|checksum mismatch|hash mismatch' -- "$out" 2>/dev/null | head -n 10 | redact_secrets | sed 's/^/    | /' || true
print_repair_guidance "$repo" "corrupt git object database"
worst=$verdict_bad
else
log_line "object database: UNKNOWN (exit $rc without a recognisable signature; fail closed)"
worst=$verdict_unknown
fi
cg=$(git -C "$repo" rev-parse --git-path objects/info/commit-graph 2>/dev/null) || cg=""
midx=$(git -C "$repo" rev-parse --git-path objects/pack/multi-pack-index 2>/dev/null) || midx=""
if [[ -n $cg && $cg != /* ]]; then cg=$repo/$cg; fi
if [[ -n $midx && $midx != /* ]]; then midx=$repo/$midx; fi
for label in commit-graph multi-pack-index; do
if [[ $label == "commit-graph" ]]; then cg_path=$cg; else cg_path=$midx; fi
if [[ -z $cg_path ]]; then
log_line "$label: path unresolvable: UNKNOWN (fail closed)"
worst=$(combine_verdict "$worst" "$verdict_unknown")
continue
fi
if [[ ! -e $cg_path && ! -L $cg_path ]]; then
log_line "$label: absent (no artifact to verify; not an error)"
continue
fi
v=0
out=$(new_temp)
log_line "verification: git $label verify"
if [[ $label == "commit-graph" ]]; then
run_logged_capture "$out" git -C "$repo" "${git_rewrite_args[@]}" commit-graph verify || v=$?
else
run_logged_capture "$out" git -C "$repo" "${git_rewrite_args[@]}" multi-pack-index verify || v=$?
fi
if [[ $v -eq 0 ]]; then
log_line "$label: OK (artifact verified)"
elif [[ $v -eq 124 || $v -eq 137 ]]; then
log_line "$label: UNKNOWN (killed with exit $v)"
worst=$(combine_verdict "$worst" "$verdict_unknown")
elif [[ -n $(classify_local_io "$out") ]]; then
log_line "$label: ENV-FAIL (local I/O error, not proven corruption)"
worst=$(combine_verdict "$worst" "$verdict_env")
elif grep -Eiq 'error|fatal|corrupt|checksum mismatch|hash mismatch|invalid|mismatch|missing' -- "$out" 2>/dev/null; then
log_line "$label: BAD (verify exit $v; the artifact is corrupt or inconsistent)"
grep -Ei 'error|fatal|corrupt|checksum mismatch|hash mismatch|invalid|mismatch|missing' -- "$out" 2>/dev/null | head -n 10 | redact_secrets | sed 's/^/    | /' || true
worst=$(combine_verdict "$worst" "$verdict_bad")
else
log_line "$label: UNKNOWN (verify exit $v without a recognisable signature; fail closed)"
worst=$(combine_verdict "$worst" "$verdict_unknown")
fi
done
return "$worst"
}
verify_lfs_payloads(){
local repo=$1 listing out rc=0 n=0 line out2 rc2=0 v=0 db="" head_sha remote_line remote_sha
listing=$(new_temp)
if ! git -C "$repo" lfs ls-files > "$listing" 2>/dev/null; then
log_line "LFS listing FAILED: UNKNOWN (a crashed listing is never 'nothing to verify')"
return "$verdict_unknown"
fi
while IFS= read -r line; do
if [[ -n $line ]]; then n=$((n+1)); fi
done < "$listing"
if [[ $n -eq 0 ]]; then
log_line "LFS payloads: listing proven empty at this checkout - nothing to verify"
return "$verdict_ok"
fi
log_line "LFS payloads: $n tracked file(s); git lfs fsck re-hashes every stored payload (the expensive check)"
out=$(new_temp)
run_logged_capture "$out" git -C "$repo" "${git_rewrite_args[@]}" lfs fsck || rc=$?
if [[ $rc -eq 0 ]]; then
log_line "LFS payloads: OK (SHA-256 payloads match their OIDs)"
return "$verdict_ok"
fi
if [[ $rc -eq 124 || $rc -eq 137 ]]; then
log_line "LFS payloads: UNKNOWN (killed with exit $rc)"
return "$verdict_unknown"
fi
if [[ -n $(classify_local_io "$out") ]]; then
log_line "LFS payloads: ENV-FAIL (local I/O error, not proven corruption)"
return "$verdict_env"
fi
if repo_uses_xet "$repo"; then
if grep -Eiq 'corrupt|checksum mismatch|hash mismatch|oid mismatch' -- "$out" 2>/dev/null; then
log_line "LFS payloads: BAD (exit $rc; Xet-managed repo but git-lfs reported genuine corruption signatures)"
grep -Ei 'corrupt|checksum mismatch|hash mismatch|oid mismatch' -- "$out" 2>/dev/null | head -n 10 | redact_secrets | sed 's/^/    | /' || true
return "$verdict_bad"
fi
log_line "WARNING: git-lfs complained on a Xet-managed repo (exit $rc) without a genuine corruption signature; git-lfs cannot validate Xet payloads"
log_line "this is NOT proven corruption, and NOT a pass: recorded as a skipped proof, bytes are still checked by the pointer scan and worktree hash tier"
mark_check_skipped lfs_fsck
note_skipped "lfs fsck (Xet payloads not validatable by git-lfs)"
return "$verdict_ok"
fi
if grep -Eiq 'unexpectedGitObject' -- "$out" 2>/dev/null; then
if grep -Ev '^[[:space:]]*$|unexpectedGitObject' -- "$out" 2>/dev/null | grep -Eiq 'error|fatal|corrupt|checksum|mismatch|missing|failed|invalid|bad ' 2>/dev/null; then
log_line "LFS payloads: BAD (exit $rc; unexpectedGitObject appeared alongside another error signature; fail closed)"
grep -Ei 'error|fatal|corrupt|checksum|mismatch|missing|failed|invalid' -- "$out" 2>/dev/null | head -n 10 | redact_secrets | sed 's/^/    | /' || true
return "$verdict_bad"
fi
log_line "note: git lfs fsck reported unexpectedGitObject (upstream committed a real blob under an LFS attribute)"
if [[ ${cache_verdict[fsck]:-} != "OK" ]]; then
log_line "LFS payloads: BAD (unexpectedGitObject cannot be excused: the fsck proof is ${cache_verdict[fsck]:-not run}; fail closed)"
return "$verdict_bad"
fi
if [[ ${cache_reused_check[fsck]:-false} == true ]]; then
log_line "LFS payloads: BAD (unexpectedGitObject cannot be excused: the fsck proof was reused from cache, not a fresh proof; fail closed)"
return "$verdict_bad"
fi
if [[ $opt_remote_head != true ]]; then
log_line "LFS payloads: BAD (unexpectedGitObject cannot be excused: live remote HEAD comparison is OFF, so HEAD==remote is unproven; fail closed)"
return "$verdict_bad"
fi
if db=$(git -C "$repo" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null); then
db=${db#refs/remotes/origin/}
fi
if [[ -z $db && -n ${default_branch:-} ]]; then db=$default_branch; fi
if [[ -z $db ]] || ! git check-ref-format "refs/heads/$db" >/dev/null 2>&1; then
log_line "LFS payloads: BAD (unexpectedGitObject cannot be excused: default branch UNKNOWN, so HEAD==remote is unproven; fail closed)"
return "$verdict_bad"
fi
head_sha=$(git -C "$repo" rev-parse HEAD 2>/dev/null) || head_sha=""
if [[ -z $head_sha ]]; then
log_line "LFS payloads: BAD (unexpectedGitObject cannot be excused: local HEAD unresolvable; fail closed)"
return "$verdict_bad"
fi
out2=$(new_temp)
log_line "lfs fsck unexpectedGitObject proof: targeted ls-remote origin refs/heads/$db (no fetch)"
run_logged_capture "$out2" git -C "$repo" "${git_rewrite_args[@]}" ls-remote origin "refs/heads/$db" || rc2=$?
if [[ $rc2 -ne 0 ]]; then
classify_failure "$rc2" "$out2" || v=$?
if [[ $v == "$verdict_network" ]]; then
log_line "LFS payloads: NETWORK-SKIP (unexpectedGitObject proof needs live remote HEAD; network unavailable; retry next run)"
return "$verdict_network"
fi
if [[ $v == "$verdict_env" ]]; then
log_line "LFS payloads: ENV-FAIL (unexpectedGitObject proof ls-remote failed, exit $rc2): $(failure_reason "local I/O error while proving remote HEAD") - fail closed"
return "$verdict_env"
fi
if [[ $v == "$verdict_bad" ]]; then
log_line "LFS payloads: BAD (unexpectedGitObject proof ls-remote was refused or failed, exit $rc2; fail closed)"
return "$verdict_bad"
fi
log_line "LFS payloads: UNKNOWN (unexpectedGitObject proof ls-remote failed, exit $rc2; fail closed)"
return "$verdict_unknown"
fi
remote_line=$(head -n 1 -- "$out2" 2>/dev/null) || remote_line=""
remote_sha=${remote_line%%$'\t'*}
if [[ -n $remote_sha && $remote_sha == "$head_sha" ]]; then
log_line "WARNING: git lfs fsck unexpectedGitObject is an upstream committed real blob under an LFS attribute (fsck OK + HEAD matches live remote $db): not corruption, recorded as skipped proof"
mark_check_skipped lfs_fsck
note_skipped "lfs fsck (unexpectedGitObject in upstream tree; skipped proof: fsck OK + HEAD matches live remote)"
return "$verdict_ok"
fi
log_line "LFS payloads: BAD (unexpectedGitObject cannot be excused: local HEAD differs from live remote $db; fail closed)"
return "$verdict_bad"
fi
log_line "LFS payloads: BAD (exit $rc)"
grep -Ei 'corrupt|hash|mismatch|missing|error' -- "$out" 2>/dev/null | head -n 10 | redact_secrets | sed 's/^/    | /' || true
print_repair_guidance "$repo" "corrupt LFS payload(s)"
return "$verdict_bad"
}
verify_submodule_objects(){
local repo=$1 out rc=0
if [[ ! -f $repo/.gitmodules ]]; then
log_line "submodule objects: none declared"
return "$verdict_ok"
fi
if [[ $opt_submodules != true ]]; then
log_line "submodule objects: not examined (submodules were skipped this run; already recorded as SKIPPED)"
mark_check_skipped submodule_fsck
return "$verdict_ok"
fi
out=$(new_temp)
log_line "submodule objects: fsck every initialised submodule recursively (gitlinks are invisible to the pointer scan)"
run_logged_capture "$out" git -C "$repo" "${git_rewrite_args[@]}" submodule foreach --recursive --quiet \
'git fsck --no-dangling --full || { echo "SUBMODULE_FSCK_FAIL: $displaypath"; exit 1; }' || rc=$?
if [[ $rc -eq 0 ]]; then
log_line "submodule objects: OK"
return "$verdict_ok"
fi
if [[ $rc -eq 124 || $rc -eq 137 ]]; then
log_line "submodule objects: UNKNOWN (killed with exit $rc)"
return "$verdict_unknown"
fi
if [[ -n $(classify_local_io "$out") ]]; then
log_line "submodule objects: ENV-FAIL (local I/O error, not proven corruption)"
return "$verdict_env"
fi
log_line "submodule objects: BAD (the first failing path is named above)"
grep -Ei 'SUBMODULE_FSCK_FAIL|missing|corrupt|error|fatal' -- "$out" 2>/dev/null | head -n 10 | redact_secrets | sed 's/^/    | /' || true
return "$verdict_bad"
}
verify_hf_crucial_files(){
local repo=$1 tree_file blob_file shards_file entry path base p shard idx idx_count=0 shard_count=0
local -a configs=() toks=() weights=() indexes=()
local -A tree_files=()
local bad=0 unk=0
tree_file=$(new_temp) || { log_line "HF crucial files: UNKNOWN (cannot create a temp file); fail closed"; return "$verdict_unknown"; }
if ! git -C "$repo" ls-tree -r -z --name-only HEAD > "$tree_file" 2>/dev/null; then
log_line "HF crucial files: UNKNOWN (tree inspection failed: git ls-tree HEAD unreadable); fail closed"
return "$verdict_unknown"
fi
while IFS= read -r -d '' path; do
if [[ -z $path ]]; then continue; fi
tree_files["$path"]=1
base=${path##*/}
case $base in
config.json|config.yaml|config.yml|params.json) configs+=("$path") ;;
esac
case $base in
tokenizer.json|tokenizer_config.json|tokenizer.model|vocab.json|vocab.txt|spiece.model|sentencepiece.bpe.model|tiktoken.model|merges.txt|special_tokens_map.json|added_tokens.json) toks+=("$path") ;;
esac
case $base in
*.index.json) indexes+=("$path") ;;
*.safetensors|*.bin|*.pt|*.pth|*.gguf|*.msgpack|*.h5|*.onnx|*.ckpt) weights+=("$path") ;;
esac
done < "$tree_file"
if [[ ${#configs[@]} -eq 0 ]]; then
log_line "HF crucial files: BAD missing model config (expected config.json / config.yaml / config.yml / params.json)"
bad=$((bad+1))
else
log_line "HF crucial files: config present (${#configs[@]} candidate(s); e.g. ${configs[0]})"
fi
if [[ ${#toks[@]} -eq 0 ]]; then
log_line "HF crucial files: BAD missing tokenizer files (expected tokenizer.json/tokenizer.model/vocab* etc.)"
bad=$((bad+1))
else
log_line "HF crucial files: tokenizer present (${#toks[@]} candidate(s); e.g. ${toks[0]})"
fi
if [[ ${#weights[@]} -eq 0 ]]; then
log_line "HF crucial files: BAD missing weight files (expected *.safetensors / *.bin / *.pt / *.pth / *.gguf etc.)"
bad=$((bad+1))
else
log_line "HF crucial files: weights present (${#weights[@]} file(s); e.g. ${weights[0]})"
fi
for p in ${configs[@]+"${configs[@]}"} ${toks[@]+"${toks[@]}"} ${weights[@]+"${weights[@]}"}; do
if [[ ! -e $repo/$p && ! -L $repo/$p ]]; then
log_line "HF crucial files: BAD crucial file missing from the checkout: $p"
bad=$((bad+1))
elif [[ ! -f $repo/$p || -L $repo/$p ]]; then
log_line "HF crucial files: BAD crucial file is not a regular file in the checkout: $p"
bad=$((bad+1))
elif [[ ! -r $repo/$p ]]; then
log_line "HF crucial files: UNKNOWN crucial file unreadable in the checkout: $p"
unk=$((unk+1))
fi
done
for idx in ${indexes[@]+"${indexes[@]}"}; do
idx_count=$((idx_count+1))
blob_file=$(new_temp) || { log_line "HF crucial files: UNKNOWN (cannot create a temp file); fail closed"; return "$verdict_unknown"; }
if ! git -C "$repo" cat-file blob "HEAD:$idx" > "$blob_file" 2>/dev/null; then
log_line "HF crucial files: UNKNOWN cannot read weight index '$idx' from the tree; fail closed"
unk=$((unk+1))
continue
fi
if [[ $have_python3 != true ]]; then
log_line "HF crucial files: UNKNOWN python3 unavailable to parse weight index '$idx'; fail closed"
unk=$((unk+1))
continue
fi
shards_file=$(new_temp) || { log_line "HF crucial files: UNKNOWN (cannot create a temp file); fail closed"; return "$verdict_unknown"; }
if ! python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
wm=d.get("weight_map") if isinstance(d,dict) else None
if not isinstance(wm,dict) or not wm: sys.exit(2)
vals=list(wm.values())
if any(not isinstance(v,str) or not v or any(ord(c)<32 or ord(c)==127 for c in v) or v.startswith("/") or "\\" in v or ".." in v.split("/") for v in vals): sys.exit(2)
sys.stdout.write("\0".join(sorted(set(vals)))+"\0")' "$blob_file" > "$shards_file" 2>/dev/null; then
log_line "HF crucial files: BAD malformed weight index '$idx' (missing/invalid weight_map); fail closed"
bad=$((bad+1))
continue
fi
local idx_bad=0 idx_shards=0
while IFS= read -r -d '' shard; do
if [[ -z $shard ]]; then continue; fi
idx_shards=$((idx_shards+1))
shard_count=$((shard_count+1))
if [[ -z ${tree_files["$shard"]:-} ]]; then
log_line "HF crucial files: BAD weight index '$idx' references missing shard '$shard' (not in HEAD tree)"
bad=$((bad+1))
idx_bad=1
continue
fi
if [[ ! -e $repo/$shard && ! -L $repo/$shard ]]; then
log_line "HF crucial files: BAD weight index '$idx' shard missing from the checkout: $shard"
bad=$((bad+1))
idx_bad=1
continue
fi
if [[ ! -f $repo/$shard || -L $repo/$shard ]]; then
log_line "HF crucial files: BAD weight index '$idx' shard is not a regular checkout file: $shard"
bad=$((bad+1))
idx_bad=1
continue
fi
if [[ ! -r $repo/$shard ]]; then
log_line "HF crucial files: UNKNOWN weight index '$idx' shard is unreadable in the checkout: $shard"
unk=$((unk+1))
idx_bad=1
continue
fi
done < "$shards_file"
if [[ $idx_shards -eq 0 ]]; then
log_line "HF crucial files: BAD weight index '$idx' references no shards; fail closed"
bad=$((bad+1))
elif [[ $idx_bad -eq 0 ]]; then
log_line "HF crucial files: weight index '$idx' references $idx_shards shard(s) - all present"
fi
done
if [[ $bad -gt 0 ]]; then
log_line "HF crucial files: BAD (config=${#configs[@]} tokenizer=${#toks[@]} weights=${#weights[@]} indexes=$idx_count shards=$shard_count)"
return "$verdict_bad"
fi
if [[ $unk -gt 0 ]]; then
log_line "HF crucial files: UNKNOWN (config=${#configs[@]} tokenizer=${#toks[@]} weights=${#weights[@]} indexes=$idx_count shards=$shard_count; fail closed)"
return "$verdict_unknown"
fi
log_line "HF crucial files: OK (config, tokenizer, weights present; indexes=$idx_count referenced-shards=$shard_count all present)"
return "$verdict_ok"
}
verify_metadata(){
local repo=$1 host=$2 worst=$verdict_ok v=0
local db="" head_sha shallow commits reflist b n_branch=0 n_pr=0 n_tag=0
local out rc=0 remote_line remote_sha
if db=$(git -C "$repo" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null); then
db=${db#refs/remotes/origin/}
fi
if [[ -z $db && -n ${default_branch:-} ]]; then db=$default_branch; fi
if [[ -n $db ]] && ! git check-ref-format "refs/heads/$db" >/dev/null 2>&1; then
log_line "metadata: default branch name is not a valid ref: UNKNOWN"
db=""
fi
if [[ -z $db ]]; then
log_line "metadata: default branch UNKNOWN (origin/HEAD unset and branch discovery unproven): fail closed"
worst=$(combine_verdict "$worst" "$verdict_unknown")
fi
head_sha=$(git -C "$repo" rev-parse HEAD 2>/dev/null) || head_sha=""
shallow=$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null) || shallow=""
commits=$(git -C "$repo" rev-list --count --all 2>/dev/null) || commits=""
reflist=$(new_temp)
if git -C "$repo" for-each-ref --format='%(refname:strip=3)' refs/remotes/origin > "$reflist" 2>/dev/null; then
while IFS= read -r b; do
case $b in
""|HEAD) continue ;;
pr/*|pull/*|mr/*) n_pr=$((n_pr+1)); continue ;;
esac
n_branch=$((n_branch+1))
done < "$reflist"
else
log_line "metadata: remote ref listing unreadable: UNKNOWN"
worst=$(combine_verdict "$worst" "$verdict_unknown")
fi
reflist=$(new_temp)
if git -C "$repo" for-each-ref --format='%(refname:strip=2)' refs/tags > "$reflist" 2>/dev/null; then
while IFS= read -r b; do
if [[ -n $b ]]; then n_tag=$((n_tag+1)); fi
done < "$reflist"
fi
v_size=$(du -sh -- "$repo" 2>/dev/null | cut -f1) || v_size=""
if [[ -z $v_size ]]; then v_size="unknown"; fi
v_commits=${commits:-unknown}
blank
sep
log_plain "📊 ARCHIVE METADATA (local, re-hashes nothing)"
log_line "clone mode: $opt_clone_mode | default branch: ${db:-UNKNOWN} | HEAD: ${head_sha:0:12} | commits (all refs): ${commits:-unknown}"
log_line "remote branches: $n_branch | extra PR/MR refs: $n_pr | tags: $n_tag | shallow: ${shallow:-unknown} | size: $v_size"
if [[ $shallow != "true" && $shallow != "false" ]]; then
log_line "metadata: shallow state unreadable: UNKNOWN"
worst=$(combine_verdict "$worst" "$verdict_unknown")
elif [[ $shallow == "true" ]]; then
if [[ $opt_clone_mode == shallow ]]; then
log_line "metadata: repository is SHALLOW as chosen (shallow mode: current commit only; NOT a full-history archive)"
else
log_line "metadata: repository is SHALLOW: BAD (full history is a contract requirement in $opt_clone_mode mode)"
worst=$(combine_verdict "$worst" "$verdict_bad")
fi
fi
if [[ ! $head_sha =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]]; then
log_line "metadata: HEAD unresolvable: BAD"
worst=$(combine_verdict "$worst" "$verdict_bad")
fi
if ! is_number "$commits" || [[ $commits -eq 0 ]]; then
log_line "metadata: commit count unprovable or zero: BAD"
worst=$(combine_verdict "$worst" "$verdict_bad")
fi
if [[ $host == "huggingface.co" && ${url_hf_type:-} == "model" ]]; then
v=0
verify_hf_crucial_files "$repo" || v=$?
worst=$(combine_verdict "$worst" "$v")
fi
if [[ $opt_remote_head != true ]]; then
log_line "metadata: live remote comparison SKIPPED by user - verification makes NO network call"
note_skipped "live remote HEAD comparison"
sep
return "$worst"
fi
if [[ -z $db ]]; then
log_line "metadata: live remote comparison NOT ATTEMPTED - default branch UNKNOWN (no guessed ref is queried)"
note_skipped "live remote HEAD comparison (default branch unknown)"
sep
return "$worst"
fi
out=$(new_temp)
log_line "metadata: LIVE remote comparison (ls-remote transfers nothing; verification never fetches)"
run_logged_capture "$out" git -C "$repo" "${git_rewrite_args[@]}" ls-remote origin "refs/heads/$db" || rc=$?
if [[ $rc -eq 0 ]]; then
remote_line=$(head -n 1 -- "$out" 2>/dev/null) || remote_line=""
remote_sha=${remote_line%%$'\t'*}
if [[ -n $remote_sha && $remote_sha == "$head_sha" ]]; then
log_line "metadata: HEAD matches the LIVE remote $db exactly (zero local commits invented)"
else
log_line "metadata: HEAD differs from the live remote $db (upstream moved, or the branch is gone): UNKNOWN - rerun to refresh, NOT corruption"
worst=$(combine_verdict "$worst" "$verdict_unknown")
fi
else
classify_failure "$rc" "$out" || v=$?
if [[ $v == "$verdict_network" ]]; then
log_line "metadata: live comparison hit the network: NETWORK-SKIP (retry next run)"
worst=$(combine_verdict "$worst" "$verdict_network")
else
log_line "metadata: live comparison failed (exit $rc): UNKNOWN"
worst=$(combine_verdict "$worst" "$verdict_unknown")
fi
fi
sep
return "$worst"
}
cache_before_device=""
cache_now=$(date +%s)
declare -A cache_verdict=() cache_reused_check=() cache_skip_check=()
cache_record_path(){
local repo=$1 gitdir
gitdir=$(git -C "$repo" rev-parse --absolute-git-dir 2>/dev/null) || gitdir=""
if [[ -z $gitdir ]]; then printf ''; return 1; fi
printf '%s/%s' "$gitdir" "$cache_record_name"
return 0
}
cache_collect(){
local repo=$1 ctmp cg midx afp="" p fsum
cache_now=$(date +%s)
cache_refs_fp=""
cache_lfs_fp=""
cache_link_fp=""
cache_artifact_fp=""
cache_head=""
cache_device=""
if ! is_git_repo "$repo"; then return 0; fi
cache_head=$(git -C "$repo" rev-parse HEAD 2>/dev/null) || cache_head=""
cache_device=$(path_device "$repo")
ctmp=$(new_temp)
if { git -C "$repo" for-each-ref --format='%(refname) %(objectname)' && git -C "$repo" rev-parse HEAD; } > "$ctmp" 2>/dev/null; then
cache_refs_fp=$(cache_fp < "$ctmp") || cache_refs_fp=""
fi
if git -C "$repo" lfs ls-files -l > "$ctmp" 2>/dev/null; then
cache_lfs_fp=$(cache_fp < "$ctmp") || cache_lfs_fp=""
fi
if git -C "$repo" ls-files -s > "$ctmp" 2>/dev/null; then
grep '^160000 ' "$ctmp" > "$ctmp.l" 2>/dev/null || true
cache_link_fp=$(cache_fp < "$ctmp.l") || cache_link_fp=""
fi
if [[ $have_cksum == true ]]; then
cg=$(git -C "$repo" rev-parse --git-path objects/info/commit-graph 2>/dev/null) || cg=""
midx=$(git -C "$repo" rev-parse --git-path objects/pack/multi-pack-index 2>/dev/null) || midx=""
if [[ -n $cg && $cg != /* ]]; then cg=$repo/$cg; fi
if [[ -n $midx && $midx != /* ]]; then midx=$repo/$midx; fi
if [[ -n $cg && -n $midx ]]; then
for p in "$cg" "$midx"; do
if [[ -e $p || -L $p ]]; then
if [[ ! -f $p || ! -r $p ]]; then afp=""; break; fi
if ! fsum=$(cksum < "$p" 2>/dev/null); then afp=""; break; fi
afp+="${p##*/}:$fsum;" || { afp=""; break; }
else
afp+="${p##*/}:absent;" || { afp=""; break; }
fi
done
if [[ -n $afp ]]; then
cache_artifact_fp=$(printf '%s' "$afp" | cksum 2>/dev/null) || cache_artifact_fp=""
fi
fi
fi
return 0
}
cache_record_read(){
local repo=$1 path line k v key
local -A parsed=()
cache_rec=()
path=$(cache_record_path "$repo") || path=""
if [[ -z $path || ! -f $path || ! -r $path ]]; then return 1; fi
while IFS= read -r line || [[ -n $line ]]; do
line=$(trim_whitespace "$line")
if [[ -z $line || $line == \#* ]]; then continue; fi
if [[ $line != *=* ]]; then return 1; fi
k=$(trim_whitespace "${line%%=*}")
v=$(trim_whitespace "${line#*=}")
case $k in
format|clone_mode|device|head|refs_fp|lfs_fp|link_fp|artifact_fp|fsck_verdict|fsck_date|fsck_uses|lfs_fsck_verdict|lfs_fsck_date|lfs_fsck_uses|submodule_fsck_verdict|submodule_fsck_date|submodule_fsck_uses) parsed[$k]=$v ;;
*) return 1 ;;
esac
done < "$path"
for key in format clone_mode device head refs_fp lfs_fp link_fp artifact_fp \
fsck_verdict fsck_date fsck_uses \
lfs_fsck_verdict lfs_fsck_date lfs_fsck_uses \
submodule_fsck_verdict submodule_fsck_date submodule_fsck_uses; do
if [[ -z ${parsed[$key]+x} ]]; then return 1; fi
done
if [[ ${parsed[format]:-} != "$cache_format" ]]; then return 1; fi
for key in "${!parsed[@]}"; do cache_rec[$key]=${parsed[$key]}; done
return 0
}
cache_check_reusable(){
local check=$1 fp=$2 verdict date uses limit secs age
if [[ $opt_verify_cache != true ]]; then return 1; fi
if [[ $cache_force == true ]]; then return 1; fi
if [[ $cache_work == true ]]; then return 1; fi
if [[ ${cache_rec[format]:-} != "$cache_format" ]]; then return 1; fi
if [[ ${cache_rec[clone_mode]:-} != "$opt_clone_mode" ]]; then return 1; fi
if [[ -z $cache_device || ${cache_rec[device]:-} != "$cache_device" ]]; then return 1; fi
verdict=${cache_rec[${check}_verdict]:-}
if [[ $verdict != "OK" ]]; then return 1; fi
if [[ -z $fp ]]; then return 1; fi
case $check in
fsck)
if [[ $cache_changed == true ]]; then return 1; fi
if [[ ${cache_rec[refs_fp]:-} != "$fp" ]]; then return 1; fi
if [[ -z $cache_artifact_fp || ${cache_rec[artifact_fp]:-} != "$cache_artifact_fp" ]]; then return 1; fi
if [[ -n $cache_head && ${cache_rec[head]:-} != "$cache_head" ]]; then return 1; fi ;;
lfs_fsck)
if [[ ${cache_rec[lfs_fp]:-} != "$fp" ]]; then return 1; fi ;;
submodule_fsck)
if [[ $cache_changed == true ]]; then return 1; fi
if [[ ${cache_rec[link_fp]:-} != "$fp" ]]; then return 1; fi ;;
*) return 1 ;;
esac
date=${cache_rec[${check}_date]:-0}
if ! is_number "$date"; then return 1; fi
if [[ $date -eq 0 ]]; then return 1; fi
if [[ $date -gt $((cache_now + 300)) ]]; then return 1; fi
if [[ $opt_cache_expiry != "indefinite" ]]; then
secs=$(cache_duration_secs "$opt_cache_expiry") || secs=""
if [[ -z $secs ]]; then return 1; fi
age=$((cache_now - date))
if [[ $age -ge $secs ]]; then return 1; fi
fi
uses=${cache_rec[${check}_uses]:-0}
if ! is_number "$uses"; then return 1; fi
limit=$opt_cache_runs
if is_number "$limit" && [[ $limit -gt 0 && $uses -ge $limit ]]; then return 1; fi
return 0
}
cache_record_invalidate(){
local repo=$1 path
path=$(cache_record_path "$repo") || path=""
if [[ -z $path ]]; then return 0; fi
if [[ -e $path || -L $path ]]; then
if rm -f -- "$path"; then
log_line "verification cache: previous record invalidated (overall verdict was not OK)"
else
log_line "WARNING: could not remove stale verification record: $path"
fi
fi
return 0
}
cache_record_write(){
local repo=$1 overall=$2 path dir ctmp check verdict date uses
if [[ $overall != "$verdict_ok" ]]; then return 0; fi
path=$(cache_record_path "$repo") || path=""
if [[ -z $path ]]; then
log_line "verification cache: cannot resolve the git dir; record NOT written (next run checks fresh)"
return 0
fi
dir=${path%/*}
if ! ctmp=$(mktemp "$dir/.passiveclone-verification.XXXXXXXX" 2>/dev/null); then
if [[ -e $path || -L $path ]]; then
if rm -f -- "$path"; then log_line "verification cache: previous record invalidated (cannot stage a new record)"; else log_line "WARNING: could not remove stale verification record: $path"; fi
fi
log_line "verification cache: cannot create a temporary record beside $path; NOT written"
return 0
fi
{
printf 'format=%s\n' "$cache_format"
printf 'clone_mode=%s\n' "$opt_clone_mode"
printf 'device=%s\n' "$cache_device"
printf 'head=%s\n' "$cache_head"
printf 'refs_fp=%s\n' "$cache_refs_fp"
printf 'lfs_fp=%s\n' "$cache_lfs_fp"
printf 'link_fp=%s\n' "$cache_link_fp"
printf 'artifact_fp=%s\n' "$cache_artifact_fp"
for check in fsck lfs_fsck submodule_fsck; do
verdict=${cache_verdict[$check]:-SKIPPED}
if [[ ${cache_skip_check[$check]:-} == true ]]; then verdict=SKIPPED; fi
date=0
uses=0
if [[ ${cache_reused_check[$check]:-} == true ]]; then
verdict=OK
date=${cache_rec[${check}_date]:-0}
uses=$(( ${cache_rec[${check}_uses]:-0} + 1 ))
elif [[ $verdict == "OK" ]]; then
date=$cache_now
fi
printf '%s_verdict=%s\n' "$check" "$verdict"
printf '%s_date=%s\n' "$check" "$date"
printf '%s_uses=%s\n' "$check" "$uses"
done
} > "$ctmp" || {
rm -f -- "$ctmp"
if [[ -e $path || -L $path ]]; then
if rm -f -- "$path"; then log_line "verification cache: previous record invalidated (cannot stage a new record)"; else log_line "WARNING: could not remove stale verification record: $path"; fi
fi
log_line "verification cache: cannot stage the record; NOT written"
return 0
}
if ! mv -fT -- "$ctmp" "$path"; then
rm -f -- "$ctmp"
if [[ -e $path || -L $path ]]; then
if rm -f -- "$path"; then log_line "verification cache: previous record invalidated (cannot install a new record)"; else log_line "WARNING: could not remove stale verification record: $path"; fi
fi
log_line "verification cache: cannot install the record at $path; next run checks fresh"
return 0
fi
log_line "verification record written: $path (clone mode $opt_clone_mode; a future unchanged run may reuse it)"
return 0
}
note_cached(){
local i=${current_index:-}
if is_number "$i"; then
it_cached[i]="${it_cached[i]:+${it_cached[i]}, }$1"
fi
cache_reused_check[$1]=true
cache_reused=$((cache_reused+1))
return 0
}
verify_item(){
local repo=$1 host=$2 worst=$verdict_ok v=0 report count check fp
log_section "🧪 VERIFICATION ($(verify_label), clone mode: $opt_clone_mode)"
report=$(pointer_scan "$repo") || true
count=$(scan_count "$report")
case $count in
0) v=$verdict_ok ;;
-1) v=$verdict_unknown ;;
*) v=$verdict_bad ;;
esac
log_line "worktree pointer proof: pending=$count ($(verdict_name "$v")) - this scan is never toggleable"
worst=$(combine_verdict "$worst" "$v")
cache_verdict=()
cache_reused_check=()
cache_skip_check=()
if ! cache_record_read "$repo"; then cache_rec=(); fi
cache_collect "$repo"
if [[ $opt_fsck == true ]]; then
v=0
if cache_check_reusable fsck "$cache_refs_fp"; then
note_cached fsck
v=$verdict_ok
cache_verdict[fsck]=OK
log_line "git fsck: CACHED VERIFICATION (record matches refs + HEAD; last verified $(date -d "@${cache_rec[fsck_date]:-0}" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')) - not a fresh proof"
else
cache_refused=$((cache_refused+1))
verify_object_database "$repo" || v=$?
cache_fresh=$((cache_fresh+1))
cache_verdict[fsck]=$(verdict_name "$v")
fi
worst=$(combine_verdict "$worst" "$v")
else
note_skipped "git fsck"
log_line "git fsck SKIPPED by user - history and objects were NOT examined"
cache_verdict[fsck]=SKIPPED
fi
if [[ $opt_lfs_fsck == true ]]; then
v=0
if cache_check_reusable lfs_fsck "$cache_lfs_fp"; then
note_cached lfs_fsck
v=$verdict_ok
cache_verdict[lfs_fsck]=OK
log_line "git lfs fsck: CACHED VERIFICATION (record matches the LFS OID inventory; last verified $(date -d "@${cache_rec[lfs_fsck_date]:-0}" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')) - not a fresh proof"
else
cache_refused=$((cache_refused+1))
verify_lfs_payloads "$repo" || v=$?
cache_fresh=$((cache_fresh+1))
cache_verdict[lfs_fsck]=$(verdict_name "$v")
fi
worst=$(combine_verdict "$worst" "$v")
else
note_skipped "lfs fsck"
log_line "git lfs fsck SKIPPED by user - stored payload hashes were NOT re-checked"
cache_verdict[lfs_fsck]=SKIPPED
fi
if [[ $opt_submodule_fsck == true ]]; then
v=0
if cache_check_reusable submodule_fsck "$cache_link_fp"; then
note_cached submodule_fsck
v=$verdict_ok
cache_verdict[submodule_fsck]=OK
log_line "submodule fsck: CACHED VERIFICATION (record matches the gitlink shas; last verified $(date -d "@${cache_rec[submodule_fsck_date]:-0}" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')) - not a fresh proof"
else
cache_refused=$((cache_refused+1))
verify_submodule_objects "$repo" || v=$?
cache_fresh=$((cache_fresh+1))
cache_verdict[submodule_fsck]=$(verdict_name "$v")
fi
worst=$(combine_verdict "$worst" "$v")
else
if [[ -f $repo/.gitmodules ]]; then
note_skipped "submodule fsck"
log_line "submodule fsck SKIPPED by user - gitlink objects were NOT examined"
else
log_line "submodule fsck: no .gitmodules in this checkout, nothing to examine"
fi
cache_verdict[submodule_fsck]=SKIPPED
fi
if [[ $opt_worktree_hash == true ]]; then
v=0
verify_worktree_hash "$repo" || v=$?
worst=$(combine_verdict "$worst" "$v")
else
note_skipped "worktree hash"
log_line "worktree hash SKIPPED by user - checkout bytes were NOT hashed (git objects, LFS store and the pointer scan are separate)"
fi
if [[ $opt_fsck != true && $opt_lfs_fsck != true && $opt_submodule_fsck != true && $opt_remote_head != true && $opt_worktree_hash != true ]]; then
log_line "⚠️ ALL FIVE OFF: pointer proof only. History, payloads, gitlinks, checkout bytes and the live remote were NOT examined."
fi
v=0
verify_metadata "$repo" "$host" || v=$?
worst=$(combine_verdict "$worst" "$v")
if [[ $worst == "$verdict_ok" ]]; then
cache_record_write "$repo" "$worst"
else
cache_record_invalidate "$repo"
log_line "verification cache: overall verdict $(verdict_name "$worst") is not OK; no record written (a failed or unproven run is never cached)"
fi
log_line "VERIFICATION RESULT: $(verdict_emoji "$(verdict_name "$worst")") $(verdict_name "$worst")"
return "$worst"
}
hf_clean_token(){
local t=$1
t=${t//[[:space:]]/}
t=${t%\"}; t=${t#\"}
t=${t%\'}; t=${t#\'}
printf '%s' "$t"
}
hf_token_from_lib(){
if [[ $have_python3 != true ]]; then return 1; fi
local t
t=$(python3 -I -c 'from huggingface_hub import get_token; print(get_token() or "")' 2>/dev/null) || return 1
t=$(hf_clean_token "$t")
if [[ -z $t ]]; then return 1; fi
token_candidate=$t
token_source="huggingface_hub.get_token() (the library used by hf auth login)"
return 0
}
hf_token_from_files(){
local -a candidates=()
local f t
if [[ -n ${HF_TOKEN_FILE:-} ]]; then candidates+=("$HF_TOKEN_FILE"); fi
if [[ -n ${HF_HOME:-} ]]; then candidates+=("$HF_HOME/token"); fi
if [[ -n ${HF_HUB_CACHE:-} ]]; then candidates+=("$HF_HUB_CACHE/../token"); fi
if [[ -n ${XDG_CACHE_HOME:-} ]]; then candidates+=("$XDG_CACHE_HOME/huggingface/token"); fi
candidates+=("$HOME/.cache/huggingface/token" "$HOME/.huggingface/token")
for f in ${candidates[@]+"${candidates[@]}"}; do
if [[ -f $f ]]; then
t=$(hf_clean_token "$(head -n 1 -- "$f" 2>/dev/null)")
if [[ -n $t ]]; then
token_candidate=$t
token_source="token file: $f"
return 0
fi
fi
done
return 1
}
hf_token_from_stored(){
if [[ $have_python3 != true ]]; then return 1; fi
local f t
for f in "${HF_HOME:-$HOME/.cache/huggingface}/stored_tokens" "$HOME/.cache/huggingface/stored_tokens"; do
if [[ ! -f $f ]]; then continue; fi
t=$(python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf-8"));print(next((v.strip() for v in d.values() if isinstance(v,str) and v.strip()),"") if isinstance(d,dict) else "")' "$f" 2>/dev/null) || continue
t=$(hf_clean_token "$t")
if [[ -n $t ]]; then
token_candidate=$t
token_source="stored_tokens JSON (first entry): $f"
return 0
fi
done
return 1
}
gh_token_from_cli(){
if ! command -v gh >/dev/null 2>&1; then return 1; fi
local t
t=$(gh auth token 2>/dev/null) || return 1
t=$(hf_clean_token "$t")
if [[ -z $t ]]; then return 1; fi
token_candidate=$t
token_source="gh auth token (the GitHub CLI's saved login)"
return 0
}
gh_token_from_hosts_file(){
local f t
for f in "${GH_CONFIG_DIR:-$HOME/.config/gh}/hosts.yml" "$HOME/.config/gh/hosts.yml"; do
if [[ ! -f $f ]]; then continue; fi
t=$(sed -n 's/^[[:space:]]*oauth_token:[[:space:]]*//p' "$f" 2>/dev/null | head -n 1)
t=$(hf_clean_token "$t")
if [[ -n $t ]]; then
token_candidate=$t
token_source="gh hosts file: $f"
return 0
fi
done
return 1
}
resolve_github_token(){
token_candidate=""
token_source=""
if [[ -n ${GH_TOKEN:-} ]]; then
GH_TOKEN=$(hf_clean_token "$GH_TOKEN")
token_source="GH_TOKEN environment variable"
elif [[ -n ${GITHUB_TOKEN:-} ]]; then
GH_TOKEN=$(hf_clean_token "$GITHUB_TOKEN")
token_source="GITHUB_TOKEN environment variable"
else
GH_TOKEN=""
if gh_token_from_cli; then GH_TOKEN=$token_candidate
elif gh_token_from_hosts_file; then GH_TOKEN=$token_candidate
fi
fi
if [[ -n ${GH_TOKEN:-} ]]; then
export GH_TOKEN
log_line "GitHub token found via: $token_source"
log_line "GitHub token length: ${#GH_TOKEN} chars (the value and any prefix are never printed)"
else
log_line "no GitHub token: github.com runs ANONYMOUSLY (public repos only, ~60 API requests/hour)"
log_line "fix: gh auth login   (run it OUTSIDE passiveclone, then rerun)  or  export GH_TOKEN=<token>"
fi
return 0
}
resolve_hf_token(){
token_candidate=""
token_source=""
if [[ -n ${HF_TOKEN:-} ]]; then
HF_TOKEN=$(hf_clean_token "$HF_TOKEN")
token_source="HF_TOKEN environment variable"
elif [[ -n ${HUGGING_FACE_HUB_TOKEN:-} ]]; then
HF_TOKEN=$(hf_clean_token "$HUGGING_FACE_HUB_TOKEN")
token_source="HUGGING_FACE_HUB_TOKEN environment variable (legacy name)"
else
HF_TOKEN=""
if hf_token_from_lib; then
HF_TOKEN=$token_candidate
elif hf_token_from_files; then
HF_TOKEN=$token_candidate
elif hf_token_from_stored; then
HF_TOKEN=$token_candidate
fi
fi
if [[ -n ${HF_TOKEN:-} ]]; then
export HF_TOKEN
export HUGGING_FACE_HUB_TOKEN="$HF_TOKEN"
log_line "HF token found via: $token_source"
log_line "HF token length: ${#HF_TOKEN} chars (the value and any prefix are never printed)"
if [[ ${#HF_TOKEN} -gt 100 ]]; then
log_line "note: long OAuth-style token - normal for a saved hf auth login"
fi
else
log_line "no HF token: downloading ANONYMOUSLY. Public repos work; gated/private repos will be refused"
log_line "fix: uvx hf auth login   (run it OUTSIDE passiveclone, then rerun)"
fi
return 0
}
host_token_present(){
local host=${1,,}
local sd=${SELF_HOSTED_DOMAIN:-}
sd=${sd,,}
sd=${sd%%:*}
case $host in
huggingface.co) [[ -n ${HF_TOKEN:-} ]] ;;
github.com) [[ -n ${GH_TOKEN:-} ]] ;;
codeberg.org) [[ -n ${CODEBERG_TOKEN:-} ]] ;;
gitlab.com) [[ -n ${GITLAB_TOKEN:-} ]] ;;
bitbucket.org) [[ -n ${BITBUCKET_TOKEN:-} ]] ;;
*) [[ -n $sd && $host == "$sd" && -n ${SELF_HOSTED_TOKEN:-} ]] ;;
esac
}
access_hint(){
case ${1:-} in
huggingface.co) printf 'uvx hf auth login (gated repos also need the license accepted on the repo page)' ;;
github.com) printf 'gh auth login (or export GH_TOKEN=<token; repo scope for private repos>)' ;;
gitlab.com) printf 'export GITLAB_TOKEN=<token with read_repository>' ;;
codeberg.org) printf 'export CODEBERG_TOKEN=<access token>' ;;
bitbucket.org) printf 'export BITBUCKET_TOKEN=<repository access token or app password>' ;;
*) printf 'export SELF_HOSTED_DOMAIN / SELF_HOSTED_TYPE / SELF_HOSTED_TOKEN for this domain' ;;
esac
return 0
}
scrub_remote_token(){
local repo=$1 clean=$2 cur
if [[ -z $clean ]]; then return 0; fi
if ! is_git_repo "$repo"; then return 0; fi
cur=$(git -C "$repo" remote get-url origin 2>/dev/null) || cur=""
if [[ $cur == "$clean" ]]; then return 0; fi
if git -C "$repo" remote set-url origin "$clean" >/dev/null 2>&1; then
log_line "origin scrubbed back to the clean URL (no token at rest in .git/config)"
else
log_line "WARNING: could not scrub origin; a token may remain inside $repo/.git/config"
fi
return 0
}
routing_dirty=false
cache_force=false
api_auth_header(){
local host=$1
local sd=${SELF_HOSTED_DOMAIN:-}
sd=${sd,,}
sd=${sd%%:*}
case $host in
github.com) if [[ -n ${GH_TOKEN:-} ]]; then printf 'Authorization: token %s' "$GH_TOKEN"; fi ;;
huggingface.co) if [[ -n ${HF_TOKEN:-} ]]; then printf 'Authorization: Bearer %s' "$HF_TOKEN"; fi ;;
gitlab.com) if [[ -n ${GITLAB_TOKEN:-} ]]; then printf 'PRIVATE-TOKEN: %s' "$GITLAB_TOKEN"; fi ;;
codeberg.org) if [[ -n ${CODEBERG_TOKEN:-} ]]; then printf 'Authorization: token %s' "$CODEBERG_TOKEN"; fi ;;
bitbucket.org) if [[ -n ${BITBUCKET_TOKEN:-} ]]; then printf 'Authorization: Bearer %s' "$BITBUCKET_TOKEN"; fi ;;
*)
if [[ -n $sd && $host == "$sd" && -n ${SELF_HOSTED_TOKEN:-} ]]; then
if [[ ${SELF_HOSTED_TYPE:-gitea} == "gitlab" ]]; then
printf 'PRIVATE-TOKEN: %s' "$SELF_HOSTED_TOKEN"
else
printf 'Authorization: token %s' "$SELF_HOSTED_TOKEN"
fi
fi ;;
esac
return 0
}
api_fetch(){
local url=$1 body=$2 hdr=$3 host=$4
local err cfg authline accept="" rc=0 code="" v=0 url_scheme
api_status=""
err=$(new_temp)
: > "$body"
: > "$hdr"
authline=$(api_auth_header "$host")
url_scheme=${url%%://*}
url_scheme=${url_scheme,,}
if [[ $url_scheme != "https" ]]; then
if [[ -n $authline ]]; then
log_line "api_fetch: refusing to send host auth over plaintext/non-HTTPS URL: $(redact_one "$url")"
fi
authline=""
fi
if [[ $host == "github.com" ]]; then accept="application/vnd.github.v3+json"; fi
if [[ $have_curl == true ]]; then
cfg=$(new_temp)
{
printf 'silent
'
printf 'show-error
'
printf 'max-time = 60
'
printf 'user-agent = "passiveclone"
'
if [[ -n $accept ]]; then printf 'header = "Accept: %s"
' "$accept"; fi
if [[ -n $authline ]]; then printf 'header = "%s"
' "${authline//\"/\\\"}"; fi
} > "$cfg"
code=$(curl --config "$cfg" --dump-header "$hdr" --output "$body" --write-out '%{http_code}' --url "$url" 2>"$err") || rc=$?
if [[ $rc -ne 0 ]]; then
log_line "api transport failure (curl exit $rc): $(redact_one "$url")"
redact_secrets < "$err" | sed 's/^/    | /'
classify_failure "$rc" "$err" || v=$?
if [[ $v == "$verdict_bad" ]]; then v=$verdict_unknown; fi
return "$v"
fi
api_status=$code
elif [[ $have_python3 == true ]]; then
code=$(PC_AUTH="$authline" PC_ACCEPT="$accept" python3 -I -c 'import os,sys,ssl,http.client,urllib.parse;u=urllib.parse.urlsplit(sys.argv[1]);(sys.exit(2) if u.scheme not in ("http","https") or not u.hostname else None);port=u.port or (443 if u.scheme=="https" else 80);headers={"User-Agent":"passiveclone"};a=os.environ.get("PC_AUTH","");ac=os.environ.get("PC_ACCEPT","");headers.update({a.split(": ",1)[0]:a.split(": ",1)[1]} if a and ": " in a and u.scheme=="https" else {});headers.update({"Accept":ac} if ac else {});conn=(http.client.HTTPSConnection(u.hostname,port,timeout=60,context=ssl.create_default_context()) if u.scheme=="https" else http.client.HTTPConnection(u.hostname,port,timeout=60));target=(u.path or "/")+(("?"+u.query) if u.query else "");conn.request("GET",target,headers=headers);resp=conn.getresponse();open(sys.argv[2],"wb").write(resp.read());links=[v for k,v in resp.getheaders() if k.lower()=="link"];open(sys.argv[3],"w",encoding="utf-8").write("".join("Link: "+v+"\n" for v in links));sys.stdout.write(str(resp.status));conn.close()' "$url" "$body" "$hdr" 2>"$err") || rc=$?
if [[ $rc -ne 0 ]]; then
log_line "api transport failure (python3 exit $rc): $(redact_one "$url")"
redact_secrets < "$err" | tail -n 5 | sed 's/^/    | /'
classify_failure "$rc" "$err" || v=$?
if [[ $v == "$verdict_bad" ]]; then v=$verdict_unknown; fi
return "$v"
fi
api_status=$code
else
log_line "api unavailable: neither curl nor python3 present"
return "$verdict_unknown"
fi
if [[ $api_status == "403" ]] && grep -Eiq 'rate limit' -- "$body" 2>/dev/null; then
log_line "api rate limit reached (HTTP 403): UNKNOWN, retry later or export a token for this host"
return "$verdict_unknown"
fi
case $api_status in
2*) return "$verdict_ok" ;;
404|401|403) return "$verdict_bad" ;;
5*) return "$verdict_network" ;;
*) return "$verdict_unknown" ;;
esac
}
json_field_lines(){
local body=$1 key=$2 l v compact matches rc=0
if [[ $have_python3 == true ]]; then
python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf-8"));k=sys.argv[2];vals=[str(x.get(k)) for x in d if isinstance(x,dict) and x.get(k)] if isinstance(d,list) else None;bad=lambda s:any(ord(c)<32 or ord(c)==127 for c in s);sys.exit(2) if vals is None or any(bad(v) for v in vals) else None;print("\n".join(vals))' "$body" "$key"
return $?
fi
compact=$(trim_whitespace "$(cat -- "$body" 2>/dev/null)") || return 1
if [[ -z $compact || ${compact:0:1} != "[" || ${compact: -1} != "]" ]]; then return 1; fi
matches=$(grep -oE "\"$key\"[[:space:]]*:[[:space:]]*\"[^\"]+\"" -- "$body" 2>/dev/null) || rc=$?
if [[ $rc -gt 1 ]]; then return 1; fi
if [[ -z $matches ]]; then
if [[ $compact =~ ^\[[[:space:]]*\]$ ]]; then return 0; fi
return 1
fi
while IFS= read -r l; do
v=${l##*:}
v=$(trim_whitespace "$v")
v=${v#\"}
v=${v%\"}
printf '%s
' "$v"
done <<< "$matches"
return 0
}
json_scalar_field(){
local body=$1 key=$2
if [[ $have_python3 != true ]]; then return 1; fi
python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf-8"));v=d.get(sys.argv[2],"") if isinstance(d,dict) else "";print(v if isinstance(v,str) else "")' "$body" "$key"
return $?
}
next_from_link(){
local hdr=$1 line link part seg
line=$(grep -i '^link:' -- "$hdr" 2>/dev/null | head -n 1) || line=""
if [[ -z $line ]]; then return 0; fi
link=${line#*:}
local IFS=,
for part in $link; do
if [[ $part == *'rel="next"'* || $part == *rel=next* ]]; then
seg=${part%%;*}
seg=$(trim_whitespace "$seg")
seg=${seg#<}
seg=${seg%>}
printf '%s' "$seg"
return 0
fi
done
return 0
}
safe_next_url(){
local next=$1 expected_host=$2 context=$3 port
local scheme rest authority host
if [[ -z $next ]]; then return 0; fi
if [[ $next == *[[:cntrl:]]* || $next == *[[:space:]]* || $next == *\\* ]]; then
log_line "api pagination: refusing next URL with control/whitespace/backslash characters ($context): $(redact_one "$next")" >&2
return 1
fi
if [[ $next != *"://"* ]]; then
log_line "api pagination: refusing non-absolute next URL ($context): $(redact_one "$next")" >&2
return 1
fi
scheme=${next%%://*}
scheme=${scheme,,}
if [[ $scheme != "https" ]]; then
log_line "api pagination: refusing non-HTTPS next URL ($context): $(redact_one "$next")" >&2
return 1
fi
rest=${next#*://}
authority=${rest%%[/?#]*}
if [[ -z $authority ]]; then
log_line "api pagination: refusing next URL with no host ($context): $(redact_one "$next")" >&2
return 1
fi
if [[ $authority == *@* ]]; then
log_line "api pagination: refusing next URL with embedded credentials ($context): $(redact_one "$next")" >&2
return 1
fi
if ! strict_authority "$authority"; then
log_line "api pagination: refusing next URL with malformed authority ($auth_error) ($context): $(redact_one "$next")" >&2
return 1
fi
host=$auth_host
if [[ $host != "${expected_host,,}" ]]; then
log_line "api pagination: refusing cross-host next URL ($context): expected $expected_host, got $(redact_one "$next")" >&2
return 1
fi
if [[ -n $auth_port && $auth_port != "443" ]]; then
log_line "api pagination: refusing next URL on non-default port ($context): $(redact_one "$next")" >&2
return 1
fi
printf '%s' "$next"
return 0
}
collect_pages(){
local baseurl=$1 key=$2 limitparam=$3 pagesize=$4 out=$5 host=$6
local page=1 url="" body hdr tmp v=0 attempt n line next
declare -A visited=()
body=$(new_temp)
hdr=$(new_temp)
tmp=$(new_temp)
while [[ $page -le 200 ]]; do
if [[ -z $url ]]; then
if [[ $baseurl == *\?* ]]; then
url="${baseurl}&${limitparam}=${pagesize}&page=${page}"
else
url="${baseurl}?${limitparam}=${pagesize}&page=${page}"
fi
fi
if [[ -n ${visited[$url]:-} ]]; then
log_line "api listing repeated a page URL: stopping (loop guard; listing incomplete: UNKNOWN)"
return "$verdict_unknown"
fi
visited[$url]=1
attempt=1
while :; do
v=0
api_fetch "$url" "$body" "$hdr" "$host" || v=$?
if [[ $v == "$verdict_network" || $v == "$verdict_unknown" ]]; then
if [[ $attempt -lt 3 ]]; then
log_line "api retry $attempt/3 in 5s: $(redact_one "$url")"
sleep 5
attempt=$((attempt+1))
continue
fi
fi
break
done
if [[ $v -ne $verdict_ok ]]; then
return "$v"
fi
if ! json_field_lines "$body" "$key" > "$tmp"; then
log_line "api listing parse FAILED: UNKNOWN (never read as 'this account has no repos'): $(redact_one "$url")"
return "$verdict_unknown"
fi
n=0
while IFS= read -r line; do
if [[ -n $line ]]; then
printf '%s
' "$line" >> "$out"
n=$((n+1))
fi
done < "$tmp"
log_line "api page $page: $n entr(ies)"
if [[ $n -eq 0 ]]; then return "$verdict_ok"; fi
next=$(next_from_link "$hdr")
if [[ -n $next ]]; then
if ! next=$(safe_next_url "$next" "$host" "creator listing"); then return "$verdict_unknown"; fi
fi
if [[ $page -ge 200 ]]; then
if [[ -n $next || ( -z $next && $n -ge $pagesize ) ]]; then
log_line "api listing hit the 200-page cap; listing incomplete: UNKNOWN"
return "$verdict_unknown"
fi
return "$verdict_ok"
fi
if [[ -n $next ]]; then
url=$next
else
if [[ $n -lt $pagesize ]]; then return "$verdict_ok"; fi
url=""
fi
page=$((page+1))
done
log_line "api listing hit the 200-page cap; listing incomplete: UNKNOWN"
return "$verdict_unknown"
}

hf_collect(){
local kind=$1 prefix=$2 author=$3 out=$4 host=$5
local url="https://$host/api/$kind?author=$author&limit=1000"
local body hdr tmp v=0 attempt pages=0 rid next
declare -A visited=()
body=$(new_temp)
hdr=$(new_temp)
tmp=$(new_temp)
while [[ -n $url && $pages -lt 200 ]]; do
if [[ -n ${visited[$url]:-} ]]; then
log_line "HF cursor repeated a URL: stopping (loop guard; listing incomplete: UNKNOWN)"
return "$verdict_unknown"
fi
visited[$url]=1
attempt=1
while :; do
v=0
api_fetch "$url" "$body" "$hdr" "$host" || v=$?
if [[ $v == "$verdict_network" || $v == "$verdict_unknown" ]]; then
if [[ $attempt -lt 3 ]]; then
log_line "api retry $attempt/3 in 5s: $kind listing"
sleep 5
attempt=$((attempt+1))
continue
fi
fi
break
done
if [[ $v -ne $verdict_ok ]]; then return "$v"; fi
if ! json_field_lines "$body" id > "$tmp"; then
log_line "HF $kind listing parse FAILED: UNKNOWN"
return "$verdict_unknown"
fi
while IFS= read -r rid; do
if [[ -n $rid ]]; then
printf 'https://%s/%s%s.git
' "$host" "$prefix" "$rid" >> "$out"
fi
done < "$tmp"
next=$(next_from_link "$hdr")
if [[ -n $next ]]; then
if ! next=$(safe_next_url "$next" "$host" "HF $kind listing"); then
return "$verdict_unknown"
fi
fi
url=$next
pages=$((pages+1))
done
if [[ $pages -ge 200 && -n ${url:-} ]]; then
log_line "HF $kind listing hit the 200-page cap; listing incomplete: UNKNOWN"
return "$verdict_unknown"
fi
return "$verdict_ok"
}
bitbucket_collect(){
local ws=$1 out=$2 host=$3
local url="https://api.bitbucket.org/2.0/repositories/$ws?pagelen=100"
local body hdr tmp v=0 attempt pages=0 line next
if [[ $have_python3 != true ]]; then
log_line "Bitbucket listing needs python3 for nested JSON pagination: UNKNOWN"
return "$verdict_unknown"
fi
body=$(new_temp)
hdr=$(new_temp)
tmp=$(new_temp)
while [[ -n $url && $pages -lt 200 ]]; do
attempt=1
while :; do
v=0
api_fetch "$url" "$body" "$hdr" "$host" || v=$?
if [[ $v == "$verdict_network" || $v == "$verdict_unknown" ]]; then
if [[ $attempt -lt 3 ]]; then
sleep 5
attempt=$((attempt+1))
continue
fi
fi
break
done
if [[ $v -ne $verdict_ok ]]; then return "$v"; fi
if ! python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf-8"));bad=lambda s:not isinstance(s,str) or any(ord(c)<32 or ord(c)==127 for c in s);n=d.get("next") or "";hs=[c.get("href") for r in d.get("values",[]) for c in r.get("links",{}).get("clone",[]) if c.get("name")=="https"];sys.exit(2) if bad(n) or any(bad(h) for h in hs) else None;print("\n".join(hs+["NEXT\t"+n]))' "$body" > "$tmp"; then
log_line "Bitbucket listing parse FAILED: UNKNOWN"
return "$verdict_unknown"
fi
next=""
while IFS= read -r line; do
if [[ $line == NEXT$'\t'* ]]; then
next=${line#NEXT$'\t'}
elif [[ -n $line ]]; then
printf '%s
' "$line" >> "$out"
fi
done < "$tmp"
if [[ -n $next ]]; then
if ! next=$(safe_next_url "$next" "api.bitbucket.org" "Bitbucket listing"); then
return "$verdict_unknown"
fi
fi
url=$next
pages=$((pages+1))
done
if [[ $pages -ge 200 && -n ${url:-} ]]; then
log_line "Bitbucket listing hit the 200-page cap; listing incomplete: UNKNOWN"
return "$verdict_unknown"
fi
return "$verdict_ok"
}
expand_creator(){
local idx=$1
local host=${it_host[idx]} name=${it_cname[idx]} scope=${it_cscope[idx]} scheme=${it_scheme[idx]}
local urls v=0 kind prefix count=0 u who body hdr
urls=$(new_temp)
log_section "👤 CREATOR line ${it_line[idx]}: $host/$name (scope: $scope)"
if [[ $host == "modelscope.cn" ]]; then
log_line "UNSUPPORTED: ModelScope has no proven creator-listing API; recorded as a note, never a guess"
it_status[idx]="SKIPPED"
it_action[idx]="skipped"
it_reason[idx]="creator expansion UNSUPPORTED on ModelScope"
return 0
fi
if [[ $have_curl != true && $have_python3 != true ]]; then
it_verdict[idx]=$verdict_unknown
it_status[idx]="UNKNOWN"
it_reason[idx]="creator listing impossible: neither curl nor python3"
return 0
fi
case $host in
github.com)
if [[ -z ${GH_TOKEN:-} ]]; then
log_line "note: no GH_TOKEN - ~60 requests/hour and PUBLIC repos only"
fi
who=""
if [[ -n ${GH_TOKEN:-} ]]; then
body=$(new_temp)
hdr=$(new_temp)
v=0
api_fetch "https://api.github.com/user" "$body" "$hdr" "$host" || v=$?
if [[ $v == "$verdict_ok" ]]; then
who=$(json_scalar_field "$body" login) || who=""
fi
log_line "GitHub authenticated as: ${who:-<unknown>}"
fi
v=0
if [[ -n $who && ${who,,} == "${name,,}" ]]; then
log_line "this profile is the token owner: /user/repos includes your PRIVATE repos"
collect_pages "https://api.github.com/user/repos?affiliation=owner" clone_url per_page 100 "$urls" "$host" || v=$?
else
log_line "listing public repos of $name (the org route may add private repos visible to your token)"
collect_pages "https://api.github.com/users/$name/repos" clone_url per_page 100 "$urls" "$host" || v=$?
if [[ $v == "$verdict_bad" ]]; then
v=0
log_line "users route did not answer; trying the organizations route"
collect_pages "https://api.github.com/orgs/$name/repos?type=all" clone_url per_page 100 "$urls" "$host" || v=$?
fi
fi ;;
huggingface.co)
if [[ -n ${HF_TOKEN:-} ]]; then
log_line "HF listing with your token: private repos you can access are included"
else
log_line "HF listing anonymously: public repos only"
fi
for kind in models datasets spaces; do
if [[ $scope == "datasets" && $kind != "datasets" ]]; then continue; fi
if [[ $scope == "spaces" && $kind != "spaces" ]]; then continue; fi
prefix=""
if [[ $kind != "models" ]]; then prefix="$kind/"; fi
v=0
hf_collect "$kind" "$prefix" "$name" "$urls" "$host" || v=$?
if [[ $v -ne $verdict_ok ]]; then break; fi
done ;;
gitlab.com)
who=""
if [[ -n ${GITLAB_TOKEN:-} ]]; then
body=$(new_temp)
hdr=$(new_temp)
v=0
api_fetch "https://gitlab.com/api/v4/user" "$body" "$hdr" "$host" || v=$?
if [[ $v == "$verdict_ok" ]]; then
who=$(json_scalar_field "$body" username) || who=""
fi
log_line "GitLab authenticated as: ${who:-<unknown>}"
fi
v=0
if [[ -n $who && ${who,,} == "${name,,}" ]]; then
log_line "this profile is the token owner: membership listing includes your PRIVATE projects"
collect_pages "https://gitlab.com/api/v4/projects?membership=true" http_url_to_repo per_page 100 "$urls" "$host" || v=$?
else
collect_pages "https://gitlab.com/api/v4/users/$name/projects" http_url_to_repo per_page 100 "$urls" "$host" || v=$?
if [[ $v == "$verdict_bad" ]]; then
v=0
log_line "users route did not answer; trying groups (including subgroups)"
collect_pages "https://gitlab.com/api/v4/groups/$name/projects?include_subgroups=true" http_url_to_repo per_page 100 "$urls" "$host" || v=$?
fi
fi ;;
codeberg.org)
collect_pages "https://codeberg.org/api/v1/users/$name/repos" clone_url limit 50 "$urls" "$host" || v=$?
if [[ $v == "$verdict_bad" ]]; then
v=0
collect_pages "https://codeberg.org/api/v1/orgs/$name/repos" clone_url limit 50 "$urls" "$host" || v=$?
fi ;;
bitbucket.org)
bitbucket_collect "$name" "$urls" "$host" || v=$? ;;
*)
log_line "custom host: trying Gitea/Forgejo shape, then GitLab shape"
collect_pages "$scheme://$host/api/v1/users/$name/repos" clone_url limit 50 "$urls" "$host" || v=$?
if [[ $v == "$verdict_bad" ]]; then
v=0
collect_pages "$scheme://$host/api/v1/orgs/$name/repos" clone_url limit 50 "$urls" "$host" || v=$?
fi
if [[ $v == "$verdict_bad" ]]; then
v=0
collect_pages "$scheme://$host/api/v4/users/$name/projects" http_url_to_repo per_page 100 "$urls" "$host" || v=$?
fi
if [[ $v == "$verdict_bad" ]]; then
v=0
collect_pages "$scheme://$host/api/v4/groups/$name/projects?include_subgroups=true" http_url_to_repo per_page 100 "$urls" "$host" || v=$?
fi
if [[ $v == "$verdict_bad" ]]; then
log_line "UNSUPPORTED: no Gitea/GitLab listing shape answered on $host; note only, never a guess"
it_status[idx]="SKIPPED"
it_action[idx]="skipped"
it_reason[idx]="creator expansion UNSUPPORTED on this custom host"
return 0
fi ;;
esac
if [[ $v -ne $verdict_ok ]]; then
it_verdict[idx]=$v
it_status[idx]=$(verdict_name "$v")
if [[ $v == "$verdict_bad" ]]; then
it_action[idx]="not-attempted"
it_reason[idx]="creator listing refused (404/auth) - $(access_hint "$host")"
else
it_action[idx]="failed"
it_reason[idx]="creator listing failed/unproven; retry next run"
fi
return 0
fi
while IFS= read -r u; do
if [[ -z $u ]]; then continue; fi
if ! parse_source_url "$u"; then
log_line "note: listing returned an unusable URL: $(redact_one "$u")"
continue
fi
if [[ $url_is_creator == true ]]; then
log_line "note: listing returned another profile (skipped, no recursion): $(redact_one "$u")"
continue
fi
if [[ $url_kind == "page" ]]; then continue; fi
add_item "$u" "${it_cat[idx]}" "${it_line[idx]}" "${it_line[idx]}"
count=$((count+1))
done < "$urls"
it_reason[idx]="expanded to $count repositories"
it_action[idx]="expanded"
it_status[idx]="OK"
log_line "creator line ${it_line[idx]} expanded to $count repositories (category inherited: ${it_cat[idx]:-<none>})"
if [[ $count -eq 0 ]]; then
log_line "note: the API answered HTTP 200 with an empty list - a PROVEN empty listing, not a network failure"
fi
return 0
}
resolve_auth(){
log_section "🔑 AUTHENTICATION (login happens OUTSIDE passiveclone)"
resolve_hf_token
resolve_github_token
local t val
for t in GITLAB_TOKEN CODEBERG_TOKEN BITBUCKET_TOKEN SELF_HOSTED_TOKEN; do
val=${!t:-}
if [[ -n $val ]]; then
log_line "$t: present (${#val} chars, value never printed)"
else
log_line "$t: not set (that host runs anonymously; public repos only)"
fi
done
if [[ -n ${SELF_HOSTED_DOMAIN:-} ]]; then
log_line "self-hosted: domain=$SELF_HOSTED_DOMAIN type=${SELF_HOSTED_TYPE:-gitea}"
fi
if [[ -n ${HF_TOKEN:-} ]]; then
if [[ $have_curl == true || $have_python3 == true ]]; then
local body hdr v=0 who
body=$(new_temp)
hdr=$(new_temp)
api_fetch "https://huggingface.co/api/whoami-v2" "$body" "$hdr" "huggingface.co" || v=$?
if [[ $v == "$verdict_ok" ]]; then
who=$(json_scalar_field "$body" name) || who=""
log_line "HF token verified: authenticated as ${who:-<unnamed>}"
log_line "reminder: gated repos additionally need the license accepted on the repo page"
else
log_line "WARNING: HF token could not be verified (verdict $(verdict_name "$v"), HTTP ${api_status:-none})"
log_line "if gated/private repos fail below: uvx hf auth login --force, then rerun"
fi
fi
fi
log_line "credential URLs are rejected; tokens travel via the environment and the per-run git credential helper only, origin stays clean"
return 0
}
target_banner(){
local n=$1 total=$2 url=$3
blank
sep_double
log_plain "🎯 TARGET $n/$total   started $(date '+%H:%M:%S')"
log_line "URL: $(redact_one "$url")"
sep_double
}
target_footer(){
local n=$1 total=$2 st=$3 action=$4 path=$5 secs=$6
sep
log_plain "$(verdict_emoji "$st") END TARGET $n/$total   $st ($action)   took $(format_secs "$secs")"
log_plain "   path: $path"
sep_double
blank
}
review_settings(){
local a irc=0 i shown=0 viable=0 refused=0 rmark="" dstat="none saved"
context_line
while :; do
build_targets
shown=0; viable=0; refused=0
rmark=""
if [[ $routing_dirty == true ]]; then rmark=" [NOT SAVED]"; fi
if [[ $defaults_present == true ]]; then dstat="saved"; fi
blank
sep_double
log_plain "🚦 REVIEW BEFORE DOWNLOAD — nothing has been downloaded yet"
sep_double
tbl_rule "4,26,50"
srow "#" "SETTING" "VALUE"
tbl_rule "4,26,50"
srow "1" "directory config" "$(clip "default=$(display_path "$download_dir") slots=${#slot_dir[@]}$rmark" 50)"
srow "2" "verification" "$(verify_label)"
srow "3" "submodules" "$opt_submodules"
srow "4" "git references" "$(clip "HF pr=$opt_hf_pr_refs GitHub PR=$opt_github_pull_refs GitLab MR=$opt_gitlab_mr_refs" 50)"
srow "5" "category (header-less lines)" "$(clip "${prompt_category_result:-<as parsed>}" 50)"
srow "6" "input source" "$(clip "${input_source_label:-<not chosen>}" 50)"
srow "7" "run-option defaults" "$dstat"
srow "9" "clone mode" "$opt_clone_mode"
srow "-" "log directory" "$(clip "$log_mode (change it at [1] then [2])" 50)"
srow "-" "summary directory" "$(clip "$summary_mode (change it at [1] then [3])" 50)"
srow "-" "after batch" "$(clip "$(after_batch_label) (change it at main menu [6])" 50)"
srow "-" "verification cache" "$(clip "$(onoff "$opt_verify_cache") expiry=$opt_cache_expiry runs=$opt_cache_runs ([2] then [7])" 50)"
tbl_rule "4,26,50"
if [[ $opt_fsck != true || $opt_lfs_fsck != true || $opt_submodule_fsck != true || $opt_remote_head != true || $opt_worktree_hash != true ]]; then
log_line "verification this run: fsck=$opt_fsck lfs_fsck=$opt_lfs_fsck submodule_fsck=$opt_submodule_fsck remote_head=$opt_remote_head worktree_hash=$opt_worktree_hash"
fi
if [[ $opt_fsck != true && $opt_lfs_fsck != true && $opt_submodule_fsck != true && $opt_remote_head != true && $opt_worktree_hash != true ]]; then
log_line "⚠️ ALL FIVE OFF: pointer proof only will run; nothing else is examined"
fi
blank
log_plain "📂 DOWNLOAD PREVIEW (per-host routing; ~ = your home directory)"
sep
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} == "creator" && ${it_action[i]} == "expanded" ]]; then
log_plain "  👤 creator line ${it_line[i]} (${it_host[i]}/${it_cname[i]}): ${it_reason[i]}"
shown=$((shown+1))
fi
done
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} == "repo" && -n ${it_target[i]} ]]; then
if [[ ${it_action[i]} == "skipped" || ${it_verdict[i]} == "$verdict_bad" ]]; then
refused=$((refused+1))
continue
fi
log_plain "  📁 $(display_path "${it_target[i]}")"
shown=$((shown+1))
viable=$((viable+1))
fi
done
sep
log_line "targets to download: $viable | skipped or refused: $refused"
if [[ $viable -eq 0 ]]; then
log_line "nothing viable to download: every link was refused, dead, skipped, or not a repository"
return 2
fi
ask a "[Enter] start downloading with these settings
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
[q] quit without downloading"
case $a in
"") if ensure_routing_applied "review"; then return 0; fi ;;
1) prompt_directory_config "review" ;;
2) ask_verify "review" ;;
3) ask_submodules "review" ;;
4) prompt_git_refs "review" ;;
5) ask_category_again ;;
6)
log_line "re-selecting input source"
irc=0
input_menu "review" || irc=$?
if [[ $irc -eq 0 ]]; then
log_line "a new input source was processed; this prepared batch is replaced and nothing from it is downloaded"
return 1
fi ;;
7) prompt_defaults "review" ;;
8) prompt_diagnostics "review" ;;
9) prompt_clone_mode "review" ;;
0)
log_line "returning to the main menu: this prepared batch is DISCARDED and nothing was downloaded"
log_line "the parsed list is not kept; [Enter] at the main menu asks for the input source again"
return 1 ;;
*) log_line "please press Enter, a number 0-9, or q" ;;
esac
done
}
compute_exit(){
local i bad=0 unk=0 st
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} == "creator" && ${it_action[i]} == "expanded" ]]; then continue; fi
st=${it_status[i]}
case $st in
BAD|PARTIAL|ENV-FAIL) bad=$((bad+1)) ;;
UNKNOWN|NETWORK-SKIP|NOT-ATTEMPTED) unk=$((unk+1)) ;;
esac
done
if [[ $bad -gt 0 ]]; then printf '1'
elif [[ $unk -gt 0 ]]; then printf '2'
else printf '0'; fi
}
write_report(){
local code=$1 note=$2 suffix="" intended d stage end_stamp end_epoch elapsed runtime meta vn
if [[ $batch_seq -ge 2 ]]; then suffix="-batch$batch_seq"; fi
if [[ -z $summary_file ]]; then adopt_orphan_paths; fi
report_written=true
intended=$summary_dir
if ! mkdir -p -- "$intended" 2>/dev/null || [[ ! -w $intended ]]; then
log_line "WARNING: the summary destination is unwritable: $intended"
if mkdir -p -- "$state_root/.summary" 2>/dev/null && [[ -w $state_root/.summary ]]; then
summary_dir=$state_root/.summary
log_line "summary RELOCATED to the state directory: $summary_dir (the chosen destination could not be written; environment, not corruption)"
elif [[ -n $tmp_root && -w $tmp_root ]]; then
summary_dir=$tmp_root
log_line "summary RELOCATED to the run temp directory: $summary_dir (last resort)"
else
log_line "FATAL: no writable summary destination exists; the summary cannot be saved"
return 1
fi
fi
summary_file=$summary_dir/summary-$runid$suffix.txt
stage=$(new_temp)
local i st src ok=0 bad=0 net=0 unk=0 skip=0 part=0 env=0 na=0 cok cbad cnet cunk j
end_stamp=$(date '+%Y-%m-%d %H:%M:%S')
end_epoch=$(date +%s)
elapsed=$((end_epoch-start_epoch))
if [[ $elapsed -lt 0 ]]; then elapsed=0; fi
runtime=$(format_runtime "$elapsed")
meta=$(printf 'build: %s
' "$build_id"
printf 'script location: %s
' "$script_dir"
printf 'default download root: %s
' "${download_dir:-<not chosen>}"
printf 'active roots: %s
' "${active_roots[*]:-<none>}"
printf 'log mode: %s
' "$log_mode"
printf 'summary mode: %s
' "$summary_mode"
if [[ $routing_dirty == true ]]; then
printf 'routing: UNSAVED CHANGES DISCARDED (nothing was written to the config file)
'
fi
printf 'started: %s
' "$start_stamp"
printf 'ended: %s
' "$end_stamp"
printf 'runtime duration: %s
' "$runtime"
printf 'settings: verify=%s fsck=%s lfs_fsck=%s submodule_fsck=%s remote_head=%s worktree_hash=%s submodules=%s hf_pr=%s github_pull=%s gitlab_mr=%s
' \
"$(verify_label)" "$opt_fsck" "$opt_lfs_fsck" "$opt_submodule_fsck" "$opt_remote_head" "$opt_worktree_hash" "$opt_submodules" "$opt_hf_pr_refs" "$opt_github_pull_refs" "$opt_gitlab_mr_refs"
printf 'after_batch: exit_after_batch=%s
' "$opt_exit_after_batch"
printf 'clone_mode: %s
' "$opt_clone_mode"
printf 'verification_cache: %s expiry=%s runs=%s force_full=%s reused=%s fresh=%s refused=%s
' "$(onoff "$opt_verify_cache")" "$opt_cache_expiry" "$opt_cache_runs" "$cache_force" "$cache_reused" "$cache_fresh" "$cache_refused"
if [[ $defaults_present == true ]]; then
printf 'run-option defaults: loaded from the config file; a choice was this-run only unless it was saved
'
else
printf 'run-option defaults: none saved; built-in values unless changed this run
'
fi)
{
printf '======== passiveclone SUMMARY %s ========
' "$runid"
printf 'note: %s
' "${note:-run complete}"
printf '%s
' "$meta"
if [[ $opt_fsck != true && $opt_lfs_fsck != true && $opt_submodule_fsck != true && $opt_remote_head != true && $opt_worktree_hash != true ]]; then
printf 'verification: POINTER PROOF ONLY - history, payloads, gitlinks, checkout bytes and the live remote were NOT examined
'
fi
if [[ -n $preflight_text ]]; then
printf '
%s
' "$preflight_text" | redact_secrets
fi
printf '
ITEMS (STATUS / ACTION / CATEGORY / URL / COMMITS / SIZE / PATH):
'
for i in ${it_url[@]+"${!it_url[@]}"}; do
src=""
if [[ -n ${it_src[i]} ]]; then src=" (via creator line ${it_src[i]})"; fi
printf '%s %s  %s  [%s]  %s%s  commits=%s  size=%s
' \
"$(verdict_emoji "${it_status[i]}")" "${it_status[i]}" "${it_action[i]}" "${it_cat[i]:--}" "$(redact_one "${it_url[i]}")" "$src" "${it_commits[i]}" "${it_size[i]}"
printf '    path  : %s
' "${it_target[i]:--}"
printf '    reason: %s
' "${it_reason[i]}"
if [[ -n ${it_skipped[i]} ]]; then
printf '    SKIPPED, NOT VERIFIED: %s
' "${it_skipped[i]}"
fi
if [[ -n ${it_cached[i]} ]]; then
printf '    CACHED VERIFICATION (reused, not a fresh proof): %s
' "${it_cached[i]}"
fi
if [[ ${it_kind[i]} == "creator" && ${it_action[i]} == "expanded" ]]; then
cok=0; cbad=0; cnet=0; cunk=0
for j in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_src[j]} == "${it_line[i]}" ]]; then
case ${it_status[j]} in
OK) cok=$((cok+1)) ;;
BAD|PARTIAL) cbad=$((cbad+1)) ;;
NETWORK-SKIP) cnet=$((cnet+1)) ;;
UNKNOWN) cunk=$((cunk+1)) ;;
esac
fi
done
printf '    creator aggregate: children OK=%s BAD=%s NETWORK-SKIP=%s UNKNOWN=%s
' "$cok" "$cbad" "$cnet" "$cunk"
continue
fi
st=${it_status[i]}
case $st in
OK) ok=$((ok+1)) ;;
BAD) bad=$((bad+1)) ;;
NETWORK-SKIP) net=$((net+1)) ;;
UNKNOWN) unk=$((unk+1)) ;;
SKIPPED) skip=$((skip+1)) ;;
PARTIAL) part=$((part+1)) ;;
ENV-FAIL) env=$((env+1)) ;;
NOT-ATTEMPTED) na=$((na+1)) ;;
esac
done
printf '
Dead, broken, or refused links (comment them out yourself; passiveclone never edits your lists):
'
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_reason[i]} == DEAD* ]]; then
printf '  line %s: %s
' "${it_line[i]}" "$(redact_one "${it_url[i]}")"
fi
done
printf '
PRE-FLIGHT REPORT:
LINE  VERDICT  REASON  URL
'
for i in ${it_url[@]+"${!it_url[@]}"}; do
vn=$(verdict_name "${it_verdict[i]}")
if [[ ${it_kind[i]} == "creator" || ${it_kind[i]} == "page" ]]; then vn=${it_status[i]}; fi
if [[ $vn == "OK" ]]; then continue; fi
printf '%s  %s  %s  %s
' "${it_line[i]}" "$vn" "${it_reason[i]}" "$(redact_one "${it_url[i]}")"
done
printf '
ITEMS (STATUS / ACTION / CATEGORY / URL / COMMITS / SIZE / PATH):
'
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_status[i]} == "OK" ]]; then continue; fi
src=""
if [[ -n ${it_src[i]} ]]; then src=" (via creator line ${it_src[i]})"; fi
printf '%s %s  %s  [%s]  %s%s  commits=%s  size=%s
' \
"$(verdict_emoji "${it_status[i]}")" "${it_status[i]}" "${it_action[i]}" "${it_cat[i]:--}" "$(redact_one "${it_url[i]}")" "$src" "${it_commits[i]}" "${it_size[i]}"
printf '    path  : %s
' "${it_target[i]:--}"
printf '    reason: %s
' "${it_reason[i]}"
if [[ -n ${it_skipped[i]} ]]; then
printf '    SKIPPED, NOT VERIFIED: %s
' "${it_skipped[i]}"
fi
if [[ -n ${it_cached[i]} ]]; then
printf '    CACHED VERIFICATION (reused, not a fresh proof): %s
' "${it_cached[i]}"
fi
if [[ ${it_kind[i]} == "creator" && ${it_action[i]} == "expanded" ]]; then
cok=0; cbad=0; cnet=0; cunk=0
for j in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_src[j]} == "${it_line[i]}" ]]; then
case ${it_status[j]} in
OK) cok=$((cok+1)) ;;
BAD|PARTIAL) cbad=$((cbad+1)) ;;
NETWORK-SKIP) cnet=$((cnet+1)) ;;
UNKNOWN) cunk=$((cunk+1)) ;;
esac
fi
done
printf '    creator aggregate: children OK=%s BAD=%s NETWORK-SKIP=%s UNKNOWN=%s
' "$cok" "$cbad" "$cnet" "$cunk"
continue
fi
done
printf '
TOTALS: OK=%s BAD=%s NETWORK-SKIP=%s UNKNOWN=%s SKIPPED=%s PARTIAL=%s ENV-FAIL=%s NOT-ATTEMPTED=%s
' "$ok" "$bad" "$net" "$unk" "$skip" "$part" "$env" "$na"
printf 'EXIT CODE: %s
' "$code"
printf '
%s
' "$meta"
printf '
log: %s
' "$log_file"
printf 'summary: %s
' "$summary_file"
} > "$stage"
if ! cp -- "$stage" "$summary_file"; then
log_line "cannot write the summary file: $summary_file"
cat -- "$stage"
return 1
fi
for d in ${summary_dests[@]+"${summary_dests[@]}"}; do
if [[ $d/.summary != "$summary_dir" ]]; then
if mkdir -p -- "$d/.summary" 2>/dev/null && [[ -w $d/.summary ]]; then
cp -- "$stage" "$d/.summary/summary-$runid$suffix.txt" 2>/dev/null || log_line "note: could not mirror the summary to $d/.summary"
else
log_line "note: summary mirror skipped (unwritable): $d/.summary"
fi
fi
done
cat -- "$summary_file"
}
finish(){
local code=$1
if [[ $code -eq 0 ]]; then code=$run_exit; fi
if [[ $routing_dirty == true ]]; then
log_line "UNSAVED routing changes were DISCARDED: nothing was written to $config_file"
log_line "  to keep a routing change, press [Enter] at directory config and let every check pass"
fi
if [[ -z $summary_file ]]; then adopt_orphan_paths; fi
if [[ $report_written != true ]]; then
write_report "$code" "" || true
fi
blank
sep_double
log_line "passiveclone finished with exit code $code"
log_line "log    : $log_file"
log_line "summary: $summary_file"
sep_double
pause_logger
exit "$code"
}
on_interrupt(){
local j
blank
log_line "⛔ INTERRUPTED: stopping now"
if [[ -n $current_target ]]; then
log_line "partial archive LEFT ON DISK and INCOMPLETE: $current_target"
log_line "nothing was deleted; rerun passiveclone with the same directory to repair/update it"
scrub_remote_token "$current_target" "${current_clean_url:-}"
if is_number "${current_index:-}"; then
it_status[current_index]="PARTIAL"
it_action[current_index]="failed"
it_reason[current_index]="interrupted by user; partial left on disk"
fi
fi
if [[ $batch_open == true ]]; then
for j in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[j]} == "repo" && ${it_action[j]} != "skipped" && ${it_verdict[j]} != "$verdict_bad" && -n ${it_target[j]} && ${it_status[j]} == "SKIPPED" && $j != ${current_index:--1} ]]; then
mark_not_attempted "$j" "interrupted before this target was attempted"
fi
done
write_retry_state
batch_open=false
fi
finish 130
}
on_exit(){
local rc=$?
if [[ -n $current_target ]]; then
scrub_remote_token "$current_target" "${current_clean_url:-}"
fi
if [[ $report_written != true ]]; then
if [[ -z $summary_file ]]; then adopt_orphan_paths; fi
write_report "$rc" "unexpected termination (see log)" || true
fi
cleanup_tmp
}
root_alive(){
local root=$1 mp dev
if [[ ! -d $root ]]; then return 1; fi
if [[ ! -w $root ]]; then return 1; fi
case $root in
/media/*|/mnt/*|/run/media/*)
mp=$(mount_point_of "$root")
if [[ ! -d $mp ]]; then return 1; fi
if ! path_is_mountpoint "$mp"; then return 1; fi ;;
esac
dev=$(path_device "$root")
if [[ -n ${root_device[$root]:-} && -n $dev && ${root_device[$root]} != "$dev" ]]; then return 1; fi
return 0
}
mark_not_attempted(){
local i=$1 why=$2
it_status[i]="NOT-ATTEMPTED"
it_action[i]="not-attempted"
it_reason[i]=$(failure_reason "$why")
}
retry_state_valid_file(){
if [[ -L $retry_file || ( -e $retry_file && ! -f $retry_file ) ]]; then return 1; fi
return 0
}
load_retry_state(){
local n=0
retry_count=0
if [[ ! -e $retry_file && ! -L $retry_file ]]; then return 0; fi
if ! retry_state_valid_file; then
log_line "retry state: refusing saved failed-link path (symlink or not a regular file); saved links ignored"
return 0
fi
if [[ ! -r $retry_file ]]; then
log_line "retry state: saved failed-link file is unreadable; saved links ignored"
return 0
fi
n=$(grep -c -v '^[[:space:]]*$' -- "$retry_file" 2>/dev/null) || n=0
if ! is_number "$n"; then n=0; fi
retry_count=$n
if [[ $retry_count -gt 0 ]]; then
log_line "retry state: $retry_count failed link(s) saved for retry (count only; URLs are shown redacted when displayed)"
fi
return 0
}
retry_item_retryable(){
local i=$1 st=${it_status[i]:-} act=${it_action[i]:-} reason=${it_reason[i]:-}
if [[ ${it_kind[i]:-} == "page" || ${it_kind[i]:-} == "creator" ]]; then return 1; fi
if [[ ${it_refused[i]:-false} == true ]]; then return 1; fi
if [[ $act == "skipped" || $st == "SKIPPED" || $st == "OK" ]]; then return 1; fi
case $reason in
DEAD*|*refused*|*"NO ACCESS"*|*"INVALID URL"*|*"URL rejected"*|*"duplicate of line"*|*"not a repository page"*|*"user skipped"*|*UNSUPPORTED*|*"target escapes"*|*"target is not a directory"*) return 1 ;;
esac
case $st in
BAD|NETWORK-SKIP|UNKNOWN|PARTIAL|ENV-FAIL|NOT-ATTEMPTED) return 0 ;;
esac
return 1
}
write_retry_state(){
local i u k line n=0 tmp="" existing_ok=false
local -a out=()
local -A in_batch=() batch_retry=() seen=()
if ! retry_state_valid_file; then
log_line "retry state: path is a symlink or not a regular file; failed links NOT saved"
return 0
fi
if [[ -e $retry_file && ! -r $retry_file ]]; then
log_line "retry state: existing saved retry file is unreadable; refusing to overwrite it"
return 0
fi
for i in ${it_url[@]+"${!it_url[@]}"}; do
u=${it_url[i]:-}
if [[ -z $u ]]; then continue; fi
in_batch[$u]=1
if retry_item_retryable "$i"; then batch_retry[$u]=1; fi
done
if [[ -n $retry_file && -f $retry_file && -r $retry_file ]]; then existing_ok=true; fi
if [[ $existing_ok == true ]]; then
while IFS= read -r line || [[ -n $line ]]; do
u=$(trim_whitespace "$line")
if [[ -z $u ]]; then continue; fi
if [[ -n ${in_batch[$u]:-} && -z ${batch_retry[$u]:-} ]]; then continue; fi
if [[ -n ${seen[$u]:-} ]]; then continue; fi
seen[$u]=1
out+=("$u")
done < "$retry_file"
fi
for i in ${it_url[@]+"${!it_url[@]}"}; do
u=${it_url[i]:-}
if [[ -z $u ]]; then continue; fi
if [[ -z ${batch_retry[$u]:-} ]]; then continue; fi
if [[ -n ${seen[$u]:-} ]]; then continue; fi
seen[$u]=1
out+=("$u")
done
n=${#out[@]}
if [[ $n -eq 0 ]]; then
if [[ -e $retry_file || -L $retry_file ]]; then
if rm -f -- "$retry_file" 2>/dev/null; then
log_line "retry state: no retryable failures remain; saved retry file removed"
else
log_line "WARNING: could not remove saved retry file: $retry_file"
fi
fi
retry_count=0
return 0
fi
if ! mkdir -p -- "$config_dir" 2>/dev/null; then
log_line "WARNING: cannot create the config directory for retry state; failed links NOT saved"
return 0
fi
if ! tmp=$(mktemp -- "$config_dir/.retry-urls.XXXXXXXX" 2>/dev/null); then
log_line "WARNING: cannot create a retry state temporary file; failed links NOT saved"
return 0
fi
if ! chmod 0600 -- "$tmp" 2>/dev/null; then
rm -f -- "$tmp"
log_line "WARNING: cannot restrict retry state permissions; failed links NOT saved"
return 0
fi
{
for u in "${out[@]}"; do
printf '%s\n' "$u"
done
} > "$tmp" || { rm -f -- "$tmp"; log_line "WARNING: cannot write retry state; failed links NOT saved"; return 0; }
if ! mv -fT -- "$tmp" "$retry_file"; then
rm -f -- "$tmp"
log_line "WARNING: cannot install retry state file; failed links NOT saved"
return 0
fi
chmod 0600 -- "$retry_file" 2>/dev/null || log_line "WARNING: could not re-confirm 0600 permissions on the retry state file"
retry_count=$n
log_line "retry state: $n failed link(s) saved for retry (mode 0600; raw URLs are never printed raw in menus or logs)"
return 0
}
run_retry_failed(){
local tmp line n=0
if ! ensure_routing_applied "main menu"; then return 0; fi
load_retry_state
if [[ $retry_count -eq 0 ]]; then
log_line "retry failed links: none saved"
return 0
fi
if ! retry_state_valid_file || [[ ! -r $retry_file ]]; then
log_line "retry failed links: saved file is unavailable or unsafe; nothing loaded"
return 0
fi
tmp=$(new_temp)
while IFS= read -r line || [[ -n $line ]]; do
line=$(trim_whitespace "$line")
if [[ -z $line ]]; then continue; fi
printf '%s\n' "$line" >> "$tmp"
n=$((n+1))
done < "$retry_file"
if [[ $n -eq 0 ]]; then
log_line "retry failed links: saved file contains no URLs"
return 0
fi
log_run_plan
log_line "retry failed links: loading $n saved link(s); URLs are redacted in display and logs"
input_source_label="retry failed links ($n saved)"
reset_items
if ! parse_input_stream "$tmp"; then
log_line "retry failed links: saved file could not be parsed as an input list; leaving it unchanged"
return 0
fi
if [[ ${#it_url[@]} -eq 0 ]]; then
log_line "retry failed links: saved file contained no usable URLs"
return 0
fi
run_batch
return 0
}
begin_batch(){
batch_seq=$((batch_seq+1))
report_written=false
batch_open=true
return 0
}
end_batch(){
local code=$1
batch_open=false
write_retry_state
write_report "$code" "batch $batch_seq complete" || true
if [[ $code -eq 1 || $run_exit -eq 1 ]]; then run_exit=1
elif [[ $code -eq 2 || $run_exit -eq 2 ]]; then run_exit=2
fi
if [[ $opt_exit_after_batch == true ]]; then
log_line "batch $batch_seq finished with code $code; log and summary saved; settings say exit after a batch"
finish "$code"
fi
log_line "batch $batch_seq finished with code $code; log and summary saved; returning to the main menu"
return 0
}
log_run_plan(){
blank
sep
log_line "RUN PLAN: verify=$(verify_label) fsck=$opt_fsck lfs_fsck=$opt_lfs_fsck submodule_fsck=$opt_submodule_fsck remote_head=$opt_remote_head worktree_hash=$opt_worktree_hash submodules=$opt_submodules hf_pr=$opt_hf_pr_refs github_pull=$opt_github_pull_refs gitlab_mr=$opt_gitlab_mr_refs exit_after_batch=$opt_exit_after_batch clone_mode=$opt_clone_mode verify_cache=$opt_verify_cache cache_expiry=$opt_cache_expiry cache_runs=$opt_cache_runs cache_force=$cache_force"
if [[ $defaults_present == true ]]; then
log_line "run-option defaults were loaded from $config_file; a choice is this-run only unless you saved it"
else
log_line "no saved run-option defaults; every value is the built-in one unless you changed it"
fi
sep
}
run_batch(){
local i j code n=0 total=0 t0 t1 r rv=0
preflight
review_settings || rv=$?
if [[ $rv -eq 1 ]]; then return 0; fi
begin_batch
if [[ $rv -eq 2 ]]; then
log_line "batch $batch_seq: no viable target was selected; this completed batch is reported as BAD with exit code 1"
end_batch 1
return 0
fi
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} != "repo" ]]; then continue; fi
if [[ ${it_action[i]} == "skipped" ]]; then continue; fi
if [[ ${it_verdict[i]} == "$verdict_bad" ]]; then continue; fi
if [[ -z ${it_target[i]} ]]; then continue; fi
total=$((total+1))
done
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[i]} != "repo" ]]; then continue; fi
if [[ ${it_action[i]} == "skipped" ]]; then continue; fi
if [[ ${it_verdict[i]} == "$verdict_bad" ]]; then continue; fi
if [[ -z ${it_target[i]} ]]; then continue; fi
r=${it_root[i]}
if ! root_alive "$r"; then
log_line "⛔ ROOT NO LONGER USABLE: $r (vanished, unmounted, unwritable, or a different device)"
log_line "   stopping the batch: every remaining target is NOT-ATTEMPTED, never BAD (environment, not corruption)"
for j in ${it_url[@]+"${!it_url[@]}"}; do
if [[ ${it_kind[j]} == "repo" && ${it_action[j]} != "skipped" && ${it_verdict[j]} != "$verdict_bad" && -n ${it_target[j]} && ${it_status[j]} == "SKIPPED" ]]; then
mark_not_attempted "$j" "root $r became unavailable before this target"
fi
done
break
fi
n=$((n+1))
t0=$(date +%s)
target_banner "$n" "$total" "${it_url[i]}"
process_item "$i" || true
t1=$(date +%s)
target_footer "$n" "$total" "${it_status[i]}" "${it_action[i]}" "${it_target[i]}" "$((t1-t0))"
sleep 2
done
code=$(compute_exit)
end_batch "$code"
}
run_single(){
local url idx answer t0 t1 rv=0
input_source_label="single URL"
ask url "🔗 Repository or profile URL:"
if [[ -z $url ]]; then
log_line "no URL entered; nothing to do"
return 1
fi
reset_items
if ! parse_source_url "$url"; then
begin_batch
add_item "$url" "" 1 ""
preflight_text="PRE-FLIGHT REPORT: line 1 BAD INVALID URL $(redact_one "$url")"
log_plain "$preflight_text"
end_batch 1
return 0
fi
if [[ $url_kind == "page" ]]; then
add_item "$url" "" 1 ""
log_line "not a repository page; nothing to download"
return 1
fi
if [[ $url_is_creator == true ]]; then
add_item "$url" "" 1 ""
run_batch
return 0
fi
prompt_category
add_item "$url" "$prompt_category_result" 1 ""
idx=$(( ${#it_url[@]} - 1 ))
probe_item "$idx"
build_targets
preflight_text="PRE-FLIGHT REPORT: line 1 $(verdict_name "${it_verdict[idx]}") ${it_reason[idx]} $(redact_one "$url")"
log_plain "$preflight_text"
if [[ ${it_verdict[idx]} == "$verdict_bad" ]]; then
ask answer "⚠️ This link was refused by the host (dead, private or gated).
[Enter] finish without downloading
[1] attempt the clone anyway
[q] quit"
if [[ $answer != "1" ]]; then
begin_batch
end_batch 1
return 0
fi
it_verdict[idx]=$verdict_unknown
it_status[idx]="UNKNOWN"
it_action[idx]="not-attempted"
it_reason[idx]="user chose to attempt a refused link"
it_refused[idx]=false
refusal_seen=false
fi
rv=0
review_settings || rv=$?
if [[ $rv -eq 1 ]]; then return 0; fi
begin_batch
if [[ $rv -eq 2 ]]; then
log_line "batch $batch_seq: no viable target was selected; this completed batch is reported as BAD with exit code 1"
end_batch 1
return 0
fi
if ! root_alive "${it_root[idx]}"; then
log_line "⛔ ROOT NO LONGER USABLE: ${it_root[idx]}; NOT-ATTEMPTED (environment, not corruption)"
mark_not_attempted "$idx" "root ${it_root[idx]} became unavailable before this target"
end_batch "$(compute_exit)"
return 0
fi
t0=$(date +%s)
target_banner 1 1 "${it_url[idx]}"
process_item "$idx" || true
t1=$(date +%s)
target_footer 1 1 "${it_status[idx]}" "${it_action[idx]}" "${it_target[idx]}" "$((t1-t0))"
end_batch "$(compute_exit)"
}
run_paste(){
local tmp line had_header=false i
input_source_label="paste"
tmp=$(new_temp)
blank
sep
log_plain "📋 PASTE MODE — one URL per line"
log_plain "  [category] headers group the lines that follow them"
log_plain "  # lines are pure comments and are ignored"
log_plain "  an EMPTY line ends input; a line containing only q quits"
sep
while :; do
if ! IFS= read -r line; then
finish 3
fi
if [[ -z $line ]]; then break; fi
if [[ ${line,,} == "q" ]]; then
log_line "quit requested during paste"
finish 0
fi
printf '%s
' "$line" >> "$tmp"
done
reset_items
if ! parse_input_stream "$tmp"; then
log_line "paste refused (invalid category headers); returning to the input menu"
return 1
fi
if [[ ${#it_url[@]} -eq 0 ]]; then
log_line "nothing usable pasted; returning to the input menu"
return 1
fi
for i in ${it_url[@]+"${!it_url[@]}"}; do
if [[ -n ${it_cat[i]} ]]; then had_header=true; fi
done
if [[ $had_header != true ]]; then
prompt_category
for i in ${it_url[@]+"${!it_url[@]}"}; do
it_cat[i]=$prompt_category_result
if [[ ${it_kind[i]} == "repo" ]] && parse_source_url "${it_url[i]}"; then
it_key[i]="${it_cat[i]}|$url_host|$url_folder_path"
fi
done
fi
run_batch
}
run_file(){
local path
input_source_label="list file"
while :; do
ask path "📄 Path to your URL list file (~ is expanded). The file is READ-ONLY:"
path=${path/#\~/$HOME}
if [[ ! -f $path || ! -r $path ]]; then
log_line "list file not found or not readable: $path"
continue
fi
reset_items
if parse_input_stream "$path"; then
break
fi
log_line "file refused (invalid category headers); enter a different path"
done
if [[ ${#it_url[@]} -eq 0 ]]; then
log_line "list file contains no URLs; returning to the input menu"
return 1
fi
log_line "loaded ${#it_url[@]} target lines from $path (passiveclone never writes your lists)"
run_batch
}
input_menu(){
local choice back=${1:-main menu}
while :; do
blank
sep_double
log_plain "📥 INPUT SOURCE — what should passiveclone download?"
sep
context_line
ask choice "[Enter] no action here; choose [1], [2] or [3]
---
[1] single repository or profile URL
[2] paste several URLs (empty line ends)
[3] path to a .txt list file
---
[0] back to $back
[q] quit"
case $choice in
1) if run_single; then return 0; fi ;;
2) if run_paste; then return 0; fi ;;
3) if run_file; then return 0; fi ;;
0) return 1 ;;
"") log_line "press 1, 2 or 3 to choose a source, 0 to go back, or q to quit" ;;
*) log_line "please answer 0, 1, 2, 3 or q" ;;
esac
done
}
cache_overview(){
overview_checked_at=$(date '+%H:%M:%S')
{ print_hosts_panel; } > "$overview_hosts_file"
if ! { check_tools; } > "$overview_tools_file"; then
cat -- "$overview_tools_file"
finish 3
fi
}
show_overview(){
cat -- "$overview_hosts_file"
cat -- "$overview_tools_file"
log_plain "  overview snapshot checked at $overview_checked_at — hosts and tools are cached; [2] in diagnostics re-probes; the directories panel below is live"
print_dirs_panel
}
prompt_diagnostics(){
local a back=${1:-main menu}
while :; do
blank
sep_double
log_plain "🩺 DIAGNOSTICS — the overview, and why the last directory check failed"
sep
context_line
log_plain "  overview snapshot checked at ${overview_checked_at:-<not probed yet>} (hosts and tools are cached)"
log_plain "  [2] re-probes hosts and tools: it re-runs the mandatory tool gate, so a tool that has"
log_plain "      gone missing ends this run with exit 3. The check is side-effect-free: LFS/Xet"
log_plain "      filters are registered per repository only, never in global git config."
ask a "[Enter] back to $back (same as [0])
---
[1] show the overview (cached hosts and tools, live directories panel)
[2] refresh the overview (re-probe hosts and tools)
[3] why did the last directory check fail?
---
[0] back to $back
[q] quit"
case $a in
""|0) return 0 ;;
1) show_overview ;;
2) cache_overview
log_line "overview re-probed"
show_overview ;;
3) explain_last_failure ;;
*) log_line "please press Enter, or type 0, 1, 2, 3 or q" ;;
esac
done
}
ensure_routing_applied(){
local back=${1:-main menu}
if [[ $routing_confirmed == true && $routing_dirty != true ]]; then return 0; fi
log_line "the directory config must be applied before a batch: check, build, lock, place logs, save if changed"
prompt_directory_config "$back"
if [[ $routing_confirmed == true && $routing_dirty != true ]]; then return 0; fi
log_line "directory config was not applied; returning without starting a batch"
return 1
}
main_hub(){
local choice
while :; do
blank
sep_double
log_plain "🏠 MAIN MENU — pick a setting, or press [Enter] to start a batch"
sep
context_line
log_plain "  <root> = each download root in the directory config; ~ = your home directory"
log_plain "  SAVE TIMING: directory changes are saved only at directory config [Enter]; run-option"
log_plain "  defaults are saved the moment you choose an 'and SAVE as default' option."
if [[ $routing_confirmed != true ]]; then
log_plain "  directory config: NOT APPLIED YET — [Enter] opens it so you can check, build and apply."
elif [[ $routing_dirty == true ]]; then
log_plain "  ⚠️ directory config has UNAPPLIED changes — [Enter] opens it to apply them first."
else
log_plain "  directory config: applied; [Enter] starts a batch (choose input, review, download)."
fi
log_plain "  the hosts/tools/directories overview printed once at startup; [5] diagnostics shows it again."
ask choice "[Enter] start a batch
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
[9] retry failed links ($retry_count saved)
---
[q] quit"
case $choice in
"")
if ensure_routing_applied "main menu"; then
log_run_plan
input_menu "main menu"
fi ;;
1) prompt_directory_config "main menu" ;;
2) ask_verify "main menu" ;;
3) ask_submodules "main menu" ;;
4) prompt_git_refs "main menu" ;;
5) prompt_diagnostics "main menu" ;;
6) prompt_settings "main menu" ;;
7) prompt_help "main menu" ;;
8) prompt_clone_mode "main menu" ;;
9) run_retry_failed ;;
*) log_line "please press Enter, or type 1-9 or q" ;;
esac
done
}
main(){
init_logging
if [[ $# -gt 0 ]]; then
log_line "FATAL: passiveclone takes no arguments or flags; run it and answer the prompts"
finish 3
fi
trap on_interrupt INT TERM
trap on_exit EXIT
print_banner
require_tty
load_config
load_retry_state
overview_hosts_file=$(new_temp)
overview_tools_file=$(new_temp)
cache_overview
show_overview
init_git_args
resolve_auth
main_hub
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
main "$@"
fi