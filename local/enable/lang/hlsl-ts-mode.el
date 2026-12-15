;;; hlsl-ts-mode.el -*- lexical-binding: t; -*-

(cfg-pkg (:elpaca dxc-disasm
                  :host github
                  :repo "repelliuss/dxc-disasm")
  (dxc-disasm-follow-mode 1)
  (dxc-disasm-auto-refresh-mode 1))

(cfg-pkg (:elpaca lsp-hlsl
                  :host github
                  :repo "repelliuss/lsp-hlsl")
  (:after-this
    (:bind lsp-hlsl-mode-map "M-l ." #'lsp-hlsl-menu)))

(cfg-pkg (:require (:elpaca hlsl-ts-mode
                            :host github
                            :repo "repelliuss/hlsl-ts-mode"))
  (:after lsp-mode
    (:require lsp-shader-sense lsp-hlsl-lsp-mode)
    (:hook-to 'hlsl-ts-mode #'lsp-deferred)))

