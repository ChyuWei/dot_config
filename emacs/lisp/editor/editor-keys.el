;;; editor-keys.el --- Thin global leader (SPC) and polymorphic local leader (SPC m) -*- lexical-binding: t; -*-

;;; Commentary:

;; Deliberately thin keybinding infrastructure:
;;
;;   1. `my/leader-map' (SPC): universal editor bindings (files, buffers,
;;      windows, search, toggles).  Domain modules (dired, lang, apps, proxy)
;;      register their own entries via `my/leader-def' and `my/leader-group'.
;;   2. `my/local-leader-def' (SPC m): polymorphic mode-local bindings that
;;      resolve dynamically along `major-mode''s `derived-mode-parent' chain,
;;      so the same key slots invoke mode-appropriate commands even across
;;      multi-major-mode / tree-sitter / indirect-edit buffers.

;;; Code:

(declare-function evil-global-set-key "evil")
(declare-function evil-local-set-key "evil")
(defvar which-key-replacement-alist)

;;; Leader maps and registration API ---------------------------------------

(defconst my/leader--evil-states '(normal visual motion)
  "Evil states in which SPC acts as the global leader key.")

(defvar my/leader-map (make-sparse-keymap)
  "Global leader keymap bound to SPC in Evil states.")

(defvar my/leader--labels nil
  "Alist of (KEY . LABEL) registered for which-key (`nil' label hides key).")

(defun my/leader--set-label (full-key label)
  "Record or update which-key LABEL for FULL-KEY in `my/leader--labels'."
  (if-let* ((cell (assoc full-key my/leader--labels)))
      (setcdr cell label)
    (push (cons full-key label) my/leader--labels)))

(defvar my/local-leader-default-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd ".") (cons "Act on object" #'embark-act))
    map)
  "Fallback local-leader map inherited by every mode-specific `SPC m' map.")

(defvar my/local-leader-maps (make-hash-table :test #'eq)
  "Map from major-mode symbol to its `SPC m' sparse keymap.")

(defun my/leader-group (key label)
  "Declare a prefix group KEY with which-key LABEL under `my/leader-map'."
  (unless (keymapp (lookup-key my/leader-map (kbd key)))
    (define-key my/leader-map (kbd key) (make-sparse-keymap)))
  (my/leader--set-label (concat "SPC " key) label))

(defun my/leader-def (key command &optional label autoload-file)
  "Bind KEY to COMMAND under `my/leader-map' (SPC).
LABEL is shown in which-key (nil hides the alias).  When AUTOLOAD-FILE is
non-nil and COMMAND is not yet defined, register an interactive autoload."
  (when (and autoload-file (not (fboundp command)))
    (autoload command autoload-file nil t))
  (define-key my/leader-map (kbd key) command)
  (my/leader--set-label (concat "SPC " key) label))

(defun my/local-leader-def (modes &rest bindings)
  "Register `SPC m' local-leader BINDINGS for MODES (a symbol or list).
Each entry in BINDINGS is (KEY COMMAND LABEL &optional AUTOLOAD-FILE).
Derived modes (e.g. `gfm-mode' from `markdown-mode') inherit parent maps
automatically via `my/local-leader-current-map'."
  (let ((mode-list (if (listp modes) modes (list modes))))
    (dolist (mode mode-list)
      (let ((map (or (gethash mode my/local-leader-maps)
                     (let ((m (make-sparse-keymap)))
                       (set-keymap-parent m my/local-leader-default-map)
                       (puthash mode m my/local-leader-maps)
                       m))))
        (dolist (spec bindings)
          (pcase-let ((`(,key ,cmd ,label ,file) spec))
            (when (and file (not (fboundp cmd)))
              (autoload cmd file nil t))
            (define-key map (kbd key)
                        (if label (cons label cmd) cmd))))))))

