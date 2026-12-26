;;; print-debug.el --- Assisted printf debugging  -*- lexical-binding: t; -*-

;; Copyright (C) 2020  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; Version: 0.0.1
;; Keywords: convenience
;; Package-Requires: ((emacs "26.1"))
;; URL: https://github.com/conao3/print-debug.el

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Assisted printf debugging.

;; To use this package, add the following code to your init.el:

;;   (leaf print-debug
;;     :ensure t
;;     :bind (("s-j" . print-debug-insert)))

;; This package is inspired by [[https://github.com/sentriz/vim-print-debug][sentriz/vim-print-debug]].


;;; Code:

(require 'format-spec)
(require 'subr-x)

(defgroup print-debug nil
  "Assisted printf debugging."
  :prefix "print-debug-"
  :group 'tools
  :link '(url-link :tag "GitHub" "https://github.com/conao3/print-debug.el"))

(defcustom print-debug-header-length 10
  "Number of characters in the debug header."
  :group 'print-debug
  :type 'integer)

(defcustom print-debug-ext-template
  '((el . "(message \"+++ %S\")")
    (go . "fmt.Printf(\"+++ %S\\n\")")
    (py . "print(f\"+++ %S\")")
    (js . "console.log(`+++ %S`);")
    (c . "printf(\"+++ %S\\n\");")
    (ts . "console.log(`+++ %S`);")
    (tsx . "console.log(`+++ %S`);")
    (sh . "printf '+++ %S\\n'")
    (rs . "eprintln!(\"+++ %S\");"))
  "Map file extension symbols to debug statement templates.

In a template, %S inserts the full header of length
`print-debug-header-length', %s inserts a single header character,
and %% inserts a literal percent sign."
  :group 'print-debug
  :type '(alist :key-type symbol :value-type string))

(defcustom print-debug-major-mode-template
  '((emacs-lisp-mode . el)
    (lisp-interaction-mode . el)
    (go-mode . go)
    (python-mode . py)
    (js-mode . js)
    (c-mode . c)
    (c++-mode . c)
    (typescript-mode . ts)
    (tsx-mode . tsx)
    (sh-mode . sh)
    (bash-mode . sh)
    (rust-mode . rs))
  "Map major mode symbols to debug templates or file extension symbols.
Use this mapping when the file extension has no configured template.
A mode ending in -ts-mode can also use the corresponding -mode entry."
  :group 'print-debug
  :type '(alist :key-type symbol
                :value-type (choice (symbol :tag "File extension")
                                    (string :tag "Template"))))

(defvar print-debug-count -1
  "Index of the most recently inserted header character.")

;; Keep headers safe in every built-in template.
(defvar print-debug-chars
  "abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
  "Alphanumeric characters used to generate debug headers.")

(defvar-local print-debug--buffer-id nil
  "Identity used to recognize debug statements inserted in this buffer.")
(put 'print-debug--buffer-id 'permanent-local t)

(defun print-debug-incf-count ()
  "Advance `print-debug-count', cycling through `print-debug-chars'."
  (setq print-debug-count (mod (1+ print-debug-count)
                               (length print-debug-chars))))

(defun print-debug-get-template (&optional prompt)
  "Return the template for the current file extension or major mode.
If neither matches and PROMPT is non-nil, ask for a file extension."
  (let* ((ext (and buffer-file-name (file-name-extension buffer-file-name)))
         (mode-name (symbol-name major-mode))
         (mode-template
          (or (alist-get major-mode print-debug-major-mode-template)
              (when (string-suffix-p "-ts-mode" mode-name)
                (alist-get (intern-soft
                            (concat (string-remove-suffix "-ts-mode" mode-name)
                                    "-mode"))
                           print-debug-major-mode-template)))))
    (or (and ext (alist-get (intern-soft ext) print-debug-ext-template))
        (if (symbolp mode-template)
            (alist-get mode-template print-debug-ext-template)
          mode-template)
        (when (and prompt print-debug-ext-template)
          (let ((choice (completing-read
                         "Debug template: "
                         (mapcar (lambda (entry) (symbol-name (car entry)))
                                 print-debug-ext-template)
                         nil t)))
            (alist-get (intern-soft choice) print-debug-ext-template)))
        (user-error "No debug template for this buffer"))))

(defun print-debug--format (template)
  "Expand TEMPLATE using the current debug header."
  (let ((char (aref print-debug-chars print-debug-count)))
    (format-spec template
                 `((?S . ,(make-string print-debug-header-length char))
                   (?s . ,(string char))))))

(defun print-debug--insert-tracked (text)
  "Insert the debug statement TEXT and track it for removal.
TEXT excludes the line boundary, which edits to nearby lines can change."
  (unless print-debug--buffer-id
    (setq print-debug--buffer-id (list nil)))
  (insert (propertize text
                      'print-debug--statement
                      (list print-debug--buffer-id text)
                      'rear-nonsticky '(print-debug--statement))))

(defun print-debug--check-line-accessible (wrap)
  "Signal an error if narrowing hides the start of the current line.
When WRAP is non-nil, also require the end of the line to be accessible."
  (when (or (save-excursion
              (beginning-of-line)
              (and (bobp) (save-restriction (widen) (not (bolp)))))
            (and wrap
                 (save-excursion
                   (end-of-line)
                   (and (eobp) (save-restriction (widen) (not (eolp)))))))
    (user-error "Narrowing hides part of the current line")))

;;;###autoload
(defun print-debug-insert (&optional arg)
  "Insert a debug statement before the current line and keep point there.
With prefix ARG of 4, reset the header sequence to its first character.
With prefix ARG of 16, insert before and after the current line.
Other prefix arguments insert just one statement.
Interactively, prompt for a template if the buffer has no matching one.
Signal an error if narrowing hides the start of the line, or its end
when inserting after the line."
  (interactive "P")
  (print-debug--check-line-accessible (= (prefix-numeric-value arg) 16))
  (let* ((prefix (prefix-numeric-value arg))
         (template (print-debug-get-template (called-interactively-p 'interactive)))
         (offset (- (point) (line-beginning-position)))
         (indent (save-excursion
                   (back-to-indentation)
                   (buffer-substring-no-properties (line-beginning-position)
                                                   (point)))))
    (setq print-debug-count
          (let* ((print-debug-count print-debug-count)
                 (before
                  (progn
                    (if (= prefix 4)
                        (setq print-debug-count 0)
                      (print-debug-incf-count))
                    (concat indent (print-debug--format template))))
                 (after
                  (when (= prefix 16)
                    (print-debug-incf-count)
                    (concat indent (print-debug--format template)))))
            (atomic-change-group
              (when after
                (save-excursion
                  (end-of-line)
                  (insert "\n")
                  (print-debug--insert-tracked after)))
              (beginning-of-line)
              (print-debug--insert-tracked before)
              (insert "\n")
              (forward-char offset))
            print-debug-count))))

(defun print-debug--removable-p (start end statement)
  "Return non-nil if START to END is the whole unchanged tracked STATEMENT."
  (and statement
       (eq (nth 0 statement) print-debug--buffer-id)
       (string= (nth 1 statement) (buffer-substring-no-properties start end))
       ;; Check the actual line boundaries, not possibly narrowed ones.
       (save-restriction
         (widen)
         (save-excursion
           (and (progn (goto-char start) (bolp))
                (progn (goto-char end) (eolp)))))))

(defun print-debug--delete-statement (start end)
  "Delete the statement from START to END with one adjacent newline.
Return non-nil on success.  Do nothing and return nil if the buffer has
other lines but no adjacent newline is accessible."
  (cond ((< end (point-max))
         (delete-region start (1+ end))
         t)
        ((> start (point-min))
         (delete-region (1- start) end)
         t)
        ((not (buffer-narrowed-p))
         (delete-region start end)
         t)))

;;;###autoload
(defun print-debug-remove ()
  "Remove unchanged debug statements inserted in the current buffer.
Only remove statements wholly inside the accessible portion of the
buffer.  Leave untracked or edited statements alone, even if they look
like generated output.  Return the number of statements removed."
  (interactive)
  (let ((start (point-min))
        (limit (point-max))
        (count 0)
        ranges)
    (while (< start limit)
      (let ((end (next-single-property-change
                  start 'print-debug--statement nil limit)))
        (when (print-debug--removable-p
               start end (get-text-property start 'print-debug--statement))
          (push (cons start end) ranges))
        (setq start end)))
    (atomic-change-group
      (save-excursion
        ;; Delete back to front so positions of earlier ranges stay valid.
        (dolist (range ranges)
          (when (print-debug--delete-statement (car range) (cdr range))
            (setq count (1+ count))))))
    (when (called-interactively-p 'interactive)
      (message "Removed %d debug statement%s" count
               (if (= count 1) "" "s")))
    count))

(provide 'print-debug)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; print-debug.el ends here
