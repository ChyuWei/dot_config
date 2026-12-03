;;; init.el --- Emacs 31 configuration (composition root & startup DAG) -*- lexical-binding: t; -*-

;;; Commentary:

;; Single composition root:
;;   1. Load all declarative modules across five semantic layers under lisp/:
;;        core/    hooks/DAG engine, packages, cached PATH, built-in defaults
;;        editor/  Evil, thin global/polymorphic keybindings, macOS helpers
;;        ui/      fonts/theme/modeline, completion/outline, Dired/Dirvish
;;        lang/    thin generic bases + self-contained language/writing slices
;;        tools/   deferred applications & session proxy
;;   2. Wire every startup activation function in an explicit topological DAG
;;      (`my/dag-wire'): zero-dependency nodes run first, `:after' edges
;;      enforce downstream ordering, and `M-x my/hooks-describe' prints the
;;      resolved execution plan.

;;; Code:

(let ((lisp-root (expand-file-name "lisp" user-emacs-directory)))
  (dolist (subdir '("core" "editor" "ui" "lang" "tools"))
    (add-to-list 'load-path (expand-file-name subdir lisp-root))))

;;; 1. Load declarative modules --------------------------------------------

;; Core
(require 'core-hooks)
(require 'core-packages)
(require 'core-env)
(require 'core-defaults)

;; Editor
(require 'editor-evil)
(require 'editor-keys)
(require 'editor-macos)

;; UI
(require 'ui-appearance)
(require 'ui-completion)
(require 'ui-dired)

;; Languages & writing (thin bases + self-contained vertical slices)
(require 'lang-base)
(require 'lang-prose)
(require 'lang-markdown)
(require 'lang-org)
(require 'lang-rust)
(require 'lang-go)
(require 'lang-elixir)
(require 'lang-typst)

;; Tools & applications
(require 'tools-proxy)
(require 'tools-apps)

;;; 2. Startup lifecycle DAG -----------------------------------------------

;; Stage 1: after-init (before command-line files are visited)
(my/dag-wire
 'my/after-init-hook
 '(modeline   my/ui-appearance-activate-modeline)
 '(line-nums  my/core-defaults-activate-display)
 '(treesit    my/lang-base-activate-treesit)
 '(files      my/core-defaults-activate-files)
 '(editing    my/core-defaults-activate-editing)
 '(macos-keys my/editor-macos-activate-keys))

;; Stage 2: startup (after command-line arguments are handled)
(my/dag-wire
 'my/startup-hook
 '(scratch my/core-defaults-activate-scratch))

;; Stage 3: window-ready (frame ready, before first user input)
(my/dag-wire
 'my/window-ready-hook
 '(evil        my/editor-evil-activate)
 '(display     my/ui-appearance-activate-display)
 '(popper      my/ui-appearance-activate-popper)
 '(completion  my/ui-completion-activate)
 '(env         my/core-env-activate       :after (display))
 '(dired       my/ui-dired-activate       :after (env))
 '(proxy       my/tools-proxy-activate    :after (env))
 '(eglot-retry my/eglot-retry-after-path  :after (env))
 '(keys        my/editor-keys-activate    :after (evil completion)))

;; Stage 4: idle (deferred until Emacs settles idle)
(my/dag-wire
 'my/idle-hook
 '(session    my/core-defaults-activate-session)
 '(formatting my/lang-base-activate-formatting)
 '(companions my/editor-evil-activate-companions)
 '(diff-hl    my/ui-appearance-activate-diff-hl)
 '(direnv     my/core-env-activate-direnv)
 '(cjk        my/editor-macos-activate-cjk))

(provide 'init)

;;; init.el ends here
