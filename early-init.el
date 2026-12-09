;;; early-init.el --- -*- lexical-binding: t; -*-

(add-to-list 'load-path (expand-file-name "local/package/enable" user-emacs-directory))

(defvar enable-config-file (concat user-emacs-directory "local/enable/config.el"))
(require 'enable)
(require 'enable-catalog)

(enable-module :local :path (concat user-emacs-directory "local/enable/"))
(enable :early)
(elpaca-wait)

;; TODO: lsp etc for some reason requires pdf info and if not installed or rebuilt blocks some hooks as errors
;; TODO: lsp cpp requires clang-tools-extra23 on void linux1
