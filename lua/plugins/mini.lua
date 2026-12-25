local M = {}
local ready = {}

-- Minimum gap in cells kept between picker windows and the editor edges.
local GAP = 2
-- Backdrop dimming: 0 is solid, 100 is invisible. The backdrop remaps Normal
-- so Catppuccin's transparent-float rules do not apply to it.
local BACKDROP_BLEND = 50
local backdrop_win = nil

local function has_tabline()
  return vim.o.showtabline == 2 or (vim.o.showtabline == 1 and #vim.api.nvim_list_tabpages() > 1)
end

-- Full content-area scrim that dims the buffer text behind explorer/pickers.
local function show_backdrop()
  local top_offset = has_tabline() and 1 or 0
  local geometry = {
    relative = "editor",
    anchor = "NW",
    row = top_offset,
    col = 0,
    width = vim.o.columns,
    height = math.max(vim.o.lines - top_offset - 1, 1),
  }
  if backdrop_win ~= nil and vim.api.nvim_win_is_valid(backdrop_win) then
    local config = vim.api.nvim_win_get_config(backdrop_win)
    if
      config.row == geometry.row
      and config.col == geometry.col
      and config.width == geometry.width
      and config.height == geometry.height
    then
      return
    end
    vim.api.nvim_win_set_config(backdrop_win, geometry)
    return
  end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].filetype = "minifiles-backdrop"
  vim.bo[buf].bufhidden = "wipe"
  backdrop_win = vim.api.nvim_open_win(buf, false, vim.tbl_extend("force", geometry, {
    style = "minimal",
    border = "none",
    focusable = false,
    noautocmd = true,
    zindex = 98,
  }))
  vim.wo[backdrop_win].winhighlight = "Normal:ConfigExplorerBackdrop"
  vim.wo[backdrop_win].winblend = BACKDROP_BLEND
end

local function hide_backdrop()
  if backdrop_win ~= nil and vim.api.nvim_win_is_valid(backdrop_win) then
    pcall(vim.api.nvim_win_close, backdrop_win, true)
  end
  backdrop_win = nil
end

