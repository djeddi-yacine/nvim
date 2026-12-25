local M = {}

local specs = {
  mini = { src = "https://github.com/nvim-mini/mini.nvim", name = "mini.nvim" },
  theme = { src = "https://github.com/catppuccin/nvim", name = "catppuccin" },
}

local function installed(spec)
  return vim.uv.fs_stat(vim.fn.stdpath("data") .. "/site/pack/core/opt/" .. spec.name) ~= nil
end

local function selected(name)
  if name == "" or name == "all" then
    return { specs.mini, specs.theme }
  end
  if specs[name] then
    return { specs[name] }
  end
  error("Choose mini, theme, or all")
end

function M.setup()
  local targets = { "mini", "theme", "all" }

  local function install(target)
    vim.pack.add(selected(target or ""), { confirm = false })
    if installed(specs.mini) then
      require("plugins.mini").setup()
    end
    require("config.theme").apply()
  end

  local function update(target)
    local chosen = selected(target or "")
    for _, spec in ipairs(chosen) do
      if not installed(spec) then
        vim.notify(spec.name .. " is not installed", vim.log.levels.WARN)
        return
      end
      vim.pack.add({ spec })
    end
    vim.pack.update(vim.tbl_map(function(spec)
      return spec.name
    end, chosen))
  end

  local function status()
    local settings = require("plugins.settings")
    local catppuccin = "Catppuccin: " .. (installed(specs.theme) and "installed" or "missing")
    catppuccin = catppuccin .. (settings.theme and " (on)" or " (off)")
    vim.notify(table.concat({
      "mini.nvim: " .. (installed(specs.mini) and "installed" or "missing"),
      catppuccin,
      "Edit lua/plugins/settings.lua to toggle Mini modules.",
    }, "\n"))
  end

  local function complete_targets()
    return targets
  end

  vim.api.nvim_create_user_command("ConfigPluginsInstall", function(opts)
    install(opts.args)
  end, { nargs = "?", complete = complete_targets, desc = "Install selected plugins" })
  vim.api.nvim_create_user_command("ConfigPluginsUpdate", function(opts)
    update(opts.args)
  end, { nargs = "?", complete = complete_targets, desc = "Review selected plugin updates" })
  vim.api.nvim_create_user_command("ConfigPluginsStatus", status, {
    desc = "Show local plugin status without network access",
  })

  local function complete_plugins(arg_lead, cmd_line, cursor_pos)
    local before = cmd_line:sub(1, cursor_pos)
    local body = before:gsub("^%s*:?%s*%S+%s*", "", 1)
    local trailing = body:match("%s$") ~= nil
    local tokens = vim.split(vim.trim(body), "%s+", { trimempty = true })
    local completed = 0
    if #tokens > 0 then
      completed = #tokens - (trailing and 0 or 1)
    end

    local candidates = {}
    if completed == 0 then
      candidates = { "status", "install", "update" }
    elseif completed == 1 then
      candidates = targets
    end
    return vim.tbl_filter(function(candidate)
      return vim.startswith(candidate, arg_lead)
    end, candidates)
  end

  vim.api.nvim_create_user_command("Plugins", function(opts)
    local args = opts.fargs
    local action = args[1] or "status"
    if action == "status" then
      status()
    elseif action == "install" then
      install(args[2])
    elseif action == "update" then
      update(args[2])
    else
      vim.notify("Usage: :Plugins [status|install|update] [mini|theme|all]", vim.log.levels.ERROR)
    end
  end, { nargs = "*", complete = complete_plugins, desc = "Plugin status, install, or update" })

  local settings = require("plugins.settings")
  if installed(specs.mini) and vim.tbl_contains(vim.tbl_values(settings.mini), true) then
    vim.pack.add({ specs.mini }) -- Local checkout: no remote update check.
    require("plugins.mini").setup()
  end
  if settings.theme and installed(specs.theme) then
    vim.pack.add({ specs.theme })
  end
  require("config.theme").apply()
end

return M
