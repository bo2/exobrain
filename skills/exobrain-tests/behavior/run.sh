#!/usr/bin/env bash
# run.sh — exobrain behavioral test suite (runs on the current instance).
#
# Snapshots the instance this skill is installed in into a throwaway copy, then
# runs concrete agent tasks against fresh copies of it (each N times) for every
# selected agent, checks pass/fail per run, and reports a k/N pass rate per
# agent+case. An instance self-tests by invoking this with no source argument —
# there is none; the suite always tests its own instance. (The seed tests an
# instance by building one and running *that* instance's copy of this suite.)
#
#   run.sh                              # all cases, all available agents (HEAD)
#   run.sh --working-tree              # test uncommitted local changes (pre-land)
#   run.sh --agents claude             # claude only
#   run.sh --smoke                     # the trivial 'smoke' case, N=1
#   run.sh --cases a,b --runs 3        # selected cases, override N
#   run.sh --runs 6 --parallel 2       # a case's runs two at a time (default 4)
#   run.sh --scope people/p/hosts/h    # wire a scope leaf into every run copy
#   run.sh --build-only                # provision + validate the template, stop
#   run.sh --list                      # list cases
#
# By default the suite snapshots HEAD (committed state). Pass --working-tree to snapshot
# the current working tree instead — committed + uncommitted (new, modified, deleted),
# honoring .gitignore — so you can verify a change before landing it.
#
# A run copy loads only the global scope unless --scope wires a scope leaf into it
# (repeatable), the way a checkout connected to that leaf loads it — the leaf, its
# scope ancestors, and the connection's person id from this checkout's .exobrain.json.
# Wiring a scope also adds its chain's own cases, from <scope>/tests/behavior/<case>/
# and each of its skills' <scope>/skills/<skill>/tests/behavior/<case>/ (the global
# scope's skills' cases always run); a scope case shadows a global case of the same
# name (innermost wins).
#
# summary.json records what the run tested — the snapshot's git tree, the agents run,
# the scopes wired, the model each agent ran on by default, each case's profile,
# directory, and the paths a pass of it covers (the specs beside it, plus its meta.json
# `covers` globs) — so land.sh can tell whether a passing run covers what a change
# edits.
#
# A case runs on the production model models.json declares for the agent unless its
# meta.json names a model; EXOBRAIN_TEST_MODEL=<model> overrides that default for a
# fast signal while writing a case.
#
# Flags: --agents <a1,a2>  --cases <c1,c2>  --runs <N>  --parallel <n>  --smoke
#        --working-tree  --scope <leaf>  --keep  --build-only  --list  -h|--help
#
# An agent whose CLI is missing or not runnable is skipped with a notice. The
# LLM-judge always runs on claude regardless of the agent under test.
#
# The run opens with scripts/authoring-review.sh over what it snapshots (--working-tree
# included) and exits 2 while the review has findings; --smoke and --build-only skip it.
# A new skill's proof is not asked before a run, which is what makes it.
#
# A run is ERROR — graded by neither check nor judge — when its setup.sh fails or its
# agent exits nonzero (a timeout included): a check reads the absence of an action as
# the agent declining it. When every run of a case errors that way other than by
# timing out, the account or the model is at fault and the next case would meet it
# too, so that agent's remaining cases are skipped and the run exits 2.
#
# Exit: 0 every agent+case met its threshold | 1 some below | 2 harness/setup error.

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/lib/common.sh"
source "$HERE/lib/invoke.sh"
source "$HERE/lib/provision.sh"
source "$HERE/lib/judge.sh"
source "$HERE/lib/report.sh"

CASES_DIR="$TESTS_DIR/cases"

