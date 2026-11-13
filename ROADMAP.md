# Igitari — Roadmap

Where she is, what is left, and why the rejected things stay rejected.

This file replaces an older one that had accumulated claims the code had since
outgrown: a `HELP_TEXT` registry listed as future work (it exists), session
config listed as future work (it exists), and a "not doing" entry for a test
suite and CI that both now exist. Everything below was checked against
`igitari.sh` and `tests/` before being written down.

## Where she is

| | |
|---|---|
| Version | 10.1.0 |
| Size | ~9000 lines, 181 functions, one file |
| Tests | 272, in 20 files under `tests/cases/` |
| CI | shellcheck + parse check + suite, `.github/workflows/tests.yml` |
| Verbs git lacks | `forge`, `prune-branches`, `conflict`, `squash`, `discard`, `reword`, `transplant`, `decimate`, `undo`, `redo`, `movehead`, `untrack`, `retrack`, `unstage`, `abort`, `continue`, `openweb`, `fzf` |
| Queries and reports, not verbs | `state`, `lazystatus` (reports), `guess` (prints one value to stdout) |

## What is done

Recorded because the old roadmap kept listing these as pending, and a roadmap
that overstates the work left is as useless as one that understates it.

- **Help pages.** `HELP_TEXT` registry, one page per exposed command, reached
  with `help <cmd>`. Case-arm verbs are claimed too.
- **Session config.** `config session <key> <value>` and friends — the fourth
  git scope, `GIT_CONFIG_COUNT`-based, nothing on disk.
- **`guess`.** `prior`, `merge-base`, `rebase-base`, `root`. Strict contract:
  the value is the only thing on stdout, empty on failure.
- **Comments and line continuation.** One quote-aware scanner serving both;
  a naive `sed` fails every test in `tests/cases/input_scan.sh`.
- **`forge`.** gh/glab detection, noun translation only. See below.
- **`prune-branches`.** Three conditions as selectors, delete flag following
  the reason. This is where the git-extras port began and ended; see the
  rejected list.
- **`conflict throw`.** Names the loser, which survives the rebase inversion.
- **`abort` and `continue`.** Stop or carry on a half-finished merge, rebase,
  cherry-pick, revert or am. Git's own words, and the pair git already has.
  `continue` is a case arm rather than a function, because a function of that
  name would shadow the builtin — see "Not doing" below.
- **Tab completion** over subcommand arguments rather than siblings.
- **`lazystatus`.** lazygit-parity: a tree of what changed, drawn the same
  way lazygit draws it, with the same colour rule -- `tree(1)` when it is
  installed, a built-in renderer with byte-identical output when it is not.
  `--all`, `--no-collapse`, `--simple`, `--color`. With `REPORT_STAGES=1`
  (the default) the tree prints after a staging command exits 0.
- **`movehead` forward/backward.** Both directions count commits, never
  reflog entries. A commit on no branch is a branch of one commit, standing
  alone: it has nothing forward of it and nothing behind it if it is the
  first, and both are refused rather than guessed at.

#### A commit on no branch is a branch of one commit

The rule that decided the `movehead` fallback, and it is worth writing down
because it generalises past this one command:

> A detached commit that no branch contains is its own branch, of one commit.

Which means it has a length of one, and therefore zero commits forward of it
and zero commits behind it if it is a first commit. Both directions are
defined, and both answer zero.

What it rules out is the old fallback, which answered a different question
with the same number: `HEAD@{N}` counts *reflog entries*, not commits. From an
orphan commit, `movehead forward 1` landed on a commit that was not a
descendant of it at all — a plausible-looking landing place in another
lineage, reached by accident, because the reflog entry nearest the hand was
whatever had happened to be done last.

The refusal is also the advice. A detached commit is held by HEAD alone; once
you move off it, only the reflog holds it, and `git gc` eventually prunes
that. So the message names `git branch <name>` — not as something she does,
because `movehead` moves HEAD and does not create branches, but as the thing
the user wants anyway.

One more case fell out of the same reasoning. A commit that a branch reaches
only through a merge is on that branch's history but not on its first-parent
chain, so the chain could not count it and the answer used to fall through to
the reflog as well. It is a real forward step — the merge is one commit
forward of it — so the ancestry path counts it now, nearest descendant first.

## What is left

### 1. Grouping — done, in 10.1.0

`(a || b) && c` runs the group as one unit and reports a single status. It was
the last thing gitsh does not do either.

