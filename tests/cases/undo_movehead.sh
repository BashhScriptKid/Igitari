# shellcheck shell=bash
# Moving HEAD around: undo, redo, movehead.
#
# Every test here is about stepping backwards that must be reversible or must
# refuse. 'backward N then forward N' is the property that broke.

# undo: wind HEAD back one step.
t_undo_steps_back() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    local target
    target=$(git rev-parse HEAD~1)

    answer_yes 'undo'
    assert_eq "$(git rev-parse HEAD)" "$target" "HEAD after undo"
}

# undo takes a step count.
t_undo_multiple_steps() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    commit_file c.txt three "third"
    local target
    target=$(git rev-parse HEAD~2)

    answer_yes 'undo 2'
    assert_eq "$(git rev-parse HEAD)" "$target" "HEAD after undo 2"
}

# redo: step forward again after an undo.
t_redo_after_undo() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    local tip
    tip=$(git rev-parse HEAD)

    answer_yes 'undo'
    assert_eq "$(n_commits)" "1" "after undo"

    answer_yes 'redo'
    assert_eq "$(git rev-parse HEAD)" "$tip" "HEAD after redo"
}

# redo must refuse when the last thing that happened was not a reset.
t_redo_refuses_without_undo() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    local before
    before=$(git rev-parse HEAD)

    answer_yes 'redo'

    assert_eq "$(git rev-parse HEAD)" "$before" "HEAD unchanged by a no-op redo"
}

# The warning is the point of asking. A hard reset keeps nothing, so the
# user is told how many files are about to go before they are asked.
#
# The warning is checked apart from the question, because the question needs
# a terminal and the words do not.
t_reset_warning_counts_the_files_at_stake() {
    commit_file a.txt one "first"
    printf 'changed\n' > a.txt
    printf 'staged\n' > b.txt
    git add b.txt

    local out
    out=$(__reset_warning back "HEAD@{1}" 2>&1)

    assert_contains "$out" "2 files" "how many files are at stake"
    assert_contains "$out" "a.txt" "and which ones"
    assert_contains "$out" "b.txt" "both the staged one and the edited one"
}

# When work is at stake, the prompt has to stand on its own: it names where
# this lands, because it is the one time the user is about to lose
# something.
t_reset_warning_names_the_destination_when_work_is_at_stake() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    printf 'changed\n' > a.txt

    local out landing
    landing=$(git log --oneline -1 "HEAD@{1}")
    out=$(__reset_warning back "HEAD@{1}" 2>&1)

    assert_contains "$out" "$landing" "where it lands, said up front"
}

# On the clean path there is nothing to warn about, so it says nothing.
# Repeating back what the user just typed is noise, not safety.
t_reset_warning_says_nothing_on_the_clean_path() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"

    local out
    out=$(__reset_warning back "HEAD@{1}" 2>&1)

    assert_eq "$out" "" "nothing at stake, nothing said"
}

# Untracked files are not touched by a reset, so they are not counted as
# files at risk - and with nothing at risk there is nothing to warn about.
t_reset_warning_ignores_untracked_files() {
    commit_file a.txt one "first"
    printf 'brand new\n' > new.txt

    local out
    out=$(__reset_warning back "HEAD@{1}" 2>&1)

    assert_eq "$out" "" "an untracked file is not at risk, so nothing is said"
}

# On a clean tree there is nothing to lose and recovery is one word ('redo'),
# so undo must not ask. The question is stubbed: if it were asked, the stub
# would fail the test instead of blocking on a terminal nobody is there to
# answer.
t_undo_on_a_clean_tree_does_not_ask() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    local target
    target=$(git rev-parse HEAD~1)

    local saved
    saved=$(declare -f __igitari_confirm)
    __igitari_confirm() {
        fail_assert "undo asked a question on a clean tree"
        return 1
    }

    undo >/dev/null 2>&1
    local status=$?

    eval "$saved"

    assert_eq "$status" "0" "undo on a clean tree should just do it"
    assert_eq "$(git rev-parse HEAD)" "$target" "HEAD after undo"
}

# Where work is at stake, it must ask. The stub answers yes and records that
# it was called.
t_undo_asks_when_work_is_at_stake() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    printf 'changed\n' > a.txt
    local target
    target=$(git rev-parse HEAD~1)

    local asked=0
    local saved
    saved=$(declare -f __igitari_confirm)
    __igitari_confirm() { asked=1; return 0; }

    undo >/dev/null 2>&1

    eval "$saved"

    assert_eq "$asked" "1" "it should have asked before throwing work away"
    assert_eq "$(git rev-parse HEAD)" "$target" "and moved when told yes"
}

# '--yes' answers the question in advance. It skips the question, not the
# warning: the user is still told what was about to be thrown away.
t_undo_yes_skips_the_question_but_not_the_warning() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    printf 'changed\n' > a.txt
    local target
    target=$(git rev-parse HEAD~1)

    local asked=0
    local saved
    saved=$(declare -f __igitari_confirm)
    __igitari_confirm() { asked=1; return 0; }

    local out
    out=$(undo --yes 2>&1)

    eval "$saved"

    assert_eq "$asked" "0" "--yes should not have asked"
    assert_contains "$out" "a.txt" "but it still says what was at stake"
    assert_contains "$out" "not asking" "and says it did not ask"
    assert_eq "$(git rev-parse HEAD)" "$target" "HEAD after undo --yes"
}

