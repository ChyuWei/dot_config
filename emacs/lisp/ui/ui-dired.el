;;; ui-dired.el --- Dired and Dirvish file sidebar -*- lexical-binding: t; -*-

;;; Commentary:

;; File browser and sidebar:
;;   - GNU `gls' with `--group-directories-first'
;;   - Dotfiles hidden by default (`dired-omit-mode', toggle with `H')
;;   - `dirvish-side' with persistent width/session, `nerd-icons', VC state
;;   - Evil normal-state tree keys (`l'/`h'/`TAB'/`N'/`q'/`a'/`s'/`y'/`?'/click)
;;   - Owns `SPC e', `SPC E', `SPC f e', `SPC f E', `SPC f d'

;;; Code:

(declare-function dired-create-empty-file "dired")
(declare-function dired-find-file "dired")
(declare-function dired-get-filename "dired")
(declare-function dired-goto-file "dired")
(declare-function dired-hide-details-mode "dired")
(declare-function dired-omit-mode "dired-x")
(declare-function dired-up-directory "dired")
(declare-function dirvish-curr "dirvish")
(declare-function dirvish-dispatch "dirvish-extras")
(declare-function dirvish-fd "dirvish-fd")
(declare-function dirvish-narrow "dirvish-narrow")
(declare-function dirvish-override-dired-mode "dirvish")
(declare-function dirvish-pre-redisplay-h "dirvish" (window))
(declare-function dirvish-quit "dirvish")
(declare-function dirvish-quicksort "dirvish-ls")
(declare-function dirvish-side "dirvish-side")
(declare-function dirvish-side--auto-jump "dirvish-side")
(declare-function dirvish-side--session-visible-p "dirvish-side")
(declare-function dirvish-side-follow-mode "dirvish-side")
(declare-function dirvish-subtree--expanded-p "dirvish-subtree")
(declare-function dirvish-subtree--parent "dirvish-subtree")
(declare-function dirvish-subtree-toggle "dirvish-subtree")
(declare-function dirvish-subtree-toggle-or-open "dirvish-subtree")
(declare-function dirvish-subtree-up "dirvish-subtree")
(declare-function dirvish-yank-menu "dirvish-yank")
(declare-function evil-define-key* "evil-core")
(declare-function my/leader-def "editor-keys")
(defvar dirvish-mode-map)
(defvar dirvish-side-width)
(defvar windmove-allow-all-windows)

;;; Dired settings ---------------------------------------------------------

(setq dired-listing-switches "-alh"
      dired-dwim-target t
      dired-auto-revert-buffer t
      dired-recursive-copies 'always
      dired-recursive-deletes 'top
      dired-kill-when-opening-new-dired-buffer t
      dired-omit-verbose nil
      dired-omit-files "^\\.")

(defun my/ui-dired-activate ()
  "Configure GNU `gls' sorting once shell PATH is imported."
  (when-let* ((gls (or (executable-find "gls")
                       (when (file-executable-p "/opt/homebrew/bin/gls")
                         "/opt/homebrew/bin/gls")
                       (when (file-executable-p "/usr/local/bin/gls")
                         "/usr/local/bin/gls"))))
    (setq insert-directory-program gls
          dired-use-ls-dired t
          dired-listing-switches "-alh --group-directories-first")))

(defun my/dired-mode-setup ()
  "Configure Dired/Dirvish buffers for clean tree browsing."
  (require 'dired-x)
  (display-line-numbers-mode -1)
  (hl-line-mode 1)
  (dired-hide-details-mode 1)
  (dired-omit-mode 1))

(add-hook 'dired-mode-hook #'my/dired-mode-setup)

;;; Dirvish setup ----------------------------------------------------------

(with-eval-after-load 'windmove
  (setq windmove-allow-all-windows t))

(defun my/dirvish-open-or-expand ()
  "Expand/collapse directory at point in place, or open file."
  (interactive)
  (let ((entry (dired-get-filename nil t)))
    (cond
     ((and entry (file-directory-p entry)) (dirvish-subtree-toggle))
     (entry (dired-find-file)))))

(defun my/dirvish-collapse-or-up ()
  "Collapse expanded directory at point, jump to parent subtree, or go up."
  (interactive)
  (cond
   ((dirvish-subtree--expanded-p) (dirvish-subtree-toggle))
   ((dirvish-subtree--parent)     (dirvish-subtree-up))
   (t                             (dired-up-directory))))

(defun my/dirvish-create-file (name)
  "Create an empty file NAME inside the directory at point (or current dir)."
  (interactive
   (let* ((entry (dired-get-filename nil t))
          (base (cond
                 ((and entry (file-directory-p entry))
                  (file-name-as-directory entry))
                 (entry (file-name-directory entry))
                 (t default-directory))))
     (list (read-file-name "New file: " base))))
  (let ((dir (file-name-directory name)))
    (when (and dir (not (file-directory-p dir)))
      (make-directory dir t)))
  (dired-create-empty-file name)
  (revert-buffer)
  (ignore-errors (dired-goto-file name)))

(defun my/dirvish--keep-side-resizable (fn window)
  "Call FN without pinning WINDOW's width via `window-size-fixed'."
  (let ((window-size-fixed nil))
    (funcall fn window)))

(defun my/dirvish--remember-side-width (&rest _)
  "Record the side window's width in `dirvish-side-width' before quitting."
  (when-let* ((window (dirvish-side--session-visible-p)))
    (setq dirvish-side-width (window-width window))))

(defun my/dirvish--follow-visible-buffer-only (fn)
  "Only auto-follow the buffer actually displayed in the selected window."
  (when (eq (current-buffer) (window-buffer (selected-window)))
    (funcall fn)))

(defun my/dirvish-setup-evil-keys ()
  "Bind Dirvish tree keys in Evil normal/motion states."
  (when (boundp 'dirvish-mode-map)
    (evil-define-key* '(normal motion) dirvish-mode-map
      (kbd "TAB")       #'dirvish-subtree-toggle
      (kbd "<backtab>") #'dirvish-subtree-up
      (kbd "S-TAB")     #'dirvish-subtree-up
      (kbd "l")         #'my/dirvish-open-or-expand
      (kbd "h")         #'my/dirvish-collapse-or-up
      (kbd "q")         #'dirvish-quit
      (kbd "N")         #'dirvish-narrow
      (kbd "H")         #'dired-omit-mode
      (kbd "a")         #'my/dirvish-create-file
      (kbd "s")         #'dirvish-quicksort
      (kbd "y")         #'dirvish-yank-menu
      (kbd "?")         #'dirvish-dispatch
      (kbd "<mouse-1>") #'dirvish-subtree-toggle-or-open)))

(defun my/dirvish--bootstrap-dired-noselect (_orig &rest args)
  "Load `dirvish' on first Dired entry so Dirvish takes over immediately."
  (advice-remove 'dired-noselect #'my/dirvish--bootstrap-dired-noselect)
  (require 'dirvish)
  (apply #'dired-noselect args))

(advice-add 'dired-noselect :around #'my/dirvish--bootstrap-dired-noselect)

(use-package dirvish
  :ensure t
  :defer t
  :custom
  (dirvish-side-attributes '(vc-state subtree-state nerd-icons collapse))
  (dirvish-side-header-line-format nil)
  (dirvish-side-mode-line-format '(:left (sort omit) :right (index)))
  (dirvish-reuse-session t)
  (dirvish-large-directory-threshold 20000)
  :config
  (advice-remove 'dired-noselect #'my/dirvish--bootstrap-dired-noselect)
  (when-let* ((lib (locate-library "dirvish")))
    (add-to-list 'load-path
                 (expand-file-name "extensions" (file-name-directory lib))))
  (require 'dirvish-side)
  (dolist (spec '((dirvish-fd        . "dirvish-fd")
                  (dirvish-narrow    . "dirvish-narrow")
                  (dirvish-quicksort . "dirvish-ls")
                  (dirvish-yank-menu . "dirvish-yank")
                  (dirvish-dispatch  . "dirvish-extras")))
    (unless (fboundp (car spec))
      (autoload (car spec) (cdr spec) nil t)))
  (customize-set-variable 'dirvish-subtree-state-style 'nerd)
  (dirvish-override-dired-mode 1)
  (dirvish-side-follow-mode 1)
  (with-eval-after-load 'evil
    (my/dirvish-setup-evil-keys))
  (advice-add 'dirvish-pre-redisplay-h :around #'my/dirvish--keep-side-resizable)
  (advice-add 'dirvish-quit            :before #'my/dirvish--remember-side-width)
  (advice-add 'dirvish-side--auto-jump :around #'my/dirvish--follow-visible-buffer-only))

;;; Interactive entry points -----------------------------------------------

(defun my/dirvish-fd (pattern)
  "Search the current directory with fd and open results in a Dired buffer."
  (interactive (list (read-string "fd pattern (comma separated): ")))
  (require 'dirvish)
  (require 'dirvish-fd)
  (dirvish-fd default-directory pattern))

(defun my/dirvish-side-window ()
  "Return the visible Dirvish side window on the current frame, if any."
  (catch 'found
    (dolist (window (window-list nil 'nomini))
      (when (and (window-parameter window 'window-side)
                 (with-current-buffer (window-buffer window)
                   (dirvish-curr)))
        (throw 'found window)))))

(defun my/dirvish-side ()
  "Open or focus the Dirvish sidebar; close it if already focused."
  (interactive)
  (require 'dirvish)
  (let ((window (my/dirvish-side-window)))
    (cond
     ((eq window (selected-window)) (dirvish-quit))
     (window (select-window window))
     (t (dirvish-side)))))

(defun my/dirvish-side-close ()
  "Close the Dirvish sidebar from any window."
  (interactive)
  (require 'dirvish)
  (when-let* ((window (my/dirvish-side-window)))
    (select-window window)
    (dirvish-quit)))

;; Leader bindings owned by this module.
(my/leader-def "e"   #'my/dirvish-side       "Sidebar: enter, or close from inside")
(my/leader-def "E"   #'my/dirvish-side-close "Close file sidebar (from anywhere)")
(my/leader-def "f e" #'my/dirvish-side       "Sidebar: enter, or close from inside")
(my/leader-def "f E" #'dired-jump            "Open file's directory")
(my/leader-def "f d" #'my/dirvish-fd         "fd results (editable dired)")

(provide 'ui-dired)

;;; ui-dired.el ends here
