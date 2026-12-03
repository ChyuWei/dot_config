;;; core-env.el --- Cached shell PATH import -*- lexical-binding: t; -*-

;;; Commentary:

;; On macOS GUI launches (parent is launchd), import shell PATH via
;; `exec-path-from-shell' and cache it as plain data in var/exec-path.eld.
;; Terminal launches already inherit the shell PATH and skip this step.
;; The cache validates format version, $SHELL, and shell rc mtimes BEFORE
;; modifying `exec-path' or PATH.

;;; Code:

(declare-function envrc-global-mode "envrc")

(defcustom my/env-cache-file
  (expand-file-name "var/exec-path.eld" user-emacs-directory)
  "Plain-data file caching the imported shell PATH."
  :type 'file
  :group 'environment)

(defconst my/env-cache-version 3
  "Format version of `my/env-cache-file'.")

(defun my/env--shell-mtimes ()
  "Return an alist of (FILE . MTIME-SECONDS) for existing shell rc files."
  (let ((zdotdir (or (getenv "ZDOTDIR") "~"))
        times)
    (dolist (file (mapcar #'expand-file-name
                          (list (expand-file-name ".zshenv" zdotdir)
                                (expand-file-name ".zprofile" zdotdir)
                                (expand-file-name ".zshrc" zdotdir)
                                "~/.profile" "~/.bash_profile")))
      (when-let* ((attrs (ignore-errors (file-attributes file)))
                  (mtime (file-attribute-modification-time attrs)))
        (push (cons file (time-to-seconds mtime)) times)))
    (nreverse times)))

(defun my/env--read-cache ()
  "Read the plist stored in `my/env-cache-file', or nil on error."
  (when (file-readable-p my/env-cache-file)
    (condition-case err
        (with-temp-buffer
          (insert-file-contents my/env-cache-file)
          (read (current-buffer)))
      (error
       (message "Ignoring unreadable PATH cache %s: %s"
                my/env-cache-file (error-message-string err))
       nil))))

(defun my/env--load-valid-cache ()
  "Apply `my/env-cache-file' only if version, $SHELL, and rc mtimes match."
  (when-let* ((data (my/env--read-cache))
              ((listp data))
              ((equal (plist-get data :version) my/env-cache-version))
              ((equal (plist-get data :shell) (getenv "SHELL")))
              ((equal (plist-get data :times) (my/env--shell-mtimes)))
              (path (plist-get data :path))
              (epath (plist-get data :exec-path)))
    (setq exec-path epath)
    (setenv "PATH" path)
    t))

(defun my/env--write-cache ()
  "Persist `exec-path', PATH, and invalidation metadata as a data plist."
  (make-directory (file-name-directory my/env-cache-file) t)
  (with-temp-file my/env-cache-file
    (let ((print-length nil) (print-level nil))
      (prin1 (list :version my/env-cache-version
                   :shell (getenv "SHELL")
                   :times (my/env--shell-mtimes)
                   :exec-path exec-path
                   :path (getenv "PATH"))
             (current-buffer))
      (insert "\n"))))

(defun my/env-refresh ()
  "Import PATH from the login+interactive shell and rewrite the cache."
  (interactive)
  (require 'exec-path-from-shell)
  (condition-case err
      (progn
        (exec-path-from-shell-initialize)
        (my/env--write-cache)
        t)
    (error
     (message "Shell PATH import failed: %s" (error-message-string err))
     nil)))

(defun my/core-env-activate ()
  "Apply cached shell PATH on GUI frames, refreshing after first paint if stale."
  (when (display-graphic-p)
    (unless (my/env--load-valid-cache)
      (redisplay)
      (my/env-refresh))))

(use-package exec-path-from-shell
  :ensure t
  :commands exec-path-from-shell-initialize
  :custom
  (exec-path-from-shell-variables '("PATH"))
  (exec-path-from-shell-arguments '("-l" "-i")))

(use-package envrc
  :ensure t
  :defer t)

(defun my/core-env-activate-direnv ()
  "Enable buffer-local `envrc-global-mode' on idle when `direnv' is installed."
  (when (executable-find "direnv")
    (require 'envrc)
    (envrc-global-mode 1)))

(provide 'core-env)

;;; core-env.el ends here