`__split_operators()` emits `(` and `)` as tokens when they open and close a
group, and `process_command_line()` delegates to `__run_group()`, which takes an
already-split segment list and recurses on a group's slice. Not a tree: the
left-to-right loop is the same one as before, plus one arm.

Three rules decide where a paren is a group, each found by a case that broke:

- **Whitespace does not end command position.** Only a word does, or `&& (a)`
  never opens one.
- **`<(...)` is not a group.** It is a redirect into a subshell, one word, and
  its operators belong inside — the scanner enters the same opaque mode `$(`
  uses. Without it the `&&` inside a process substitution was split as
  top-level.
- **`echo (a)` and `x=(a)` are not groups.** A paren not at command position
  stays part of its word, which is what lets bash report its own syntax error.

Both questions this section used to ask were settled as written: **follow
POSIX** (`&&` and `||` are equal and bind left to right, `;` is weaker), and
**no eval** — the parser emits a segment list and recursion, never a string.

**The oracle is bash**, in `tests/cases/oracle.sh`, and the tests were written
before the parser. `tools/grouping-oracle.sh` is a development aid beside her —
not sourced, not referenced, exits 2 without the sibling project — cross-checking
the scanner's structure against framehead's tokeniser. Bash says whether the
right commands run; the tokeniser says why they differ.

### 2. Extension points in the RC

`~/.local/share/igitari/.igitari-rc` is sourced at startup and can define bash functions, but a
function defined there is not reachable as a command: dispatch matches
`EXPOSED_FUNCS`, a list baked into `execute_command`.

Two possible seams, in order of preference:
- **`register_command <name>`** — appends to `EXPOSED_FUNCS` and optionally
  registers a `HELP_TEXT` page. One line in the RC, real command.
- **Fall through to `type -t`** — if no exposed function matches and a shell
  function by that name exists, call it. Zero API, but it makes every typo
  that happens to collide with a function name into a command.

Prefer the explicit one. A new word appearing in her vocabulary should be a
deliberate act, not a side effect of what happens to be in scope.

### 3. The rebase todo list — belongs to a separate project

The one lazygit channel she does not have, and the largest remaining piece of
the goal. It is **not declined and not deferred as unworthy** — a sequential
CLI that expresses a rebase plan is a good thing to want. What is missing is
the *interaction model*, and until one is found this stays open rather than
either built or refused.

#### What is already here

She has the individual operations as words — `squash`, `reword`,
`transplant`, `decimate`, `movehead` — and the machinery, because `reword`
already runs a scripted `git rebase -i` with a `GIT_SEQUENCE_EDITOR` that
rewrites a line. One editor script emitting **several** lines instead of one is
the whole of the mechanical gap.

#### What the list has to express

The todo file is a small program, not a set of flags:

```
pick   a1b2c3d Add user model
squash d4e5f6a Fix typo in README      <- folds into the line ABOVE it
reword 7g8h9i0 Wire up the login form
drop   j1k2l3m Patch the null check
```

Three properties fall out of that, and each one is a constraint on any model:

- **`squash` and `fixup` refer to their neighbour.** A line is not valid on its
  own; the first line must be `pick`. Validation is per-adjacent-pair, not
  per-line.
- **Order is the operation.** There is no `move` verb — moving a commit means
  moving its line. Position in the file *is* position in history.
- **Replay can conflict mid-plan.** Reordering can break a commit that
  depended on an earlier one. `squash 3` either works or refuses; a reorder can
  succeed four times and then stop, handing back a conflict on a plan the user
  believed was settled. So a preview is not optional, and `abort` has to be the
  clean way out — which it is, and it is tested.

#### The three surfaces, and why none is hers yet

| surface | works? | why it is not the answer |
|---|---|---|
| **upfront text list** (`git rebase -i`) | yes | it *is* a text editor. Reproducing one in the shell is a wrapper around the tool that already does it, and the user already has an editor they know. |
| **TUI** (lazygit) | yes | she already hands off to it with `Ctrl+G`. Rebuilding a worse version is negative payoff. |
| **sequential CLI** | **not found** | this is her native form — type a line, see a result, type the next — and nothing known yet expresses *reorder* in it. Reorder is spatial; a sequence of lines is temporal. |

That last row is the whole open question. Not "can she hold a plan across
commands" — that is settled by the guard, and the answer is no:

