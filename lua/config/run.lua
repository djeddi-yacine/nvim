local M = {}

-- Replace a standalone `%` token with the current file path (shell-escaped),
-- so `:ConfigRun leaf %` works like Vim's `%` file shorthand.
local function expand_percent(cmd)
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" then
    return cmd
  end
  local escaped = vim.fn.shellescape(file)
  local padded = " " .. cmd .. " "
  padded = padded:gsub("%f[%S]%%%f[%s]", function()
    return escaped
  end)
  return padded:sub(2, -2)
end

function M.run(cmd)
  cmd = vim.trim(cmd or "")
  if cmd == "" then
    return
  end

  local command = expand_percent(cmd)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buflisted = false
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.api.nvim_win_set_buf(0, buf)
  vim.fn.termopen({ vim.o.shell, "-c", command })
  vim.cmd.startinsert()
end

function M.setup()
  local function run_command(opts)
    if vim.trim(opts.args) == "" then
      vim.ui.input({ prompt = "Run in current window: " }, function(input)
        if input ~= nil then
          M.run(input)
        end
      end)
      return
    end
    M.run(opts.args)
  end
  local spec = {
    nargs = "*",
    complete = "shellcmd",
    desc = "Replace the current window with a command's terminal output",
  }
  vim.api.nvim_create_user_command("ConfigRun", run_command, spec)
  vim.api.nvim_create_user_command("Run", run_command, spec)
end

return M