# redo takes it too, and refuses anything else.
t_redo_yes_skips_the_question() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    local tip
    tip=$(git rev-parse HEAD)

    undo >/dev/null 2>&1
    printf 'changed\n' > a.txt

    local asked=0
    local saved
    saved=$(declare -f __igitari_confirm)
    __igitari_confirm() { asked=1; return 0; }

    local out
    out=$(redo --yes 2>&1)

    eval "$saved"

    assert_eq "$asked" "0" "--yes should not have asked"
    assert_eq "$(git rev-parse HEAD)" "$tip" "HEAD after redo --yes"
}

t_redo_refuses_an_argument_it_does_not_know() {
    commit_file a.txt one "first"

    local out status=0
    out=$(redo 2 2>&1) || status=$?

    ((status != 0)) || fail_assert "redo should refuse an argument it does not take"
    assert_contains "$out" "2" "and name what it did not like"
}

# movehead: detach and park, without moving any branch.
t_movehead_backward_detaches() {
    commit_file a.txt one "first"
    commit_file b.txt two "second"
    commit_file c.txt three "third"
    local branch_tip target
    branch_tip=$(git rev-parse master 2>/dev/null || git rev-parse main)
    target=$(git rev-parse HEAD~2)

    movehead backward 2 >/dev/null 2>&1

    assert_eq "$(git rev-parse HEAD)" "$target" "HEAD after movehead"
    git symbolic-ref -q HEAD >/dev/null 2>&1 \
        && fail_assert "HEAD should be detached after movehead"
    # No branch may have moved. This is the promise that makes it safe to
    # wander around in history.
    assert_eq "$(git rev-parse master 2>/dev/null || git rev-parse main)" "$branch_tip" "branch tip"
    # The working tree follows, so the newest file is not on disk any more.
    assert_no_file c.txt
    # And the commits are all still reachable -- nothing was lost.
    assert_eq "$(git rev-list --count "$branch_tip")" "3" "commits still reachable"
}

# backward N then forward N must return to where you started. This is the
# property that broke: 'forward' used to count reflog offsets, and 'backward'
# writes reflog entries of its own, so it landed short every time.
# backward N then forward N must return to where you started. This is the
# property that broke: 'forward' counted reflog offsets, and 'backward' writes
# reflog entries of its own, so it landed short.
#
# Each step count needs its own fresh repo. Reusing one hides the bug, because
# the second iteration inherits a reflog deep enough to work by accident --
# which is exactly how a false-negative test looks green.
movehead_round_trip_once() {
    local n="$1"
    commit_file a.txt one "c1"
    commit_file b.txt two "c2"
    commit_file c.txt three "c3"

    local start
    start=$(git rev-parse HEAD)
    movehead backward "$n" >/dev/null 2>&1
    [[ "$(git rev-parse HEAD)" == "$start" ]] \
        && fail_assert "backward $n did not move"

    movehead forward "$n" >/dev/null 2>&1
    assert_eq "$(git rev-parse HEAD)" "$start" "backward $n then forward $n"
    git symbolic-ref -q HEAD >/dev/null 2>&1 \
        || fail_assert "should have reattached to a branch after forward $n"
}

t_movehead_round_trip_1() { movehead_round_trip_once 1; }

t_movehead_round_trip_2() { movehead_round_trip_once 2; }

# Asking for more steps than the branch holds must refuse, not fall back to
# the reflog. The reflog answers a different question -- how many entries back,
# not how many commits forward -- so the old fallback landed on a commit that
# was neither the tip nor 'steps' away, and looked like it had worked.
t_movehead_forward_refuses_past_tip() {
    commit_file a.txt 1 "one"
    commit_file a.txt 2 "two"
    commit_file a.txt 3 "three"

    git checkout -q "HEAD~2" 2>/dev/null

    local before
    before=$(git rev-parse HEAD)

    local out
    out=$(movehead forward 10 2>&1) && fail_assert "should refuse to move 10 forward"

    assert_eq "$(git rev-parse HEAD)" "$before" "HEAD after a refused move"
    case "$out" in
        *"Only 2 commit"*) ;;
        *) fail_assert "should name how far it could go; got: $out" ;;
    esac
    case "$out" in
        *"Nothing was moved"*) ;;
        *) fail_assert "should say nothing moved; got: $out" ;;
    esac
}

# And the boundary is exact: asking for precisely what is available works.
t_movehead_forward_moves_exactly_to_tip() {
    commit_file a.txt 1 "one"
    commit_file a.txt 2 "two"
    commit_file a.txt 3 "three"

    local tip
    tip=$(git rev-parse HEAD)
    git checkout -q "HEAD~2" 2>/dev/null

    movehead forward 2 >/dev/null 2>&1 \
        || fail_assert "moving exactly to the tip should succeed"

    assert_eq "$(git rev-parse HEAD)" "$tip" "HEAD at the tip"
    assert_eq "$(git symbolic-ref --short HEAD 2>/dev/null)" "master" \
        "should be back on the branch"
}