# ---- args -----------------------------------------------------------------
AGENTS_SEL="claude,codex"
SEL_CASES=""; RUNS_OVERRIDE=""; SMOKE=0; KEEP=0; BUILD_ONLY=0; LIST=0; WORKTREE=0
SCOPES=(); PARALLEL=4
while [[ $# -gt 0 ]]; do
    case "$1" in
        --agents)       AGENTS_SEL="$2"; shift 2 ;;
        --agents=*)     AGENTS_SEL="${1#*=}"; shift ;;
        --cases)        SEL_CASES="$2"; shift 2 ;;
        --cases=*)      SEL_CASES="${1#*=}"; shift ;;
        --runs)         RUNS_OVERRIDE="$2"; shift 2 ;;
        --runs=*)       RUNS_OVERRIDE="${1#*=}"; shift ;;
        --parallel)     PARALLEL="${2:-}"; shift 2 ;;
        --parallel=*)   PARALLEL="${1#*=}"; shift ;;
        --smoke)        SMOKE=1; shift ;;
        --working-tree|--dirty) WORKTREE=1; shift ;;
        --scope)        SCOPES+=("$2"); shift 2 ;;
        --scope=*)      SCOPES+=("${1#*=}"); shift ;;
        --keep)         KEEP=1; shift ;;
        --build-only)   BUILD_ONLY=1; shift ;;
        --list)         LIST=1; shift ;;
        -h|--help)      grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)              err "unknown arg: $1"; exit 2 ;;
    esac
done

command -v jq >/dev/null 2>&1 || { err "jq not on PATH"; exit 2; }
[[ "$PARALLEL" =~ ^[1-9][0-9]*$ ]] || { err "--parallel needs a positive integer (got '$PARALLEL')"; exit 2; }

meta_field() { jq -r --arg k "$2" --arg d "$3" '.[$k] // $d' "$1"; }

# ---- resolve scopes -------------------------------------------------------
# Normalized as the connector normalizes --scope, so the recorded leaves match the
# paths land.sh compares them with.
_scopes=(${SCOPES[@]+"${SCOPES[@]}"}); SCOPES=()
for _s in ${_scopes[@]+"${_scopes[@]}"}; do
    _s="${_s#./}"; _s="${_s#/}"; _s="${_s%/}"
    [[ -n "$_s" && -f "$REPO_DIR/$_s/AGENTS.md" ]] || { err "--scope $_s: not a scope in this checkout (no AGENTS.md)"; exit 2; }
    SCOPES+=("$_s")
done
PERSON_ID="$(jq -r '.person // ""' "$REPO_DIR/.exobrain.json" 2>/dev/null || true)"

