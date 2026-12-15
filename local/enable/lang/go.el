;;; go.el -*- lexical-binding: t; -*-

(store-install "go"
  :skip '(:system android))

(cfg-pkg go-template-mode)
(cfg-pkg go-template-helper-mode
  (:hook-to 'yaml-ts-mode #'rps-go-template-helper-maybe-enable))

(cfg go-ts-mode
  (:prepend exec-path (or (getenv "GOBIN") (:join-d rps-dir-home "go" "bin")))
  (:opt go-ts-mode-indent-offset 4)
  (:after lsp-mode
    (:hook #'lsp-deferred #'lsp-inlay-hints-mode)))


(defun rps-go-template-helper-maybe-enable ()
  "Enable template highlighting in Helm YAML templates."
  (when (and buffer-file-name
             (string-match-p
              (rx "/templates/" (* any) "." (or "yaml" "yml") eos)
              buffer-file-name))
    (go-template-helper-mode 1)))

