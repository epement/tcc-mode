# tcc-mode.el

A GNU Emacs major mode derived from `bat-mode` for editing **JP Software Take Command Console (TCC)** batch files (`.btm`). This mode is also appropriate for normal CMD batch files (`.bat` and `.cmd`) because the percent-matching in `bat-mode` will match across multiple lines.

## Features

* **TCC Control-Flow & Built-In Highlighting:** Highlights `IFF`/`ELSEIFF`/`ENDIFF`, `DO`/`ENDDO`, `SWITCH`/`CASE`/`ENDSWITCH`, `GOSUB`/`RETURN`, `ECHOS`, `ECHOERR`, `ECHOSERR`, `FSEARCH`, `TEE`, `Y`, and more.
* **Paired `SET` / `UNSET` Coloring:** Aligns `UNSET`, `UNALIAS`, `UNFUNCTION`, `SETLOCAL`, `ENDLOCAL`, and `SETDOS` with `bat-mode`'s `SET` highlighting.
* **TCC Variable & Function Support:** Accurately highlights variable functions (`%@EVAL[...]`), internal variables (`%_CWD`), special batch parameters (`%#`, `%$`, `%*`, `%0`–`%9`), explicit bracketed variables (`%[...]`), and standard `%VAR%` variables—without `bat-mode`'s greedy `%...%` cross-line bleeding.
* **Backtick Support:** Highlights backtick command substitutions and literal strings (`` `...` ``).
* **Comment & `TEXT` Block Protection:**
  * Lines starting with `::` are strictly protected as comments so keywords or variables inside them are never miscolored.
  * `TEXT ... ENDTEXT` blocks render cleanly without miscoloring plain output text as TCC commands.
  * File extensions like `.cmd` in filenames (`foo.cmd`) are prevented from falsely highlighting as the `cmd` utility.
* **Automatic Block Indentation:** Indents `IFF`, `DO`, `SWITCH`, and `TEXT` blocks automatically (`tcc-indent-offset`, defaulting to `2` spaces).
* **Imenu Integration:** Quickly jump between `:label` and `GOSUB` targets via `M-x imenu`.

## Installation

### Manual Installation
1. Download `tcc-mode.el` and place it in a directory on your Emacs `load-path` (e.g., `~/.emacs.d/lisp/`).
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
;; Set indentation width (default is 2)
(setq tcc-indent-offset 4)
```

If you only want `tcc-mode` to handle `.btm` files and leave `.bat`/`.cmd` files in standard `bat-mode`:

```elisp
(setq auto-mode-alist
      (delete '("\\.\\(btm\\|bat\\|cmd\\)\\'" . tcc-mode) auto-mode-alist))
(add-to-list 'auto-mode-alist '("\\.btm\\'" . tcc-mode))
```

## Testing

Open the Take Command batch file `test-syntax.btm` in Emacs to visually verify syntax highlighting, bracket matching, comment protection, `TEXT...ENDTEXT` blocks, indentation (`C-x h` then `C-M-\`), and Imenu (`M-x imenu`).

## License

This project is licensed under the GNU General Public License v3.0 (GPL-3.0). Co-authored with Google Gemini.
