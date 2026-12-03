;;; lang-rust.el --- Rust language configuration -*- lexical-binding: t; -*-

;;; Commentary:

;; Self-contained Rust module:
;;   - Tree-sitter `rust-ts-mode' registration
;;   - `cargo-transient' workflow menu and direct Cargo actions
;;   - Polymorphic `SPC m' local-leader bindings for `rust-mode' / `rust-ts-mode'

;;; Code:

(declare-function cargo-transient "cargo-transient")
(declare-function my/local-leader-def "editor-keys")
(declare-function my/treesit-register "lang-base")

(my/treesit-register 'rust-ts-mode)

(use-package cargo-transient
  :ensure t
  :defer t)

(with-eval-after-load 'rust-mode
  (defvar rust-mode-map)
  (define-key rust-mode-map (kbd "C-c m") #'cargo-transient))

(with-eval-after-load 'rust-ts-mode
  (defvar rust-ts-mode-map)
  (define-key rust-ts-mode-map (kbd "C-c m") #'cargo-transient))

(my/local-leader-def
 '(rust-mode rust-ts-mode)
 '("m" cargo-transient        "Cargo menu"  "cargo-transient")
 '("c" cargo-transient-check  "Cargo check" "cargo-transient")
 '("b" cargo-transient-build  "Cargo build" "cargo-transient")
 '("t" cargo-transient-test   "Cargo test"  "cargo-transient")
 '("r" cargo-transient-run    "Cargo run"   "cargo-transient")
 '("l" cargo-transient-clippy "Clippy"      "cargo-transient")
 '("f" cargo-transient-fmt    "Cargo fmt"   "cargo-transient"))

(provide 'lang-rust)

;;; lang-rust.el ends here
