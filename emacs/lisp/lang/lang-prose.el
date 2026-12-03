;;; lang-prose.el --- Shared prose layout for Markdown and Org -*- lexical-binding: t; -*-

;;; Commentary:

;; Shared typography and centered reading layout for writing modes
;; (`lang-markdown.el' and `lang-org.el'):
;;   - `olivetti-mode' centered column (plain margins, no fancy fringe churn)
;;   - `visual-line-mode' + `word-wrap-by-category' (Chinese by char, English by word)
;;   - Balanced heading height helper (`my/prose-apply-heading-scales')

;;; Code:

(declare-function my/leader-def "editor-keys")
(declare-function olivetti-mode "olivetti")

(defconst my/prose-heading-heights '(1.35 1.25 1.15 1.08 1.0 1.0)
  "Balanced relative heights for levels 1..6 across Org and Markdown.")

(defun my/prose-apply-heading-scales (prefix)
  "Apply `my/prose-heading-heights' to faces named PREFIX1..PREFIX6."
  (let ((level 0))
    (dolist (height my/prose-heading-heights)
      (setq level (1+ level))
      (set-face-attribute (intern (format "%s%d" prefix level))
                          nil :height height))))

(use-package olivetti
  :ensure t
  :defer t
  :custom
  (olivetti-body-width 96)
  (olivetti-margin-width 6)
  (olivetti-style nil))

(defun my/prose-layout ()
  "Apply the shared Org/Markdown centered writing layout in this buffer."
  (olivetti-mode 1)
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
