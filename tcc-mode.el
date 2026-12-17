;;; tcc-mode.el - Major mode for editing Take Command Console (TCC) batch files -*- lexical-binding: t; -*-

;; Author: Community / Co-authored with Google Gemini
;; Keywords: languages, batch, tcc, windows
;; Package-Requires: ((emacs "26.1"))
;; Version: 0.3.2
;; Updated: 2026-12-16 20:28:05 (UTC-0500)

;; Copyright (C) 2026 by Eric Pement. Distribution terms below.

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
(require 'subr-x)

(defgroup tcc nil
  "Major mode for editing Take Command Console (TCC) batch files."
  :prefix "tcc-"
  :group 'languages)

(defcustom tcc-indent-offset 2
  "Number of spaces for each indentation step in `tcc-mode'."
  :type 'integer
  :group 'tcc)

(defface tcc-operator-face
  '((t :inherit font-lock-builtin-face :weight bold))
  "Face for TCC logical/boolean operators such as `.AND.', `.OR.', and `.XOR.'."
  :group 'tcc)

(defface tcc-redirection-face
  '((t :inherit font-lock-type-face))
  "Face for TCC redirection operators."
  :group 'tcc)

(defface tcc-heredoc-label-face
  '((t :inherit font-lock-constant-face :weight bold))
  "Face for TCC here-document opening and closing labels."
  :group 'tcc)

(defvar tcc-operators
  '(".AND." ".OR." ".XOR.")
  "TCC boolean/logical operators.")

(defvar tcc-keywords
  '( ;; Flow control
    "IFF" "THEN" "ELSEIFF" "ENDIFF"
    "DO" "ENDDO" "ITERATE" "LEAVE" "FOR"
    "SWITCH" "CASE" "DEFAULT" "ENDSWITCH"
    "GOSUB" "RETURN" "DEFER" "DELAY"

    ;; Boolean literals (kept as keywords)
    "TRUE" "FALSE"

    ;; File search and compression
    "FFIND" "FSEARCH"
    "ZIP" "UNZIP" "GZIP" "UNGZIP" "BZIP2" "UNBZIP2"

    ;; Display, drawing, alerts
    "ECHOS" "ECHOERR" "ECHOSERR" "ECHOX" "ECHOXERR"
    "DRAWBOX" "DRAWHLINE" "DRAWVLINE" "FONT" "MSGBOX"
    "SCREEN" "SCRPUT" "VSCRPUT" "COLOR" "BEEP" "VBEEP"
    "PRINTF" "QUERYBOX" "STATUSBAR" "OSD"
    "TEXT" "ENDTEXT" "COMMENT" "ENDCOMMENT"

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

(defconst tcc--heredoc-header-regexp
  (concat
   "^[ \t]*"
   "\\([^ \t\r\n]+\\)"                   ; group 1: command
   "\\(?:[ \t]+[^\r\n]*?\\)?"            ; optional args before <<
   "[ \t]+<<-?[ \t]+"
   "\\(?:"
   "\\([\"']\\)\\([^\"'\r\n]+\\)\\2"     ; group 2: quote, group 3: quoted label
   "\\|"
   "\\([^ \t\r\n\"']+\\)"                ; group 4: unquoted label
   "\\)"
   "[ \t]*\r?\n")
  "Match a TCC here-document opening line for LF or CRLF buffers.")

(defun tcc--heredoc-close-regexp (label)
  "Return a line-anchored regexp matching closing here-doc LABEL for LF or CRLF."
  (concat "^[ \t]*\\(" (regexp-quote label) "\\)[ \t]*\r?$"))

(defun tcc--propertize-heredoc-at-match (limit)
  "Propertize a here-doc starting at the current match, up to LIMIT.
Return the buffer position to continue scanning from."
  (let* ((match-end-pos (match-end 0))
         (cmd (match-string 1))
         (quoted (not (null (match-string 2))))
         (label (or (match-string 3) (match-string 4)))
         (open-lbl-beg (or (match-beginning 2) (match-beginning 4)))
         (open-lbl-end (if (match-beginning 2)
                           (1+ (match-end 3))
                         (match-end 4)))
         (nl-pos (1- match-end-pos))
         (body-start match-end-pos)
         (kind (if quoted 'quoted 'unquoted))
         (case-fold-search t)
         (close-re (tcc--heredoc-close-regexp label)))
    (if (string-match-p "\\`\\(?:REM\\|::\\)\\'" cmd)
        match-end-pos
      (put-text-property open-lbl-beg open-lbl-end 'tcc-heredoc-label t)
      (save-match-data
        (goto-char body-start)
        (if (re-search-forward close-re limit t)
            (let ((close-bol (match-beginning 0))
                  (close-lbl-beg (match-beginning 1))
                  (close-lbl-end (match-end 1))
                  (after-close (match-end 0)))
              (put-text-property close-lbl-beg close-lbl-end 'tcc-heredoc-label t)
              (when (and (> nl-pos (point-min))
                         (> close-bol body-start))
                (put-text-property nl-pos (1+ nl-pos)
                                   'syntax-table (string-to-syntax "|"))
                (put-text-property (1- close-bol) close-bol
                                   'syntax-table (string-to-syntax "|"))
                (put-text-property body-start close-bol 'tcc-heredoc kind))
              (max after-close (1+ match-end-pos)))
          ;; No closing label found within LIMIT: propertize body up to LIMIT
          (when (and (> nl-pos (point-min))
                     (> limit body-start))
            (put-text-property nl-pos (1+ nl-pos)
                               'syntax-table (string-to-syntax "|"))
            (put-text-property body-start limit 'tcc-heredoc kind))
          (max limit (1+ match-end-pos)))))))

(defun tcc--match-heredoc-label (limit)
  "Match here-document opening and closing labels up to LIMIT."
  (let ((found nil))
    (while (and (not found) (< (point) limit))
      (if (get-text-property (point) 'tcc-heredoc-label)
          (let ((end (or (next-single-property-change
                          (point) 'tcc-heredoc-label nil limit)
                         limit)))
            (if (> end (point))
                (progn
                  (set-match-data (list (point) end))
                  (goto-char end)
                  (setq found t))
              (goto-char (min limit (1+ (point))))))
        (let ((next (next-single-property-change
                     (point) 'tcc-heredoc-label nil limit)))
          (goto-char (if (and next (> next (point)))
                         next
                       (min limit (1+ (point))))))))
    found))

(defun tcc--match-heredoc-variable (limit)
  "Match batch and TCC variables inside unquoted here-documents up to LIMIT."
  (let ((case-fold-search t)
        (var-re (concat "%[#$*?!0-9]"
                        "\\|%\\(?:@[A-Za-z0-9_]+\\|_[A-Za-z0-9_]+\\)"
                        "\\|%\\["
                        "\\|%[A-Za-z0-9_]+%?"))
        (found nil))
    (while (and (not found) (< (point) limit))
      (if (eq (get-text-property (point) 'tcc-heredoc) 'unquoted)
          (let ((seg-end (or (next-single-property-change
                              (point) 'tcc-heredoc nil limit)
                             limit)))
            (if (and (> seg-end (point))
                     (re-search-forward var-re seg-end t))
                (setq found t)
              (goto-char (if (> seg-end (point))
                             seg-end
                           (min limit (1+ (point)))))))
        (let ((next (next-single-property-change
                     (point) 'tcc-heredoc nil limit)))
          (goto-char (if (and next (> next (point)))
                         next
                       (min limit (1+ (point))))))))
    found))

(defvar tcc-font-lock-keywords
  `(;; 1. TCC operators (.AND., .OR., .XOR.)
    (,(concat "\\(?:^\\|[^[:alnum:]_]\\)"
              (regexp-opt tcc-operators t)
              "\\(?:[^[:alnum:]_]\\|$\\)")
     (1 'tcc-operator-face))
    ;; 2. TCC flow-control and built-in commands
    (,(concat "\\_<" (regexp-opt tcc-keywords t) "\\_>")
     . font-lock-keyword-face)
    ;; 3. SET-related commands (colored identically to bat-mode's SET)
    (,(concat "\\_<" (regexp-opt tcc-builtin-keywords t) "\\_>")
     . font-lock-builtin-face)
    ;; 4. Prevent `.cmd` file extensions from highlighting as the `cmd` utility
    ("\\.[Cc][Mm][Dd]\\_>"
     (0 'default))
    ;; 5. Enhanced TCC redirection symbols
    ("\\(?:>>:[au8]8?\\|>:[au8]\\|[012]>&[012]\\|<<<\\|>>&>\\|>>&\\|>&>\\|>&\\)"
     . tcc-redirection-face)
    ;; 6. Backtick command substitution / literal quoting (`...`)
    ("`[^`\n]*`"
     . font-lock-preprocessor-face)
    ;; 7. TCC special single-char variables (%#, %$, %*, %?, %!, %0-%9)
    ("%[#$*?!0-9]"
     . font-lock-builtin-face)
    ;; 8. TCC variable functions (%@EVAL[...]) and internal vars (%_CWD)
    ("%\\(@[A-Za-z0-9_]+\\|_[A-Za-z0-9_]+\\)"
     . font-lock-builtin-face)
    ;; 9. TCC explicit bracket variables (%[...])
    ("%\\["
     . font-lock-builtin-face)
    ;; 10. Standard %VAR% variables (strictly no spaces/brackets/newlines inside)
    ("%[A-Za-z0-9_]+%"
     . font-lock-builtin-face)
    ;; 11. Here-document opening and closing labels
    (tcc--match-heredoc-label
     (0 'tcc-heredoc-label-face t))
    ;; 12. Variables inside unquoted here-documents (%DATE%, %date, %home, etc.)
    (tcc--match-heredoc-variable
     (0 'font-lock-builtin-face t))
    ;; 13. Command-line switches (/S, /A:D, etc.)
    ("\\s-/[A-Za-z0-9:?+-]+"
     . font-lock-constant-face))
  "Additional font-lock rules for `tcc-mode'.")

(defvar tcc-imenu-generic-expression
  '(("Labels / Subroutines" "^\\s-*:\\([^:\r\n]+\\)" 1))
  "Imenu pattern for `:label` targets in TCC batch files.")

(defun tcc-syntax-propertize (start end)
  "Treat `::` lines as comments; `TEXT`, `COMMENT`, and here-docs as strings."
  (remove-text-properties start end '(tcc-heredoc nil tcc-heredoc-label nil))
  (let ((case-fold-search t))
    (funcall
     (syntax-propertize-rules
      ("^\\s-*\\(:\\):" (1 "<"))
      ("^\\s-*TEXT\\_>[^\r\n]*\r?\\(\n\\)" (1 "|"))
      ("\\(\n\\)\\s-*ENDTEXT\\_>[ \t]*\r?$" (1 "|"))
      ("^\\s-*COMMENT\\_>[^\r\n]*\r?\\(\n\\)" (1 "|"))
      ("\\(\n\\)\\s-*ENDCOMMENT\\_>[ \t]*\r?$" (1 "|")))
     start end)
    (save-excursion
      (goto-char start)
      (while (and (< (point) end)
                  (re-search-forward tcc--heredoc-header-regexp end t))
        (let ((next-pos (tcc--propertize-heredoc-at-match end)))
          (goto-char (max next-pos (1+ (match-beginning 0)))))))))

(defun tcc--inside-block-p (open-re close-re)
  "Return non-nil if point is strictly inside a block delimited by OPEN-RE and CLOSE-RE."
  (save-excursion
    (beginning-of-line)
    (let ((case-fold-search t)
          (inside nil))
      (while (and (not (bobp))
                  (progn
                    (forward-line -1)
                    (cond
                     ((looking-at-p close-re)
                      nil)
                     ((looking-at-p open-re)
                      (setq inside t)
                      nil)
                     (t t)))))
      inside)))

(defun tcc--inside-text-block-p ()
  "Return non-nil if point is strictly inside a `TEXT ... ENDTEXT' block."
  (tcc--inside-block-p "^\\s-*TEXT\\_>" "^\\s-*ENDTEXT\\_>"))

(defun tcc--inside-comment-block-p ()
  "Return non-nil if point is strictly inside a `COMMENT ... ENDCOMMENT' block."
  (tcc--inside-block-p "^\\s-*COMMENT\\_>" "^\\s-*ENDCOMMENT\\_>"))

(defun tcc--parse-heredocs-before (limit)
  "Return a list of active/completed here-docs from `point-min' up to LIMIT."
  (let ((case-fold-search t)
        (active nil)
        (finished nil))
    (save-excursion
      (goto-char (point-min))
      (while (< (point) limit)
        (let* ((bol (line-beginning-position))
               (eol (line-end-position))
               (raw-line (buffer-substring-no-properties bol eol))
               (line-with-nl (concat raw-line "\n")))
          (cond
           (active
            (let* ((hd (car active))
                   (label (plist-get hd :label)))
              (when (and (stringp label)
                         (string-match-p (tcc--heredoc-close-regexp label) raw-line))
                (setq finished (cons (plist-put (copy-sequence hd) :closed t) finished))
                (setq active (cdr active)))))
           ((string-match tcc--heredoc-header-regexp line-with-nl)
            (let* ((lead (and (string-match "^\\([ \t]*\\)" raw-line)
                              (match-string 1 raw-line)))
                   (cmd (match-string 1 line-with-nl))
                   (cmd-col (string-width (or lead "")))
                   (quoted (not (null (match-string 2 line-with-nl))))
                   (label (or (match-string 3 line-with-nl)
                              (match-string 4 line-with-nl))))
              (when (and (stringp label)
                         (not (string-match-p "\\`\\(?:REM\\|::\\)\\'" cmd)))
                (setq active
                      (cons (list :label label
                                  :quoted quoted
                                  :cmd-col cmd-col
                                  :closed nil)
                            active))))))
          (if (< eol (point-max))
              (goto-char (1+ eol))
            (goto-char (point-max))))))
    (nreverse (append active finished))))

(defun tcc--indent-to-column (col)
  "Indent current line using spaces to COL, preserving point relative to content."
  (let ((indent-tabs-mode nil)
        (target-col (max 0 col)))
    (save-excursion
      (beginning-of-line)
      (delete-horizontal-space)
      (insert (make-string target-col ?\s)))
    (when (< (current-column) target-col)
      (move-to-column target-col))))

(defun tcc-indent-line ()
  "Indent current line for TCC block structures and here-documents using spaces only."
  (interactive)
  (let* ((case-fold-search t)
         (indent-tabs-mode nil)
         (raw-line (buffer-substring-no-properties
                    (line-beginning-position) (line-end-position)))
         (cur-line (string-trim raw-line))
         (active-hd (cl-find-if
                     (lambda (hd) (not (plist-get hd :closed)))
                     (tcc--parse-heredocs-before (line-beginning-position)))))
    (cond
     ;; Keep TEXT, ENDTEXT, COMMENT, and ENDCOMMENT at column 0
     ((string-match-p
       "\\`\\(?:TEXT\\|ENDTEXT\\|COMMENT\\|ENDCOMMENT\\)\\_>"
       cur-line)
      (tcc--indent-to-column 0))
     ;; Leave lines inside TEXT...ENDTEXT or COMMENT...ENDCOMMENT untouched
     ((or (tcc--inside-text-block-p)
          (tcc--inside-comment-block-p))
      nil)
     ;; Inside an open here-doc: align closing label with opening command, leave body untouched
     (active-hd
      (let ((label (plist-get active-hd :label))
            (cmd-col (plist-get active-hd :cmd-col)))
        (when (and (stringp label)
                   (string-equal-ignore-case cur-line label))
          (tcc--indent-to-column cmd-col))))
     (t
      (let ((depth 0)
            (switch-state nil) ; nil, 'in-switch, or 'in-case
            (cur-pos (line-beginning-position)))
	(save-excursion
          (goto-char (point-min))
          (while (< (point) cur-pos)
            (let ((line (string-trim
                         (buffer-substring-no-properties
                          (line-beginning-position) (line-end-position)))))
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
        (tcc--indent-to-column (* depth tcc-indent-offset)))))))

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
