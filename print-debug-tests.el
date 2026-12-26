;;; print-debug-tests.el --- Test definitions for print-debug  -*- lexical-binding: t; -*-

;; Copyright (C) 2019  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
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

;; Test definitions for `print-debug'.


;;; Code:

(require 'cl-lib)
(require 'cort)
(require 'print-debug)

(cort-deftest print-debug-test-templates
  (mapcar (lambda (entry)
            (let ((mode (car entry))
                  (extension (cdr entry)))
              `(:equal (let ((major-mode ',mode))
                         (print-debug-get-template))
                       (alist-get ',extension print-debug-ext-template))))
          '((emacs-lisp-mode . el)
            (lisp-interaction-mode . el)
            (go-mode . go)
            (go-ts-mode . go)
            (python-mode . py)
            (python-ts-mode . py)
            (js-mode . js)
            (js-ts-mode . js)
            (c-mode . c)
            (c-ts-mode . c)
            (c++-mode . c)
            (c++-ts-mode . c)
            (typescript-mode . ts)
            (typescript-ts-mode . ts)
            (tsx-mode . tsx)
            (tsx-ts-mode . tsx)
            (sh-mode . sh)
            (bash-ts-mode . sh)
            (rust-mode . rs)
            (rust-ts-mode . rs))))

(cort-deftest print-debug-test-template-overrides
  '((:equal (let ((buffer-file-name "/tmp/example.py")
                  (major-mode 'emacs-lisp-mode)
                  (print-debug-ext-template '((py . "custom Python"))))
              (print-debug-get-template))
            "custom Python")
    (:equal (let ((major-mode 'fundamental-mode)
                  (print-debug-major-mode-template
                   '((fundamental-mode . "custom template"))))
              (print-debug-get-template))
            "custom template")
    (:equal (let ((major-mode 'fundamental-mode))
              (cl-letf (((symbol-function 'completing-read)
                         (lambda (_prompt choices _predicate require-match)
                           (when (and require-match (member "py" choices))
                             "py"))))
                (print-debug-get-template t)))
            (alist-get 'py print-debug-ext-template))
    (:cort-error user-error
                 (let ((major-mode 'fundamental-mode))
                   (print-debug-get-template)))))

(cort-deftest print-debug-test-insert
  '((:equal (with-temp-buffer
              (emacs-lisp-mode)
              (insert "\t  (+ 1 2)")
              (goto-char (point-min))
              (forward-char 5)
              (let ((print-debug-count -1))
                (print-debug-insert)
                (list (buffer-string)
                      (- (point) (line-beginning-position))
                      print-debug-count)))
            '("\t  (message \"+++ aaaaaaaaaa\")\n\t  (+ 1 2)" 5 0))
    (:equal (with-temp-buffer
              (let ((major-mode 'fundamental-mode)
                    (print-debug-major-mode-template
                     '((fundamental-mode . "%S %s %%")))
                    (print-debug-header-length 3)
                    (print-debug-count 20))
                (print-debug-insert 4)
                (list (buffer-string) (line-number-at-pos) print-debug-count)))
            '("aaa a %\n" 2 0))
    (:equal (with-temp-buffer
              (emacs-lisp-mode)
              (let ((print-debug-chars "ab")
                    (print-debug-count 1))
                (print-debug-insert 2)
                (list (buffer-string) print-debug-count)))
            '("(message \"+++ aaaaaaaaaa\")\n" 0))))

(cort-deftest print-debug-test-wrap
  '((:equal (with-temp-buffer
              (python-mode)
              (insert "def example():\n\treturn 42")
              (back-to-indentation)
              (let ((print-debug-count -1))
                (print-debug-insert 16)
                (list (buffer-string) (line-number-at-pos)
                      (current-column) print-debug-count)))
            '("def example():\n\tprint(f\"+++ aaaaaaaaaa\")\n\treturn 42\n\tprint(f\"+++ bbbbbbbbbb\")"
             3 8 1))
    (:equal (with-temp-buffer
              (python-mode)
              (insert "if ready:\n    work()\nfinish()\n")
              (goto-char (point-min))
              (forward-line 1)
              (buffer-enable-undo)
              (let ((print-debug-count -1))
                (print-debug-insert 16)
                (let ((wrapped (buffer-string))
                      (offset (- (point) (line-beginning-position))))
                  (undo-boundary)
                  (undo-only)
                  (list wrapped offset (buffer-string)))))
            '("if ready:\n    print(f\"+++ aaaaaaaaaa\")\n    work()\n    print(f\"+++ bbbbbbbbbb\")\nfinish()\n"
             0 "if ready:\n    work()\nfinish()\n"))
    (:equal (with-temp-buffer
              (emacs-lisp-mode)
              (insert "(+ 1 2)")
              (goto-char (point-min))
              (add-text-properties (point-min) (1+ (point-min))
                                   '(read-only t front-sticky (read-only)))
              (let ((print-debug-count -1))
                (condition-case nil
                    (print-debug-insert 16)
                  (text-read-only nil))
                (list (buffer-substring-no-properties (point-min) (point-max))
                      print-debug-count)))
            '("(+ 1 2)" -1))))

;; Each entry is (START END ARG REJECTED REMOVED) for narrowing "abcdef".
(cort-deftest print-debug-test-insert-narrowed
  (mapcar (lambda (entry)
            (pcase-let ((`(,start ,end ,arg ,rejected ,removed) entry))
              `(:equal (with-temp-buffer
                         (insert "abcdef")
                         (narrow-to-region ,start ,end)
                         (goto-char ,start)
                         (let* ((major-mode 'emacs-lisp-mode)
                                (print-debug-count 7)
                                (rejected (condition-case nil
                                              (progn (print-debug-insert ,arg) nil)
                                            (user-error
                                             (list (point) print-debug-count
                                                   (buffer-string))))))
                           (widen)
                           (list rejected (print-debug-remove) (buffer-string))))
                       '(,(and rejected
                               (list start 7 (substring "abcdef" (1- start) (1- end))))
                         ,removed "abcdef"))))
          '((4 6 nil t 0)
            (4 6 4 t 0)
            (4 6 16 t 0)
            (4 7 nil t 0)
            (1 6 16 t 0)
            (1 6 nil nil 1)
            (1 7 nil nil 1)
            (1 7 16 nil 2))))

(cort-deftest print-debug-test-language-output
  (mapcar (lambda (entry)
            (let ((extension (car entry))
                  (statement (cdr entry)))
              `(:equal (with-temp-buffer
                         (let ((buffer-file-name ,(concat "example." extension))
                               (print-debug-count -1))
                           (print-debug-insert)
                           (buffer-string)))
                       ,(concat statement "\n"))))
          '(("el" . "(message \"+++ aaaaaaaaaa\")")
            ("go" . "fmt.Printf(\"+++ aaaaaaaaaa\\n\")")
            ("py" . "print(f\"+++ aaaaaaaaaa\")")
            ("js" . "console.log(`+++ aaaaaaaaaa`);")
            ("c" . "printf(\"+++ aaaaaaaaaa\\n\");")
            ("ts" . "console.log(`+++ aaaaaaaaaa`);")
            ("tsx" . "console.log(`+++ aaaaaaaaaa`);")
            ("sh" . "printf '+++ aaaaaaaaaa\\n'")
            ("rs" . "eprintln!(\"+++ aaaaaaaaaa\");"))))

(cort-deftest print-debug-test-header-cycle
  '((:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1)
                    (print-debug-header-length 1)
                    (headers ""))
                (dotimes (_ 63)
                  (print-debug-insert)
                  (setq headers (concat headers
                                        (string (aref print-debug-chars
                                                      print-debug-count)))))
                (list headers print-debug-count)))
            '("abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZa" 0))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count 60))
                (insert "(work)")
                (let ((current-prefix-arg '(16)))
                  (call-interactively #'print-debug-insert))
                (list (buffer-string) print-debug-count)))
            '("(message \"+++ ZZZZZZZZZZ\")\n(work)\n(message \"+++ aaaaaaaaaa\")"
              0))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count 8))
                (print-debug-insert '(4))
                (print-debug-insert 0)
                (print-debug-insert '-)
                (list (buffer-string) print-debug-count)))
            '("(message \"+++ aaaaaaaaaa\")\n(message \"+++ bbbbbbbbbb\")\n(message \"+++ cccccccccc\")\n"
              2))))

(cort-deftest print-debug-test-remove
  '((:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1)
                    (original "(work)\n(message \"+++ aaaaaaaaaa\")\n(message \"ordinary log\")\n"))
                (insert original)
                (goto-char (point-min))
                (print-debug-insert 16)
                (list (print-debug-remove) (buffer-string) print-debug-count
                      (print-debug-remove))))
            '(2 "(work)\n(message \"+++ aaaaaaaaaa\")\n(message \"ordinary log\")\n" 1 0))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "\t(work)")
                (back-to-indentation)
                (print-debug-insert 16)
                (list (print-debug-remove) (buffer-string) (current-column))))
            '(2 "\t(work)" 8))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n")
                (goto-char (point-min))
                (print-debug-insert)
                (print-debug-insert 4)
                (list (print-debug-remove) (buffer-string))))
            '(2 "(work)\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n")
                (goto-char (point-min))
                (print-debug-insert 16)
                (goto-char (point-min))
                (insert ";; ")
                (forward-line 2)
                (end-of-line)
                (insert " ; keep")
                (list (print-debug-remove) (buffer-string))))
            '(0 ";; (message \"+++ aaaaaaaaaa\")\n(work)\n(message \"+++ bbbbbbbbbb\") ; keep\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)")
                (print-debug-insert 16)
                (goto-char (point-min))
                (search-forward "+++ a")
                (delete-char -1)
                (insert "x")
                (list (print-debug-remove) (buffer-string))))
            '(1 "(message \"+++ xaaaaaaaaa\")\n(work)"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (print-debug-insert)
                (let ((copied (buffer-string)))
                  (with-temp-buffer
                    (insert copied)
                    (list (print-debug-remove) (buffer-string))))))
            '(0 "(message \"+++ aaaaaaaaaa\")\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n")
                (goto-char (point-min))
                (print-debug-insert 16)
                (let ((narrowed
                       (save-restriction
                         (narrow-to-region (1+ (point-min)) (point))
                         (print-debug-remove))))
                  (list narrowed (print-debug-remove) (buffer-string)))))
            '(0 2 "(work)\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)")
                (print-debug-insert 16)
                (buffer-enable-undo)
                (print-debug-remove)
                (undo-boundary)
                (undo-only)
                (list (print-debug-remove) (buffer-string))))
            '(2 "(work)"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)")
                (print-debug-insert 16)
                (put-text-property (point-min) (1+ (point-min)) 'read-only t)
                (let ((blocked (condition-case nil
                                   (progn (print-debug-remove) nil)
                                 (text-read-only t))))
                  (let ((inhibit-read-only t))
                    (list blocked (print-debug-remove) (buffer-string))))))
            '(t 2 "(work)"))))

(cort-deftest print-debug-test-remove-after-nearby-edits
  '((:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n(next)\n")
                (goto-char (point-min))
                (print-debug-insert 16)
                (kill-whole-line)
                (list (print-debug-remove) (buffer-string))))
            '(2 "(next)\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n(next)\n")
                (goto-char (point-min))
                (print-debug-insert 16)
                (forward-line 1)
                (print-debug-insert)
                (list (print-debug-remove) (buffer-string))))
            '(3 "(work)\n(next)\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n")
                (goto-char (point-min))
                (print-debug-insert)
                (forward-line -1)
                (end-of-line)
                (insert "\n(new)")
                (list (print-debug-remove) (buffer-string))))
            '(1 "(new)\n(work)\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n")
                (goto-char (point-min))
                (print-debug-insert 16)
                (forward-line 1)
                (insert "(new)\n")
                (list (print-debug-remove) (buffer-string))))
            '(2 "(work)\n(new)\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n")
                (goto-char (point-min))
                (print-debug-insert)
                (forward-line -1)
                (print-debug-insert 16)
                (list (print-debug-remove) (buffer-string))))
            '(3 "(work)\n"))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)")
                (goto-char (point-min))
                (print-debug-insert 16)
                (kill-whole-line)
                (list (print-debug-remove) (buffer-string))))
            '(2 ""))
    (:equal (with-temp-buffer
              (let ((major-mode 'emacs-lisp-mode)
                    (print-debug-count -1))
                (insert "(work)\n")
                (goto-char (point-min))
                (print-debug-insert)
                (let ((narrowed
                       (save-restriction
                         (narrow-to-region (point-min) (1- (point)))
                         (print-debug-remove))))
                  (list narrowed (print-debug-remove) (buffer-string)))))
            '(0 1 "(work)\n"))))

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; print-debug-tests.el ends here
