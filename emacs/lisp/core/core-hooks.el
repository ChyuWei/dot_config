;;; core-hooks.el --- Named startup hooks and DAG scheduler -*- lexical-binding: t; -*-

;;; Commentary:

;; Named one-shot startup hooks relaying Emacs's native lifecycle hooks:
;;
;;   my/after-init-hook   <- after-init-hook
;;   my/first-file-hook   <- first find-file-hook
;;   my/startup-hook      <- emacs-startup-hook
;;   my/window-ready-hook <- window-setup-hook
;;   my/idle-hook         <- idle timer (after `my/init-idle-delay')
;;
;; `my/dag-wire' registers nodes for a hook stage in topological order:
;; zero-dependency nodes run first (preserving declaration order), and
;; `:after (DEP ...)' edges guarantee downstream nodes run strictly after
;; their prerequisites.  Cycles and missing dependencies fail loudly.

;;; Code:

(defgroup my nil
  "Personal Emacs configuration."
  :group 'convenience)

(defvar my/after-init-hook nil
  "Hook run once right after init.el has been loaded.")

(defvar my/first-file-hook nil
  "Hook run once when the first file buffer is visited.")

(defvar my/startup-hook nil
  "Hook run once from `emacs-startup-hook'.")

(defvar my/window-ready-hook nil
  "Hook run once from `window-setup-hook'.")

(defvar my/idle-hook nil
  "Hook run once after Emacs settles idle for `my/init-idle-delay' seconds.")

(defcustom my/init-idle-delay 1
  "Seconds of idle time before `my/idle-hook' runs."
  :type 'number
  :group 'my)

(defconst my/init--hook-order
  '(my/after-init-hook
    my/first-file-hook
    my/startup-hook
    my/window-ready-hook
    my/idle-hook)
  "Ordered list of startup hooks walked by `my/init-run-all'.")

(defvar my/init--completed-hooks nil
  "Startup hooks that have already run in this session.")

(defvar my/init--idle-timer nil
  "Timer firing `my/idle-hook'.")

(defvar my/dag--stages nil
  "Alist of (HOOK . ORDERED-SPECS) recorded by `my/dag-wire' for inspection.")

(defvar my/dag--timings (make-hash-table :test #'eq)
  "Map of activation function symbol to its last execution time in ms.")

;;; DAG topological sort & wiring ------------------------------------------

(defun my/dag--parse-spec (spec)
  "Normalize SPEC `(NAME FN [:after DEPS])' into `(NAME FN DEPS)'."
  (let* ((name (nth 0 spec))
         (fn   (nth 1 spec))
         (rest (nthcdr 2 spec))
         (after (plist-get rest :after)))
    (unless (symbolp name)
      (error "DAG node name must be a symbol: %S" spec))
    (unless (fboundp fn)
      (error "DAG node %S references undefined function %S" name fn))
    (list name fn (delete-dups (copy-sequence (if (listp after) after (list after)))))))

(defun my/dag--topo-sort (specs)
  "Return parsed SPECS in stable topological order (zero-indegree first).
Signals an error on duplicate names, unknown dependencies, or cycles."
  (let* ((nodes (mapcar #'my/dag--parse-spec specs))
         (by-name (make-hash-table :test #'eq))
         (indegree (make-hash-table :test #'eq))
         (dependents (make-hash-table :test #'eq))
         (ready nil)
         (ordered nil))
    (dolist (node nodes)
      (let ((name (nth 0 node)))
        (when (gethash name by-name)
          (error "Duplicate DAG node: %S" name))
        (puthash name node by-name)
        (puthash name 0 indegree)))
    (dolist (node nodes)
      (let ((name (nth 0 node))
            (deps (nth 2 node)))
        (dolist (dep deps)
          (unless (gethash dep by-name)
            (error "DAG node %S depends on unknown node %S" name dep))
          (puthash name (1+ (gethash name indegree)) indegree)
          (puthash dep (append (gethash dep dependents) (list name)) dependents))))
    ;; Preserve declaration order among zero-indegree nodes.
    (dolist (node nodes)
      (when (zerop (gethash (nth 0 node) indegree))
        (setq ready (append ready (list (nth 0 node))))))
    (while ready
      (let ((curr (pop ready)))
        (push (gethash curr by-name) ordered)
        (dolist (next (gethash curr dependents))
          (let ((deg (1- (gethash next indegree))))
            (puthash next deg indegree)
            (when (zerop deg)
              (setq ready (append ready (list next))))))))
    (unless (= (length ordered) (length nodes))
      (error "Cycle detected in startup DAG"))
    (nreverse ordered)))

(defun my/dag-wire (hook &rest specs)
  "Topologically sort SPECS and install their functions onto HOOK.
Replaces any previous functions on HOOK so reloading `init.el' is idempotent."
  (let ((ordered (my/dag--topo-sort specs)))
    (set hook (mapcar #'cadr ordered))
    (setf (alist-get hook my/dag--stages) ordered)
    ordered))

(defun my/hooks-describe ()
  "Display the resolved topological startup DAG and per-node timings."
  (interactive)
  (with-help-window "*Startup DAG*"
    (princ "Startup Lifecycle DAG (zero-dependency nodes run first):\n\n")
    (dolist (hook my/init--hook-order)
      (when-let* ((ordered (alist-get hook my/dag--stages)))
        (princ (format "%s\n" hook))
        (let ((idx 0))
          (dolist (node ordered)
            (setq idx (1+ idx))
            (pcase-let ((`(,name ,fn ,deps) node))
              (let ((ms (gethash fn my/dag--timings)))
                (princ (format "  %2d. %-14s %7s  %-36s%s\n"
                               idx name
                               (if ms (format "%5.1fms" ms) "   --  ")
                               fn
                               (if deps (format "  (after: %S)" deps) "")))))))
        (princ "\n")))))

;;; One-shot lifecycle relays ----------------------------------------------

(defun my/init-run-hook-once (hook)
  "Run HOOK at most once per session, isolating errors and recording timings."
  (unless (memq hook my/init--completed-hooks)
    (push hook my/init--completed-hooks)
    (dolist (fn (symbol-value hook))
      (let ((start (float-time)))
        (condition-case err
            (funcall fn)
          (error
           (display-warning 'init
                            (format "%s (%s) failed: %s"
                                    hook fn (error-message-string err))
                            :error)))
        (puthash fn (* 1000.0 (- (float-time) start)) my/dag--timings)))))

(defun my/init-run-all ()
  "Run all remaining startup hooks in order (for batch mode / reload)."
  (interactive)
  (dolist (hook my/init--hook-order)
    (my/init-run-hook-once hook)))

(defun my/reload-config ()
  "Re-read init.el and re-run the startup hooks."
  (interactive)
  (let ((start (float-time)))
    (condition-case err
        (progn
          (load (expand-file-name "init.el" user-emacs-directory) nil t)
          (setq my/init--completed-hooks nil)
          (my/init-run-all)
          (message "Config reloaded (%d ms)"
                   (round (* 1000 (- (float-time) start)))))
      (error
       (message "Reload failed; startup hooks not rerun: %s"
                (error-message-string err))))))

(defun my/init--schedule-idle-hook ()
  "Schedule `my/idle-hook' once Emacs becomes idle."
  (when (timerp my/init--idle-timer)
    (cancel-timer my/init--idle-timer))
  (setq my/init--idle-timer
        (run-with-idle-timer
         my/init-idle-delay nil #'my/init-run-hook-once 'my/idle-hook)))

(defun my/init--on-after-init ()
  (my/init-run-hook-once 'my/after-init-hook)
  (my/init--schedule-idle-hook))

(defun my/init--on-first-file ()
  (remove-hook 'find-file-hook #'my/init--on-first-file)
  (my/init-run-hook-once 'my/first-file-hook))

(defun my/init--on-startup ()
  (my/init-run-hook-once 'my/startup-hook))

(defun my/init--on-window-ready ()
  (my/init-run-hook-once 'my/window-ready-hook))

(add-hook 'after-init-hook    #'my/init--on-after-init)
(add-hook 'find-file-hook     #'my/init--on-first-file)
(add-hook 'emacs-startup-hook #'my/init--on-startup)
(add-hook 'window-setup-hook  #'my/init--on-window-ready)

(provide 'core-hooks)

;;; core-hooks.el ends here
