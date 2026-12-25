return {
  server = "clangd",
  executable = "clangd",
  config = {
    cmd = {
      "clangd",
      "--background-index",
      "--clang-tidy",
      "--all-scopes-completion",
      "--completion-style=detailed",
      "--header-insertion=never",
      "--pch-storage=memory",
      "--enable-config",
    },
    filetypes = { "c", "cpp", "objc", "objcpp" },
    root_markers = {
      "compile_commands.json",
      "compile_flags.txt",
      ".clangd",
      "CMakeLists.txt",
      "meson.build",
      "Makefile",
      ".git",
    },
    on_attach = function(client, bufnr)
      if client:supports_method("textDocument/inlayHint") then
        vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
      end
    end,
  },
}
