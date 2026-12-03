;;; editor-evil.el --- Vim modal editing (Evil and companions) -*- lexical-binding: t; -*-

;;; Commentary:

;; Vim-only modal editing layer: Evil, evil-collection, surround/matchit,
;; unified folding (kirigami), on-screen jumps (avy), jump flash (nav-flash),
;; built-in `gc'/`gcc' comment operator, and Vim lookup/navigation helpers.

;;; Code:

(eval-when-compile
  (defvar evil-want-keybinding)
  (let ((evil-want-keybinding nil))
    (require 'evil nil t)))

(declare-function evil-define-key* "evil-core")
(declare-function evil-define-minor-mode-key "evil-core")
(declare-function evil-get-command-property "evil-common")
(declare-function evil-global-set-key "evil")
(declare-function evil-has-command-property-p "evil-common")
(declare-function evil-jump-backward "evil-jumps")
(declare-function evil-jump-forward "evil-jumps")
(declare-function evil-mode "evil")
(declare-function evil-next-visual-line "evil-commands")
(declare-function evil-operator-range "evil-macros")
(declare-function evil-previous-visual-line "evil-commands")
(declare-function evil-set-command-properties "evil-common")
(declare-function evil-visual-rotate "evil-states")
(declare-function evil-visual-state-p "evil-states")
(declare-function evil-collection-init "evil-collection")
(declare-function grep-change-to-grep-edit-mode "grep")
(declare-function kirigami-global-mode "kirigami")
(declare-function my/evil-comment "editor-evil")
(declare-function xref-change-to-xref-edit-mode "xref")
(defvar evil-normal-state-map)
(defvar evil-visual-state-map)
(defvar vundo-glyph-alist)
(defvar vundo-unicode-symbols)

;; Work around Evil 1.15.0 reading unbound `evil-mode-buffers' in post-command.
(defvar evil-mode-buffers nil)

;;; Lookup and Vim key helpers ---------------------------------------------

(defun my/evil-goto-definition-xref (string _position)
  "Try xref definition lookup for STRING before falling back to imenu/search."
  (when (fboundp 'xref-find-definitions)
    (condition-case nil
        (progn (xref-find-definitions string) t)
      (user-error nil))))

(defun my/lookup-documentation ()
  "Show documentation for the symbol at point (Vim `K')."
  (interactive)
  (let* ((name (thing-at-point 'symbol t))
         (symbol (and name (intern-soft name))))
    (cond
     ((and symbol (or (fboundp symbol) (boundp symbol) (facep symbol)))
      (describe-symbol symbol))
     ((and (fboundp 'eldoc-doc-buffer)
           (progn (ignore-errors (eldoc-print-current-symbol-info)) t)
           (ignore-errors (eldoc-doc-buffer)))
      nil)
     (name (message "No documentation for %s" name))
     (t (user-error "No symbol at point")))))

(defun my/evil--setup-normal-keys ()
  "Install additive Vim normal/visual keys once Evil is loaded."
  (setq evil-lookup-func #'my/lookup-documentation
        evil-goto-definition-functions
        '(my/evil-goto-definition-xref
          evil-goto-definition-imenu
          evil-goto-definition-search))
  (dolist (entry '(("[ b" . previous-buffer)
                   ("] b" . next-buffer)
                   ("[ d" . flymake-goto-prev-error)
                   ("] d" . flymake-goto-next-error)
                   ("[ q" . previous-error)
                   ("] q" . next-error)
                   ("gD"  . xref-find-definitions)
                   ("g r" . xref-find-references)
                   ("zo"  . kirigami-open-fold)
                   ("zO"  . kirigami-open-fold-rec)
                   ("zc"  . kirigami-close-fold)
                   ("za"  . kirigami-toggle-fold)
                   ("zr"  . kirigami-open-folds)
                   ("zm"  . kirigami-close-folds)
                   ("gc"  . my/evil-comment)))
    (define-key evil-normal-state-map (kbd (car entry)) (cdr entry)))
  (define-key evil-visual-state-map (kbd "gc") #'my/evil-comment)
  (dolist (state '(normal insert visual))
    (evil-global-set-key state (kbd "C-s") #'save-buffer))
  ;; Mouse side buttons navigate Evil jump history (like browser/IDE back/forward).
  (keymap-global-set "<mouse-8>" #'evil-jump-backward)
  (keymap-global-set "<mouse-9>" #'evil-jump-forward)
  ;; Emacs 31 built-in writable *grep* / *xref* result buffers (`e').
  (with-eval-after-load 'grep
    (defvar grep-mode-map)
    (evil-define-key* 'normal grep-mode-map (kbd "e") #'grep-change-to-grep-edit-mode))
  (with-eval-after-load 'xref
    (defvar xref--xref-buffer-mode-map)
    (evil-define-key* 'normal xref--xref-buffer-mode-map (kbd "e") #'xref-change-to-xref-edit-mode)))

;;; Evil core --------------------------------------------------------------

(use-package evil
  :ensure t
  :defer t
  :init
  (setq evil-want-integration t
        evil-want-keybinding nil
        evil-want-C-u-scroll nil
        evil-want-C-i-jump nil
        evil-want-Y-yank-to-eol nil
        evil-respect-visual-line-mode t)
  :config
  (setq evil-undo-system 'undo-redo
        evil-want-fine-undo t
        evil-split-window-below t
        evil-vsplit-window-right t
        evil-shift-width 4
        evil-cross-lines t
        evil-ex-search-vim-style-regexp t
        evil-normal-state-cursor '(box)
        evil-insert-state-cursor '(bar)
        evil-visual-state-cursor '(box))
  (evil-define-minor-mode-key 'motion 'visual-line-mode
    (kbd "C-n") #'evil-next-visual-line
    (kbd "C-p") #'evil-previous-visual-line)
  (evil-define-operator my/evil-comment (beg end)
    "Toggle comments on BEG..END (Vim `gc' / `gcc')."
    :move-point nil
    (interactive "<r>")
    (comment-or-uncomment-region beg end))
  (my/evil--setup-normal-keys))

(use-package evil-collection
  :ensure t
  :after evil
  :init
  (setq evil-collection-mode-list
        '(dired wdired help ibuffer occur grep compile xref
                org org-agenda markdown-mode imenu-list))
  :config
  (evil-collection-init))

;;; Companions -------------------------------------------------------------

(use-package evil-surround :ensure t :defer t)
(use-package evil-matchit  :ensure t :defer t)

(use-package nav-flash
  :ensure t
  :defer t
  :init
  (dolist (hook '(consult-after-jump-hook xref-after-jump-hook))
    (add-hook hook #'nav-flash-show)))

(use-package avy
  :ensure t
  :defer t
  :custom
  (avy-all-windows nil)
  (avy-case-fold-search t))

(use-package kirigami
  :ensure t
  :defer t
  :custom
  (kirigami-show-menu-bar nil)
  (kirigami-show-context-menu nil))

(use-package expreg
  :ensure t
  :defer t
  :bind (("C-=" . expreg-expand)
         ("C--" . expreg-contract)))

(use-package vundo
  :ensure t
  :defer t
  :bind (("C-x u" . vundo))
  :config
  (setq vundo-glyph-alist vundo-unicode-symbols))

;;; Activation -------------------------------------------------------------

(defun my/editor-evil-activate ()
  "Enable Evil and Vim keys before the first keystroke."
  (require 'evil)
  (evil-mode 1))

(defun my/editor-evil-activate-companions ()
  "Enable Evil companion modes and kirigami folding on idle."
  (require 'kirigami)
  (kirigami-global-mode 1)
  (dolist (mode '(global-evil-surround-mode
                  global-evil-matchit-mode))
    (when (fboundp mode)
      (funcall mode 1))))

(provide 'editor-evil)

;;; editor-evil.el ends here
