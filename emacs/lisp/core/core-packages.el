;;; core-packages.el --- Package management (fast-path quickstart) -*- lexical-binding: t; -*-

;;; Commentary:

;; Domestic ELPA/MELPA mirrors, `package-quickstart', `use-package', and
;; `no-littering'.
;;
;; Fast path: when `var/package-quickstart.elc' exists, load it directly
;; (~9 ms) without eagerly requiring `package.el' (~71 ms) or `use-package'
;; (~30 ms).  Both autoload seamlessly if an uncompiled `.el' file is edited
;; or when running `M-x package-install'.  On a fresh install (no quickstart
;; cache), falls back to full `package-initialize' + `:ensure' installation.

;;; Code:

(eval-when-compile
  (require 'package)
  (require 'use-package-ensure)
  (require 'no-littering nil t))

(defvar my/elpa-mirror "tuna"
  "Package archive mirror used for `package-archives' (\"tuna\" or \"ustc\").")

(let* ((mirrors '(("tuna" . "https://mirrors.tuna.tsinghua.edu.cn/elpa/")
                  ("ustc" . "https://mirrors.ustc.edu.cn/elpa/")))
       (base (or (cdr (assoc my/elpa-mirror mirrors))
                 (cdr (assoc "tuna" mirrors)))))
  (setq package-archives
        `(("gnu"    . ,(concat base "gnu/"))
          ("nongnu" . ,(concat base "nongnu/"))
          ("melpa"  . ,(concat base "melpa/")))))

(setq package-archive-priorities
      '(("gnu" . 30) ("nongnu" . 20) ("melpa" . 10))
      package-quickstart t
      package-quickstart-file
      (expand-file-name "var/package-quickstart.el" user-emacs-directory))

(autoload 'use-package "use-package" nil nil 'macro)

(setq use-package-ensure-function
      (lambda (name args state &optional no-refresh)
        ;; Never trigger `package-initialize' for `:ensure nil' packages.
        (when (car args)
          (condition-case err
              (progn
                (require 'package)
                (require 'use-package-ensure)
                (when (and (not package--initialized)
                           (not (package-installed-p name)))
                  (package-initialize t))
                (use-package-ensure-elpa name args state no-refresh))
            (error
             (message "Could not install %s: %s"
                      name (error-message-string err)))))))

(if (or (file-readable-p (concat package-quickstart-file "c"))
        (file-readable-p package-quickstart-file))
    ;; Fast path: load the prebuilt autoloads & load-path file directly.
    (load (file-name-sans-extension package-quickstart-file) nil t)
  ;; Cold/fresh install path: full package initialization and archive refresh.
  (make-directory (file-name-directory package-quickstart-file) t)
  (require 'package)
  (package-initialize)
  (when (and package--initialized (not package-archive-contents))
    (condition-case err
        (package-refresh-contents)
      (error
       (message "Package archive refresh failed: %s"
                (error-message-string err)))))
  (require 'use-package)
  (require 'use-package-ensure)
  (unless (package-installed-p 'no-littering)
    (ignore-errors (package-install 'no-littering))))

(require 'no-littering nil t)
(when (fboundp 'no-littering-theme-backups)
  (no-littering-theme-backups))

(setq custom-file
      (if (fboundp 'no-littering-expand-etc-file-name)
          (no-littering-expand-etc-file-name "custom.el")
        (expand-file-name "custom.el" user-emacs-directory)))
(load custom-file :noerror)

;; Prevent `package-autoremove' from wiping `:ensure'-installed packages.
(defun my/package-select-installed ()
  "Mark every installed package as selected before `package-autoremove'."
  (require 'package)
  (package-load-all-descriptors)
  (setq package-selected-packages (mapcar #'car package-alist)))

(with-eval-after-load 'package
  (advice-add 'package-autoremove :before #'my/package-select-installed))

(provide 'core-packages)

;;; core-packages.el ends here
