;;; tcc-mode.el --- Major mode for editing Take Command Console (TCC) batch files -*- lexical-binding: t; -*-

;; Copyright (C) 2026

;; Author: Community / Co-authored with Google Gemini
;; Keywords: languages, batch, tcc, windows
;; Package-Requires: ((emacs "26.1"))
;; Version: 0.1.0

;; This file is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This file is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;;; Commentary:

;; `tcc-mode' provides a major mode derived from GNU Emacs's built-in
;; `bat-mode' for editing JP Software Take Command Console (TCC) batch
;; scripts (.btm, .bat, and .cmd).
;;
;; Features:
;; - Syntax highlighting for TCC control-flow and built-in commands
;;   (IFF/ENDIFF, DO/ENDDO, SWITCH/ENDSWITCH, GOSUB, SETLOCAL, ECHOS, etc.).
;; - Highlighting for TCC variable functions (%@EVAL[...]), internal
;;   variables (%_CWD), special parameters (%#, %$, %*), bracketed
;;   variables (%[...]), and backtick command substitution (`...`).
;; - Protection against `bat-mode' multi-line `%...%` bleed and false
;;   `.cmd` file-extension command highlighting.
;; - Proper `::` full-line comment protection and `TEXT...ENDTEXT` block
;;   highlighting.
;; - Automatic block indentation and Imenu support for `:label` targets.
;;
;; Installation:
;; Place `tcc-mode.el' in your `load-path' and add to your `init.el':
;;   (require 'tcc-mode)

;;; Code:

(require 'bat-mode)
(require 'cl-lib)

(defgroup tcc nil
  "Major mode for editing Take Command Console (TCC) batch files."
  :prefix "tcc-"
  :group 'languages)

(defcustom tcc-indent-offset 2
  "Number of spaces for each indentation step in `tcc-mode'."
  :type 'integer
  :group 'tcc)

(defvar tcc-keywords
  '("IFF" "THEN" "ELSEIFF" "ENDIFF"
    "DO" "ENDDO" "ITERATE" "LEAVE"
    "SWITCH" "CASE" "DEFAULT" "ENDSWITCH"
    "GOSUB" "RETURN"
    "TEXT" "ENDTEXT"
    "ECHOS" "ECHOERR" "ECHOSERR"
    "FSEARCH" "TEE" "Y"
    "ALIAS" "FUNCTION" "SCRPUT" "VSCRPUT" "DRAWBOX" "DRAWHLINE" "DRAWVLINE")
  "TCC-specific commands and flow-control keywords.")

(defvar tcc-builtin-keywords
  '("UNSET" "UNALIAS" "UNFUNCTION" "SETLOCAL" "ENDLOCAL" "SETDOS")
  "TCC commands that share `font-lock-builtin-face' with `SET'.")

(defvar tcc-font-lock-keywords
  `(;; 1. TCC flow-control and built-in commands
    (,(concat "\\_<" (regexp-opt tcc-keywords t) "\\_>")
     . font-lock-keyword-face)
    ;; 2. SET-related commands (colored identically to bat-mode's SET)
    (,(concat "\\_<" (regexp-opt tcc-builtin-keywords t) "\\_>")
     . font-lock-builtin-face)
    ;; 3. Prevent `.cmd` file extensions from highlighting as the `cmd` utility
    ("\\.[Cc][Mm][Dd]\\_>"
     (0 'default t))
    ;; 4. Backtick command substitution / literal quoting (`...`)
    ("`[^`\n]*`"
     . font-lock-preprocessor-face)
    ;; 5. TCC special single-char variables (%#, %$, %*, %?, %!, %0-%9)
    ("%[#$*?!0-9]"
     (0 font-lock-builtin-face t))
    ;; 6. TCC variable functions (%@EVAL[...]) and internal vars (%_CWD)
    ("%\\(@[A-Za-z0-9_]+\\|_[A-Za-z0-9_]+\\)"
     (0 font-lock-builtin-face t))
    ;; 7. TCC explicit bracket variables (%[...])
    ("%\\["
     (0 font-lock-builtin-face t))
    ;; 8. Standard %VAR% variables (strictly no spaces/brackets/newlines inside)
    ("%[A-Za-z0-9_]+%"
     (0 font-lock-builtin-face t))
    ;; 9. Command-line switches (/S, /A:D, etc.)
    ("\\s-/[A-Za-z0-9:?+-]+"
     . font-lock-constant-face))
  "Additional font-lock rules for `tcc-mode'.")