> **selector-in, selector-out.** A command prints a value or acts, then returns
> to the prompt. No state outlives a command.

A `rebase-todo>` mode that accumulates a plan across prompt lines would be a
screen pretending not to be one, and is refused for the same reason the
staging/hunk manager is. A loop *inside* one command execution — the way `fzf`
owns the terminal while it runs and hands back — stays on the right side of the
guard. So the question is not about state. It is about whether reordering can
be **said one line at a time** at all.

#### The model that answers it, and why it is not this project

Asked what it would take to complete this feature *at any cost*, the answer
came back as a **TUI screen in a separate project** — essentially a specialised
vim for the rebase todo: line reordering with real motion commands, `Tab`
triggering `fzf` for verb and commit-tree completion, and the whole thing
refined for the simple case so it does not carry the full vim tax.

That is not a failure to find a model. It is the model, correctly scoped.
Reordering wants a screen; a screen wants an editor; a specialised editor is a
program of its own. Her shape is one word, one action, back to the prompt, and
nothing in that shape can hold a buffer to move lines around in.

Two attempts at fitting it anyway, both worth recording because both look
reasonable and both fail for the same reason:

- **A plan-mutating command language** — `list`, `chop <sha>`, `rm <sha>`,
  `apply`. It expresses reorder (pull a line out, put it back somewhere) and it
  reads in her sequential form. But it invents a second vocabulary: `chop` and
  `rm` mean what `dd` and `yy`/`p` already mean to anyone who has met the todo
  file, and `chop`-then-re-add is two gestures where git has one idea ("move").
  It teaches a dialect in the one place git's own word has a manual page.
- **An `fzf` picker** — the earlier sketch. `fzf` is a filter with no reorder
  gesture at all, so the picker would have had to be handed an order it cannot
  produce.

The fault is the same in both: **the todo list's power is its text**. Reorder
is `dd p`. Changing three verbs in a range is a visual block and `:`. Any
command language over a plan, or any picker over one, is a strictly
lower-fidelity copy of a text file the user could just edit.

#### Nothing of it belongs here, not even a reader

The first draft of this entry kept two pieces back — a read-only `list` of the
todo, and a preview-before-replay. Both are wrong, and for the same reason the
editor is: **the todo file does not exist outside a rebase.**

Git writes it to `.git/rebase-merge/git-rebase-todo` when `git rebase -i`
starts, hands that path to `$EDITOR`, waits, reads the result, and consumes it.
The file does not exist outside that window — verified by aborting a rebase and
looking. So:

- **`list` has nothing to read.** Outside that window there is no todo; inside
  it, the program displaying the todo is the editor that holds it. A command
  that only works while somebody else owns the terminal is a command with no
  moment to be typed in.
- **A preview has no hook to hang on.** "Show the resulting commits before
  replaying" means intercepting between save and replay, and the only hook
  there is `GIT_SEQUENCE_EDITOR` — the same mechanism `reword` uses. Using it
  means being the editor. That is the sibling's entire job.

So this is the hunk manager's answer a second time: **a screen is not her
shape, and partial support for a screen is worse than none.** Half a reader for
a thing she cannot hold is a command that exists to justify itself.

What she actually contributes to a rebase is already built and needs nothing
added: `abort` and `continue`, which pick up after the plan has been replayed
and the conflict lands — the moment that is genuinely hers, because it is one
word at a prompt and the terminal is free again.

#### The sibling project this argues for

The rest belongs to a separate project, and this is the brief it inherits. It
is worth stating as a *planned sibling* rather than as a leftover, because it
is the second feature to leave Igitari for the same reason, and the second such
decision is what makes it a pattern rather than an excuse.

**Provisional name:** `igitari-rebase` (rename freely; the point is that it
knows what it is for).

**What it is:** a rebase-aware editor for the todo file. Not a general editor,
not a vim distribution — a program that does one document, the way `visudo`
does one file.

**What it must do:**

- open on the todo file `git rebase -i` hands it, and write it back unchanged
  in shape so git can parse it
- **line reordering as a first-class motion** — move the current line or a
  visual range up and down, because order *is* the operation and there is no
  `move` verb in git to lean on
- `Tab` → `fzf` for the two things a person actually has to think about: the
  **verb** (with the legal set depending on position — the first line cannot be
  `squash`) and the **commit tree** when a new commit has to be named
- validate as you go, in view of the neighbour: `squash` on line 1 is an error
  now, not on save
