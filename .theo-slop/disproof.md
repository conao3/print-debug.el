# Stage 2 independent review

Reviewed 29c3a609e0472df538085fd32e4b7353f6293b0c. Of three audit findings, F1 survived and F2 and F3 were disproved. Counting the two supplemental leads gives **1 survived, 3 disproved, 1 vetoed**.

I read all six Stage 1 files, the implementation, Cort cases, README usage and cleanup contract, Makefile, Cask, hook, workflow and lock. I ran focused probes with Emacs 30.1 in fresh Emacs Lisp buffers using `emacs -Q --batch -l print-debug.el`. The 58-case runs and performance timings are Stage 1 data.

## F1 survived - insertion splits a physical line

At print-debug.el:161-187 the motion commands obey narrowing. The cleanup predicate at lines 190-200 widens to validate both physical boundaries. The insertion and wrap tests use complete lines. The narrowing tests restrict cleanup only.

Insert `abcdef`, narrow to the indicated positions, call `print-debug-insert` with a fresh counter, widen and call `print-debug-remove`. A and B denote complete generated forms. The table shows literal newline escapes.

| Accessible region | Argument | Removed | Remaining text |
| --- | --- | ---: | --- |
| [4,6) | nil | 0 | `abcA\ndef` |
| [4,6) | 16 | 0 | `abcA\nde\nBf` |
| [1,6) | nil | 1 | `abcdef` |
| [1,6) | 16 | 1 | `abcde\nBf` |
| [1,7) | nil / 16 | 1 / 2 | `abcdef` |

A safe fix would check the physical beginning before insertion and the physical end only for prefix 16. Reject unsafe positions before changing text, point or counter. Retain the successful right-clipped single insertion and whole-line controls. Keep cleanup's physical boundary checks intact.

## F2 disproved - no established exemption for tracked copies

The observation reproduces. In an empty buffer, insert once, run `kill-ring-save` over the buffer and yank at the end. Cleanup returns 2. Repeating with a property-free copy returns 1 and leaves the identical plain line. Killing and yanking the original returns 1 on cleanup.

The property carries the originating buffer identity and original text (print-debug.el:141-149). Both yanked lines pass the ownership, content and boundary checks (190-200). README.org:95-103 and the removal docstring protect ordinary logging, edited and untracked lines. They give no separate rule for duplicating tracked text. The cross-buffer test (print-debug-tests.el:255-263) changes ownership context. Stripping tracking on yank could also break cleanup after a move. Preserve current behavior.

## F3 disproved - live Makefile variable

Makefile:45 directly expands the line 7 assignment in the help target, also reached by default via all. Running `make help` printed `https://github.com/conao3/print-debug.el#contribution`. Adding `REPO_NAME=probe` changed that path to `conao3/probe#contribution`. Keep the override.

## Dense removal vetoed - observable regression

The reported 2.070x dense speedup exceeds 1.5x. A two-line counterexample rules out the proposed grouping regardless of timing. Insert `work`, go to position 1, call `print-debug-insert` with 4 then nil, and narrow from 1 to one character before point. This exposes [1,54), two complete forms and only their internal newline.

- Baseline removal returns 1. The last statement consumes the internal newline, leaving the first form and, after widening, the original work line.
- In a fresh identical buffer, calling `print-debug--delete-statement` on the proposed merged endpoints 1 and 54 returns nil. Both forms remain. Neither outer newline is accessible (print-debug.el:202-215).

The final Cort case covers a single isolated form. It cannot detect this difference. No timing rerun is necessary to reject a behavior change.

## CI saving disproved as deterministic

The push and pull_request triggers run three distinct Emacs versions. A push head and PR merge ref can differ. Superseded PR cancellation saves nothing without overlap or after completion. Three times the offline median estimates local work only. No measured cache benefit or test speedup follows from adding a timeout. Keep the matrix, workflow and four matching locked action references.

## Compatibility and sleep checks

Preserve the print-debug feature and group, both autoloaded commands, raw prefix behavior, removal count, template lookup, counter helper, three customization variables, count and character table in api-surface.before.txt. README bindings, tests and downstream Lisp callers retain their interfaces. No timeout or cancellation victim sleeps were found. No source, tests, build files or workflows changed.

WORKFLOW_ACTIONS_LOCK_NEEDED: no
