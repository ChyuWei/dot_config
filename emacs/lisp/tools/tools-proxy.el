;;; tools-proxy.el --- Per-session HTTP(S) proxy toggle -*- lexical-binding: t; -*-

;;; Commentary:

;; Temporary, per-session proxy switch (`SPC u p' / `M-x my/proxy-toggle')
;; updating both subprocess env vars and Emacs's `url-proxy-services'.
;; Exposes an allocation-free cached predicate for the modeline (`🫡').

;;; Code:

(declare-function my/leader-def "editor-keys")
(declare-function url-generic-parse-url "url-parse")
(declare-function url-host "url-parse")
(declare-function url-port "url-parse")

(defcustom my/proxy-url "http://127.0.0.1:10808"
  "Default proxy URL used by `my/proxy-enable'."
  :type 'string
  :group 'environment)

(defconst my/proxy-env-vars
  '("http_proxy" "https_proxy" "HTTP_PROXY" "HTTPS_PROXY")
  "Environment variables managed by `my/proxy-enable' / `my/proxy-disable'.")

(defvar my/proxy--saved nil)
(defvar my/proxy--saved-url-proxy nil)
(defvar my/proxy--active-cache nil)

(defun my/proxy--compute-enabled-p ()
  "Compute whether proxy env vars or `url-proxy-services' are active."
  (or (catch 'active
        (dolist (name my/proxy-env-vars)
          (let ((value (getenv name)))
            (when (and value (not (string-empty-p value)))
              (throw 'active t)))))
      (and (bound-and-true-p url-proxy-services) t)))

(defun my/proxy--refresh-cache ()
  "Refresh `my/proxy--active-cache' from the current environment."
  (setq my/proxy--active-cache (my/proxy--compute-enabled-p)))

(defun my/proxy-enabled-p ()
  "Return non-nil when traffic is currently tunnelled through a proxy."
  (my/proxy--compute-enabled-p))

(defun my/proxy-enabled-cached-p ()
  "Allocation-free proxy check for modeline redraws."
  my/proxy--active-cache)

(defun my/proxy--url-proxy-services (url)
  "Convert URL into a `url-proxy-services' alist."
  (require 'url-parse)
  (let* ((parsed (url-generic-parse-url
                  (if (string-match-p "\\`[a-zA-Z][a-zA-Z0-9+.-]*://" url)
                      url
                    (concat "http://" url))))
         (host (url-host parsed))
         (proxy (and host (format "%s:%s" host (or (url-port parsed) 80)))))
    (unless proxy (user-error "Cannot find a proxy host in %s" url))
    `(("no_proxy" . "^\\(localhost\\|127\\.0\\.0\\.1\\|::1\\)")
      ("http" . ,proxy)
      ("https" . ,proxy))))

(defun my/proxy-enable (&optional url)
  "Enable proxy at URL (default `my/proxy-url') for Emacs and subprocesses."
  (interactive (list (read-string "Proxy URL: " my/proxy-url)))
  (let* ((url (or url my/proxy-url))
         (services (my/proxy--url-proxy-services url)))
    (unless my/proxy--saved
      (setq my/proxy--saved
            (mapcar (lambda (name) (cons name (getenv name))) my/proxy-env-vars)
            my/proxy--saved-url-proxy (bound-and-true-p url-proxy-services)))
    (dolist (name my/proxy-env-vars)
      (setenv name url))
    (setq url-proxy-services services)
    (my/proxy--refresh-cache)
    (message "Proxy enabled: %s" url)
    url))

(defun my/proxy-disable ()
  "Disable the session proxy and restore prior settings."
  (interactive)
  (cond
   (my/proxy--saved
    (dolist (name my/proxy-env-vars)
      (setenv name (cdr (assoc name my/proxy--saved))))
    (setq url-proxy-services my/proxy--saved-url-proxy
          my/proxy--saved nil
          my/proxy--saved-url-proxy nil)
    (my/proxy--refresh-cache)
    (message "Proxy disabled; environment restored"))
   (t
    (dolist (name my/proxy-env-vars)
      (setenv name nil))
    (setq url-proxy-services nil)
    (my/proxy--refresh-cache)
    (message "Proxy disabled"))))

(defun my/proxy-toggle (&optional url)
  "Toggle proxy at URL (default `my/proxy-url'; prefix arg prompts)."
  (interactive (list (when current-prefix-arg
                       (read-string "Proxy URL: " my/proxy-url))))
  (if (my/proxy-enabled-p)
      (my/proxy-disable)
    (my/proxy-enable (or url my/proxy-url)))
  (force-mode-line-update t)
  (my/proxy-enabled-p))

(defun my/tools-proxy-activate ()
  "Sync cached proxy indicator from the imported environment."
  (my/proxy--refresh-cache))

(my/leader-def "u p" #'my/proxy-toggle "Toggle proxy (modeline shows 🫡)")

(provide 'tools-proxy)

;;; tools-proxy.el ends here
