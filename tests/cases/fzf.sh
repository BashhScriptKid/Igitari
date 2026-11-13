# shellcheck shell=bash
# The fzf selectors: which line a selector picks, what it extracts from it, and
# what it says when there is nothing to pick.
#
# fzf owns the terminal while it runs, so the picker itself cannot be driven
# from a test. Everything around it can be, and the rules all live there: the
# list a selector builds, the field it pulls out of the chosen line, the return
# type it honours, and the guard that fires on an empty list. The picker has no
# rules in it; the selectors do.
#
# The seam is the 'fzf' binary on PATH. new_repo already puts a stub there that
# exits 0, so a bare 'fzf' is harmless in every other case file. Here the stub
# is replaced with one that *chooses*: it prints the first line it is handed,
# which is what a user selecting the top entry produces.

# Replace the fzf stub for one test.
#
#   __fzf_choose first        pick the first line offered (the common case)
#   __fzf_choose '<text>'     pick a specific line
#   __fzf_choose none         pick nothing -- the cancelled case
__fzf_choose() {
    local mode="$1"
    local stub="$STUB_BIN/fzf"

    case "$mode" in
    none)
        # Exit 0 with no output: fzf's own behaviour on Esc is status 130, but
        # the selectors already take their status from the output being empty,
        # so this is the harsher of the two cases and the one that matters.
        printf '#!/bin/sh\nexit 0\n' >"$stub"
        ;;
    first)
        # The selector pipes the list in on stdin; pick the first line.
        printf '#!/bin/sh\nhead -n 1\n' >"$stub"
        ;;
    *)
        printf '#!/bin/sh\nprintf "%%s\\n" %q\n' "$mode" >"$stub"
        ;;
    esac
    chmod +x "$stub"
}

# Run a selector, capturing output. The hash is cleared because PATH's stub
# changed and bash caches command locations.
_fzf_out() {
    hash -r 2>/dev/null
    # Colour out: the selectors ask git for '--color=always' because a terminal
    # wants it, and the escape codes are not what these tests compare.
    # stderr in: the help page is written to stderr on purpose, so 'fzf' with
    # no selector is a failed command and its text still has to be readable.
    fzf "$@" 2>&1 | sed -e 's/\x1b\[[0-9;]*m//g'
}

# --- commits ---------------------------------------------------------------

t_fzf_commits_returns_a_short_sha() {
    new_repo
    commit_file one.txt one
    commit_file two.txt two

    # The newest commit is first in 'git log --oneline', so the stub picks it.
    __fzf_choose first
    local out
    out=$(_fzf_out commits)

    # A short sha: hex, and either the full object name or git's abbreviation.
    # A sha and nothing else: no colour codes. 'git log --color=always' is what
    # the picker is fed, and the first version of this selector returned the
    # coloured field, which git then refused as an object name -- so
    # 'fzf commits message' was silently empty for every user.
    [[ "$out" =~ ^[0-9a-f]{7,64}$ ]] || fail_assert "not a bare sha: [$out]"
    # Asserted on the raw call as well: _fzf_out strips colour for comparison,
    # so the check above would pass on a coloured sha. This is the bug that
    # reached users, so it is tested without the harness's help.
    hash -r 2>/dev/null
    local raw
    raw=$(fzf commits 2>/dev/null)
    [[ "$raw" != *$'\e['* ]] || fail_assert "sha carries colour codes: [$raw]"
    # And it is the commit the picker would have shown first.
    assert_eq "$(git rev-parse --short "$out")" "$(git rev-parse --short HEAD)"
}

t_fzf_commits_message_returns_the_subject() {
    new_repo
    commit_file one.txt one
    commit_file two.txt two "second commit"

    __fzf_choose first
    assert_eq "$(_fzf_out commits message)" "second commit"
}

t_fzf_commits_cancelled_prints_nothing() {
    new_repo
    commit_file one.txt one

    __fzf_choose none
    assert_eq "$(_fzf_out commits)" ""
}