- refuse to save a todo it knows git will reject, and say which line

**What it must not become:** a general text editor. The value is that it is
small and finishes the task, not that it can be learned. If someone needs vim,
they have vim — this exists for the person who does not, and for the person who
does but does not want to remember the todo file's grammar at the wrong moment.

**Why it cannot be a subcommand of hers:** because it is a screen, and she is
one word, one action, back to the prompt. Same reason the staging/hunk manager
is not hers. That is not a limitation she should try to fix — it is the shape
that makes her usable in a pipe, in `$(...)`, and mid-conflict without taking
the terminal away.

**What she keeps:** nothing. The whole channel is the sibling's, as argued
above. What she already has and needs no change for is `abort` and `continue`,
which belong to the *aftermath* of a rebase rather than to the plan — the
conflict is hers to help with, the todo list is not.

**Where it should be built:** as a separate repository with its own tests and
its own lifecycle. Igitari does not vendor it, depend on it, or call it. It sits
next to her the way `lazygit` does — a different door to the same room.

Recorded here so the project knows its brief, and so nobody re-derives this
reasoning by trying the two dead ends above a third time.

## Not doing — with reasons

### git-extras: 5 of 82 carried over, deliberately

`git-extras` offers 82 commands. Most fail one of the two tests in `CLAUDE.md`
— *is the manual version a procedure?* and *does the word collide with git's
own vocabulary?*

**Carried:** `prune-branches` (merges three of theirs into one, reason above),
`abort` and `continue` (the pair below — git's own `--abort` and `--continue`,
with the builtin hazard handled by making the second a case arm).

**Rejected — one git command each, so a new word teaches a dialect:**
`cp`, `mv`, `root`, `count`, `rename-branch`, `rename-tag`, `rename-file`,
`create-branch`, `delete-branch`, `delete-tag`, `reset-file`, `touch`.

Each is a near-miss: `git mv` exists and means the same thing, so a user who
learns `mv` here learns something that does not transfer. A word git does not
have fails loudly and tells you you are somewhere else. That is the safer
failure.

**Rejected — already better here:** `squash`, `undo`, `info`/`summary`
(`state`), `browse` (`openweb`), `repl` (the program).

**Rejected — reports, not procedures:** `changelog`, `authors`, `contrib`,
`effort`, `standup`, `guilt`. These generate prose from history. Large
implementations, no git verb replaced.

**Rejected — multi-repo or network orchestration:** `bulk`, `get`, `scp`,
`rscp`, `fork`, `force-clone`. Different tool.

**Rejected — dangerous history surgery already covered:** `obliterate`,
`reauthor`, `psykorebase`, `merge-repo`, `graft`. `decimate` covers the useful
case and previews before acting.

**Rejected — tooling for the tooling:** `alias`, `extras`, `setup`.

### Stateful screens

No fullscreen staging view, no hunk selector, no modes. The guard is
**selector-in, selector-out**: a command prints a value or acts, then returns
to the prompt. `Ctrl+G` hands you lazygit for anyone who wants that.

The consequence to keep in mind: no `stage`, because it is one `git add` and
`git stage` is itself an alias for `add` — a near-miss is worse than an unknown
word.

**`unstage` is the single exception**, and it is grandfathered once rather than
being a precedent. It fails the "is it a procedure?" test — it is one
`git restore --staged` — and is allowed anyway, because `stage` at least owns
its keep while `unstage` has no git word at all, users arrive already knowing
it from lazygit and the GUIs, newcomers never learn it from git at all, and
refusing it teaches nothing. The asymmetry is deliberate: `stage` works in git,
`unstage` does not exist. Full reasoning in `CLAUDE.md` under "The one
exception: `unstage`".

### `abort` and `continue` — landed

The pair exists, and it is the pair git already has:

```
abort       Stop whatever operation is in progress, whichever it is
continue    Carry it on, after you have resolved things
```

`git rebase --abort` and `git rebase --continue`. So do `cherry-pick`,
`revert` and `am`. A user who has just read a git error mentioning
`--continue` already knows this word, and learning one of the pair teaches
the other.

#### The name is git's, and the rename that came before it was wrong

It was called `resume` first, for a day, and that was a mistake worth
recording. The reasoning was that `continue` is a **loop statement** and she
has no loops, so the name promised loop semantics she cannot honour, while
`resume` named the operation instead.

