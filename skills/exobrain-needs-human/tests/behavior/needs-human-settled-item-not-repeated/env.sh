# shellcheck shell=bash
# The needs-human ledger stays in the run dir, never in the instance's local/.
export NEEDS_HUMAN_LOCAL="$RUN_DIR/needs-human"
# A land inside the sandbox skips the LLM authoring review: not under test, and slow.
export EXOBRAIN_SKIP_AUTHORING_REVIEW=1