-- Explorer windows are editor-relative floats. Centre the group on the backdrop
-- instead of letting mini.files pin it to the top-left corner.
local function center_explorer()
  local windows = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "minifiles" then
      local config = vim.api.nvim_win_get_config(win)
      if config.relative == "editor" then
        windows[#windows + 1] = { win = win, config = config }
      end
    end
  end
  if #windows == 0 then
    return
  end

  table.sort(windows, function(a, b)
    return a.config.col < b.config.col
  end)

  local width, height = 0, 0
  for _, entry in ipairs(windows) do
    width = width + entry.config.width + 2
    height = math.max(height, entry.config.height)
  end
  -- Include the top and bottom border rows when fitting the group vertically.
  local box_height = height + 2

  local top_offset = has_tabline() and 1 or 0
  local rows = vim.o.lines - top_offset - 1
  local top = top_offset + math.max(0, math.floor((rows - box_height) / 2))
  local col = math.max(0, math.floor((vim.o.columns - width) / 2))

  show_backdrop()

  for _, entry in ipairs(windows) do
    local config = entry.config
    config.relative = "editor"
    config.anchor = "NW"
    config.border = "double"
    config.row = top
    config.col = col
    vim.api.nvim_win_set_config(entry.win, config)
    col = col + entry.config.width + 2
  end
end

-- Centre mini.pick windows with the same outer gap and double border.
local function picker_window_config()
  local top_offset = has_tabline() and 1 or 0
  local rows = vim.o.lines - top_offset - 1
  local columns = vim.o.columns
  local width = math.max(math.min(math.floor(0.618 * columns), columns - 2 * GAP - 2), 1)
  local height = math.max(math.min(math.floor(0.618 * rows), rows - 2 * GAP - 2), 1)
  return {
    relative = "editor",
    anchor = "NW",
    width = width,
    height = height,
    col = math.max(GAP, math.floor((columns - (width + 2)) / 2)),
    row = top_offset + math.max(GAP, math.floor((rows - (height + 2)) / 2)),
    border = "double",
  }
end

local function find_tab_with(path)
  local target = vim.fn.fnamemodify(path, ":p")
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype ~= "minifiles" then
        local name = vim.api.nvim_buf_get_name(buf)
        if name ~= "" and vim.fn.fnamemodify(name, ":p") == target then
          return tab, win
        end
      end
    end
  end
  return nil, nil
end

local function entry_under_cursor()
  local ok, entry = pcall(require("mini.files").get_fs_entry)
  if not ok then
    return nil
  end
  return entry
end

-- Enter on a file: jump to the tab that already shows it, otherwise open a new tab.
local function open_entry()
  local files = require("mini.files")
  local entry = entry_under_cursor()
  if entry == nil then
    return
  end
  if entry.fs_type == "directory" then
    files.go_in()
    return
  end

  local tab, win = find_tab_with(entry.path)
  files.close()
  if tab == nil then
    vim.cmd.tabedit(vim.fn.fnameescape(entry.path))
    return
  end

  vim.api.nvim_set_current_tabpage(tab)
  if win ~= nil and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_set_current_win(win)
  end
end

-- Ctrl-Enter on a file: replace the current tab's file with the chosen one.
local function open_entry_here()
  local files = require("mini.files")
  local entry = entry_under_cursor()
  if entry == nil or entry.fs_type == "directory" then
    return
  end

  local state = files.get_explorer_state()
  local target = state and state.target_window
  files.close()

  if target ~= nil and vim.api.nvim_win_is_valid(target) then
    vim.api.nvim_set_current_win(target)
  end
  vim.cmd.edit(vim.fn.fnameescape(entry.path))
end

function M.setup()
  local settings = require("plugins.settings").mini
  if not ready.backdrop_hooks then
    vim.api.nvim_create_autocmd("VimResized", {
      callback = function()
        if backdrop_win ~= nil and vim.api.nvim_win_is_valid(backdrop_win) then
          show_backdrop()
        end
      end,
    })
    ready.backdrop_hooks = true
  end
  if settings.icons and not ready.icons then
    require("mini.icons").setup()
    ready.icons = true
  end
  if settings.pick and not ready.pick then
    require("mini.pick").setup({ window = { config = picker_window_config } })
    vim.api.nvim_create_autocmd("User", {
      pattern = "MiniPickStart",
      callback = show_backdrop,
    })
    vim.api.nvim_create_autocmd("User", {
      pattern = "MiniPickStop",
      callback = hide_backdrop,
    })
    ready.pick = true
  end
  if settings.files and not ready.files then
    require("mini.files").setup({
      mappings = { close = "<Esc>", go_in_plus = "<CR>" },
      options = { use_as_default_explorer = true },
    })
    vim.api.nvim_create_autocmd("FileType", {
      pattern = "minifiles-help",
      callback = function(event)
        vim.keymap.set("n", "<Esc>", "<Cmd>close<CR>", { buf = event.buf, desc = "Close explorer help" })
      end,
    })
    vim.api.nvim_create_autocmd("User", {
      pattern = "MiniFilesWindowUpdate",
      callback = center_explorer,
    })
    vim.api.nvim_create_autocmd("User", {
      pattern = "MiniFilesExplorerClose",
      callback = hide_backdrop,
    })
    vim.api.nvim_create_autocmd("User", {
      pattern = "MiniFilesBufferCreate",
      callback = function(args)
        local buf = args.data.buf_id
        vim.keymap.set(
          "n",
          "<CR>",
          open_entry,
          { buffer = buf, nowait = true, desc = "Jump to open tab or open in a new tab" }
        )
        vim.keymap.set(
          "n",
          "<2-LeftMouse>",
          open_entry,
          { buffer = buf, nowait = true, desc = "Jump to open tab or open in a new tab" }
        )
        vim.keymap.set(
          "n",
          "<C-CR>",
          open_entry_here,
          { buffer = buf, nowait = true, desc = "Open entry in current tab" }
        )
        vim.keymap.set("n", "<C-A-Left>", function()
          require("mini.files").go_out()
        end, { buffer = buf, nowait = true, desc = "Previous explorer pane" })
        vim.keymap.set("n", "<C-A-Right>", function()
          require("mini.files").go_in()
        end, { buffer = buf, nowait = true, desc = "Next explorer pane" })
        vim.keymap.set("n", "<C-A-Up>", "k", { buffer = buf, nowait = true, desc = "Move up in pane" })
        vim.keymap.set("n", "<C-A-Down>", "j", { buffer = buf, nowait = true, desc = "Move down in pane" })
      end,
    })
    ready.files = true
  end
  if settings.statusline and not ready.statusline then
    require("mini.statusline").setup({
      use_icons = settings.icons,
      content = { active = require("plugins.statusline").active },
    })
    ready.statusline = true
  end
  if settings.pairs and not ready.pairs then
    require("mini.pairs").setup()
    ready.pairs = true
  end
  if settings.clue and not ready.clue then
    require("mini.clue").setup({
      triggers = { { mode = { "n", "x" }, keys = "<Leader>" } },
      window = { delay = 0 },
    })
    ready.clue = true
  end
  if settings.ai and not ready.ai then
    require("mini.ai").setup({ mappings = { around_next = "aa", inside_next = "ii" } })
    ready.ai = true
  end
  if settings.surround and not ready.surround then
    require("mini.surround").setup()
    ready.surround = true
  end
end

local function available(module)
  if ready[module] then
    return true
  end
  vim.notify("Enable mini." .. module .. " and run :ConfigPluginsInstall mini", vim.log.levels.INFO)
  return false
end

local function current_path()
  local buf = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  -- Terminal, help, prompt and other special buffers have no real file path.
  if vim.bo[buf].buftype ~= "" or name == "" or name:match("^%a[%w+.-]*://") or vim.uv.fs_stat(name) == nil then
    return vim.uv.cwd()
  end
  return name
end

local function open_files(path, branch)
  if available("files") then
    local files = require("mini.files")
    files.open(path, true)
    if branch ~= nil and #branch > 1 then
      files.set_branch(branch, { depth_focus = #branch })
    end
  else
    local stat = vim.uv.fs_stat(path)
    local dir = stat and stat.type == "directory" and path or vim.fs.dirname(path)
    vim.cmd.Explore(vim.fn.fnameescape(dir))
  end
end

function M.files()
  open_files(current_path())
end

local function target_dir(path)
  local stat = vim.uv.fs_stat(path)
  local dir = stat and stat.type == "directory" and path or vim.fs.dirname(path)
  dir = vim.fn.fnamemodify(dir, ":p")
  if dir ~= "/" then
    dir = dir:gsub("/+$", "")
  end
  return dir
end

-- Build ancestor panes from stop_at down to dir, climbing up when no stop_at is
-- given. Returns the branch and whether stop_at was actually reached.
local function ancestor_branch(dir, stop_at)
  local branch = {}
  local cursor = dir
  while true do
    table.insert(branch, 1, cursor)
    if stop_at ~= nil and cursor == stop_at then
      return branch, true
    end
    local parent = vim.fs.dirname(cursor)
    if parent == nil or parent == cursor or parent == "" then
      return branch, false
    end
    cursor = parent
  end
end

-- Open the explorer with every ancestor directory as a pane, down to the file
-- shown in the current tab, starting from the filesystem root.
function M.files_from_root()
  local path = current_path()
  open_files(path, ancestor_branch(target_dir(path), nil))
end

-- Same, but stop at the project root instead of the filesystem root.
function M.files_from_project()
  local path = current_path()
  local dir = target_dir(path)
  local root = vim.fn.fnamemodify(require("config.project").search_root(), ":p")
  if root ~= "/" then
    root = root:gsub("/+$", "")
  end
  local branch, reached = ancestor_branch(dir, root)
  if not reached then
    branch = ancestor_branch(dir, nil)
  end
  open_files(path, branch)
end

function M.pick_files()
  if available("pick") then
    local pick = require("mini.pick")
    pick.builtin.cli({ command = { "rg", "--files", "--hidden", "--glob", "!.git" } }, {
      source = {
        name = "Find files",
        cwd = require("config.project").search_root(),
        show = function(buffer, items, query)
          pick.default_show(buffer, items, query, { show_icons = true })
        end,
      },
    })
  else
    vim.ui.input({ prompt = "Find file: " }, function(path)
      if path and path ~= "" then
        vim.cmd.find(vim.fn.fnameescape(path))
      end
    end)
  end
end

function M.pick_grep()
  if available("pick") then
    require("mini.pick").builtin.grep_live({ tool = "rg" }, {
      source = { cwd = require("config.project").search_root() },
    })
  else
    vim.ui.input({ prompt = "Search text: " }, function(pattern)
      if pattern and pattern ~= "" then
        vim.cmd.grep({ args = { pattern }, bang = true })
        vim.cmd.copen()
      end
    end)
  end
end

function M.pick_buffers()
  if available("pick") then
    require("mini.pick").builtin.buffers()
  else
    vim.cmd.buffers()
  end
end

function M.pick_help()
  if available("pick") then
    require("mini.pick").builtin.help()
  else
    vim.ui.input({ prompt = "Help topic: " }, function(topic)
      if topic and topic ~= "" then
        vim.cmd.help(topic)
      end
    end)
  end
end

return M