(defvar tcc-imenu-generic-expression
  '(("Labels / Subroutines" "^\\s-*:\\([^:\n]+\\)" 1))
  "Imenu pattern for `:label` targets in TCC batch files.")

(defun tcc-syntax-propertize (start end)
  "Treat `::` lines as comments and `TEXT...ENDTEXT` blocks as plain text strings."
  (let ((case-fold-search t))
    (funcall
     (syntax-propertize-rules
      ;; Ensure `::` at the start of a line acts as a full-line comment
      ("^\\s-*\\(:\\):" (1 "<"))
      ;; Start generic string fence right after the TEXT line
      ("^\\s-*TEXT\\_>.*\\(\n\\)" (1 "|"))
      ;; End generic string fence right before ENDTEXT
      ("\\(\n\\)\\s-*ENDTEXT\\_>" (1 "|")))
     start end)))

(defun tcc-indent-line ()
  "Indent current line for TCC block structures (`IFF`, `DO`, `SWITCH`, `TEXT`)."
  (interactive)
  (let ((indent-col 0)
        (cur-line (string-trim (thing-at-point 'line t))))
    (save-excursion
      (beginning-of-line)
      ;; Find the previous non-blank, non-comment line
      (while (and (not (bobp))
                  (progn
                    (forward-line -1)
                    (looking-at-p "^\\s-*\\($\\|::\\|REM\\_>\\)"))))
      (unless (bobp)
        (setq indent-col (current-indentation))
        (let ((prev-line (string-trim (thing-at-point 'line t))))
          ;; Increase indent after block openers
          (when (string-match-p
                 "\\`\\(?:IFF\\|ELSE\\|ELSEIFF\\|DO\\|SWITCH\\|CASE\\|DEFAULT\\|TEXT\\)\\_>"
                 prev-line)
            (setq indent-col (+ indent-col tab-width))))))
    ;; Decrease indent if the current line closes or branches a block
    (when (string-match-p
           "\\`\\(?:ELSE\\|ELSEIFF\\|ENDIFF\\|ENDDO\\|CASE\\|DEFAULT\\|ENDSWITCH\\|ENDTEXT\\)\\_>"
           cur-line)
      (setq indent-col (max 0 (- indent-col tab-width))))
    ;; Apply indentation
    (if (<= (current-column) (current-indentation))
        (indent-line-to indent-col)
      (save-excursion (indent-line-to indent-col)))))

;;;###autoload
(define-derived-mode tcc-mode bat-mode "TCC"
  "Major mode for editing Take Command Console (TCC) batch files."
  ;; Prevent bat-mode's greedy %...% rule from spanning across lines or spaces
  (setq-local font-lock-defaults
              (list (append tcc-font-lock-keywords
                            (cl-remove-if
                             (lambda (rule)
                               (and (stringp (car-safe rule))
                                    (string-match-p "%" (car rule))))
                             bat-font-lock-keywords))
                    nil t))
  (setq-local syntax-propertize-function #'tcc-syntax-propertize)
  (setq-local imenu-generic-expression tcc-imenu-generic-expression)
  (setq-local indent-line-function #'tcc-indent-line)
  (setq-local tab-width tcc-indent-offset))

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.\\(btm\\|bat\\|cmd\\)\\'" . tcc-mode))

(provide 'tcc-mode)

;;; tcc-mode.el ends here