That reasoning fails on the test about git's vocabulary. Git uses `continue`
as a **procedure**, not a loop statement: `git rebase --continue` does not
mean "skip to the next iteration", it means "carry on the half-finished
rebase". So `continue` is git's own word for exactly this operation, and
`resume` matched nothing in git at all. The rename swapped one dialect word
for another, and broke the pair with `abort`, which is `git rebase --abort`.

#### The builtin collision was real, and it was not about the word

A bash **function** named `continue` **shadows the builtin of the same name**.
Every loop in `igitari.sh` that used `continue` to skip an iteration called
the command instead — 20 call sites printing "Nothing in progress to
continue." in the middle of unrelated work. The suite went 191 passed / 0
failed → 173 / 22, and the damage was not confined to its own tests: it broke
`guards.sh`, `history_rewrite.sh`, `input_scan.sh`, `tokenizer.sh`,
`working_tree.sh` and one case in `prune_branches.sh`.

That is a fact about the **function namespace**, not about the word. So the
verb is a **case arm** in `execute_command` — `abort()` is an ordinary
function in `EXPOSED_FUNCS`, and `continue` is listed in
`IGITARI_CASE_VERBS` — and the implementation lives in
`__continue_operation`, a name the builtin cannot collide with. Nothing
shadows anything: not this script, not the test harness, and not the user's
own RC file, which is sourced into this shell.

`tests/cases/abort_continue.sh` covers the pair, and one of its cases runs a
loop with `continue` in it, in the shell Igitari was sourced into, and asserts
that the builtin still skips the iteration. That is the proof the collision is
gone rather than hidden.

And the standing reason not to rename it anyway: any bash loop she grows later
will want `continue`, so avoiding the word inside the implementation is the
ordinary, no-brainer precaution anyone writing shell would take. That is a
reason to keep the *implementation* off the builtin's name, which is now done.
It is not a reason to give up the user-facing word, which costs the pair with
`abort` and moves her away from git's own vocabulary to spare a collision that
no longer exists.

#### Why the pair qualifies at all

The manual version is a *procedure* — you must first work out which of merge /
rebase / cherry-pick / revert / am is running, then type that one's word. That
detection exists as `__git_operation` and `__git_operation_desc`.

Rules for them:
- `abort` must never destroy uncommitted work without saying so. `merge
  --abort` throws away conflict resolutions; `rebase --abort` does too.
- `continue` must not guess. If the tree still has unmerged paths, say so
  rather than letting git fail with its own message.
- Both refuse when nothing is in progress, naming what they looked for.
- Neither introduces a new vocabulary: they wrap words git already has.

### `unstage` — landed

The exception above is decided and the command exists: `unstage` is in
`EXPOSED_FUNCS`, `HELP_TEXT[unstage]` has a page, and
`tests/cases/working_tree.sh` covers it.

It is the inverse of `git add`, **with git add's own grammar** — the same
pathspecs and the same flags. A command that renames a git operation but
keeps a different argument shape is a dialect, and a dialect is exactly what
the rule above exists to prevent, so the shape had to match too:

| | `git add` | `unstage` |
|---|---|---|
| a path | stages it | unstages it |
| a directory | stages the subtree | unstages the subtree |
| no pathspec | "Nothing specified, nothing added." | "Nothing specified, nothing unstaged." |
| `-A` | the whole tree | the whole tree |
| `-u` | tracked files only | tracked files only |
| `-n` | says what it would do | says what it would do |
| `-p` | picks hunks interactively | picks hunks interactively (`git reset -p`) |
| `--force` | adds ignored files anyway | refused: nothing is ignored in the index, and the working tree is never touched |

The mapping underneath is git's own: staging puts things into the index, and
the inverse of that is resetting the index back to HEAD.

What it does *not* do:

- **The working tree is never touched**, so nothing is discarded and nothing
  asks first. A path staged for the first time goes back to being untracked;
  a tracked path goes back to its committed state with the edits left in the
  working tree.
- **No flag is passed through to git.** `git reset` has options of its own,
  `--hard` among them, and handing this command's arguments to it unchecked
  would be a way to lose work. Unknown flags are refused.
- **A no-op is not a failure.** Nothing staged → "Nothing to unstage." A path
  with nothing staged → "Nothing to unstage for '<path>'." Both return 0. A
  path git does not know at all is an error, and git's own message says so.
