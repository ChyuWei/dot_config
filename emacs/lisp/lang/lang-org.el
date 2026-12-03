;;; lang-org.el --- Org reading, writing, capture, agenda and export -*- lexical-binding: t; -*-

;;; Commentary:

;; Self-contained Org domain module:
;;   - Built-in Org with CJK-friendly emphasis boundaries, capture, agenda,
;;     refile, Babel, and Markdown/GFM/Typst exporters
;;   - `org-modern', `org-modern-indent', `org-appear', `toc-org',
;;     `org-transclusion', `org-tree-slide', `org-remark'
;;   - Global `SPC n ...' note entries + mode-local `SPC m ...' actions

;;; Code:

(declare-function electric-pair-default-inhibit "elec-pair")
(declare-function evil-define-key* "evil-core")
(declare-function my/leader-def "editor-keys")
(declare-function my/local-leader-def "editor-keys")
(declare-function my/prose-apply-heading-scales "lang-prose")
(declare-function my/prose-layout "lang-prose")
(declare-function org-appear-mode "org-appear")
(declare-function org-babel-do-load-languages "org")
(declare-function org-metadown "org")
(declare-function org-metaleft "org")
(declare-function org-metaright "org")
(declare-function org-metaup "org")
(declare-function org-modern-indent-mode "org-modern-indent")
(declare-function org-modern-mode "org-modern")
(declare-function org-set-emph-re "org")
(defvar org-directory)
(defvar org-export-backends)

(setq org-directory (expand-file-name "~/org"))

;;; Org core ---------------------------------------------------------------

