# tcc-mode.el

A GNU Emacs major mode derived from `bat-mode` for editing **JP Software Take Command Console (TCC)** batch files (`.btm`). This mode is also appropriate for normal CMD batch files (`.bat` and `.cmd`) because the percent-matching in `bat-mode` will match across multiple lines.

## Features

* **TCC Flow-Control & Built-In Highlighting:** Highlights `IFF`/`ELSEIFF`/`ENDIFF`, `DO`/`ENDDO`, `SWITCH`/`CASE`/`ENDSWITCH`, `GOSUB`/`RETURN`, `ECHOS`, `ECHOERR`, `ECHOSERR`, `FSEARCH`, `TEE`, `Y`, and many more commands internal to Take Command.
* **Paired `SET` / `UNSET` Coloring:** Aligns `UNSET`, `UNALIAS`, `UNFUNCTION`, `SETLOCAL`, `ENDLOCAL`, and `SETDOS` with `bat-mode`'s `SET` highlighting.
* **TCC Variable & Function Support:** Accurately highlights variable functions (like `%@EVAL[...]`), internal variables (`%_CWD`), special batch parameters (`%#`, `%$`, `%*`, `%0` .. `%9`), explicit bracketed variables (`%[...]`), and standard `%VAR%` variables. The `bat-mode` that comes with Emacs uses a greedy regex to look for `%...%` in variables, which can cross multiple lines.
* **Backtick Support:** Highlights backtick command substitutions and literal strings (`` `...` ``).
* **Support for Label comments, `TEXT`, and `COMMENT` Blocks:**
  * Lines starting with `::` display as comments. Keywords or variables inside them are not highlighted.
  * `TEXT ... ENDTEXT` blocks render without highlighting variables or keywords.
  * `COMMENT ... ENDCOMMENT` blocks render the same as `TEXT ... ENDTEXT` blocks.
* **Support for Here-documents:**
  * Here-documents with unquoted labels (`<< END` or `<<- END`) show variables with highlighting ON.
  * Here-documents with double-quoted labels (`<< "END"` or `<<- "END"`) show variables as plain text.
* **Avoid False Matches:** 
  * File extensions with `.cmd` (`foo.cmd`) do not highlight like `cmd` command.
* **Automatic Block Indentation:** Indents `IFF`, `DO`, `SWITCH`, and `TEXT` blocks automatically (`tcc-indent-offset`, defaulting to `2` spaces).
* **Imenu Integration:** Quickly jump between `:label` and `GOSUB` targets via `M-x imenu`.

## Installation

### Manual Installation
1. Download `tcc-mode.el` and place it in a directory on your Emacs `load-path` (e.g., `~/.emacs.d/lisp/` or `emacs/share/emacs/site-lisp`).
2. Add the following to your `init.el`:

```elisp
(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))
(require 'tcc-mode)
```

### Using `use-package` (Emacs 29+ `:vc` or local path)

```elisp
(use-package tcc-mode
  :load-path "lisp/"
  :mode ("\\.\\(btm\\|bat\\|cmd\\)\\'" . tcc-mode))
```

## Customization

You can customize `tcc-mode` via `M-x customize-group RET tcc RET`, or in your `init.el`:

```elisp
;; Set or redefine the indentation width (default is 2)
(setq tcc-indent-offset 4)
```

`tcc-mode` is configured as the editing mode Emacs will use for `.bat`, `.cmd`, and `.btm` filetypes. If you want `tcc-mode` active only for `.btm` files, but edit `.bat` or `.cmd` in standard `bat-mode`, do this:

```elisp
(setq auto-mode-alist
      (delete '("\\.\\(btm\\|bat\\|cmd\\)\\'" . tcc-mode) auto-mode-alist))
(add-to-list 'auto-mode-alist '("\\.btm\\'" . tcc-mode))
```

## Testing

For complete testing, there are two identical Take Command batch files: one with Windows line endings (`test-syntax-CRLF.btm`) and one with Unix line endings (`test-syntax-LF.btm`). After downloading from Github, check each one to confirm that the file retains its intended line ending. The Take Command `list` program will do this: `list /x filename`. Open each file in Emacs to visually verify syntax highlighting, bracket matching, comment protection, `TEXT...ENDTEXT` and `COMMENT...ENDCOMMENT` blocks, Here-document highlighting, syntax-aware indentation (within Emacs, run `C-x h` then `C-M-\\` to examine the indentation of the `IFF...ENDIFF` block), and Imenu (`M-x imenu`).

## License

This project is licensed under the GNU General Public License v3.0 (GPL-3.0). Co-authored with Google Gemini.
