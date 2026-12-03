;;; lang-prose.el --- Shared prose layout for Markdown and Org -*- lexical-binding: t; -*-

;;; Commentary:

;; Shared typography and centered reading layout for writing modes
;; (`lang-markdown.el' and `lang-org.el'):
;;   - `olivetti-mode' centered column (plain margins, no fancy fringe churn)
;;   - `visual-line-mode' + `word-wrap-by-category' (Chinese by char, English by word)
;;   - Balanced heading height helper (`my/prose-apply-heading-scales')

;;; Code:

(declare-function evil-define-minor-mode-key "evil-core")
(declare-function evil-insert-state-p "evil-states")
(declare-function iscroll-mode "iscroll")
(declare-function iscroll-next-line "iscroll")
(declare-function iscroll-previous-line "iscroll")
(declare-function my/leader-def "editor-keys")
(declare-function olivetti-mode "olivetti")
(declare-function pretty-tables-redraw "pretty-tables")
(defvar pretty-tables-borders)
(defvar pretty-tables-reveal)
(defvar pretty-tables-width)

(defconst my/prose-heading-heights '(1.35 1.25 1.15 1.08 1.0 1.0)
  "Balanced relative heights for levels 1..6 across Org and Markdown.")

(defun my/prose-apply-heading-scales (prefix)
  "Apply `my/prose-heading-heights' to faces named PREFIX1..PREFIX6."
  (let ((level 0))
    (dolist (height my/prose-heading-heights)
      (setq level (1+ level))
      (set-face-attribute (intern (format "%s%d" prefix level))
                          nil :height height))))

(defun my/prose--redraw-tables ()
  "Redraw `pretty-tables' after window margins change (e.g. `olivetti-mode')."
  (when (fboundp 'pretty-tables-redraw)
    (pretty-tables-redraw)))

(use-package olivetti
  :ensure t
  :defer t
  :custom
  (olivetti-body-width 116)
  (olivetti-margin-width 6)
  (olivetti-style nil)
  :config
  (add-hook 'olivetti-mode-hook #'my/prose--redraw-tables))

;; Aligned, cell-wrapped tables with continuous borders for Org & Markdown.
(use-package pretty-tables
  :vc (:url "https://github.com/alberti42/pretty-tables.el"
       :rev :newest
       :main-file "pretty-tables.el")
  :defer t
  :init
  (setq pretty-tables-borders 'lines
        pretty-tables-width 108)
  (with-eval-after-load 'evil
    (setq pretty-tables-reveal #'evil-insert-state-p)))

;; Smooth line-height pixel scrolling over tall inline images in Org/Markdown.
(use-package iscroll
  :ensure t
  :defer t
  :config
  (with-eval-after-load 'evil
    (evil-define-minor-mode-key '(normal motion) 'iscroll-mode
      (kbd "j") #'iscroll-next-line
      (kbd "k") #'iscroll-previous-line)))

(defun my/prose-layout ()
  "Apply the shared Org/Markdown centered writing layout in this buffer."
  (olivetti-mode 1)
  (iscroll-mode 1)
  (display-line-numbers-mode -1))

(defun my/prose-text-setup ()
  "Enable soft wrapping in text buffers (Org wraps via `org-indent')."
  (visual-line-mode 1)
  (unless (derived-mode-p 'org-mode)
    (visual-wrap-prefix-mode 1)))

(add-hook 'text-mode-hook #'my/prose-text-setup)

(my/leader-def "u z" #'olivetti-mode "Toggle centered writing")

(provide 'lang-prose)

;;; lang-prose.el ends here