(use-package org
  :ensure nil
  :defer t
  :config
  (make-directory org-directory t)
  (setq
   org-startup-indented t
   org-startup-with-inline-images t
   org-image-actual-width '(800)
   org-hide-emphasis-markers t
   org-pretty-entities t
   org-ellipsis "…"
   org-hide-leading-stars t
   org-auto-align-tags nil
   org-tags-column 0
   org-agenda-tags-column 0
   org-imenu-depth 8
   org-special-ctrl-a/e t
   org-insert-heading-respect-content t
   org-M-RET-may-split-line '((default . nil))
   org-return-follows-link t
   org-cycle-separator-lines 1
   org-fold-catch-invisible-edits 'show-and-error
   org-use-sub-superscripts '{}
   ;; Source blocks
   org-src-fontify-natively t
   org-src-tab-acts-natively t
   org-src-preserve-indentation t
   org-src-content-indentation 0
   org-src-window-setup 'current-window
   ;; Agenda, refile and capture
   org-log-done 'time
   org-agenda-files (list org-directory)
   org-agenda-window-setup 'current-window
   org-refile-targets '((org-agenda-files :maxlevel . 3))
   org-refile-use-outline-path 'file
   org-outline-path-complete-in-steps nil
   org-refile-allow-creating-parent-nodes 'confirm
   org-capture-templates
   '(("t" "Task" entry
      (file+headline "~/org/inbox.org" "Tasks")
      "* TODO %?\n%U\n" :empty-lines 1)
     ("n" "Note" entry
      (file+headline "~/org/notes.org" "Notes")
      "* %?\n%U\n" :empty-lines 1)
     ("d" "Diary" entry
      (file+headline "~/org/diary.org" "Diary")
      "* %U\n%?\n" :empty-lines 1))
   ;; Babel
   org-babel-python-command "python3"
   org-plantuml-exec-mode 'plantuml
   org-confirm-babel-evaluate nil)

  (my/prose-apply-heading-scales "org-level-")

  (advice-add 'org-babel-execute-src-block :before #'my/org--load-babel-languages)
  (add-to-list 'org-src-lang-modes '("rust" . rust-ts))

  ;; Allow CJK characters directly adjacent to `*bold*', `~code~', etc.
  (setq org-emphasis-regexp-components
        '("-[:space:]('\"{[:multibyte:]"
          "-[:space:].,:!?;'\")}\\[[:multibyte:]"
          "[:space:]"
          "."
          1))
  (org-set-emph-re 'org-emphasis-regexp-components
                   org-emphasis-regexp-components)

  (with-eval-after-load 'ox
    (require 'ox-md)
    (add-to-list 'org-export-backends 'md))

  (with-eval-after-load 'evil
    (evil-define-key* '(normal insert) org-mode-map
      (kbd "M-h") #'org-metaleft
      (kbd "M-l") #'org-metaright
      (kbd "M-j") #'org-metadown
      (kbd "M-k") #'org-metaup)))

(defun my/org--load-babel-languages (&rest _)
  "Load configured Babel backends lazily on first source-block execution."
  (advice-remove 'org-babel-execute-src-block #'my/org--load-babel-languages)
  (org-babel-do-load-languages
   'org-babel-load-languages
   '((emacs-lisp . t) (shell . t) (python . t)
     (sql . t) (sqlite . t) (org . t)
     (dot . t) (plantuml . t))))

;;; Enhancements & exporters -----------------------------------------------

(use-package toc-org
  :ensure t
  :hook (org-mode . toc-org-mode))

(use-package org-transclusion
  :ensure t
  :defer t
  :bind (:map org-mode-map
              ("C-c t" . org-transclusion-add)
              ("C-c M-r" . org-transclusion-remove)))

(use-package org-tree-slide
  :ensure t
  :defer t
  :config
  (setopt org-tree-slide-skip-outline-level 0
          org-tree-slide-activate-message "Presentation started."
          org-tree-slide-deactivate-message "Presentation finished."))

(use-package org-remark
  :ensure t
  :hook ((org-mode . org-remark-mode)
         (markdown-mode . org-remark-mode))
  :bind (:map org-remark-mode-map
              ("C-c r m" . org-remark-mark)
              ("C-c r o" . org-remark-open)
              ("C-c r n" . org-remark-next)
              ("C-c r p" . org-remark-prev)
              ("C-c r d" . org-remark-remove))
  :config
  (setopt org-remark-notes-file-name
          (expand-file-name "remark.org" org-directory)))

(use-package org-modern
  :ensure t
  :defer t
  :custom
  (org-modern-fold-stars
   '(("▶" . "▼") ("▷" . "▽") ("▸" . "▾") ("▹" . "▿"))))

(use-package org-appear
  :ensure t
  :defer t
  :config
  (setopt org-appear-autoemphasis t
          org-appear-autolinks t
          org-appear-autoentities t
          org-appear-autosubmarkers t
          org-appear-delay 0.08))

(use-package ox-gfm
  :ensure t
  :after ox
  :config
  (add-to-list 'org-export-backends 'gfm))

(use-package ox-typst
  :ensure t
  :after ox
  :config
  (add-to-list 'org-export-backends 'typst))

(use-package org-modern-indent
  :ensure nil
  :vc (:url "https://github.com/jdtsmith/org-modern-indent")
  :defer t)

;;; Per-buffer setup -------------------------------------------------------

(defun my/org-setup ()
  "Enable reading/writing minor modes in Org buffers."
  (org-modern-mode 1)
  (org-appear-mode 1)
  (my/prose-layout)
  (setq-local electric-pair-inhibit-predicate
              (lambda (char)
                (or (char-equal char ?<)
                    (electric-pair-default-inhibit char))))
  (electric-pair-local-mode 1))

(add-hook 'org-mode-hook #'my/org-setup)
(add-hook 'org-mode-hook #'org-modern-indent-mode 90)

;;; Keybindings (global notes + polymorphic `SPC m') -----------------------

(my/leader-def "n a" #'org-agenda         "Open agenda")
(my/leader-def "n c" #'org-capture        "Capture note")
(my/leader-def "n l" #'org-store-link     "Store link" "ol")

(my/local-leader-def
 'org-mode
 '("t" org-todo                   "Cycle TODO"           "org")
 '("x" org-toggle-checkbox        "Toggle checkbox"      "org")
 '("p" my/paste-image             "Paste clipboard image")
 '("i" org-toggle-inline-images   "Toggle inline images" "org")
 '("l" org-insert-link            "Insert link"          "ol")
 '("e" org-export-dispatch        "Export"               "ox")
 '("'" org-edit-special           "Edit source block"    "org-src")
 '("r" org-refile                 "Refile"               "org-refile")
 '("s" org-tree-slide-mode        "Presentation slides"))

(provide 'lang-org)

;;; lang-org.el ends here
