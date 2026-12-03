;;; editor-macos.el --- macOS-specific integration -*- lexical-binding: t; -*-

;;; Commentary:

;; Everything specific to macOS in one place:
;;   - Cmd (super) standard editing shortcuts (`s-s', `s-c', `s-v', ...)
;;   - `macism' automatic English/Chinese input-source switching with Evil
;;   - `emt' CJK word tokenization via macOS NLP
;;   - `my/paste-image' clipboard PNG screenshot paste (`pngpaste' / `osascript')

;;; Code:

(declare-function emt-mode "emt")
(declare-function evil-goto-definition "evil-commands")
(declare-function markdown-display-inline-images "markdown-mode")
(declare-function markdown-follow-thing-at-point "markdown-mode")
(declare-function markdown-link-p "markdown-mode")
(declare-function org-in-regexp "org")
(declare-function org-open-at-point "org")
(declare-function org-redisplay-inline-images "org")
(defvar emt-lib-path)
(defvar org-link-any-re)

;;; Cmd (super) shortcuts & smart mouse click ------------------------------

(defun my/text-scale-reset ()
  "Reset the current buffer's text scale to default."
  (interactive)
  (text-scale-set 0))

(defun my/macos-cmd-click (event)
  "VS Code-style Cmd+click at EVENT: follow links/URLs or jump to definition."
  (interactive "e")
  (mouse-set-point event)
  (cond
   ((and (derived-mode-p 'org-mode)
         (fboundp 'org-in-regexp)
         (or (org-in-regexp org-link-any-re 1)
             (thing-at-point 'url t)))
    (org-open-at-point))
   ((and (derived-mode-p 'markdown-mode)
         (fboundp 'markdown-link-p)
         (markdown-link-p))
    (markdown-follow-thing-at-point nil))
   ((thing-at-point 'url t)
    (browse-url-at-point))
   ((and (derived-mode-p 'prog-mode) (fboundp 'evil-goto-definition))
    (call-interactively #'evil-goto-definition))
   ((derived-mode-p 'prog-mode)
    (call-interactively #'xref-find-definitions))
   (t
    (user-error "Nothing to follow at click"))))

(defun my/editor-macos-activate-keys ()
  "Install standard macOS Cmd (super) editing, zoom, and click shortcuts."
  (when (eq system-type 'darwin)
    (dolist (entry '(("s-s"         . save-buffer)
                     ("s-c"         . kill-ring-save)
                     ("s-v"         . clipboard-yank)
                     ("s-x"         . kill-region)
                     ("s-a"         . mark-whole-buffer)
                     ("s-z"         . undo)
                     ("s-Z"         . undo-redo)
                     ("s-f"         . consult-line)
                     ("s-="         . text-scale-increase)
                     ("s--"         . text-scale-decrease)
                     ("s-0"         . my/text-scale-reset)
                     ("s-<mouse-1>" . my/macos-cmd-click)))
      (keymap-global-set (car entry) (cdr entry)))))

;;; macism input-source switching ------------------------------------------

(defcustom my/macism-english-source "com.apple.keylayout.ABC"
  "macOS input source ID used in Evil normal/motion states and minibuffer."
  :type 'string
  :group 'my)

(defvar my/macism-program 'uninitialized
  "Cached path to the `macism' executable, or nil when unavailable.")

(defvar-local my/macism--saved-source nil
  "Input source remembered per buffer when leaving Evil insert state.")

(defvar my/macism--minibuffer-saved nil
  "Input source remembered when entering the minibuffer from Insert state.")

(defun my/macism--program ()
  "Return the path to `macism', caching both hits and misses."
  (when (eq my/macism-program 'uninitialized)
    (setq my/macism-program
          (or (executable-find "macism")
              (when (file-executable-p "/opt/homebrew/bin/macism")
                "/opt/homebrew/bin/macism")
              (when (file-executable-p "/usr/local/bin/macism")
                "/usr/local/bin/macism"))))
  my/macism-program)

(defun my/macism--active-p ()
  "Return non-nil when `macism' switching should run in this session."
  (and (eq system-type 'darwin)
       (display-graphic-p)
       (not noninteractive)
       (my/macism--program)))

(defun my/macism--current ()
  "Return the current macOS input source ID, or nil."
  (when-let* ((bin (my/macism--program)))
    (with-temp-buffer
      (when (zerop (call-process bin nil '(t nil) nil))
        (let ((out (string-trim (buffer-string))))
          (unless (string-empty-p out) out))))))

(defun my/macism--select (source &optional sync)
  "Switch macOS input source to SOURCE (synchronously if SYNC is non-nil)."
  (when-let* ((bin (my/macism--program))
              ((and (stringp source) (not (string-empty-p source)))))
    (if sync
        (call-process bin nil nil nil source)
      (let ((process-connection-type nil))
        (start-process "macism" nil bin source)))))

(defun my/macism-on-insert-exit ()
  "Remember this buffer's input source and switch to English for Normal state."
  (when (my/macism--active-p)
    (let ((current (my/macism--current)))
      (setq my/macism--saved-source current)
      (when (and current (not (equal current my/macism-english-source)))
        (my/macism--select my/macism-english-source t)))))

(defun my/macism-on-insert-entry ()
  "Restore this buffer's remembered input source when entering Insert state."
  (when (and (my/macism--active-p)
             my/macism--saved-source
             (not (equal my/macism--saved-source my/macism-english-source)))
    (my/macism--select my/macism--saved-source nil)))

(defun my/macism-on-minibuffer-setup ()
  "Switch to English when entering the minibuffer from Insert/Emacs state."
  (setq my/macism--minibuffer-saved nil)
  (when (and (my/macism--active-p)
             (= (minibuffer-depth) 1))
    (let* ((win (minibuffer-selected-window))
           (origin-state
            (and (window-live-p win)
                 (with-current-buffer (window-buffer win)
                   (and (bound-and-true-p evil-local-mode)
                        (bound-and-true-p evil-state))))))
      (when (memq origin-state '(insert emacs nil))
        (let ((current (my/macism--current)))
          (when (and current (not (equal current my/macism-english-source)))
            (setq my/macism--minibuffer-saved current)
            (my/macism--select my/macism-english-source t)))))))

(defun my/macism-on-minibuffer-exit ()
  "Restore remembered input source if returning to Evil insert state."
  (when (and (my/macism--active-p)
             (= (minibuffer-depth) 1)
             my/macism--minibuffer-saved)
    (let ((saved my/macism--minibuffer-saved))
      (setq my/macism--minibuffer-saved nil)
      (run-at-time 0 nil
                   (lambda ()
                     (when (and (bound-and-true-p evil-local-mode)
                                (eq (bound-and-true-p evil-state) 'insert))
                       (my/macism--select saved nil)))))))

(defun my/macism-on-focus-in ()
  "Ensure English input source when returning to Emacs in Normal/Motion state."
  (when (and (my/macism--active-p)
             (frame-focus-state)
             (bound-and-true-p evil-local-mode)
             (memq (bound-and-true-p evil-state) '(normal motion visual operator)))
    (my/macism--select my/macism-english-source nil)))

(with-eval-after-load 'evil
  (when (eq system-type 'darwin)
    (add-hook 'evil-insert-state-exit-hook #'my/macism-on-insert-exit)
    (add-hook 'evil-insert-state-entry-hook #'my/macism-on-insert-entry)
    (add-hook 'minibuffer-setup-hook #'my/macism-on-minibuffer-setup)
    (add-hook 'minibuffer-exit-hook #'my/macism-on-minibuffer-exit)
    (add-function :after after-focus-change-function #'my/macism-on-focus-in)))

;;; CJK word tokenization (emt) --------------------------------------------

(use-package emt
  :if (eq system-type 'darwin)
  :vc (:url "https://github.com/ChyuWei/emt" :rev :newest)
  :defer t)

(defun my/editor-macos-activate-cjk ()
  "Enable `emt-mode' on idle when its native module exists."
  (when (eq system-type 'darwin)
    (require 'emt)
    (if (file-exists-p emt-lib-path)
        (emt-mode 1)
      (message "emt module missing at %s; run M-x emt-download-module"
               emt-lib-path))))

;;; Clipboard image paste --------------------------------------------------

(defun my/paste-image ()
  "Save a PNG image from the macOS clipboard into `images/' and insert a link."
  (interactive)
  (unless (eq system-type 'darwin)
    (user-error "Clipboard image paste is configured for macOS only"))
  (let* ((base-dir (if buffer-file-name
                       (file-name-directory buffer-file-name)
                     default-directory))
         (img-dir (expand-file-name "images" base-dir))
         (dir-existed (file-directory-p img-dir))
         (filename (format-time-string "%Y%m%d-%H%M%S.png"))
         (target (expand-file-name filename img-dir))
         (rel (concat "images/" filename))
         (pngpaste (executable-find "pngpaste")))
    (unless dir-existed
      (make-directory img-dir t))
    (let ((status
           (if pngpaste
               (call-process pngpaste nil nil nil target)
             (call-process
              "osascript" nil nil nil
              "-e"
              (format
               (concat
                "set imgData to the clipboard as «class PNGf»\n"
                "set fp to open for access POSIX file %S with write permission\n"
                "set eof fp to 0\n"
                "write imgData to fp\n"
                "close access fp")
               target)))))
      (unless (and (zerop status)
                   (file-exists-p target)
                   (> (file-attribute-size (file-attributes target)) 0))
        (ignore-errors (delete-file target))
        (when (and (not dir-existed)
                   (file-directory-p img-dir)
                   (directory-empty-p img-dir))
          (ignore-errors (delete-directory img-dir)))
        (user-error "No PNG image found in clipboard")))
    (cond
     ((derived-mode-p 'org-mode)
      (insert (format "[[file:%s]]" rel))
      (when (fboundp 'org-redisplay-inline-images)
        (org-redisplay-inline-images)))
     ((derived-mode-p 'markdown-mode)
      (insert (format "![](%s)" rel))
      (when (and (bound-and-true-p markdown-inline-image-overlays)
                 (fboundp 'markdown-display-inline-images))
        (markdown-display-inline-images)))
     (t
      (insert rel)))
    (message "Saved clipboard image to %s" rel)))

(provide 'editor-macos)

;;; editor-macos.el ends here