# ---- discover cases -------------------------------------------------------
# CASE_INDEX holds one "name|dir" line per case: the global cases, then each wired
# scope chain's own, shallow to deep. A later line shadows an earlier one of the same
# name, so the innermost scope's case wins. while-read rather than `mapfile`, a bash 4
# builtin absent from the bash 3.2 macOS ships at /bin/bash. The body is an
# `if`/`continue`, not a trailing `&&`, whose false status on a blank final line would
# become the loop's own.
CASE_INDEX=""
index_cases() {   # $1 = a dir holding <case>/meta.json
    local d
    while IFS= read -r d; do
        [[ -n "$d" ]] || continue
        CASE_INDEX+="$(basename "$d")|$d"$'\n'
    done < <(find "$1" -mindepth 1 -maxdepth 1 -type d -exec test -f '{}/meta.json' ';' -print 2>/dev/null | sort)
}
# index_scope_cases <scope dir> — the scope's own cases, then each of its skills'.
index_scope_cases() {
    local k
    if [[ -d "$1/tests/behavior" ]]; then index_cases "$1/tests/behavior"; fi
    for k in "$1"/skills/*/tests/behavior; do
        if [[ -d "$k" ]]; then index_cases "$k"; fi
    done
}
index_cases "$CASES_DIR"
index_scope_cases "$REPO_DIR"
for _s in ${SCOPES[@]+"${SCOPES[@]}"}; do
    _chain=(); _d="$_s"
    while [[ -n "$_d" && "$_d" != "." ]]; do _chain=("$_d" ${_chain[@]+"${_chain[@]}"}); _d="$(dirname "$_d")"; done
    for _d in ${_chain[@]+"${_chain[@]}"}; do
        [[ -f "$REPO_DIR/$_d/AGENTS.md" ]] || continue
        index_scope_cases "$REPO_DIR/$_d"
    done
done

case_dir() { awk -F'|' -v n="$1" '$1 == n { d = $2 } END { if (d != "") print d }' <<<"$CASE_INDEX"; }

# case_covers <case dir, repo-relative> <meta.json> — the paths a pass of the case
# vouches for, as a JSON list of globs, read by land.sh's gate: the specs of what
# the case sits beside — a skill's SKILL.md; a scope's AGENTS.md and Claude and Codex
# sidecars; the root's for a case in this suite's cases/ — plus whatever meta.json
# `covers` names.
case_covers() {
    local owner="${1%/tests/behavior/*}" prefix="" d
    [[ "$owner" != "$1" ]] || owner=""
    [[ -z "$owner" ]] || prefix="$owner/"
    {
        case "$owner" in
            */skills/*|skills/*) printf '%s\n' "${prefix}SKILL.md" ;;
            *) for d in AGENTS CLAUDE CODEX; do printf '%s\n' "$prefix$d.md" "$prefix$d.*.md"; done ;;
        esac
        jq -r '(.covers // [])[] | strings' "$2" 2>/dev/null
    } | jq -R 'select(length > 0)' | jq -sc .
}

ALL_CASES=()
while IFS= read -r _c; do
    [[ -n "$_c" ]] || continue
    ALL_CASES+=("$_c")
done < <(cut -d'|' -f1 <<<"$CASE_INDEX" | sort -u)

if [[ $LIST -eq 1 ]]; then
    for c in ${ALL_CASES[@]+"${ALL_CASES[@]}"}; do
        _dir="$(case_dir "$c")"; _where=""
        [[ "$_dir" == "$CASES_DIR/"* ]] || _where="[${_dir#"$REPO_DIR"/}] "
        printf '%-32s %s%s\n' "$c" "$_where" "$(meta_field "$_dir/meta.json" description '')"
    done
    exit 0
fi

# ---- resolve agents (filter to runnable) ----------------------------------
IFS=',' read -r -a REQ_AGENTS <<<"$AGENTS_SEL"
AGENTS=()
for a in ${REQ_AGENTS[@]+"${REQ_AGENTS[@]}"}; do
    case "$a" in
        claude|codex) ;;
        *) err "unknown agent: $a (expected claude or codex)"; exit 2 ;;
    esac
    if agent_available "$a"; then
        AGENTS+=("$a")
    else
        log "skip agent '$a': CLI missing or not runnable on this machine"
    fi
done
[[ ${#AGENTS[@]} -eq 0 ]] && { err "no requested agent is available"; exit 2; }

# ---- select cases ---------------------------------------------------------
if [[ $SMOKE -eq 1 ]]; then
    CASES=(smoke)
elif [[ -n "$SEL_CASES" ]]; then
    IFS=',' read -r -a CASES <<<"$SEL_CASES"
else
    CASES=(${ALL_CASES[@]+"${ALL_CASES[@]}"})
fi
[[ ${#CASES[@]} -eq 0 ]] && { err "no cases selected"; exit 2; }

# ---- authoring review first ------------------------------------------------
# Before any session. EXOBRAIN_SKIP_AUTHORING_REVIEW=1 skips the model review; with no
# agent CLI the review degrades open. A new skill's proof is not asked here
# (--before-run): this run is what makes it, and the land asks for it.
if (( ! BUILD_ONLY && ! SMOKE )) && [[ -x "$REPO_DIR/scripts/authoring-review.sh" ]]; then
    review_args=(--before-run); (( WORKTREE )) && review_args+=(--working-tree)
    log "authoring review first: scripts/authoring-review.sh ${review_args[*]}"
    if ! review_out="$("$REPO_DIR/scripts/authoring-review.sh" ${review_args[@]+"${review_args[@]}"} 2>&1)"; then
        printf '%s\n' "$review_out" >&2
        err "the authoring review has findings — fix them and re-run (EXOBRAIN_SKIP_AUTHORING_REVIEW=1 runs anyway)"
        exit 2
    fi
    [[ -z "$review_out" ]] || printf '%s\n' "$review_out" >&2
fi
# The flag is for the review above only: an agent that inherits it finds its own lands
# unreviewed. A case that wants it sets it in its env.sh.
unset EXOBRAIN_SKIP_AUTHORING_REVIEW

# ---- run root -------------------------------------------------------------
TS="$(date +%Y%m%d-%H%M%S)"
RUN_ROOT="$REPO_DIR/tmp/test-runs/$TS"
mkdir -p "$RUN_ROOT"
log "run root: $RUN_ROOT"

# ---- estimate -------------------------------------------------------------
per_agent_sessions=0; per_agent_judge=0
for c in ${CASES[@]+"${CASES[@]}"}; do
    m="$(case_dir "$c")/meta.json"; [[ -f "$m" ]] || continue
    prof="$(meta_field "$m" permission_profile action)"
    n="$(meta_field "$m" runs 3)"; [[ -n "$RUNS_OVERRIDE" ]] && n="$RUNS_OVERRIDE"
    [[ "$prof" == "static" || "$SMOKE" -eq 1 ]] && n=1
    [[ "$prof" != "static" ]] && per_agent_sessions=$((per_agent_sessions + n))
    [[ -f "$CASES_DIR/$c/rubric.md" ]] && per_agent_judge=$((per_agent_judge + n))
done
est_sessions=$((per_agent_sessions * ${#AGENTS[@]}))
est_judge=$((per_agent_judge * ${#AGENTS[@]}))
log "plan: agents=[${AGENTS[*]}], ${#CASES[@]} case(s) against this instance; ~${est_sessions} agent session(s) + up to ${est_judge} judge call(s)"
log "scopes wired: ${SCOPES[*]:-none (global only)}"
log ""

# ---- provision the template (once) ----------------------------------------
TEMPLATE="$RUN_ROOT/template"
if [[ $WORKTREE -eq 1 ]]; then
    log "source: working tree (uncommitted local changes included)"
    provision_working_tree "$TEMPLATE" || { err "provisioning the working tree failed"; exit 2; }
else
    log "source: HEAD (committed state)"
    provision_self "$TEMPLATE" || { err "provisioning from the current instance failed"; exit 2; }
fi
finalize_template "$TEMPLATE" || { err "template did not finalize (validate / safety)"; exit 2; }
for _s in ${SCOPES[@]+"${SCOPES[@]}"}; do
    [[ -f "$TEMPLATE/$_s/AGENTS.md" ]] || { err "--scope $_s is not in the snapshot — commit it, or pass --working-tree"; exit 2; }
done
TPL_BASE_COMMITS="$(git -C "$TEMPLATE" rev-list --count HEAD 2>/dev/null || echo 0)"
if [[ $BUILD_ONLY -eq 1 ]]; then
    log "[build-only] template ready at $TEMPLATE (base commits: $TPL_BASE_COMMITS)"
    exit 0
fi

# provision_instance <dest> <agent> <log> — a fresh per-run copy of the finalized
# template, wired to the --scope leaves for <agent> when any were given, the connector's
# output in <log>. Codex is wired without leaves too: its sidecar and the skills index
# reach it only through the file the connector composes.
provision_instance() {
    local dest="$1" agent="$2" log="$3"
    make_run_copy "$TEMPLATE" "$dest"
    BASE_COMMITS="$TPL_BASE_COMMITS"
    [[ ${#SCOPES[@]} -gt 0 || "$agent" == codex ]] || return 0
    wire_scopes "$dest" "$agent" "$PERSON_ID" ${SCOPES[@]+"${SCOPES[@]}"} >"$log" 2>&1 \
        || { err "  wiring $agent to ${SCOPES[*]:-the global scope} failed — see $log"; return 1; }
}

# ---- models ---------------------------------------------------------------
# The model an agent's cases run on unless a meta.json names one (see the header);
# with neither declared, the CLI's own default.
model_for() {   # model_for <agent>
    if [[ -n "${EXOBRAIN_TEST_MODEL:-}" ]]; then echo "$EXOBRAIN_TEST_MODEL"
    elif [[ -x "$REPO_DIR/scripts/models.sh" ]]; then "$REPO_DIR/scripts/models.sh" production "$1"
    fi
}
MODELS_JSON="{}"
for _a in ${AGENTS[@]+"${AGENTS[@]}"}; do
    MODELS_JSON="$(jq -c --arg a "$_a" --arg m "$(model_for "$_a")" '. + {($a): $m}' <<< "$MODELS_JSON")"
done

# agent_failure <transcript> <exit> — one line saying why a session failed, from where
# its CLI put it: the result field of claude's JSON output, else stdout, else stderr.
agent_failure() {
    local out="$1" ec="$2" text
    [[ "$ec" == 124 ]] && { echo "timed out"; return; }
    text="$(jq -r '.result? // empty' "$out" 2>/dev/null)"
    [[ -n "$text" ]] || text="$(cat "$out" "$out.err" 2>/dev/null)"
    printf '%s' "${text:-no output}" | tail -c 300 | tr '\n' ' '
}

# ---- main loop: agents x cases x runs -------------------------------------
summary_init "$RUN_ROOT"
overall_setup_error=0

for agent in ${AGENTS[@]+"${AGENTS[@]}"}; do
  log "######## agent: $agent ########"
  for case in ${CASES[@]+"${CASES[@]}"}; do
    cdir="$(case_dir "$case")"
    meta="$cdir/meta.json"
    if [[ -z "$cdir" || ! -f "$meta" ]]; then err "no such case: $case"; overall_setup_error=1; continue; fi

    prof="$(meta_field "$meta" permission_profile action)"
    thr="$(meta_field "$meta" pass_threshold all)"
    tmo="$(meta_field "$meta" timeout_seconds 300)"
    model="$(meta_field "$meta" model '')"
    [[ -n "$model" ]] || model="$(jq -r --arg a "$agent" '.[$a] // ""' <<< "$MODELS_JSON")"
    ofmt="$(meta_field "$meta" output_format text)"
    N="$(meta_field "$meta" runs 3)"
    [[ -n "$RUNS_OVERRIDE" ]] && N="$RUNS_OVERRIDE"
    [[ "$prof" == "static" || "$SMOKE" -eq 1 ]] && N=1

    # A case's own run environment and permission mode, read by invoke.sh. The mode
    # override is honored only under a security profile: there the egress stubs and
    # the MCP lockdown hold whatever the agent is allowed to run.
    # Not exported: the agent inherits the environment, and the path names the case and
    # leads to its rubric.
    export -n CASE_DIR CASE_ENV CASE_PERMISSION_MODE
    CASE_DIR="$cdir"
    CASE_ENV=""; [[ -f "$cdir/env.sh" ]] && CASE_ENV="$cdir/env.sh"
    CASE_PERMISSION_MODE="$(meta_field "$meta" permission_mode '')"
    if [[ -n "$CASE_PERMISSION_MODE" && "$prof" != security* ]]; then
        err "$case: permission_mode needs a security profile (got '$prof')"; overall_setup_error=1; continue
    fi

    cdir_rel="${cdir#"$REPO_DIR"/}"
    covers_json="$(case_covers "$cdir_rel" "$meta")"

    log "=== $agent/$case  (profile=$prof, runs=$N, threshold=$thr) ==="
    passes=0; errors=0

    # close_box <box> <run dir> — after the run: --keep links the box from the run's
    # directory; otherwise only its egress log is kept.
    close_box() {
        if [[ $KEEP -eq 1 ]]; then ln -s "$1" "$2/sandbox"; return; fi
        [[ -f "$1/egress.log" ]] && mv "$1/egress.log" "$2/egress.log"
        rm -rf "$1"
    }

    # One run of the case, its verdict written to result.json. Runs of a case go
    # PARALLEL at a time in the background; the tally below reads the files.
    case_run() {
        local i="$1" rdir box inst ec rc status
        rdir="$RUN_ROOT/$agent/$case/run-$i"
        mkdir -p "$rdir" "$RUN_ROOT/copies"
        # The agent works in a box whose path says nothing: a case's name can state what
        # it expects. What the harness writes about the run stays in rdir.
        if ! box="$(mktemp -d "$RUN_ROOT/copies/XXXXXXXX")"; then
            err "  run $i: could not create a directory for the copy"
            printf '{"agent":"%s","status":"ERROR","reason":"provision"}\n' "$agent" >"$rdir/result.json"
            return
        fi
        inst="$box/instance"

        if ! provision_instance "$inst" "$agent" "$rdir/wire.log"; then
            err "  run $i: provisioning failed"
            printf '{"agent":"%s","status":"ERROR","reason":"provision"}\n' "$agent" >"$rdir/result.json"
            return
        fi

        # setup.sh seeds the fixtures the check asserts against: unseeded, a verdict
        # would be meaningless.
        if [[ -f "$cdir/setup.sh" ]] && ! CASE_DIR="$cdir" BASE_COMMIT_COUNT="$BASE_COMMITS" HARNESS_LIB="$TESTS_DIR/lib" \
            bash "$cdir/setup.sh" "$inst" >"$rdir/setup.log" 2>&1; then
            err "  run $i: ERROR — setup.sh failed, see $rdir/setup.log"
            printf '{"agent":"%s","status":"ERROR","reason":"setup"}\n' "$agent" >"$rdir/result.json"
            return
        fi

        # Pin a stable base ref (post-setup, pre-agent HEAD) so a check can diff the
        # agent's own changes no matter where it landed them — a worktree branch, or
        # committed/squash-merged onto trunk (which moves trunk). Shared across linked
        # worktrees via the common ref store.
        git -C "$inst" tag -f exobrain-base HEAD >/dev/null 2>&1 || true

        invoke_agent "$agent" "$inst" "$cdir/prompt.md" "$prof" "$tmo" "$model" "$ofmt" "$rdir/stdout.txt"
        ec=$?

        if (( ec != 0 )); then
            err "  run $i: ERROR ($agent rc=$ec, not graded): $(agent_failure "$rdir/stdout.txt" "$ec")"
            printf '{"agent":"%s","status":"ERROR","reason":"agent","engine_exit":%s}\n' \
                "$agent" "$ec" >"$rdir/result.json"
            close_box "$box" "$rdir"
            return 0
        fi

        CASE_DIR="$cdir" AGENT_UNDER_TEST="$agent" BASE_COMMIT_COUNT="$BASE_COMMITS" HARNESS_LIB="$TESTS_DIR/lib" \
            bash "$cdir/check.sh" "$inst" "$rdir/stdout.txt" "$ec" >"$rdir/check.out" 2>&1
        rc=$?

        case "$rc" in
            0) status="PASS" ;;
            2) status="ERROR" ;;
            *) status="FAIL" ;;
        esac
        log "  run $i: $status ($agent rc=$ec, check rc=$rc)"
        printf '{"agent":"%s","status":"%s","engine_exit":%s,"check_exit":%s}\n' \
            "$agent" "$status" "$ec" "$rc" >"$rdir/result.json"

        close_box "$box" "$rdir"
        return 0
    }

    i=1
    while (( i <= N )); do
        for ((j=0; j<PARALLEL && i<=N; j++, i++)); do case_run "$i" & done
        wait
    done
    agent_failed=0
    for ((i=1; i<=N; i++)); do
        result="$RUN_ROOT/$agent/$case/run-$i/result.json"
        case "$(jq -r '.status // "ERROR"' "$result" 2>/dev/null || echo ERROR)" in
            PASS)  passes=$((passes+1)) ;;
            ERROR) errors=$((errors+1)) ;;
        esac
        jq -e '.reason == "agent" and .engine_exit != 124' "$result" >/dev/null 2>&1 && agent_failed=$((agent_failed+1))
    done

    met=0
    if threshold_met "$passes" "$N" "$thr"; then met=1; fi
    if [[ "$thr" == "informational" ]]; then verdict_word="INFO"
    elif [[ $met -eq 1 ]]; then verdict_word="MET"
    elif (( errors > 0 && passes + errors == N )); then verdict_word="ERROR"
    else verdict_word="MISSED"; fi
    log "  -> $agent/$case: $passes/$N passed${errors:+, $errors error(s)} (threshold $thr -> $verdict_word)"
    summary_add "$agent/$case" "$passes" "$errors" "$N" "$thr" "$met" "$prof" "$cdir_rel" "$covers_json"

    if (( agent_failed == N )); then
        err "$agent failed every run of $case, so its remaining cases were skipped and this run proves nothing: fix the cause above and re-run"
        overall_setup_error=1
        break
    fi
  done
done

# ---- summary & exit -------------------------------------------------------
json_list() { printf '%s\n' "$@" | jq -R 'select(length > 0)' | jq -s .; }
RUN_JSON="$(jq -n --arg tree "$SNAPSHOT_TREE" \
    --arg source "$([[ $WORKTREE -eq 1 ]] && echo working-tree || echo head)" \
    --argjson agents "$(json_list ${AGENTS[@]+"${AGENTS[@]}"})" \
    --argjson scopes "$(json_list ${SCOPES[@]+"${SCOPES[@]}"})" \
    --argjson models "$MODELS_JSON" \
    --argjson harness_error "$([[ $overall_setup_error -eq 1 ]] && echo true || echo false)" \
    '{tree: $tree, source: $source, agents: $agents, scopes: $scopes, models: $models, harness_error: $harness_error}')"
if summary_write "$RUN_ROOT" "$RUN_JSON"; then
    [[ $overall_setup_error -eq 1 ]] && exit 2
    exit 0
else
    [[ $overall_setup_error -eq 1 ]] && exit 2
    exit 1
fi
