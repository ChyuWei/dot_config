;;; lang-typst.el --- Typst language configuration -*- lexical-binding: t; -*-

;;; Commentary:

;; Self-contained Typst module:
;;   - `typst-ts-mode' for `.typ' files
;;   - Tinymist LSP registration for Eglot

;;; Code:

(declare-function my/eglot-ensure "lang-base")
(defvar eglot-server-programs)

(use-package typst-ts-mode
  :ensure t
  :defer t
  :mode ("\\.typ\\'" . typst-ts-mode)
  :hook (typst-ts-mode . my/eglot-ensure)
  :init
  (with-eval-after-load 'eglot
    (add-to-list 'eglot-server-programs
                 '(typst-ts-mode . ("tinymist" "lsp")))))

(provide 'lang-typst)

;;; lang-typst.el ends here
