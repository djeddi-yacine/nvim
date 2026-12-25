return {
  server = "lean",
  executable = "lake",
  config = {
    cmd = { "lake", "serve" },
    filetypes = { "lean" },
    root_markers = { "lakefile.lean", "lakefile.toml", "lean-toolchain", "lake-manifest.json", ".git" },
  },
}
