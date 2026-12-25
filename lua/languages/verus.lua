local function inlay_hints(client, bufnr)
  if client:supports_method("textDocument/inlayHint") then
    vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
  end
end

local verus = vim.fn.exepath("verus")

return {
  server = "verus_analyzer",
  executable = "verus-analyzer",
  config = {
    cmd = { "verus-analyzer" },
    cmd_env = verus ~= "" and { VERUS_BINARY_PATH = verus } or nil,
    filetypes = { "rust" },
    root_markers = { "Cargo.toml", "rust-project.json", ".git" },
    on_attach = inlay_hints,
  },
}
