;;; tools-apps.el --- Deferred Emacs applications -*- lexical-binding: t; -*-

;;; Commentary:

;; Optional, on-demand applications that never slow startup:
;;   - Magit   (`SPC g ...', `C-x g')
;;   - Ghostel (`SPC A t')
;;   - Pilish  (`SPC A p', `SPC A P')
;;   - Appine  (`SPC A a/u/o', macOS only)

;;; Code:

(declare-function difftastic-bindings-mode "difftastic-bindings")
(declare-function evil-collection-magit-setup "evil-collection-magit")
(declare-function evil-collection-require "evil-collection")
(declare-function evil-define-key* "evil-core")
(declare-function ghostel-copy-mode "ghostel" (&optional arg))
(declare-function ghostel-send-C-backslash "ghostel" ())
(declare-function ghostel-send-C-z "ghostel" ())
(declare-function ghostel-yank "ghostel" ())
(declare-function my/leader-def "editor-keys")
(declare-function pilish--setup-session "pilish" (dir &optional session))
(declare-function pilish--show-session-buffers "pilish" (chat-buf input-buf))
(defvar evil-emacs-state-modes)
(defvar ghostel-mode-map)

;;; Magit ------------------------------------------------------------------

(use-package magit
  :ensure t
  :defer t
  :bind ("C-x g" . magit-status)
  :custom
  (magit-display-buffer-function
   #'magit-display-buffer-same-window-except-diff-v1)
  :config
  (with-eval-after-load 'evil-collection
    (evil-collection-require 'magit)
    (evil-collection-magit-setup)))

(use-package difftastic
  :ensure t
  :defer t
  :init
  (with-eval-after-load 'magit
    (when (executable-find "difft")
      (require 'difftastic-bindings)
      (difftastic-bindings-mode 1))))

(dolist (spec
         '(("g g" magit-status            "Git status")
           ("g s" magit-status            "Git status")
           ("g d" magit-diff-working-tree "Working tree diff")
           ("g D" difftastic-magit-diff   "AST diff (difftastic)")
           ("g b" magit-blame             "Blame")
           ("g f" magit-log-buffer-file   "File history")
           ("g l" magit-log-current       "Repo history")))
  (apply #'my/leader-def spec))

;;; Ghostel (libghostty-vt terminal) ---------------------------------------

(defun my/ghostel-copy ()
  "Copy region to clipboard, or enter `ghostel-copy-mode' when none."
  (interactive)
  (if (use-region-p)
      (kill-ring-save (region-beginning) (region-end))
    (ghostel-copy-mode)))

(use-package ghostel
  :ensure t
  :defer t
  :init
  (setq ghostel-keymap-exceptions '("C-x" "M-x" "C-g"))
  (with-eval-after-load 'evil
    (add-to-list 'evil-emacs-state-modes 'ghostel-mode))
  :config
  (define-key ghostel-mode-map (kbd "C-\\") #'ghostel-send-C-backslash)
  (define-key ghostel-mode-map (kbd "s-v")  #'ghostel-yank)
  (define-key ghostel-mode-map (kbd "s-c")  #'my/ghostel-copy)
  (with-eval-after-load 'evil
    (evil-define-key* 'emacs ghostel-mode-map
      (kbd "C-z") #'ghostel-send-C-z)))

(my/leader-def "A t" #'ghostel "Terminal (ghostel)")

;;; Pilish (Pi coding agent frontend) --------------------------------------

(defun my/pilish-in (dir &optional session)
  "Start a pi conversation whose working directory is DIR."
  (interactive
   (list (read-directory-name "Pi working directory: " nil nil t)
         (when current-prefix-arg
           (read-string "Session name: "))))
  (require 'pilish)
  (let* ((default-directory (file-name-as-directory (expand-file-name dir)))
         (chat-buf (pilish--setup-session default-directory session))
         (input-buf (buffer-local-value 'pilish--input-buffer chat-buf)))
    (pilish--show-session-buffers chat-buf input-buf)))

(use-package pilish
  :ensure t
  :defer t)

(my/leader-def "A p" #'pilish       "Pi session in this project")
(my/leader-def "A P" #'my/pilish-in "Pi session in chosen directory")

;;; Appine (macOS native WebKit / PDFKit views) ----------------------------

(use-package appine
  :if (eq system-type 'darwin)
  :vc (:url "https://github.com/chaoswork/appine" :rev :newest)
  :no-require t
  :defer t
  :custom
  (appine-use-for-org-links nil))

(when (eq system-type 'darwin)
  (my/leader-def "A a" #'appine           "Appine (Browser / PDF)")
  (my/leader-def "A u" #'appine-open-url  "Open URL in Appine")
  (my/leader-def "A o" #'appine-open-file "Open file in Appine"))

(provide 'tools-apps)

;;; tools-apps.el ends here
