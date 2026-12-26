# Stage 1 review

Scope includes all 251 lines of print-debug.el, all 377 lines of print-debug-tests.el, Makefile, Cask and git-hooks/pre-commit. Findings await independent verification. No deletion is proposed at this stage.

## F1 Narrowing can split a source line

print-debug.el:161-187,190-200 (bug)

In a fresh Emacs Lisp buffer insert abcdef, narrow to [4,6), run print-debug-insert, widen and run print-debug-remove. The result starts with abc immediately followed by the message form, then a newline and def. Removal returns 0. Insertion uses the accessible beginning of line while removal checks the physical boundary.

Verify that insertion rejects a partial line or preserves the original physical line and allows cleanup.

## F2 Cleanup also deletes same-buffer copies

print-debug.el:141-149,190-200 (potential bug)

In an empty Emacs Lisp buffer run print-debug-insert, copy the entire buffer with kill-ring-save and yank at point-max. Removal returns 2 and leaves an empty buffer. Both lines share the buffer identity. The cross-buffer case at print-debug-tests.el:255-263 does not exercise this.

Confirm whether an intentional duplicate should survive under the documented promise to remove only lines inserted by the command.

## F3 REPO_NAME has no consumer

Makefile:7 (unused build variable)

The help URL uses REPO_USER and PACKAGE_NAME. No target or hook references REPO_NAME.

Check external Makefile consumers before removal.

## Test and source review

All 58 cases exercise observable behavior. The mode table checks resolution and the language table checks literal emitted text. The header loop checks counter progression even though it reads the character table directly. The removal cases distinguish edits, undo, narrowing, ownership and adjacent lines. No unfailable tests, redundant wrappers, comments restating code, duplicated logic or fixed sleeps identified. No legacy Lisp path identified.