t_fzf_commits_unknown_returntype_falls_back_to_sha() {
    new_repo
    commit_file one.txt one

    __fzf_choose first
    local out
    out=$(_fzf_out commits nonsense)

    # An unhonoured return type must not print an error or an empty line: the
    # documented default is the sha.
    [[ "$out" =~ ^[0-9a-f]{7,64}$ ]] || fail_assert "not a sha: [$out]"
}

# --- tags ------------------------------------------------------------------

t_fzf_tags_name_returns_the_tag_name() {
    new_repo
    commit_file one.txt one
    git tag v1.0

    __fzf_choose first
    assert_eq "$(_fzf_out tags name)" "v1.0"
}

t_fzf_tags_sha_returns_a_sha() {
    new_repo
    commit_file one.txt one
    git tag v1.0

    __fzf_choose first
    local out
    out=$(_fzf_out tags sha)
    assert_eq "$out" "$(git rev-parse v1.0)"
}

t_fzf_tags_with_no_tags_reports_it() {
    new_repo
    commit_file one.txt one

    __fzf_choose first
    local out
    out=$(_fzf_out tags)

    assert_contains "$out" "No tags"
}

# --- file selectors --------------------------------------------------------
#
# These take no return type: they print the selected path, and nothing else.
# The list each one builds is the rule worth checking.

t_fzf_staged_with_nothing_staged_reports_it() {
    new_repo
    commit_file one.txt one

    __fzf_choose first
    local out
    out=$(_fzf_out staged)

    assert_contains "$out" "no staged files"
}

t_fzf_staged_lists_a_staged_file() {
    new_repo
    commit_file one.txt one
    printf 'changed\n' >one.txt
    git add one.txt

    __fzf_choose first
    assert_eq "$(_fzf_out staged)" "one.txt"
}

t_fzf_unstaged_lists_a_modified_file() {
    new_repo
    commit_file one.txt one
    printf 'changed\n' >one.txt

    __fzf_choose first
    assert_eq "$(_fzf_out unstaged)" "one.txt"
}

t_fzf_unstaged_with_nothing_unstaged_reports_it() {
    new_repo
    commit_file one.txt one

    __fzf_choose first
    local out
    out=$(_fzf_out unstaged)

    assert_contains "$out" "no unstaged files"
}

t_fzf_untracked_lists_a_new_file() {
    new_repo
    commit_file one.txt one
    touch stray.txt

    __fzf_choose first
    assert_eq "$(_fzf_out untracked)" "stray.txt"
}

t_fzf_untracked_with_nothing_untracked_reports_it() {
    new_repo
    commit_file one.txt one

    __fzf_choose first
    local out
    out=$(_fzf_out untracked)

    assert_contains "$out" "no untracked files"
}

# --- stashes ---------------------------------------------------------------

t_fzf_stashes_ref_returns_a_stash_ref() {
    new_repo
    commit_file one.txt one
    printf 'changed\n' >one.txt
    git stash push -q -m "work in progress"

    __fzf_choose first
    local out
    out=$(_fzf_out stashes ref)

    assert_contains "$out" "stash@{0}"
}

t_fzf_stashes_with_none_reports_it() {
    new_repo
    commit_file one.txt one

    __fzf_choose first
    local out
    out=$(_fzf_out stashes)

    # Whatever she says, it must not be a ref: there is no stash to name.
    [[ "$out" != *"stash@{"* ]] || fail_assert "named a ref with no stash: [$out]"
}

# --- the help page ---------------------------------------------------------

t_fzf_with_no_selector_names_every_selector() {
    new_repo
    commit_file one.txt one

    __fzf_choose first
    local out
    out=$(_fzf_out)

    # The dispatcher's arms and the help page must agree, or the page is
    # promising less than she can do (or more).
    local sel
    for sel in commits tags reflogs staged unstaged tracked untracked stashes dangling; do
        [[ "$out" == *"$sel"* ]] || fail_assert "help omits '$sel'"
    done
}

t_fzf_with_an_unknown_selector_prints_help_and_fails() {
    new_repo
    commit_file one.txt one

    __fzf_choose first
    local rc=0 out
    out=$(_fzf_out potato) || rc=$?

    assert_eq "$rc" 1
    assert_contains "$out" "commits"
}
