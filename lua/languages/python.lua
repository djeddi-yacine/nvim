return {
  servers = {
    {
      server = "ty",
      executable = "ty",
      config = {
        cmd = { "ty", "server" },
        filetypes = { "python" },
        root_markers = { "pyproject.toml", "uv.lock", "ty.toml", ".git" },
      },
    },
    {
      server = "ruff",
      executable = "ruff",
      config = {
        cmd = { "ruff", "server" },
        filetypes = { "python" },
        root_markers = { "pyproject.toml", "ruff.toml", ".ruff.toml", "uv.lock", ".git" },
      },
    },
  },
}