# At the tip of a branch there is nothing forward of it either, and the
# refusal says so instead of moving.
#
# What this asserts is behaviour and the facts the message carries -- the
# branch, which is the thing the user needs to know -- not the sentences.
# She speaks in her own voice, and rewording her must not cost a test
# change.
t_movehead_forward_refuses_at_the_tip() {
    commit_file a.txt 1 "one"
    commit_file b.txt 2 "two"

    local branch tip
    branch=$(git symbolic-ref --short HEAD)
    tip=$(git rev-parse HEAD)
    # Detached, but standing exactly on the tip: a branch contains this
    # commit, and nothing descends from it.
    git checkout -q "$tip" 2>/dev/null

    local before
    before=$(git rev-parse HEAD)

    local out
    out=$(movehead forward 1 2>&1) && fail_assert "should refuse to move forward from the tip"

    assert_eq "$(git rev-parse HEAD)" "$before" "HEAD after a refused move"
    # The branch is the fact worth naming: it is where the user came from,
    # and it is what 'forward' would have walked up.
    assert_contains "$out" "$branch" "should name the branch"
}

# Zero is not a step. It used to reattach HEAD to the branch tip having
# "moved" nowhere, which looks like success.
t_movehead_zero_is_refused() {
    commit_file a.txt 1 "one"
    commit_file a.txt 2 "two"
    git checkout -q "HEAD~1" 2>/dev/null

    local before
    before=$(git rev-parse HEAD)

    movehead forward 0 >/dev/null 2>&1 && fail_assert "zero steps should be refused"
    assert_eq "$(git rev-parse HEAD)" "$before" "HEAD after a refused zero-step move"
}

# A commit on no branch is a branch of one commit: it stands alone, and
# nothing descends from it, so there is nothing forward to move to.
#
# The reflog used to answer here, and it answered a different question --
# HEAD@{N} is N entries back, not N commits forward -- so 'forward 1' could
# land on a commit that was not a descendant of this one at all, in another
# lineage entirely, and look like it had worked.
t_movehead_forward_refuses_on_a_commit_with_no_branch() {
    commit_file a.txt 1 "one"
    commit_file b.txt 2 "two"

    # A commit on a branch of its own, then let the branch go: the commit
    # survives, reachable only from HEAD.
    local orphan
    orphan=$(git rev-parse HEAD)
    git checkout -q --orphan orphan 2>/dev/null
    git commit -q --allow-empty -m "orphan root" 2>/dev/null
    orphan=$(git rev-parse HEAD)
    git checkout -q master 2>/dev/null || git checkout -q main
    git branch -D orphan >/dev/null 2>&1
    git checkout -q "$orphan" 2>/dev/null

    local before
    before=$(git rev-parse HEAD)

    local out
    out=$(movehead forward 1 2>&1) && fail_assert "should refuse to move forward from a commit on no branch"

    assert_eq "$(git rev-parse HEAD)" "$before" "HEAD after a refused move"
    # The one actionable fact here is the command that keeps the commit.
    # Everything else in the message is hers.
    assert_contains "$out" "git branch" "should say how to keep the commit"
}

# The same reasoning backwards: a first commit has nothing behind it, and
# 'HEAD~1' does not exist. Git's own answer was about pathspecs.
t_movehead_backward_refuses_past_the_first_commit() {
    commit_file a.txt 1 "one"

    local before
    before=$(git rev-parse HEAD)

    local out
    out=$(movehead backward 1 2>&1) && fail_assert "should refuse to go back past the first commit"

    assert_eq "$(git rev-parse HEAD)" "$before" "HEAD after a refused move"
    # The one thing that must not happen is handing git's own error back:
    # 'pathspec' is about paths, and the user asked about commits.
    assert_not_contains "$out" "pathspec" "should not pass git's pathspec error through"
}

# A commit that a branch reaches only through a merge is still on that
# branch's history, and the merge is one commit forward of it. The commit is
# not on the branch's first-parent chain, so the chain alone cannot count it.
t_movehead_forward_from_a_merge_side_parent() {
    commit_file a.txt 1 "one"

    git checkout -q -b side 2>/dev/null
    commit_file side.txt s "side"
    local side_commit
    side_commit=$(git rev-parse HEAD)

    git checkout -q master 2>/dev/null || git checkout -q main
    commit_file b.txt 2 "two"
    git merge -q --no-ff side -m "merge side" 2>/dev/null

    local tip
    tip=$(git rev-parse HEAD)
    git checkout -q "$side_commit" 2>/dev/null

    movehead forward 1 >/dev/null 2>&1 \
        || fail_assert "moving forward from a merge side parent should succeed"

    assert_eq "$(git rev-parse HEAD)" "$tip" "HEAD at the merge"
}
