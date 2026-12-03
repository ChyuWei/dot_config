;;; lang-markdown.el --- Markdown reading and writing -*- lexical-binding: t; -*-

;;; Commentary:

;; Self-contained Markdown domain module:
;;   - `gfm-mode' (from `markdown-mode') + `edit-indirect' (`C-c ''`)
;;   - Typography aligned with `lang-prose.el'
;;   - One-key source/rendered toggle (`SPC m h')
;;   - Mode-local `SPC m' writing bindings (inherited by `gfm-mode')

;;; Code:

(declare-function evil-define-key* "evil-core")
(declare-function markdown-demote "markdown-mode")
(declare-function markdown-follow-thing-at-point "markdown-mode")
(declare-function markdown-move-down "markdown-mode")
(declare-function markdown-move-up "markdown-mode")
(declare-function markdown-promote "markdown-mode")
(declare-function markdown-toggle-inline-images "markdown-mode")
(declare-function markdown-toggle-markup-hiding "markdown-mode")
(declare-function markdown-toggle-url-hiding "markdown-mode")
(declare-function my/local-leader-def "editor-keys")
(declare-function my/prose-apply-heading-scales "lang-prose")
(declare-function my/prose-layout "lang-prose")
(declare-function pretty-tables-disable "pretty-tables")
(declare-function pretty-tables-enable "pretty-tables")
(declare-function pretty-tables-for-markdown--draw-delimiter "pretty-tables-for-markdown")
(declare-function pretty-tables-for-markdown--tables "pretty-tables-for-markdown")
(declare-function pretty-tables-redraw "pretty-tables")
(defvar markdown-hide-markup)
(defvar markdown-hide-urls)

;;; Interactive commands ---------------------------------------------------

(defun my/markdown-toggle-markup ()
  "Toggle Markdown markup and URL hiding together (source <-> rendered view)."
  (interactive)
  (if (derived-mode-p 'markdown-mode)
      (let ((hide (not (or markdown-hide-markup markdown-hide-urls))))
        (markdown-toggle-markup-hiding (if hide 1 -1))
        (markdown-toggle-url-hiding (if hide 1 -1))
        (when (fboundp 'pretty-tables-redraw)
          (pretty-tables-redraw))
        (message "Markdown %s view" (if hide "rendered" "source")))
    (user-error "Not a Markdown buffer")))

(defun my/markdown-toggle-images ()
  "Toggle inline image display in the current Markdown buffer."
  (interactive)
  (if (derived-mode-p 'markdown-mode)
      (markdown-toggle-inline-images)
    (user-error "Not a Markdown buffer")))

;;; Pretty tables adaptor for `gfm-mode' / `markdown-mode' -----------------

(define-minor-mode my/markdown-pretty-tables-mode
  "Display GFM/Markdown pipe tables with `pretty-tables' aligned wrapping."
  :lighter nil
  (if my/markdown-pretty-tables-mode
      (if (and (fboundp 'treesit-available-p)
               (treesit-available-p)
               (treesit-language-available-p 'markdown)
               (require 'pretty-tables-for-markdown nil t))
          (progn
            (unless (treesit-parser-list nil 'markdown)
              (treesit-parser-create 'markdown))
            (pretty-tables-enable
             :tables #'pretty-tables-for-markdown--tables
             :separator #'pretty-tables-for-markdown--draw-delimiter
             :line-break "<br[ \t]*/?>"
             :face 'markdown-table-face
             :follow (lambda () (markdown-follow-thing-at-point nil))))
        (setq my/markdown-pretty-tables-mode nil))
    (when (fboundp 'pretty-tables-disable)
      (pretty-tables-disable))))

;;; Buffer setup -----------------------------------------------------------

(defun my/markdown-mode-setup ()
  "Configure prose layout, pretty tables, and delimiter pairing for Markdown."
  (my/prose-layout)
  (my/markdown-pretty-tables-mode 1)
  (electric-pair-local-mode 1))

;;; Packages ---------------------------------------------------------------

(use-package edit-indirect
  :ensure t
  :defer t)

(use-package markdown-mode
  :ensure t
  :mode (("\\.md\\'" . gfm-mode)
         ("\\.markdown\\'" . gfm-mode)
         ("\\.mdown\\'" . gfm-mode))
  :hook (markdown-mode . my/markdown-mode-setup)
  :config
  (setopt markdown-fontify-code-blocks-natively t
          markdown-enable-math t
          markdown-enable-wiki-links t
          markdown-italic-underscore t
          markdown-asymmetric-header t
          markdown-hide-urls t
          markdown-hide-markup nil
          markdown-max-image-size '(800 . 600)
          markdown-list-indent-width 2
          markdown-indent-on-enter 'indent-and-new-item
          markdown-gfm-use-electric-backquote nil)
  (dolist (pair '(("rust" . rust-ts-mode)
                  ("python" . python-ts-mode)
                  ("elixir" . elixir-ts-mode)
                  ("toml" . toml-ts-mode)))
    (add-to-list 'markdown-code-lang-modes pair))
  ;; Typography unified with theme outline faces (no cross-module Org dependency).
  (my/prose-apply-heading-scales "markdown-header-face-")
  (dotimes (i 6)
    (set-face-attribute (intern (format "markdown-header-face-%d" (1+ i))) nil
                        :inherit (intern (format "outline-%d" (1+ i)))
                        :weight 'semibold))
  (set-face-attribute 'markdown-blockquote-face nil :inherit 'font-lock-doc-face)
  (set-face-attribute 'markdown-code-face nil :inherit 'fixed-pitch)
  (set-face-attribute 'markdown-pre-face nil :inherit 'fixed-pitch)
  (set-face-attribute 'markdown-inline-code-face nil :inherit '(fixed-pitch shadow))
  (set-face-attribute 'markdown-table-face nil :inherit 'fixed-pitch)
  ;; Structural editing keys matching Org conventions.
  (with-eval-after-load 'evil
    (evil-define-key* '(normal insert) markdown-mode-map
      (kbd "M-h") #'markdown-promote
      (kbd "M-l") #'markdown-demote
      (kbd "M-j") #'markdown-move-down
      (kbd "M-k") #'markdown-move-up)))

;;; Keybindings (polymorphic `SPC m') --------------------------------------

(my/local-leader-def
 'markdown-mode
 '("h" my/markdown-toggle-markup     "Toggle source / rendered")
 '("i" my/markdown-toggle-images     "Toggle inline images")
 '("p" my/paste-image                "Paste clipboard image")
 '("l" markdown-insert-link          "Insert link"          "markdown-mode")
 '("c" markdown-insert-gfm-code-block "Insert code block"   "markdown-mode")
 '("x" markdown-toggle-gfm-checkbox  "Toggle checkbox"      "markdown-mode")
 '("t" markdown-table-align          "Align table"          "markdown-mode")
 '("e" markdown-edit-code-block      "Edit code block"      "markdown-mode")
 '("o" markdown-follow-thing-at-point "Follow link"         "markdown-mode"))

(provide 'lang-markdown)

;;; lang-markdown.el ends here
