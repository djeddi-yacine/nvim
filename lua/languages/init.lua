local M = {}

local names = { "go", "c", "rust", "verus", "lean", "python", "dart", "buf", "lua" }
local settings = require("languages.settings")
local definitions = {}

local function server_list(definition)
  if definition.servers ~= nil then
    return definition.servers
  end
  return { { server = definition.server, executable = definition.executable, config = definition.config } }
end

local function set_language(name, enabled, quiet)
  local definition = definitions[name]
  if not definition then
    vim.notify("Unknown language: " .. name, vim.log.levels.ERROR)
    return
  end
  local servers = server_list(definition)
  if enabled then
    for _, item in ipairs(servers) do
      if vim.fn.executable(item.executable) == 0 then
        vim.notify(item.executable .. " is not on PATH", vim.log.levels.ERROR)
        return
      end
    end
  end
  settings[name] = enabled
  for _, item in ipairs(servers) do
    vim.lsp.enable(item.server, enabled)
  end

  local filetypes = {}
  for _, item in ipairs(servers) do
    for _, filetype in ipairs(item.config.filetypes or {}) do
      filetypes[filetype] = true
    end
  end

  if not enabled then
    for _, buffer in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(buffer) and filetypes[vim.bo[buffer].filetype] then
        local active = vim.iter(vim.lsp.get_clients({ bufnr = buffer })):any(function(client)
          return not client:is_stopped()
        end)
        if not active then
          pcall(vim.keymap.del, "n", "gd", { buf = buffer })
          pcall(vim.keymap.del, "i", "<C-Space>", { buf = buffer })
        end
      end
    end
  else
    -- Re-run FileType so a command entered after startup also attaches to
    -- already-open buffers. Neovim's enable() handles future buffers itself.
    for _, buffer in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(buffer) and filetypes[vim.bo[buffer].filetype] then
        vim.api.nvim_exec_autocmds("FileType", { buf = buffer, modeline = false })
      end
    end
  end
  if not quiet then
    vim.notify(name .. (enabled and " enabled" or " disabled") .. " for this session")
  end
end

function M.setup()
  vim.filetype.add({
    filename = {
      ["buf.yaml"] = "buf-config",
      ["buf.gen.yaml"] = "buf-config",
      ["buf.policy.yaml"] = "buf-config",
      ["buf.lock"] = "buf-config",
    },
  })

  for _, name in ipairs(names) do
    local definition = require("languages." .. name)
    definitions[name] = definition
    for _, item in ipairs(server_list(definition)) do
      vim.lsp.config(item.server, item.config)
    end
    if settings[name] then
      set_language(name, true, true)
    end
  end

  local completion = function()
    return names
  end

  local function show_languages()
    local lines = {}
    for _, name in ipairs(names) do
      local states = {}
      for _, item in ipairs(server_list(definitions[name])) do
        states[#states + 1] = item.executable .. (vim.fn.executable(item.executable) == 1 and " found" or " missing")
      end
      lines[#lines + 1] = string.format(
        "%s: %s (%s)",
        name,
        settings[name] and "on" or "off",
        table.concat(states, ", ")
      )
    end
    vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO)
  end

  local function complete_languages(arg_lead, cmd_line, cursor_pos)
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
      candidates = { "on", "off" }
      vim.list_extend(candidates, names)
    elseif completed == 1 then
      candidates = names
    end
    return vim.tbl_filter(function(candidate)
      return vim.startswith(candidate, arg_lead)
    end, candidates)
  end

  vim.api.nvim_create_user_command("ConfigLangEnable", function(opts)
    set_language(opts.args, true)
  end, { nargs = 1, complete = completion, desc = "Enable a language for this session" })
  vim.api.nvim_create_user_command("ConfigLangDisable", function(opts)
    set_language(opts.args, false)
  end, { nargs = 1, complete = completion, desc = "Disable a language for this session" })
  vim.api.nvim_create_user_command("ConfigLanguages", show_languages, { desc = "Show language status" })
  vim.api.nvim_create_user_command("Lang", function(opts)
    local args = opts.fargs
    if #args == 0 then
      show_languages()
      return
    end
    if #args == 1 then
      if args[1] == "on" or args[1] == "off" then
        vim.notify("Usage: :Lang [on|off] <language>", vim.log.levels.ERROR)
        return
      end
      if definitions[args[1]] == nil then
        vim.notify("Unknown language: " .. args[1], vim.log.levels.ERROR)
        return
      end
      set_language(args[1], not settings[args[1]])
      return
    end
    if #args == 2 and (args[1] == "on" or args[1] == "off") then
      set_language(args[2], args[1] == "on")
      return
    end
    vim.notify("Usage: :Lang [on|off] <language>", vim.log.levels.ERROR)
  end, { nargs = "*", complete = complete_languages, desc = "Toggle or list language servers" })
end

return M
