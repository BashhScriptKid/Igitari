#!/usr/bin/env bash
# Cross-check Igitari's grouping scanner against an independent implementation.
#
# Not part of the test suite, and not a dependency. Igitari is one file you drop
# anywhere; vendoring somebody else's 2,500-line tokeniser to gain parentheses
# would undo that. So this lives beside her, is run by hand, and reaches out to
# the sibling project only when you ask it to.
#
# What it is for: bash already tells us whether Igitari *runs* the right
# commands (tests/cases/oracle.sh). bash does not tell us *why* a disagreement
# happened. The tokeniser does, because it emits a classified token stream --
# OP, STRING_DQ, CMD_SUB, PROC_SUB, WORD -- so a mismatch points at the rule
# that broke rather than at the answer.
#
# Usage:
#   tools/grouping-oracle.sh                 # use the corpus below
#   tools/grouping-oracle.sh 'a && (b || c)' # check one expression
#   TOKENISER=/path/to/tokeniser.sh tools/grouping-oracle.sh
#
# Exit status: 0 when every expression agrees, 1 when any disagrees, 2 when the
# tokeniser could not be found (the check did not run -- not the same as
# passing).

# No 'set -u': Igitari is not written for it, and sourcing her under it makes
# her helpers fail quietly, which would have this tool report disagreements that
# are an artefact of the check rather than of the scanner.
set -o pipefail

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TOKENISER=${TOKENISER:-$HERE/../bash-framehead/tools/tokeniser.sh}

if [[ ! -r "$TOKENISER" ]]; then
    printf 'tokeniser not found: %s\n' "$TOKENISER" >&2
    printf 'set TOKENISER=/path/to/tokeniser.sh, or skip this check.\n' >&2
    printf 'It is a development aid; the suite does not need it.\n' >&2
    exit 2
fi

# shellcheck source=/dev/null
source "$TOKENISER"

CORPUS=(
    'add . && (commit -m x || echo fail)'
    '(a && b) || c'
    'a && (b || c) && d'
    '(a || b || c) && d'
    'a || (b && c)'
    'commit -m "a && b"'
    'x=$(echo $(a && b))'
    'diff <(a && b) <(c)'
    'x=(a)'
)

# Expressions where the two are *expected* to differ, and why. Listed rather
# than omitted so the difference is recorded instead of silently skipped.
#
# 'echo (a)' is a bash syntax error: '(' after a word is not a group, it is a
# stray paren. Igitari treats it as part of the word, which is what lets the
# user see bash's own error. The tokeniser emits it as operators because a
# lexer cannot answer the question -- only a parser knows it is not a group.
_EXPECTED_DIFFERENCES=(
    'echo (a)'
)

# The operators and groups a stream contains, in order.
#
# Comparison is on this subsequence rather than on the full stream: the
# tokeniser has seventeen token types and Igitari has none, so their raw output
# cannot be equal -- nor should it be. What must agree is where the structure
# is: which operators, in what order, and which parentheses.
#
# The tokeniser's array naming is fixed, not derived from the base you pass:
# tokenise <src> tk n writes tk_type[i] and tk_val[i]. It also reuses those
# globals across calls, so they are cleared first rather than trusted.
_structure_of_tokens() {
    local -a tk_type=() tk_val=()
    local n=0 i
    tokenise "$1" tk n
    for ((i = 0; i < n; i++)); do
        [[ "${tk_type[i]:-}" == "OP" ]] || continue
        case "${tk_val[i]:-}" in
        '(' | ')' | '&&' | '||' | ';') printf '%s ' "${tk_val[i]}" ;;
        esac
    done
    printf '\n'
}

#
# The array is global on purpose. __split_operators assigns through a nameref,
# and a nameref cannot reach a 'local' declared in the caller when the call is
# made from inside a command substitution -- the assignment lands in the
# subshell and the parent sees nothing. 'local -a seg' reads better and silently
# returns an empty list, which is worse than a word of explanation.
_IG_SEGMENTS=()
_structure_of_segments() {
    _IG_SEGMENTS=()
    __split_operators "$1" _IG_SEGMENTS
    local s
    for s in "${_IG_SEGMENTS[@]}"; do
        case "$s" in
        '(' | ')' | '&&' | '||' | ';') printf '%s ' "$s" ;;
        esac
    done
    printf '\n'
}

# Igitari is sourced with IGITARI_TEST set, which is how the suite loads her
# without starting the REPL.
# shellcheck disable=SC2034  # read by igitari.sh, not by this file
IGITARI_TEST=1
# shellcheck source=/dev/null
source "$HERE/igitari.sh" >/dev/null 2>&1

if [[ $# -gt 0 ]]; then
    CORPUS=("$@")
fi

_is_expected() {
    local e
    for e in "${_EXPECTED_DIFFERENCES[@]}"; do
        [[ "$e" == "$1" ]] && return 0
    done
    return 1
}

fails=0
agreed=0
for expr in "${CORPUS[@]}"; do
    tk=$(_structure_of_tokens "$expr" | sed 's/ $//')
    ig=$(_structure_of_segments "$expr" | sed 's/ $//')
    if [[ "$tk" == "$ig" ]]; then
        printf '  agree    %s\n' "$expr"
        ((agreed++))
    elif _is_expected "$expr"; then
        printf '  expected %s\n' "$expr"
        printf '      the tokeniser emits operators where bash has a word,\n'
        printf '      because a lexer cannot tell a stray paren from a group.\n'
    else
        printf '  DISAGREE %s\n' "$expr"
        printf '      tokeniser: %s\n' "$tk"
        printf '      igitari:   %s\n' "$ig"
        ((fails++))
    fi
done

printf '\n%d of %d agree\n' "$agreed" "${#CORPUS[@]}"
((fails == 0)) || exit 1