(defun my/local-leader-current-map ()
  "Return the `SPC m' keymap for the current buffer's `major-mode' chain."
  (let ((mode major-mode)
        (found nil))
    (while (and mode (not found))
      (setq found (gethash mode my/local-leader-maps))
      (setq mode (get mode 'derived-mode-parent)))
    (or found my/local-leader-default-map)))

;; Bind `SPC m' dynamically to the current major mode's local-leader map.
(define-key my/leader-map (kbd "m")
  `(menu-item "+Mode" nil
              :filter ,(lambda (&optional _) (my/local-leader-current-map))))
(my/leader--set-label "SPC m" "+Mode")

;;; Universal global groups & bindings -------------------------------------

(dolist (group '(("b" . "+Buffers")
                 ("f" . "+Files / Projects")
                 ("s" . "+Search / Jump")
                 ("w" . "+Windows")
                 ("c" . "+Code")
                 ("g" . "+Git")
                 ("u" . "+Display / Toggles")
                 ("q" . "+Quit")
                 ("n" . "+Notes")
                 ("j" . "+On-screen Jumps")
                 ("A" . "+Apps")))
  (my/leader-group (car group) (cdr group)))

(dolist (spec
         '(;; Top-level quick entries
           ("SPC" my/find-project-file     "Find project file")
           (","   consult-buffer           "Switch buffer")
           ("/"   consult-ripgrep          "Search project")
           (":"   execute-extended-command "Execute command")
           ("."   scratch-buffer           "Open scratch")
           ("-"   split-window-below       "Split below")
           ("|"   split-window-right       "Split right")
           (";"   embark-dwim              "Embark DWIM")
           ("v"   expreg-expand            "Expand region (tree-sitter)")
           ;; Buffers
           ("b b" my/switch-other-buffer   "Previous buffer")
           ("b u" vundo                    "Undo tree (vundo)")
           ("b i" ibuffer                  "List buffers")
           ("b d" kill-current-buffer      "Kill buffer")
           ("b D" kill-buffer-and-window   "Kill buffer and window")
           ("b j" consult-buffer           "Select buffer")
           ;; Files / Projects
           ("f f" find-file                "Open file")
           ("f F" consult-fd               "Find files in directory")
           ("f c" my/open-init-file        "Open Emacs config")
           ("f z" consult-zoxide           "Jump to recent directory")
           ("f n" my/new-file              "New file")
           ("f r" consult-recent-file      "Recent files")
           ("f p" project-switch-project   "Switch project")
           ("f s" save-buffer              "Save file")
           ("f t" project-shell            "Open project shell")
           ("f T" shell                    "Open shell")
           ;; Search / Jump
           ("s b" consult-line             "Search current buffer")
           ("s g" consult-ripgrep          "Search project")
           ("s G" my/grep-directory        "Search directory")
           ("s r" query-replace            "Find and replace")
           ("s c" consult-history          "Input history")
           ("s h" apropos-command          "Search help")
           ("s k" describe-bindings        "Show key bindings")
           ("s m" consult-mark             "Jump to mark")
           ("s '" vertico-repeat           "Resume last search" "vertico-repeat")
           ;; Windows
           ("w h" windmove-left            "Window left")
           ("w j" windmove-down            "Window down")
           ("w k" windmove-up              "Window up")
           ("w l" windmove-right           "Window right")
           ("w w" other-window             "Next window")
           ("w d" delete-window            "Close window")
           ("w m" delete-other-windows     "Only this window")
           ("w -" split-window-below       "Split below")
           ("w |" split-window-right       "Split right")
           ("w <" evil-window-decrease-width "Decrease width")
           ("w >" evil-window-increase-width "Increase width")
           ("w =" balance-windows          "Balance windows")
           ;; Jumps
           ("j j" avy-goto-char-timer      "Jump to char")
           ("j l" avy-goto-line            "Jump to line")
           ;; Display / Toggles
           ("u w" visual-line-mode         "Toggle word wrap")
           ("u l" display-line-numbers-mode "Toggle line numbers")
           ("u m" mode-line-invisible-mode "Toggle mode line")
           ;; Quit
           ("q q" save-buffers-kill-emacs  "Quit Emacs")))
  (apply #'my/leader-def spec))

;;; Install SPC into Evil + sync which-key ---------------------------------

(defun my/leader--evil-local-setup ()
  "Ensure SPC stays the leader even in modes that bind SPC locally."
  (when (bound-and-true-p evil-local-mode)
    (dolist (state my/leader--evil-states)
      (evil-local-set-key state (kbd "SPC") my/leader-map))))

(defun my/which-key-apply-labels ()
  "Register all collected `my/leader--labels' with which-key (idempotent)."
  (require 'which-key nil t)
  (when (boundp 'which-key-replacement-alist)
    (dolist (spec (reverse my/leader--labels))
      (let* ((key (car spec))
             (label (cdr spec))
             (match (cons (concat "\\`" (regexp-quote (key-description (kbd key))) "\\'")
                          nil))
             (replacement (if label (cons nil label) t)))
        (if-let* ((cell (assoc match which-key-replacement-alist)))
            (setcdr cell replacement)
          (push (cons match replacement) which-key-replacement-alist))))))

(defun my/editor-keys-activate ()
  "Bind SPC leader in Evil states and apply which-key labels."
  (require 'evil)
  (dolist (state my/leader--evil-states)
    (evil-global-set-key state (kbd "SPC") my/leader-map))
  (add-hook 'evil-local-mode-hook #'my/leader--evil-local-setup)
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (my/leader--evil-local-setup)))
  (my/which-key-apply-labels))

(provide 'editor-keys)

;;; editor-keys.el ends here
