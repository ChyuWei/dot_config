;;; ui-completion.el --- Minibuffer, in-buffer completion and outline -*- lexical-binding: t; -*-

;;; Commentary:

;; Composable completion & navigation stack:
;;   - Minibuffer: vertico (fixed height, directory, repeat) + orderless +
;;                 marginalia + consult + embark + consult-zoxide
;;   - In-buffer : corfu + cape + tempel (auto in code, manual in prose)
;;   - Outline   : consult heading jump + on-demand `imenu-list' sidebar
;;   - Discovery : aligned-column `which-key'

;;; Code:

(declare-function consult-imenu "consult")
(declare-function consult-org-heading "consult-org")
(declare-function imenu--subalist-p "imenu")
(declare-function my/leader-def "editor-keys")
(defvar imenu-list--imenu-entries)
(defvar which-key-add-column-padding)
(defvar which-key-min-column-description-width)

;;; Search & completion styles ---------------------------------------------

(setq consult-fd-args
      '((if (executable-find "fdfind" 'remote) "fdfind" "fd")
        "--color=never" "--full-path" "--hidden" "--exclude" ".git"))

(use-package orderless
  :ensure t
  :defer t
  :init
  (setq completion-styles '(orderless basic)
        completion-category-defaults nil
        completion-category-overrides
        '((file (styles basic partial-completion)))))

;;; Minibuffer completion --------------------------------------------------

(use-package vertico
  :ensure t
  :defer t
  :custom
  (vertico-cycle t)
  (vertico-count 10)
  ;; Fixed height: never shrink or expand the minibuffer as candidates change.
  (vertico-resize nil))

(use-package vertico-directory
  :after vertico
  :ensure nil
  :bind (:map vertico-map
              ("RET" . vertico-directory-enter)
              ("DEL" . vertico-directory-delete-char)
              ("M-DEL" . vertico-directory-delete-word))
  :hook (rfn-eshadow-update-overlay . vertico-directory-tidy))

(use-package vertico-repeat
  :after vertico
  :ensure nil
  :hook (minibuffer-setup . vertico-repeat-save))

(use-package vertico-mouse
  :after vertico
  :ensure nil
  :config
  (vertico-mouse-mode 1))

(use-package marginalia
  :ensure t
  :defer t
  :custom
  (marginalia-align 'right))

(use-package consult
  :ensure t
  :bind (("M-y" . consult-yank-pop))
  :custom
  (consult-preview-key '(:debounce 0.2 any))
  (consult-narrow-key "<"))

(use-package embark
  :ensure t
  :bind (:map minibuffer-local-map
              ("C-." . embark-act)
              ("C-;" . embark-dwim))
  :config
  (setq prefix-help-command #'embark-prefix-help-command))

(use-package embark-consult
  :ensure t
  :after (embark consult)
  :hook (embark-collect-mode . consult-preview-at-point-mode))

(use-package consult-zoxide
  :ensure t
  :defer t)

;;; In-buffer completion & templates ---------------------------------------

(use-package corfu
  :ensure t
  :defer t
  :bind (:map corfu-map
              ("C-d" . corfu-info-documentation)
              ("M-." . corfu-info-location))
  :custom
  (corfu-auto t)
  (corfu-auto-delay 0.25)
  (corfu-auto-prefix 2)
  (corfu-cycle t)
  (corfu-preselect 'valid)
  (corfu-on-exact-match nil)
  (corfu-quit-no-match 'separator)
  (corfu-popupinfo-delay '(0.6 . 0.3)))

;; File-path and dabbrev completion as fallbacks after major-mode/LSP CAPFs.
;; In prose (`text-mode'), keep completion manual (TAB / C-M-i) so macOS NS
;; does not churn child-frames while typing.
(defun my/completion-setup-prog ()
  "Append file-path and dabbrev fallbacks after LSP/major-mode CAPFs."
  (add-hook 'completion-at-point-functions #'cape-file 80 t)
  (add-hook 'completion-at-point-functions #'cape-dabbrev 90 t))

(defun my/completion-setup-text ()
  "Use manual Corfu in prose with file-path and dabbrev fallbacks."
  (setq-local corfu-auto nil)
  (add-hook 'completion-at-point-functions #'cape-file 80 t)
  (add-hook 'completion-at-point-functions #'cape-dabbrev 90 t))

(use-package cape
  :ensure t
  :defer t
  :init
  (add-hook 'prog-mode-hook #'my/completion-setup-prog)
  (add-hook 'text-mode-hook #'my/completion-setup-text))

(defun my/tempel-setup-completion ()
  "Offer exact template-name matches ahead of Eglot/buffer completion."
  (add-hook 'completion-at-point-functions #'tempel-expand -90 t))

(use-package tempel
  :ensure t
  :commands (tempel-expand tempel-complete tempel-insert)
  :bind (("M-+" . tempel-complete)
         ("M-*" . tempel-insert))
  :hook ((prog-mode text-mode conf-mode) . my/tempel-setup-completion))

(use-package tempel-collection
  :ensure t
  :after tempel)

;;; Heading jump & outline sidebar -----------------------------------------

(defun my/jump-to-heading ()
  "Jump to a heading or symbol, using Org's heading list when in `org-mode'."
  (interactive)
  (if (derived-mode-p 'org-mode)
      (consult-org-heading)
    (consult-imenu)))

(use-package imenu-list
  :ensure t
  :defer t
  :init
  (setq imenu-list-position 'right
        imenu-list-size 26
        imenu-list-auto-update t
        imenu-list-idle-update-delay 0.5))

(defun my/imenu-clean-tree (entries)
  "Return a copy of Imenu ENTRIES without synthetic or duplicate nodes."
  (require 'imenu)
  (let (result previous-parent-heading)
    (dolist (entry entries)
      (let ((name (substring-no-properties (car entry))))
        (cond
         ((member name '("." "-"))
          (when (imenu--subalist-p entry)
            (dolist (child (my/imenu-clean-tree (cdr entry)))
              (push child result)))
          (setq previous-parent-heading nil))
         ((imenu--subalist-p entry)
          (push (cons (car entry)
                      (my/imenu-clean-tree (cdr entry)))
                result)
          (setq previous-parent-heading name))
         ((equal name previous-parent-heading)
          (setq previous-parent-heading nil))
         (t
          (push entry result)
          (setq previous-parent-heading nil)))))
    (nreverse result)))

(defun my/imenu-list-clean-entries (orig &rest args)
  "Clean synthetic/duplicate entries from `imenu-list' after ORIG runs."
  (apply orig args)
  (setq imenu-list--imenu-entries
        (my/imenu-clean-tree imenu-list--imenu-entries)))

(advice-add 'imenu-list-collect-entries :around #'my/imenu-list-clean-entries)

(defun my/consult-imenu-drop-pseudo (orig &rest args)
  "Drop synthetic \".\" Imenu entries produced by ORIG."
  (let (filtered)
    (dolist (candidate (apply orig args) (nreverse filtered))
      (let ((name (substring-no-properties (car candidate))))
        (unless (or (equal name ".")
                    (string-suffix-p " ." name))
          (push candidate filtered))))))

(advice-add 'consult-imenu--compute :around #'my/consult-imenu-drop-pseudo)

;; Outline & jump leader entries owned by this module.
(my/leader-def "s s" #'my/jump-to-heading      "Jump to heading / symbol")
(my/leader-def "c s" #'imenu-list-smart-toggle "Toggle symbol outline")

;;; Fixed-width columns for which-key --------------------------------------

(defvar my/which-key--fixed-key-width nil)
(defvar my/which-key--fixed-desc-width nil)

(defun my/which-key--max-width (rows index)
  (let ((width 0))
    (dolist (row rows width)
      (let ((value (nth index row)))
        (when (stringp value)
          (setq width (max width (string-width value))))))))

(defun my/which-key--list-to-pages-fixed (orig keys avl-lines avl-width)
  (let ((my/which-key--fixed-key-width (my/which-key--max-width keys 0))
        (my/which-key--fixed-desc-width (my/which-key--max-width keys 2)))
    (funcall orig keys avl-lines avl-width)))

(defun my/which-key--pad-column-fixed (orig col-keys avl-width)
  (if (and my/which-key--fixed-key-width my/which-key--fixed-desc-width)
      (let* ((key-width (+ which-key-add-column-padding
                           my/which-key--fixed-key-width))
             (sep-width (my/which-key--max-width col-keys 1))
             (desc-width (min (- avl-width key-width sep-width)
                              (max my/which-key--fixed-desc-width
                                   which-key-min-column-description-width)))
             (format (concat "%" (int-to-string key-width) "s%s%s")))
        (cons (+ key-width sep-width desc-width)
              (mapcar (lambda (row)
                        (let ((key (nth 0 row))
                              (separator (nth 1 row))
                              (description (nth 2 row)))
                          (concat (format format key separator description)
                                  (make-string
                                   (max (- desc-width (string-width description)) 0)
                                   ?\s))))
                      col-keys)))
    (funcall orig col-keys avl-width)))

(use-package which-key
  :ensure nil
  :defer t
  :custom
  (which-key-idle-delay 0.4)
  (which-key-idle-secondary-delay 0.05)
  (which-key-popup-type 'side-window)
  (which-key-side-window-location 'bottom)
  (which-key-side-window-max-height 0.35)
  (which-key-show-prefix 'left)
  (which-key-sort-order 'which-key-prefix-then-key-order)
  (which-key-sort-uppercase-first nil)
  (which-key-max-description-length 36)
  (which-key-separator "  ")
  (which-key-add-column-padding 0)
  :config
  (advice-add 'which-key--list-to-pages :around #'my/which-key--list-to-pages-fixed)
  (advice-add 'which-key--pad-column   :around #'my/which-key--pad-column-fixed))

;;; Activation -------------------------------------------------------------

(defun my/ui-completion-activate ()
  "Enable Vertico, Marginalia, Corfu, and Which-key before the first input."
  (require 'vertico)
  (vertico-mode 1)
  (require 'marginalia)
  (marginalia-mode 1)
  (require 'corfu)
  (global-corfu-mode 1)
  (corfu-popupinfo-mode 1)
  (which-key-mode 1))

(provide 'ui-completion)

;;; ui-completion.el ends here
