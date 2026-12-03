;;; core-defaults.el --- Core built-in editing and session defaults -*- lexical-binding: t; -*-

;;; Commentary:

;; Pure Emacs built-in behavior: backups, sessions, typing, scrolling, mouse,
;; search, line numbers, and persistent *scratch*.  Domain-specific features
;; live in ui/, editor/, lang/, and tools/.

;;; Code:

(defvar pixel-scroll-precision-large-scroll-height)
(defvar pixel-scroll-precision-use-momentum)
(declare-function ansi-color-compilation-filter "ansi-color")
(declare-function ediff-setup-windows-plain "ediff-wind")
(declare-function no-littering-expand-var-file-name "no-littering")
(declare-function persistent-scratch-mode "persistent-scratch")
(declare-function persistent-scratch-setup-default "persistent-scratch")
(declare-function consult-fd "consult")
(declare-function consult-ripgrep "consult")
(defvar compilation-scroll-output)
(defvar context-menu-functions)
(defvar ediff-split-window-function)
(defvar ediff-window-setup-function)
(defvar mouse-wheel-flip-direction)
(defvar mouse-wheel-scroll-amount)
(defvar mouse-wheel-tilt-scroll)

;;; Files, backups and history ---------------------------------------------

(setq backup-by-copying t
      version-control t
      delete-old-versions t
      kept-new-versions 5
      kept-old-versions 2
      create-lockfiles nil
      require-final-newline t
      vc-follow-symlinks t
      large-file-warning-threshold (* 50 1024 1024)
      recentf-max-saved-items 200
      recentf-max-menu-items 25
      history-length 1000
      history-delete-duplicates t
      savehist-additional-variables '(search-ring regexp-search-ring kill-ring)
      global-auto-revert-non-file-buffers t
      use-file-dialog nil
      use-dialog-box nil
      uniquify-buffer-name-style 'forward)

;;; Typing, scrolling, mouse and search ------------------------------------

(setq-default indent-tabs-mode nil
              tab-width 4
              tab-always-indent 'complete
              fill-column 80
              sentence-end-double-space nil
              scroll-margin 0
              echo-keystrokes 0.02
              line-move-visual t
              word-wrap-by-category t
              line-spacing '(0.125 . 0.125)
              xref-search-program 'ripgrep)

(setq use-short-answers t
      enable-recursive-minibuffers t
      read-extended-command-predicate #'command-completion-default-include-p
      completion-ignore-case t
      read-file-name-completion-ignore-case t
      read-buffer-completion-ignore-case t
      select-enable-clipboard t
      save-interprogram-paste-before-kill t
      mouse-yank-at-point t
      kill-do-not-save-duplicates t
      minibuffer-prompt-properties
      '(read-only t cursor-intangible t face minibuffer-prompt)
      scroll-conservatively 101
      scroll-preserve-screen-position t
      auto-window-vscroll nil
      mouse-wheel-scroll-amount
      '(2 ((shift) . hscroll) ((meta) . nil) ((control) . text-scale))
      mouse-wheel-tilt-scroll t
      mouse-wheel-flip-direction t
      mouse-drag-and-drop-region t
      mouse-drag-and-drop-region-cross-program t
      isearch-wrap-pause 'no
      isearch-repeat-on-direction-change t
      isearch-allow-scroll t
      isearch-lazy-count t
      ring-bell-function #'ignore
      window-combination-resize t
      visual-line-fringe-indicators nil
      display-line-numbers-type t
      display-line-numbers-width 3
      display-line-numbers-grow-only t
      ;; Compilation & Ediff ergonomics.
      compilation-scroll-output 'first-error
      ediff-window-setup-function #'ediff-setup-windows-plain
      ediff-split-window-function #'split-window-horizontally)

(with-eval-after-load 'compile
  (require 'ansi-color)
  (add-hook 'compilation-filter-hook #'ansi-color-compilation-filter))

(add-hook 'minibuffer-setup-hook #'cursor-intangible-mode)

;; Strip text properties from `kill-ring' before `savehist' writes to disk so
;; var/savehist.el stays compact and fast to load.
(add-hook 'savehist-save-hook
          (lambda ()
            (setq kill-ring
                  (delq nil
                        (mapcar (lambda (entry)
                                  (when (stringp entry)
                                    (substring-no-properties entry)))
                                kill-ring)))))

;;; General file & buffer helper commands ----------------------------------

(defun my/open-init-file ()
  "Open this Emacs configuration's entry point."
  (interactive)
  (find-file (expand-file-name "init.el" user-emacs-directory)))

(defun my/find-project-file ()
  "Find a project file, falling back to `consult-fd' in current directory."
  (interactive)
  (if (project-current)
      (project-find-file)
    (consult-fd default-directory)))

(defun my/new-file ()
  "Create a new unnamed buffer."
  (interactive)
  (switch-to-buffer (generate-new-buffer "untitled")))

(defun my/switch-other-buffer ()
  "Switch to the previously used buffer."
  (interactive)
  (switch-to-buffer (other-buffer (current-buffer) t)))

(defun my/grep-directory ()
  "Search the current directory rather than the project root."
  (interactive)
  (consult-ripgrep default-directory))

;;; Persistent scratch -----------------------------------------------------

(use-package persistent-scratch
  :ensure t
  :defer t)

;;; Activation -------------------------------------------------------------

(defun my/core-defaults-activate-display ()
  "Enable global line numbers (prose & dired modes turn them off locally)."
  (global-display-line-numbers-mode 1))

(defun my/core-defaults-activate-files ()
  "Enable recentf and save-place before command-line files are visited."
  (require 'recentf)
  (defvar recentf-exclude)
  (dolist (dir '("elpa" "var" "etc"))
    (add-to-list 'recentf-exclude
                 (concat "\\`"
                         (regexp-quote
                          (expand-file-name dir user-emacs-directory)))))
  (let ((inhibit-message t))
    (recentf-mode 1))
  (save-place-mode 1))

(defun my/core-defaults-activate-scratch ()
  "Restore `*scratch*' and enable `persistent-scratch-mode' in one step."
  (unless noninteractive
    (require 'persistent-scratch)
    (let ((file (no-littering-expand-var-file-name "persistent-scratch")))
      (setq persistent-scratch-save-file file)
      (unless (file-exists-p file)
        (with-temp-file file (insert "nil\n"))
        (set-file-modes file #o600))
      (when-let* ((buf (get-buffer "*scratch*")))
        (with-current-buffer buf
          (when (bound-and-true-p indent-bars-mode)
            (indent-bars-mode -1))))
      (let ((prog-mode-hook nil))
        (persistent-scratch-setup-default))
      (when (get-buffer "*scratch*")
        (with-current-buffer "*scratch*"
          (persistent-scratch-mode 1))))))

(defun my/context-menu-ide (menu click)
  "Add IDE navigation and Embark actions to the right-click context MENU."
  (define-key-after menu [my-ide-sep] menu-bar-separator)
  (when (fboundp 'xref-find-definitions)
    (define-key-after menu [my-goto-def]
      `(menu-item "Go to Definition"
                  ,(lambda ()
                     (interactive)
                     (mouse-set-point click)
                     (call-interactively #'xref-find-definitions)))))
  (when (fboundp 'xref-find-references)
    (define-key-after menu [my-find-refs]
      `(menu-item "Find References"
                  ,(lambda ()
                     (interactive)
                     (mouse-set-point click)
                     (call-interactively #'xref-find-references)))))
  (when (fboundp 'embark-act)
    (define-key-after menu [my-embark-act]
      `(menu-item "Embark Act…"
                  ,(lambda ()
                     (interactive)
                     (mouse-set-point click)
                     (call-interactively #'embark-act)))))
  menu)

(defun my/core-defaults-activate-editing ()
  "Enable global modes that affect the very first keystrokes and scrolling."
  (delete-selection-mode 1)
  ;; Prevent accidental scroll-wheel paste and trackpad pinch zoom.
  (keymap-global-set "<mouse-2>" #'ignore)
  (keymap-global-set "<pinch>" #'ignore)
  (setq pixel-scroll-precision-large-scroll-height 40.0
        pixel-scroll-precision-use-momentum nil)
  (pixel-scroll-precision-mode 1)
  (blink-cursor-mode -1))

(defun my/core-defaults-activate-session ()
  "Enable disk/session and secondary convenience modes on idle."
  (savehist-mode 1)
  (global-auto-revert-mode 1)
  (winner-mode 1)
  (context-menu-mode 1)
  (add-hook 'context-menu-functions #'my/context-menu-ide 80)
  (repeat-mode 1)
  (global-so-long-mode 1))

(provide 'core-defaults)

;;; core-defaults.el ends here
