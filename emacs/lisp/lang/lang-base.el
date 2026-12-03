;;; lang-base.el --- Generic programming foundation -*- lexical-binding: t; -*-

;;; Commentary:

;; Universal programming protocol shared by every language:
;;   - Tree-sitter registration API (`my/treesit-register')
;;   - Eglot (local language servers, zero events-buffer logging) & Flymake
;;   - Apheleia (async format-on-save)
;;   - Code editing ergonomics: pairing, hl-line, hs-minor-mode folding,
;;     indent-bars, rainbow-delimiters, symbol-overlay, separedit
;;   - Generic `SPC c ...' code bindings

;;; Code:

(declare-function apheleia-global-mode "apheleia")
(declare-function eglot-ensure "eglot")
(declare-function eglot-managed-p "eglot")
(declare-function my/leader-def "editor-keys")
(declare-function no-littering-expand-var-file-name "no-littering")
(defvar apheleia-mode-alist)
(defvar eglot-server-programs)
(defvar hs-adjust-block-end-function)
(defvar treesit-enabled-modes)
(defvar treesit--install-language-grammar-out-dir-history)

;;; Tree-sitter registry ---------------------------------------------------

(defvar my/treesit-enabled-ts-modes '(python-ts-mode toml-ts-mode)
  "Tree-sitter modes to activate via `treesit-enabled-modes'.
Language modules with dedicated files register themselves with
`my/treesit-register'; simple grammar-only languages stay listed here.")

(defun my/treesit-register (&rest modes)
  "Register one or more tree-sitter MODES to be enabled on init."
  (dolist (mode modes)
    (add-to-list 'my/treesit-enabled-ts-modes mode)))

(with-eval-after-load 'treesit
  (make-directory (no-littering-expand-var-file-name "treesit/") t))

;;; Eglot & Flymake --------------------------------------------------------

(use-package eglot
  :ensure nil
  :defer t
  :custom
  (eglot-autoshutdown t)
  (eglot-sync-connect 0)
  (eglot-extend-to-xref t)
  (eglot-events-buffer-config '(:size 0 :format full)))

(use-package flymake
  :ensure nil
  :defer t
  :custom
  (flymake-indicator-type 'margins)
  (flymake-margin-indicator-position 'right-margin)
  (flymake-margin-indicators-string
   '((error   "E" compilation-error)
     (warning "W" compilation-warning)
     (note    "N" compilation-info)))
  (flymake-autoresize-margins t))

(defvar-local my/eglot-missing-server nil
  "Non-nil when Eglot skipped connecting because the server was not on PATH.")

(defun my/eglot--entry-modes (spec)
  (cond ((null spec) nil)
        ((symbolp spec) (list spec))
        ((keywordp (cadr spec)) (list (car spec)))
        (t (mapcar (lambda (entry) (if (consp entry) (car entry) entry)) spec))))

(defun my/eglot--entry-program (contact)
  (cond ((stringp contact) contact)
        ((and (consp contact) (stringp (car contact))) (car contact))
        ((functionp contact)
         (let ((resolved (condition-case nil (funcall contact nil) (error nil))))
           (and (consp resolved) (stringp (car resolved)) (car resolved))))))

(defun my/eglot--contact ()
  (let ((entry
         (and major-mode
              (catch 'found
                (dolist (candidate eglot-server-programs)
                  (dolist (mode (my/eglot--entry-modes (car candidate)))
                    (when (provided-mode-derived-p major-mode mode)
                      (throw 'found candidate))))))))
    (cons entry (and entry (my/eglot--entry-program (cdr entry))))))

(defun my/eglot-ensure ()
  "Connect a local file buffer to Eglot only if its server executable exists."
  (when (and buffer-file-name
             (not (file-remote-p buffer-file-name))
             (not (derived-mode-p 'emacs-lisp-mode 'lisp-data-mode)))
    (require 'eglot)
    (unless (eglot-managed-p)
      (setq my/eglot-missing-server nil)
      (pcase-let ((`(,mapped . ,program) (my/eglot--contact)))
        (when mapped
          (cond
           ((and program (not (executable-find program)))
            (setq my/eglot-missing-server t)
            (message "[Eglot] Not started: %s not found; install manually" program))
           (t
            (condition-case err
                (eglot-ensure)
              (error
               (message "[Eglot] Not started: %s" (error-message-string err)))))))))))

