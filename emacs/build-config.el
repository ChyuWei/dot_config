;;; build-config.el --- Compile configuration and activation cache -*- lexical-binding: t; -*-

;; Run from the repository root:
;;   emacs -Q --batch --init-directory=emacs -l emacs/build-config.el
;; `load-prefer-newer' keeps edited source usable until the next rebuild.
(setq user-emacs-directory (file-name-directory load-file-name))
(load (expand-file-name "early-init.el" user-emacs-directory))
(require 'package)
(require 'use-package)
(require 'use-package-ensure)
;; Refresh package descriptors and quickstart cache BEFORE loading init.el
;; so newly installed ELPA / :vc packages are recognized on the first pass.
(setq package-quickstart t
      package-quickstart-file
      (expand-file-name "var/package-quickstart.el" user-emacs-directory))
(package-initialize t)
(package-quickstart-refresh)
(load (expand-file-name "init.el" user-emacs-directory))
(require 'bytecomp)

;; Compile all modules to `.elc' with `use-package' macros fully expanded at
;; compile time (so runtime startup pays zero `use-package' or `package.el'
;; overhead).
(dolist (file (cons (expand-file-name "init.el" user-emacs-directory)
                    (directory-files-recursively
                     (expand-file-name "lisp" user-emacs-directory)
                     "\\.el\\'")))
  (unless (byte-compile-file file)
    (error "Compilation failed: %s" file)))
(princ "Built configuration bytecode and package activation cache\n")
