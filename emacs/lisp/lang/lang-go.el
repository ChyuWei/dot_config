;;; lang-go.el --- Go language configuration -*- lexical-binding: t; -*-

;;; Commentary:

;; Self-contained Go module:
;;   - Tree-sitter `go-ts-mode' and `go-mod-ts-mode' registration
;;   - Tab-based indentation matching `gofmt' (`tab-width' 4)
;;   - Automatic `gopls' via Eglot + organize-imports on save + `gofmt' via Apheleia
;;   - Go build/test/vet/mod commands, compiled transient menu (`C-c m`),
;;     and polymorphic `SPC m' local-leader bindings

;;; Code:

(eval-when-compile (require 'transient nil t))

(declare-function eglot-code-action-organize-imports "eglot" (beg &optional end))
(declare-function eglot-managed-p "eglot")
(declare-function my/go--transient-menu "lang-go")
(declare-function my/local-leader-def "editor-keys")
(declare-function my/treesit-register "lang-base")
(declare-function transient--set-layout "transient")
(declare-function transient-prefix "transient")
(declare-function transient-setup "transient")
(defvar go-ts-mode-indent-offset)
(defvar markdown-code-lang-modes)
(defvar org-src-lang-modes)

(my/treesit-register 'go-ts-mode 'go-mod-ts-mode)

(setq go-ts-mode-indent-offset 4)

;;; Buffer setup & save hooks ----------------------------------------------

(defun my/go-organize-imports ()
  "Organize Go imports via `gopls' when Eglot is active in this buffer."
  (interactive)
  (when (and (fboundp 'eglot-managed-p) (eglot-managed-p))
    (ignore-errors
      (eglot-code-action-organize-imports (point-min) (point-max)))))

(defun my/go-mode-setup ()
  "Apply Go tab indentation and organize imports before saving."
  (setq-local indent-tabs-mode t
              tab-width 4)
  (add-hook 'before-save-hook #'my/go-organize-imports -10 t))

(add-hook 'go-ts-mode-hook #'my/go-mode-setup)

;;; Markdown / Org code-block integration ----------------------------------

(with-eval-after-load 'markdown-mode
  (add-to-list 'markdown-code-lang-modes '("go" . go-ts-mode)))

(with-eval-after-load 'org
  (add-to-list 'org-src-lang-modes '("go" . go-ts)))

;;; Go workflow commands ---------------------------------------------------

(defun my/go--module-root ()
  "Return the nearest `go.mod' directory, or `default-directory'."
  (or (locate-dominating-file default-directory "go.mod")
      default-directory))

(defun my/go--compile (args &optional in-package)
  "Run `go ARGS' via `compile' from the module root (or current dir if IN-PACKAGE)."
  (let ((default-directory (if in-package default-directory (my/go--module-root))))
    (compile (concat "go " args))))

(defun my/go-test-at-point ()
  "Run the Go test/benchmark/example enclosing point."
  (interactive)
  (save-excursion
    (end-of-line)
    (if (re-search-backward
         "^func[[:space:]]+\\(\\(?:Test\\|Benchmark\\|Example\\)[[:alnum:]_]*\\)"
         nil t)
        (let ((name (match-string-no-properties 1)))
          (if (string-prefix-p "Benchmark" name)
              (my/go--compile (format "test -v -run '^$' -bench '^%s$' ." name) t)
            (my/go--compile (format "test -v -run '^%s$' ." name) t)))
      (user-error "No Test/Benchmark/Example function found before point"))))

(defun my/go-test-pkg ()
  "Run `go test -v .' in the current package directory."
  (interactive)
  (my/go--compile "test -v ." t))

(defun my/go-test-all ()
  "Run `go test ./...' from the module root."
  (interactive)
  (my/go--compile "test ./..."))

(defun my/go-build ()
  "Run `go build ./...' from the module root."
  (interactive)
  (my/go--compile "build ./..."))

(defun my/go-run ()
  "Run `go run .' in the current package directory."
  (interactive)
  (my/go--compile "run ." t))

(defun my/go-vet ()
  "Run `go vet ./...' from the module root."
  (interactive)
  (my/go--compile "vet ./..."))

(defun my/go-mod-tidy ()
  "Run `go mod tidy' from the module root."
  (interactive)
  (my/go--compile "mod tidy"))

;; Compiled transient menu (zero startup cost, no runtime `eval').
(with-eval-after-load 'transient
  (transient-define-prefix my/go--transient-menu ()
    "Go build, test, and module commands."
    [["Test"
      ("t" "test at point" my/go-test-at-point)
      ("p" "test package"  my/go-test-pkg)
      ("T" "test all"      my/go-test-all)]
     ["Build & Check"
      ("b" "build"            my/go-build)
      ("r" "run ."            my/go-run)
      ("v" "vet"              my/go-vet)
      ("o" "organize imports" my/go-organize-imports)]
     ["Module"
      ("d" "mod tidy" my/go-mod-tidy)]]))

(defun my/go-transient ()
  "Open the Go workflow transient menu."
  (interactive)
  (require 'transient)
  (call-interactively #'my/go--transient-menu))

(with-eval-after-load 'go-ts-mode
  (defvar go-ts-mode-map)
  (defvar go-mod-ts-mode-map)
  (define-key go-ts-mode-map (kbd "C-c m") #'my/go-transient)
  (when (boundp 'go-mod-ts-mode-map)
    (define-key go-mod-ts-mode-map (kbd "C-c m") #'my/go-transient)))

;;; Keybindings (polymorphic `SPC m') --------------------------------------

(my/local-leader-def
 '(go-ts-mode go-mod-ts-mode)
 '("m" my/go-transient        "Go menu")
 '("t" my/go-test-at-point    "Test at point")
 '("p" my/go-test-pkg         "Test package")
 '("T" my/go-test-all         "Test all")
 '("b" my/go-build            "Go build")
 '("r" my/go-run              "Go run")
 '("v" my/go-vet              "Go vet")
 '("o" my/go-organize-imports "Organize imports")
 '("d" my/go-mod-tidy         "Go mod tidy"))

(provide 'lang-go)

;;; lang-go.el ends here