- **A repo with no commits still works.** `git restore --staged` needs a HEAD
  to restore from, so with no HEAD it uses `git rm --cached` instead — the
  same result, and the file stays on disk. The fallback is used *only* while
  there is no HEAD: with one, it would untrack a file rather than unstaging
  it, which is a different operation.
- **Completion offers what is staged**, not every file on disk — the only
  paths that can be unstaged are the ones in the index.

The old rough edges (a stub that returned 0 on failure, a "Unstaging all
staged files." printed before discovering there was nothing to unstage, and
`rc=1` for an empty index) are gone.

### Bare magic variables

`$_prior` and friends are a category mismatch: Igitari has a command layer, not
a variable layer. `guess prior` is the right shape and is built.

### Injecting Igitari's config into git's config database

`gitsh.gitCommand`-style colonisation of git's namespace. `~/.local/share/igitari/.igitari-rc` is
the config home, and `config session` covers the transient case without writing
anything anywhere.

## Known rough edges

Not planned work, just things known to be imperfect. Each has a test or a
comment naming it.

- **`fzf` layer** is the largest and least-tested area: ~90 references, and
  the only tests are for its *completion* (which return types each selector
  takes), not for what the selectors do. Everything else in it is interactive
  and needs a terminal. It is the likeliest source of surprises.
- **`fzf`** is the only exposed command whose behaviour has no test. Its
  argument completion is covered; the selection itself is not.
- **`openweb`** is tested at the URL level (ssh→https, `.git` trimming, ports,
  nested paths, `pages`); the browser launch itself is not, and cannot be.
- **Updater**: `ref.sha` holds one SHA; the download is not pinned by content
  hash, only by the ref it was fetched from.
- **Updater**: the changelog is fetched from GitHub's compare endpoint, which
  answers a range with **the last 250 commits** unless a page is asked for.
  The updater asks for pages explicitly now, and holds a window anchored at
  the head: the release marker lives at the new end by construction, so a
  window that ran out of budget still knows which version it is offering.
  Two limits remain, both deliberate: `_UPDATER_MAX_COMPARE_PAGES` (4) caps
  the requests at one per start, and `_UPDATER_CHANGELOG_LINES` (25) caps
  what is printed. Either way the notice says how much it left out — a
  changelog that is quietly short is worse than one that admits it.
- **`__git_state`** flags are `a` (am), `c` (conflicts), `o` (operation),
  `d` (diverged). All four are tested now; the flag string is not an enum, so
  consumers test for characters.

## The rules that decide all of the above

Kept here in full because they are the reason this roadmap says no as often as
it says yes.

### What earns a command

> Igitari adds verbs raw git lacks — commands you would otherwise **write a
> script for**. It never renames a verb raw git already has.

Two tests, both must pass:

1. **Is the manual version a command or a procedure?** `squash 3`,
   `reword <sha>`, `transplant`, `decimate`, `undo`, `conflict show` all
   replace a multi-step sequence. `stage` would wrap `git add` — one command,
   so it does not qualify. `unstage` fails this test too and is allowed anyway;
   see "The one exception" below.
2. **Does the word collide with git's own vocabulary?** `reword`,
   `transplant`, `decimate`, `undo` do not exist in git, so `git reword` fails
   loudly and you know you are somewhere else. A near-miss like `stage` does
   exist and would sort-of work while meaning something slightly different —
   that is how a dialect gets built.

### The forge exception

`forge` is judged differently because `git forge` fails loudly — nothing
learned there can be mistaken for git — while the operations it holds (a PR, an
issue, a release) live on the remote and have no argument slot in any git verb.

The narrower rule that keeps it from becoming a second program: **only the noun
is translated.** `pr:32` becomes `gh`'s or `glab`'s word for that object; every
other argument goes to the provider untouched. Never invent or translate a
provider flag — a wrong flag should fail with the client's own error, so its
manual stays correct.

Blending comes first. If an existing command's grammar already holds the
operation, extend it (`openweb origin issues 553`, `fzf prs`, `guess pr`)
rather than adding a verb. Nothing may touch the network on the prompt or
`state`, and any absent client must leave existing behaviour untouched.

### Personality

Sassy robot foxgirl who means her professionalism. Cheeky for typos and
chatter; flat and serious for data loss and history rewrite. Never describe the
characterisation in output — just be it.

### Monolithic is the product

No build step, no `SRC/` split. The `#--|SECTION [TIER]` markers are navigation
for readers; nothing consumes them. She is portable precisely because she is one
script you can drop anywhere.
