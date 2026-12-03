;;; lang-elixir.el --- Elixir and HEEx language configuration -*- lexical-binding: t; -*-

;;; Commentary:

;; Self-contained Elixir / Phoenix module:
;;   - Tree-sitter `elixir-ts-mode' and `heex-ts-mode' registration
;;   - Expert LSP registration in `eglot-server-programs'
;;   - `mix', `exunit', `elixir-iex', and lazy Mix/ExUnit transient menu
;;   - Polymorphic `SPC m' local-leader bindings for Elixir & HEEx buffers

;;; Code:

(eval-when-compile (require 'transient nil t))

(declare-function my/local-leader-def "editor-keys")
(declare-function my/mix--transient-menu "lang-elixir")
(declare-function my/treesit-register "lang-base")
(declare-function transient--set-layout "transient")
(declare-function transient-prefix "transient")
(declare-function transient-setup "transient")
(defvar eglot-server-programs)

(my/treesit-register 'elixir-ts-mode 'heex-ts-mode)

;; Expert is the official single-binary Elixir LSP (`--stdio').
(with-eval-after-load 'eglot
  (setf (alist-get '(elixir-mode elixir-ts-mode heex-ts-mode)
                   eglot-server-programs nil nil #'equal)
        '("expert" "--stdio")))

(use-package mix
  :ensure t
  :defer t
  :hook ((elixir-mode elixir-ts-mode) . mix-minor-mode))

(use-package exunit
  :ensure t
  :defer t
  :hook ((elixir-mode elixir-ts-mode) . exunit-mode))

(use-package elixir-iex
  :ensure t
  :defer t)

;;; Mix / ExUnit / IEx commands --------------------------------------------

(defun my/mix--root ()
  "Return the nearest Mix project root, or `default-directory'."
  (or (locate-dominating-file default-directory "mix.exs")
      default-directory))

(defun my/mix--run (args)
  "Run `mix ARGS' from the Mix project root."
  (let ((default-directory (my/mix--root)))
    (compile (concat "mix " args))))

(defun my/mix--exunit (command)
  "Load ExUnit and invoke COMMAND interactively."
  (require 'exunit)
  (call-interactively command))

(defun my/mix-compile ()
  "Run `mix compile'."
  (interactive)
  (my/mix--run "compile"))

(defun my/mix-deps-get ()
  "Run `mix deps.get'."
  (interactive)
  (my/mix--run "deps.get"))

(defun my/mix-deps-update ()
  "Run `mix deps.update'."
  (interactive)
  (my/mix--run "deps.update"))

(defun my/mix-format ()
  "Run `mix format'."
  (interactive)
  (my/mix--run "format"))

(defun my/mix-clean ()
  "Run `mix clean'."
  (interactive)
  (my/mix--run "clean"))

(defun my/mix-run ()
  "Prompt for a Mix task and run it."
  (interactive)
  (my/mix--run (read-string "mix task: ")))

(defun my/mix-test-all ()
  "Run `mix test'."
  (interactive)
  (my/mix--run "test"))

(defun my/mix-exunit-verify ()
  "Run the current buffer or corresponding ExUnit test file."
  (interactive)
  (my/mix--exunit #'exunit-verify))

(defun my/mix-exunit-single ()
  "Run the ExUnit test at point."
  (interactive)
  (my/mix--exunit #'exunit-verify-single))

(defun my/mix-exunit-rerun ()
  "Re-run the last ExUnit test command."
  (interactive)
  (my/mix--exunit #'exunit-rerun))

(defun my/mix-iex ()
  "Start an IEx REPL."
  (interactive)
  (require 'elixir-iex)
  (call-interactively #'elixir-iex))

;; Define the compiled transient prefix when `transient' loads (zero startup
;; cost and no runtime `eval').
(with-eval-after-load 'transient
  (transient-define-prefix my/mix--transient-menu ()
    "Mix, ExUnit and IEx commands."
    [["Mix"
      ("c" "compile"     my/mix-compile)
      ("d" "deps.get"    my/mix-deps-get)
      ("u" "deps.update" my/mix-deps-update)
      ("f" "format"      my/mix-format)
      ("k" "clean"       my/mix-clean)
      ("r" "run task"    my/mix-run)]
     ["Test"
      ("t" "all tests"     my/mix-test-all)
      ("v" "verify file"   my/mix-exunit-verify)
      ("s" "test at point" my/mix-exunit-single)
      ("R" "re-run last"   my/mix-exunit-rerun)]
     ["REPL"
      ("i" "IEx" my/mix-iex)]]))

(defun my/mix-transient ()
  "Open the Mix, ExUnit, and IEx transient menu."
  (interactive)
  (require 'transient)
  (call-interactively #'my/mix--transient-menu))

(with-eval-after-load 'elixir-mode
  (defvar elixir-mode-map)
  (define-key elixir-mode-map (kbd "C-c m") #'my/mix-transient))

(with-eval-after-load 'elixir-ts-mode
  (defvar elixir-ts-mode-map)
  (define-key elixir-ts-mode-map (kbd "C-c m") #'my/mix-transient))

(with-eval-after-load 'heex-ts-mode
  (defvar heex-ts-mode-map)
  (define-key heex-ts-mode-map (kbd "C-c m") #'my/mix-transient))

(my/local-leader-def
 '(elixir-mode elixir-ts-mode heex-ts-mode)
 '("m" my/mix-transient     "Mix / ExUnit menu")
 '("c" my/mix-compile       "Mix compile")
 '("t" my/mix-test-all      "Mix test all")
 '("v" my/mix-exunit-verify "ExUnit verify file")
 '("s" my/mix-exunit-single "ExUnit test at point")
 '("R" my/mix-exunit-rerun  "ExUnit re-run last")
 '("r" my/mix-iex           "IEx REPL")
 '("f" my/mix-format        "Mix format"))

(provide 'lang-elixir)

;;; lang-elixir.el ends here
