;;; early-init.el --- Startup defaults for Emacs 31 -*- lexical-binding: t; -*-

;;; Commentary:

;; Prepare startup performance and the initial frame.
;; Shell paths are imported after window setup by init-env.el.
;; Packages, the named startup hooks and the remaining UI settings belong
;; to init.el and lisp/.  This file deliberately loads nothing.

;;; Code:

;;; Startup and runtime performance ---------------------------------------

;; Temporarily disable regex file-name handlers during startup so every
;; `load' / `require' skips Tramp/archive/compression regex checks.
(defvar my/default-file-name-handler-alist file-name-handler-alist)
(setq file-name-handler-alist nil)

;; Use a larger GC budget while loading, then settle into an interactive
;; budget paired with focus-out collection so GC pauses stay out of typing.
(setq gc-cons-threshold (* 128 1024 1024)
      gc-cons-percentage 0.6)

(defun my/gc-on-focus-out ()
  "Run garbage collection when all Emacs frames lose focus."
  (unless (frame-focus-state)
    (garbage-collect)))

(add-hook 'emacs-startup-hook
          (lambda ()
            (setq file-name-handler-alist
                  (delete-dups (append file-name-handler-alist
                                       my/default-file-name-handler-alist))
                  gc-cons-threshold (* 64 1024 1024)
                  gc-cons-percentage 0.1)
            (add-function :after after-focus-change-function
                          #'my/gc-on-focus-out)))

(setq read-process-output-max (* 4 1024 1024)
      ;; init-packages.el activates packages after configuring the archives.
      package-enable-at-startup nil
      native-comp-async-report-warnings-errors 'silent
      native-comp-jit-compilation t
      ;; Prefer edited source over stale bytecode.
      load-prefer-newer t
      ;; Avoid rebuilding large CJK/emoji fontsets.
      inhibit-compacting-font-caches t
      ;; Keep redisplay and scrolling snappy under rapid input (e.g. holding j/k).
      redisplay-skip-fontification-on-input t
      fast-but-imprecise-scrolling t
      jit-lock-defer-time 0
      ;; Skip bidirectional text scanning (LTR-only notes & code).
      bidi-inhibit-bpa t)

(setq-default bidi-display-reordering 'left-to-right
              bidi-paragraph-direction 'left-to-right)

;;; Initial frame ---------------------------------------------------------

(setq frame-inhibit-implied-resize t
      frame-resize-pixelwise t
      inhibit-startup-screen t)
(add-to-list 'default-frame-alist '(font . "JetBrains Mono-16"))
(add-to-list 'default-frame-alist '(width . 120))
(add-to-list 'default-frame-alist '(height . 40))
(when (eq system-type 'darwin)
  (add-to-list 'default-frame-alist '(ns-transparent-titlebar . t))
  (add-to-list 'default-frame-alist '(ns-appearance . light)))
;; `initial-frame-alist' is separate from `default-frame-alist'; use the
;; correct font from the very first frame so there is no small-to-large flash.
(add-to-list 'initial-frame-alist '(font . "JetBrains Mono-16"))

;; Keep the menu bar available while learning Emacs.
(tool-bar-mode -1)
(scroll-bar-mode -1)

;; Built-in Modus Themes (WCAG AAA >= 7:1 contrast, red-green color-vision
;; friendly deuteranopia palette) with softened, non-glaring backgrounds:
;;   - Light default: warm parchment (#f6f1e7) instead of blinding #ffffff
;;   - Dark toggle  : deep slate (#141824) instead of harsh #000000
(setq modus-themes-italic-constructs t
      modus-themes-bold-constructs t
      modus-themes-common-palette-overrides
      '((fringe unspecified)
        (border-mode-line-active unspecified)
        (border-mode-line-inactive unspecified)
        (bg-mode-line-active bg-dim))
      modus-operandi-deuteranopia-palette-overrides
      '((bg-main "#f6f1e7")
        (bg-dim "#ebe3d5")
        (bg-active "#e0d6c5")
        (bg-inactive "#efe8dc")
        (fg-main "#1e1e1e")
        (bg-prose-block-contents "#efe8dc")
        (bg-prose-block-delimiter "#e6ddce"))
      modus-vivendi-deuteranopia-palette-overrides
      '((bg-main "#141824")
        (bg-dim "#1d2233")
        (bg-active "#2a3147")
        (bg-inactive "#191e2d")
        (fg-main "#eceff4")
        (bg-prose-block-contents "#1a2030")
        (bg-prose-block-delimiter "#232a3e")))
(load-theme 'modus-operandi-deuteranopia t)

(provide 'early-init)

;;; early-init.el ends here
