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
            (c++-ts-mode . c))))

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

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; print-debug-tests.el ends here
