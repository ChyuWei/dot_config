;;; ui-appearance.el --- Fonts, theme toggle, native modeline and diff-hl -*- lexical-binding: t; -*-

;;; Commentary:

;; Visual defaults: JetBrains Mono + LXGW WenKai (2:1 CJK rescale),
;; built-in Modus deuteranopia light/dark toggle (`SPC u t'), lightweight
;; native modeline, and save-driven `diff-hl'.

;;; Code:

(declare-function diff-hl-dired-mode "diff-hl-dired")
(declare-function diff-hl-magit-post-refresh "diff-hl")
(declare-function global-diff-hl-mode "diff-hl")
(declare-function my/leader-def "editor-keys")
(declare-function my/proxy-enabled-cached-p "tools-proxy" ())
(declare-function popper-echo-mode "popper-echo")
(declare-function popper-mode "popper")
(defvar evil-state)
(defvar popper-display-control)
(defvar popper-reference-buffers)
(defvar popper-window-height)

(setq frame-title-format "%b — Emacs"
      initial-scratch-message nil)

;;; Fonts ------------------------------------------------------------------

(defvar my/fonts-configured-p nil)
(defvar my/fontsets-configured-p nil)

(defun my/setup-fontsets ()
  "Apply CJK and symbol fontsets once, after the first frame is up."
  (when (and (display-graphic-p) (not my/fontsets-configured-p))
    (setq my/fontsets-configured-p t)
    ;; Match 1 CJK glyph to 2 ASCII cells of JetBrains Mono so Org/Markdown
    ;; tables align natively without `valign-mode'.
    (setf (alist-get "LXGW WenKai Mono" face-font-rescale-alist nil nil #'equal) 1.2)
    (setf (alist-get "LXGW WenKai" face-font-rescale-alist nil nil #'equal) 1.2)
    (setf (alist-get "PingFang SC" face-font-rescale-alist nil nil #'equal) 1.2)
    (dolist (script '(han cjk-misc))
      (set-fontset-font t script (font-spec :family "LXGW WenKai Mono"))
      (set-fontset-font t script (font-spec :family "LXGW WenKai") nil 'append)
      (set-fontset-font t script (font-spec :family "PingFang SC") nil 'append))
    (dolist (entry '((symbol "Apple Symbols")
                     ((#xe000 . #xf8ff) "Symbols Nerd Font Mono")
                     (emoji "Apple Color Emoji" append)))
      (apply #'set-fontset-font t (car entry)
             (font-spec :family (cadr entry))
             (when (nth 2 entry) (list nil (nth 2 entry)))))))

(defun my/setup-fonts (&rest _)
  "Apply Latin faces immediately and defer heavier CJK/symbol fontsets."
  (when (and (display-graphic-p) (not my/fonts-configured-p))
    (dolist (face '(default fixed-pitch variable-pitch))
      (set-face-attribute face nil :family "JetBrains Mono"
                          :height (if (eq face 'default) 160 1.0)))
    (setq my/fonts-configured-p t)
    (run-with-idle-timer 0.3 nil #'my/setup-fontsets)))

;;; Theme toggle (deuteranopia warm light <-> soft dark) -------------------

(defconst my/light-theme 'modus-operandi-deuteranopia
  "Warm parchment, high-contrast deuteranopia light theme.")

(defconst my/dark-theme 'modus-vivendi-deuteranopia
  "Soft slate, high-contrast deuteranopia dark theme.")

(defun my/modeline--refresh-box ()
  "Match the subtle vertical padding box on `mode-line' to the active theme."
  (dolist (face '(mode-line mode-line-inactive))
    (when-let* ((bg (face-background face nil t)))
      (set-face-attribute face nil :box `(:line-width 5 :color ,bg)))))

(defun my/ui--refresh-org-table-face ()
  "Give `org-table' a subtle card background matching the active Modus theme."
  (when (facep 'org-table)
    (when-let* ((bg (or (face-background 'org-block nil t)
                        (face-background 'mode-line-inactive nil t))))
      (set-face-attribute 'org-table nil :inherit 'fixed-pitch :background bg))))

(defun my/toggle-theme ()
  "Toggle between warm light and soft dark deuteranopia Modus themes."
  (interactive)
  (let* ((dark-p (custom-theme-enabled-p my/light-theme))
         (target (if dark-p my/dark-theme my/light-theme)))
    (mapc #'disable-theme custom-enabled-themes)
    (load-theme target t)
    (when (and (eq system-type 'darwin) (display-graphic-p))
      (set-frame-parameter nil 'ns-appearance (if dark-p 'dark 'light)))
    (my/modeline--refresh-box)
    (my/ui--refresh-org-table-face)
    (message "Theme: %s" target)))

(my/leader-def "u t" #'my/toggle-theme "Toggle light/dark theme")

;;; Lightweight native modeline --------------------------------------------

;; Keep `nerd-icons' deferred for Dirvish sidebar icons.
(use-package nerd-icons
  :ensure t
  :defer t)

(defconst my/modeline--badge-normal  (propertize " N " 'face '(:weight bold)))
(defconst my/modeline--badge-insert  (propertize " I " 'face '(:inherit success :weight bold)))
(defconst my/modeline--badge-visual  (propertize " V " 'face '(:inherit warning :weight bold)))
(defconst my/modeline--badge-replace (propertize " R " 'face '(:inherit error :weight bold)))
(defconst my/modeline--badge-emacs   (propertize " E " 'face '(:inherit warning :weight bold)))
(defconst my/modeline--badge-motion  (propertize " M " 'face 'shadow))
(defconst my/modeline--status-ro     (propertize "RO " 'face 'shadow))
(defconst my/modeline--status-mod    (propertize "● " 'face 'warning))

(defvar-local my/modeline--vc-source nil)
(defvar-local my/modeline--vc-formatted nil)

(defun my/modeline-mode-badge ()
  "Return a compact Evil modal badge for the mode line (zero allocation)."
  (if (bound-and-true-p evil-local-mode)
      (pcase evil-state
        ('normal  my/modeline--badge-normal)
        ('insert  my/modeline--badge-insert)
        ('visual  my/modeline--badge-visual)
        ('replace my/modeline--badge-replace)
        ('emacs   my/modeline--badge-emacs)
        (_        my/modeline--badge-motion))
    ""))

(defun my/modeline-buffer-status ()
  "Return a compact modified / read-only indicator (zero allocation)."
  (cond
   (buffer-read-only    my/modeline--status-ro)
   ((buffer-modified-p) my/modeline--status-mod)
   (t "")))

(defun my/modeline-vc ()
  "Return a cached compact Git branch string, or nil."
  (when (and vc-mode (stringp vc-mode))
    (unless (eq vc-mode my/modeline--vc-source)
      (setq my/modeline--vc-source vc-mode
            my/modeline--vc-formatted
            (let ((branch (string-trim (replace-regexp-in-string "^ Git[-:@]" "" vc-mode))))
              (propertize (concat "  " branch " ") 'face 'shadow))))
    my/modeline--vc-formatted))

(defun my/modeline-setup ()
  "Install the lightweight native mode line."
  (setq-default
   mode-line-format
   '(" "
     (:eval (my/modeline-mode-badge))
     " "
     (:eval (my/modeline-buffer-status))
     (:propertize "%b" face mode-line-buffer-id)
     "  "
     (:propertize "%l:%c %p" face shadow)
     mode-line-format-right-align
     (:eval (when (and (fboundp 'my/proxy-enabled-cached-p)
                       (my/proxy-enabled-cached-p))
              " 🫡 "))
     (:eval (my/modeline-vc))
     mode-line-misc-info
     " "
     (:propertize mode-name face shadow)
     "  "))
  (my/modeline--refresh-box))

;;; Change indicators (diff-hl) --------------------------------------------

(use-package diff-hl
  :ensure t
  :defer t)

;;; Popup window management (popper) ---------------------------------------

(use-package popper
  :ensure t
  :defer t
  :bind (("C-`"   . popper-toggle)
         ("M-`"   . popper-cycle)
         ("C-M-`" . popper-toggle-type))
  :init
  (setq popper-reference-buffers
        '("\\*Messages\\*"
          "\\*Warnings\\*"
          "Output\\*$"
          "\\*Async Shell Command\\*"
          "\\*Flymake diagnostics.*\\*"
          help-mode
          compilation-mode
          occur-mode
          grep-mode
          xref--xref-buffer-mode)
        popper-window-height 0.32
        popper-display-control t))

(my/leader-def "w p" #'popper-toggle      "Toggle popup window")
(my/leader-def "w P" #'popper-cycle       "Cycle popup windows")
(my/leader-def "w t" #'popper-toggle-type "Promote / demote popup")

;;; Activation -------------------------------------------------------------

(defun my/ui-appearance-activate-display ()
  "Ensure the theme and fonts are active."
  (unless (or (custom-theme-enabled-p my/light-theme)
              (custom-theme-enabled-p my/dark-theme))
    (load-theme my/light-theme t))
  (if (display-graphic-p)
      (my/setup-fonts)
    (add-hook 'after-make-frame-functions #'my/setup-fonts)))

(defun my/ui-appearance-activate-modeline ()
  "Install the native modeline before the first paint."
  (my/modeline-setup))

(defun my/ui-appearance-activate-popper ()
  "Enable unified bottom popup management."
  (require 'popper)
  (popper-mode 1)
  (popper-echo-mode 1))

(defun my/ui-appearance-activate-diff-hl ()
  "Enable save-driven diff-hl indicators on idle (no flydiff subprocesses)."
  (require 'diff-hl)
  (global-diff-hl-mode 1)
  (add-hook 'dired-mode-hook #'diff-hl-dired-mode)
  (with-eval-after-load 'magit
    (add-hook 'magit-post-refresh-hook #'diff-hl-magit-post-refresh)))

(provide 'ui-appearance)

;;; ui-appearance.el ends here
