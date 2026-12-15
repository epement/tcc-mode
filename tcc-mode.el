;;; tcc-mode.el --- Major mode for editing Take Command Console (TCC) batch files -*- lexical-binding: t; -*-

;; Copyright (C) 2026

;; Author: Community / Co-authored with Google Gemini
;; Keywords: languages, batch, tcc, windows
;; Package-Requires: ((emacs "26.1"))
;; Version: 0.2.1
;; Updated: 2026-12-15 14:27:45 (UTC-0500)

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
  '( ;; Flow control
    "IFF" "THEN" "ELSEIFF" "ENDIFF" 
    "DO" "ENDDO" "ITERATE" "LEAVE" "FOR"
    "SWITCH" "CASE" "DEFAULT" "ENDSWITCH"
    "GOSUB" "RETURN" "DEFER" "DELAY"

    ;; Boolean, logical operators
    "TRUE" "FALSE" ".AND." ".OR." ".XOR."

    ;; File search and compression
    "FFIND" "FSEARCH"
    "ZIP" "UNZIP" "GZIP" "UNGZIP" "BZIP2" "UNBZIP2"

    ;; Display, drawing, alerts
    "ECHOS" "ECHOERR" "ECHOSERR" "ECHOX" "ECHOXERR"
    "DRAWBOX" "DRAWHLINE" "DRAWVLINE" "FONT" "MSGBOX"
    "SCREEN" "SCRPUT" "VSCRPUT" "COLOR" "BEEP" "VBEEP"  
    "PRINTF" "QUERYBOX"  "STATUSBAR" "OSD"
    "TEXT" "ENDTEXT"

    ;; Math
    "EXPR" "RANDOM"

    ;; Aliases, functions, arrays
    "ALIAS" "UNALIAS" "FUNCTION" "UNFUNCTION"
    "SETLOCAL" "ENDLOCAL" "SETARRAY" "UNSETARRAY"

    ;; Pipes, redirection, stdin/stdout
    "TEE" "PEE" "Y" "TS" "CHRONIC"

    ;; Logging, monitoring, debugging
    "LOG" "EVENTLOG" "EVENTMONITOR"
    "SCREENMONITOR" "SERVICEMONITOR"
    "BREAKPOINT" "CALLER"

    ;; Databases
    "ODBC" "UNQLITE" 
 
    ;; Web
    "WEBFORM" "WEBSOCKET" "WEBUPLOAD"

    ;; Misc and other
    "GLOBAL" "LIST" "VIEW"
    )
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
     (0 'default))
    ;; 4. Backtick command substitution / literal quoting (`...`)
    ("`[^`\n]*`"
     . font-lock-preprocessor-face)
    ;; 5. TCC special single-char variables (%#, %$, %*, %?, %!, %0-%9)
    ("%[#$*?!0-9]"
     . font-lock-builtin-face)
    ;; 6. TCC variable functions (%@EVAL[...]) and internal vars (%_CWD)
    ("%\\(@[A-Za-z0-9_]+\\|_[A-Za-z0-9_]+\\)"
     . font-lock-builtin-face)
    ;; 7. TCC explicit bracket variables (%[...])
    ("%\\["
     . font-lock-builtin-face)
    ;; 8. Standard %VAR% variables (strictly no spaces/brackets/newlines inside)
    ("%[A-Za-z0-9_]+%"
     . font-lock-builtin-face)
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
      ("^\\s-*\\(:\\):" (1 "<"))
      ("^\\s-*TEXT\\_>.*\\(\n\\)" (1 "|"))
      ("\\(\n\\)\\s-*ENDTEXT\\_>" (1 "|")))
     start end)))

(defun tcc--inside-text-block-p ()
  "Return non-nil if point is strictly inside a `TEXT ... ENDTEXT' block."
  (save-excursion
    (beginning-of-line)
    (let ((case-fold-search t)
          (in-text nil))
      (while (and (not (bobp))
                  (progn
                    (forward-line -1)
                    (cond
                     ((looking-at-p "^\\s-*ENDTEXT\\_>")
                      nil)
                     ((looking-at-p "^\\s-*TEXT\\_>")
                      (setq in-text t)
                      nil)
                     (t t)))))
      in-text)))

(defun tcc-indent-line ()
  "Indent current line for TCC block structures using spaces only."
  (interactive)
  (let ((case-fold-search t)
        (indent-tabs-mode nil)
        (cur-line (string-trim (thing-at-point 'line t))))
    (cond
     ;; Keep TEXT and ENDTEXT at column 0
     ((string-match-p "\\`\\(?:TEXT\\|ENDTEXT\\)\\_>" cur-line)
      (indent-line-to 0))
     ;; Leave lines inside TEXT...ENDTEXT untouched
     ((tcc--inside-text-block-p)
      nil)
     (t
      (let ((depth 0)
            (switch-state nil) ; nil, 'in-switch, or 'in-case
            (cur-pos (line-beginning-position)))
        (save-excursion
          (goto-char (point-min))
          (while (< (point) cur-pos)
            (let ((line (string-trim (thing-at-point 'line t))))
              (unless (string-match-p "\\`\\(?:$\\|::\\|REM\\_>\\)" line)
                (cond
                 ((string-match-p "\\`\\(?:IFF\\|DO\\)\\_>" line)
                  (setq depth (1+ depth)))
                 ((string-match-p "\\`SWITCH\\_>" line)
                  (setq depth (1+ depth))
                  (setq switch-state 'in-switch))
                 ((string-match-p "\\`\\(?:CASE\\|DEFAULT\\)\\_>" line)
                  ;; Only increment depth on the FIRST CASE/DEFAULT after SWITCH
                  (when (eq switch-state 'in-switch)
                    (setq depth (1+ depth))
                    (setq switch-state 'in-case)))
                 ((string-match-p "\\`ENDSWITCH\\_>" line)
                  (when (eq switch-state 'in-case)
                    (setq depth (1- depth)))
                  (setq depth (max 0 (1- depth)))
                  (setq switch-state nil))
                 ((string-match-p "\\`\\(?:ENDIFF\\|ENDDO\\)\\_>" line)
                  (setq depth (max 0 (1- depth)))))))
            (forward-line 1)))
        ;; Adjust current line if it is a branch or closer
        (cond
         ((string-match-p "\\`\\(?:ELSE\\|ELSEIFF\\|ENDIFF\\|ENDDO\\)\\_>" cur-line)
          (setq depth (max 0 (1- depth))))
         ((string-match-p "\\`\\(?:CASE\\|DEFAULT\\)\\_>" cur-line)
          (when (eq switch-state 'in-case)
            (setq depth (max 0 (1- depth)))))
         ((string-match-p "\\`ENDSWITCH\\_>" cur-line)
          (when (eq switch-state 'in-case)
            (setq depth (max 0 (1- depth))))
          (setq depth (max 0 (1- depth)))))
        ;; Replace any existing leading tabs with spaces and indent to target column
        (let ((target-col (* depth tcc-indent-offset)))
          (save-excursion
            (beginning-of-line)
            (delete-horizontal-space)
            (insert (make-string target-col ?\s)))
          (when (< (current-column) target-col)
            (move-to-column target-col))))))))

;;;###autoload
(define-derived-mode tcc-mode bat-mode "TCC"
  "Major mode for editing Take Command Console (TCC) batch files."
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
  (setq-local indent-tabs-mode nil)
  (setq-local tab-width tcc-indent-offset))

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.\\(btm\\|bat\\|cmd\\)\\'" . tcc-mode))

(provide 'tcc-mode)

;;; tcc-mode.el ends here