(defun my/eglot-retry-after-path ()
  "Retry Eglot in buffers opened before shell PATH was imported."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and (bound-and-true-p my/eglot-missing-server)
                 buffer-file-name)
        (my/eglot-ensure)))))

;;; Code buffer ergonomics -------------------------------------------------

(defun my/prog-mode-setup ()
  "Shared setup for programming buffers: pairing, hl-line, folding, LSP."
  (electric-pair-local-mode 1)
  (hl-line-mode 1)
  (require 'hideshow)
  (ignore-errors (hs-minor-mode 1))
  (setq-local hs-adjust-block-end-function
              (lambda (beg) (max beg (1- (line-beginning-position)))))
  (my/eglot-ensure))

(add-hook 'prog-mode-hook #'my/prog-mode-setup)

(defun my/indent-bars--guard-timer (orig buf)
  "Skip stale `indent-bars' highlight timer if BUF left `indent-bars-mode'."
  (when (and (buffer-live-p buf)
             (buffer-local-value 'indent-bars-mode buf)
             (buffer-local-value 'indent-bars--offset buf))
    (funcall orig buf)))

(use-package indent-bars
  :ensure t
  :hook ((prog-mode yaml-ts-mode) . indent-bars-mode)
  :custom
  (indent-bars-prefer-character t)
  (indent-bars-color-by-depth nil)
  (indent-bars-no-descend-lists nil)
  :config
  (advice-add 'indent-bars--update-current-depth-highlight-in-buffer
              :around #'my/indent-bars--guard-timer))

(use-package rainbow-delimiters
  :ensure t
  :hook (prog-mode . rainbow-delimiters-mode))

(use-package symbol-overlay
  :ensure t
  :bind (("M-s h ." . symbol-overlay-put)
         ("M-s h n" . symbol-overlay-jump-next)
         ("M-s h b" . symbol-overlay-jump-prev)
         ("M-s h c" . symbol-overlay-remove-all))
  :config
  (setq symbol-overlay-inhibit-map t))

(use-package apheleia
  :ensure t
  :defer t)

(use-package separedit
  :ensure t
  :defer t
  :bind (("C-c '" . separedit))
  :custom
  (separedit-default-mode 'markdown-mode))

;;; Generic code leader bindings -------------------------------------------

(dolist (spec
         '(("c a" eglot-code-actions             "Code actions"      "eglot")
           ("c r" eglot-rename                   "Rename symbol"     "eglot")
           ("c f" eglot-format                   "Format code"       "eglot")
           ("c l" eglot                          "Connect LSP"       "eglot")
           ("c q" eglot-shutdown                 "Disconnect LSP"    "eglot")
           ("c R" eglot-reconnect                "Reconnect LSP"     "eglot")
           ("c d" flymake-show-buffer-diagnostics "Buffer diagnostics" "flymake")
           ("c g" evil-goto-definition           "Go to definition")
           ("c G" xref-find-references           "Find references")
           ("c b" xref-go-back                   "Go back")
           ("s d" consult-flymake                "Search diagnostics")
           ("s H" symbol-overlay-put             "Mark / unmark symbol")
           ("s n" symbol-overlay-jump-next       "Next same symbol")
           ("s p" symbol-overlay-jump-prev       "Previous same symbol")
           ("s u" symbol-overlay-remove-all      "Clear symbol marks")
           ("u d" flymake-mode                   "Toggle diagnostics")))
  (apply #'my/leader-def spec))

;;; Activation -------------------------------------------------------------

(defun my/lang-base-activate-treesit ()
  "Apply `my/treesit-enabled-ts-modes' and point grammar downloads to var/."
  (require 'treesit)
  (setopt treesit-enabled-modes my/treesit-enabled-ts-modes)
  (setq treesit--install-language-grammar-out-dir-history
        (list (no-littering-expand-var-file-name "treesit/"))))

(defun my/lang-base-activate-formatting ()
  "Enable async format-on-save via Apheleia (except `emacs-lisp-mode')."
  (require 'apheleia)
  (setq apheleia-mode-alist
        (assq-delete-all 'emacs-lisp-mode apheleia-mode-alist))
  (apheleia-global-mode 1))

(provide 'lang-base)

;;; lang-base.el ends here
