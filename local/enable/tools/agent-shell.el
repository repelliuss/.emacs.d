;;; agent-shell.el -*- lexical-binding: t; -*-

(enable-if (not rps-system-android-p))

;; npm ships with nodejs itself, so no separate binary/setup step is
;; needed the way pnpm required.
(store-thread
  (store-install "nodejs")
  :then
  (store-register store-current-system 'npm
    :query (lambda (name) (= 0 (call-process "npm" nil nil nil "view" name "version")))
    :check (lambda (name) (= 0 (call-process "npm" nil nil nil "list" "-g" name)))
    :install (lambda (name ctx)
               (store-async-install-process ctx (format "npm:%s" name)
                 (if rps-system-windows-p
                     (list "npm" "install" "-g" name)
                   (list "sudo" "npm" "install" "-g" name))
                 :on-success (lambda () (store-install-ok ctx))))
    :update (lambda (name ctx)
              (store-async-install-process ctx (format "npm:update:%s" name)
                (if rps-system-windows-p
                    (list "npm" "update" "-g" name)
                  (list "sudo" "npm" "update" "-g" name))
                :on-success (lambda () (store-update-ok ctx))))
    :uninstall (lambda (name ctx)
                 (store-async-process (format "npm:remove:%s" name)
                     (if rps-system-windows-p
                         (list "npm" "uninstall" "-g" name)
                       (list "sudo" "npm" "uninstall" "-g" name))
                   :on-success (lambda () (store-uninstall-ok ctx))
                   :on-fail (lambda () (store-uninstall-fail ctx)))))
  
  :then
  (store-install "claude-code"
    :npm '(:name "@anthropic-ai/claude-code")
    :skip '(:system android))

  :then
  (store-install "claude-agent-acp"
    :npm '(:name "@agentclientprotocol/claude-agent-acp"))

  :then
  ;; opencode-ai's package.json restricts `os' to
  ;; darwin/linux/win32 and Termux node reports `android' —
  ;; npm refuses the install outright there.
  (store-install "opencode"
    :npm '(:name "opencode/cli")
    :skip '(:system android)))

(cfg-pkg agent-shell
  (:bind rps-keymap-leader
         (:autoload "a" #'agent-shell
                    "A" #'agent-shell-new-shell))

  (:opt agent-shell-dot-subdir-function #'rps-agent-shell-dot-subdir-function
        agent-shell-status-kind-label-function #'agent-shell--inverse-icon-status-kind-label
        agent-shell-prefer-viewport-interaction nil)

  (when rps-system-wsl-p
    (:opt agent-shell-inhibit-system-sleep nil))

  (when rps-user-work-p
    (:prepend exec-path (file-name-concat (getenv "LOCALAPPDATA") "opencode"))
    (:opt agent-shell-preferred-agent-config '(preselect . opencode)))

  (when rps-user-home-desktop-p
    (:opt agent-shell-preferred-agent-config '(preselect . claude-code)))

  (when rps-system-windows-p
    (:opt agent-shell-path-resolver-function #'rps-agent-shell-resolve-path-for-windows))

  (:after-this
    (:bind rps-keymap-leader "a" #'agent-shell)))

(store-thread
  (store-install "texlive"
    :xbps '(:name "texlive-full")
    :skip '(:system android))

  :then
  (store-install "dvisvgm"
    :skip '(:system android)))

(cfg-pkg (:elpaca latex-to-svg-backend
                    :host github
                    :repo "alberti42/latex-to-svg-backend"))

(cfg-pkg (:elpaca agent-shell-math-renderer
                  :host github
                  :repo "alberti42/agent-shell-math-renderer")
  (:opt agent-shell-math-renderer-render-submitted-prompts t
        agent-shell-math-renderer-render-inline-dollar nil)
  (:hook-into agent-shell-mode)
  (:hook-to 'enable-theme-functions #'agent-shell-math-renderer-on-theme-change))

(cfg-pkg emcp
  (:opt emcp-default-profile 'full-control)
  (:after agent-shell
    (:prepend agent-shell-mcp-servers '((name . "emcp")
                                        (type . "http")
                                        (headers . ())
                                        (url . (lambda ()
                                                 (require 'emcp)
                                                 (let ((server (emcp-start emcp-default-profile)))
                                                   (emcp-server-url server))))))))

(cfg-pkg (:elpaca agent-shell-queue-transient
                  :host github
                  :repo "mrcnski/agent-shell-queue-transient")
  (:hook-into agent-shell-mode)
  (:after agent-shell
    (:bind agent-shell-mode-map
           "C-<return>" #'agent-shell-queue-transient)))

(store-install "mermaid"
  :npm '(:name "@mermaid-js/mermaid-cli")
  :explicit t)

(cfg-pkg (:elpaca agent-ui
                  :host github
                  :repo "smyrgeorge/agent-ui"
                  :files (:defaults "bin" "skills" "assets"))
  (:hook-into agent-shell-mode)
  (setenv "EMACSCLIENT" (executable-find "emacsclient"))
  (setq agent-ui-command (expand-file-name "local/bin/agent-ui.cmd" user-emacs-directory))
  ;; agent-ui spawns Emacs via (expand-file-name invocation-name ...), which lacks ".exe" here.
  (when (eq system-type 'windows-nt)
    (setq invocation-name "emacs.exe"))
  (:after agent-ui
    ;; agent-ui-mcp.el hardcodes bin/agent-ui, which Windows cannot execute. Advice cannot
    ;; intercept agent-ui's same-file calls, so register our own patched entry instead.
    (setq agent-ui-mcp nil)
    (defun rps-agent-ui-mcp-register ()
      (agent-ui--mcp-unregister)
      (let ((server (agent-ui-mcp-server)))
        (cl-callf (lambda (args)
                    (append (butlast args 2)
                            (list "--eval" (format "(setq agent-ui-mcp-command %S)" agent-ui-command))
                            (last args 2)))
            (alist-get 'args server))
        (setq agent-shell-mcp-servers (append agent-shell-mcp-servers (list server))
              agent-ui-agent-mcp t)))
    (add-hook 'agent-ui-mode-hook
              (lambda () (when agent-ui-mode (rps-agent-ui-mcp-register))))
    (when agent-ui-mode
      (rps-agent-ui-mcp-register)))
  ;; Popper's side window cannot hold agent-ui's pane layout, so canvases go through
  ;; `display-buffer' and the rule below puts them under the agent-shell popup.
  ;; Canvases are global buffers: show one only in a tab where its session is shown.
  (:after agent-ui-canvas
    (defun rps-agent-ui-canvas-of (session)
      (get-buffer (concat "Agent UI: " (buffer-name session))))
    (defun rps-agent-ui-display-canvas (canvas)
      (when (seq-some (lambda (w) (eq canvas (rps-agent-ui-canvas-of (window-buffer w))))
                      (window-list nil 'nomini))
        (agent-ui-display-canvas canvas)))
    (defun rps-agent-ui-sync-tab (&rest _)
      (dolist (w (window-list nil 'nomini))
        (when-let* ((canvas (rps-agent-ui-canvas-of (window-buffer w)))
                    ((not (get-buffer-window canvas))))
          (save-selected-window (rps-agent-ui-display-canvas canvas)))))
    (setq agent-ui-display-function #'rps-agent-ui-display-canvas)
    (add-hook 'tab-bar-tab-post-select-functions #'rps-agent-ui-sync-tab)
    ;; Canvas images are sized to one line height; extra line spacing makes them overlap.
    (add-hook 'agent-ui-canvas-mode-hook (lambda () (setq-local line-spacing 0)))))

(cfg-pkg (:elpaca agent-shell-consult
                  :host github
                  :repo "Gleek/agent-shell-consult")
  (:bind rps-keymap-buffer
         "a" #'agent-shell-consult))

(defun rps-agent-shell-dot-subdir-function (subdir)
  (expand-file-name (file-name-concat ".agent-shell"
                                      (or (file-remote-p default-directory 'host) (system-name))
                                      (file-name-nondirectory (directory-file-name (agent-shell-cwd)))
                                      subdir)
                    rps-dir-cache))

(defun rps-agent-shell-resolve-path-for-windows (path)
  (let ((p (string-replace "/" "\\" path)))
    (when (string-match "^[a-z]" p)
      (setq p (replace-match (upcase (match-string 0 p)) t t p)))
    p))
