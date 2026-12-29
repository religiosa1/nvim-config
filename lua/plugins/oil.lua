-- I mostly use oil as a netrw replacement for now. The main file explorer is mini.files now.

local FileOwner = require("util.file_owner")
local FileUtils = require("util.files")
local ShellOutput = require("util.shell_output")

local function float_only_close()
  local is_float = vim.api.nvim_win_get_config(0).relative ~= ""
  if is_float then
    require("oil").close()
  end
end

-- In float mode oil creates the preview window with focusable = false, so it
-- can't be focused/scrolled directly (leaving the oil float closes it). Scroll
-- the preview from inside the oil buffer instead, keeping focus (and the float).
-- Falls back to scrolling the oil listing when no preview is open.
local function scroll_preview(motion)
  return function()
    local keys = vim.api.nvim_replace_termcodes(motion, true, false, true)
    local win = require("oil.util").get_preview_win()
    if win then
      vim.fn.win_execute(win, "normal! " .. keys)
    else
      vim.cmd("normal! " .. keys)
    end
  end
end

---Oil calls it on every float layout, so the zoom survives toggling the preview,
---and a newly opened float starts unzoomed.
---@param conf vim.api.keyset.win_config
---@return vim.api.keyset.win_config
local function zoomed_float_layout(conf)
  if vim.w.oil_zoomed then
    local layout = require("oil.layout")
    local border_size = 2
    conf.width = layout.get_editor_width() - border_size
    conf.height = layout.get_editor_height() - border_size
    conf.row = vim.fn.win_screenpos(1)[1] - 1 -- below the tabline
    conf.col = 0
  end
  return conf
end

---Snacks zoom shows the listing in a new window on top, detached from the oil preview,
---so resize the oil float and its preview instead.
local function toggle_zoom()
  if not vim.w.is_oil_win then
    Snacks.zen.zoom()
    return
  end
  vim.w.oil_zoomed = not vim.w.oil_zoomed
  local layout = require("oil.layout")
  vim.api.nvim_win_set_config(0, layout.get_fullscreen_win_opts())

  local preview_win = require("oil.util").get_preview_win()
  if preview_win then
    local float = require("oil.config").float
    local listing, preview = layout.split_window(0, float.preview_split, float.padding)
    vim.api.nvim_win_set_config(0, vim.tbl_extend("error", { relative = "editor" }, listing))
    vim.api.nvim_win_set_config(preview_win, vim.tbl_extend("error", { relative = "editor" }, preview))
  end
end

---Absolute path of the entry under the cursor in an oil buffer.
---@return string
local function get_selection_path()
  local oil = require("oil")
  local dir = oil.get_current_dir()
  local entry = oil.get_cursor_entry()
  if not dir or not entry then
    error("No file or directory selected")
  end
  return dir .. entry.name
end

---Run shell commands in the background one after another, then show their combined output
---and refresh the oil listing.
---@param commands string[]
---@param dir string
---@param oil_buf integer
local function run_shell_commands(commands, dir, oil_buf)
  -- shared by stdout and stderr to keep them in the order of arrival
  local chunks = {}
  local function collect(_, data)
    table.insert(chunks, data)
  end
  local failures = {}

  local function finish()
    ShellOutput.show(table.concat(chunks))
    if #failures > 0 then
      vim.notify("Command failed\n" .. table.concat(failures, "\n"), vim.log.levels.ERROR)
    end
    -- re-rendering would discard unsaved edits
    if vim.api.nvim_buf_is_loaded(oil_buf) and not vim.bo[oil_buf].modified then
      require("oil.view").render_buffer_async(oil_buf, {})
    end
  end

  -- TODO: no way to cancel a running command or to see its output before it ends (e.g. `tail -f`)
  local function run(index)
    local command = commands[index]
    if not command then
      finish()
      return
    end
    vim.system(
      { vim.o.shell, vim.o.shellcmdflag, command },
      { cwd = dir, stdout = collect, stderr = collect },
      vim.schedule_wrap(function(result)
        if result.code ~= 0 or result.signal ~= 0 then
          local status = result.signal ~= 0 and ("signal " .. result.signal) or ("exit code " .. result.code)
          table.insert(failures, status .. ": " .. command)
        end
        run(index + 1)
      end)
    )
  end
  run(1)
end

---Split off trailing ";" and "&", keeping an escaped one (`find -exec ... \;`) in the command.
---@param input string
---@return string command
---@return string terminator
local function split_terminator(input)
  local command, terminator = input:match("^%s*(.-)([%s;&]*)$")
  if vim.endswith(command, "\\") then
    command, terminator = command .. terminator:sub(1, 1), terminator:sub(2)
  end
  return command, terminator
end

---Put files in place of standalone "*" and "?", or at the end if there are none.
---@param command string
---@param files string
---@return string
local function insert_files(command, files)
  -- padded, so that markers at the line edges match too
  local result, count = (" " .. command .. " "):gsub("(%s)[*?]%f[%s]", function(space)
    return space .. files
  end)
  return count > 0 and vim.trim(result) or (command .. " " .. files)
end

---Dired-like "!": prompt for a shell command and run it on the selected files.
---Files replace a standalone "*" or "?", otherwise they're appended.
---"?" or trailing ";" runs the command once per file, sequentially, instead of once for all files.
---Also shadows the native "!" filter, which would replace the listing with the command output.
local function shell_command_on_entries()
  local oil = require("oil")
  local dir = oil.get_current_dir()
  if not dir then
    vim.notify("No directory", vim.log.levels.WARN)
    return
  end

  local first, last = vim.fn.line("v"), vim.fn.line(".")
  if first > last then
    first, last = last, first
  end
  local files = {}
  for lnum = first, last do
    local entry = oil.get_entry_on_line(0, lnum)
    -- selecting the whole listing shouldn't run the command on the parent directory
    if entry and entry.name ~= ".." then
      -- "./" keeps names starting with "-" from being read as flags
      table.insert(files, vim.fn.shellescape("./" .. entry.name))
    end
  end
  if #files == 0 then
    vim.notify("No file or directory selected", vim.log.levels.WARN)
    return
  end

  if vim.fn.mode() ~= "n" then
    vim.cmd("normal! \27")
  end
  local oil_buf = vim.api.nvim_get_current_buf()
  local input = vim.fn.input {
    prompt = ("! on %d %s: "):format(#files, #files == 1 and "file" or "files"),
    completion = "shellcmdline",
  }
  -- Trailing "&" is dropped: commands never block, and files appended after it
  -- would be executed as commands themselves.
  local command, terminator = split_terminator(input)
  if command == "" then
    return
  end

  local is_per_file = terminator:find(";") or (" " .. command .. " "):find("%s%?%s")
  local targets = is_per_file and files or { table.concat(files, " ") }
  local commands = vim.tbl_map(function(target)
    return insert_files(command, target)
  end, targets)
  run_shell_commands(commands, dir, oil_buf)
end

---@return string? "user:group"
local function get_entry_owner(entry)
  local meta = entry[require("oil.constants").FIELD_META]
  local stat = meta and meta.stat
  -- not every adapter provides ids
  return stat and stat.uid and FileOwner.format(stat.uid, stat.gid) or nil
end

-- Oil has no owner column. File stats are only fetched for built-in columns, so it has to be
-- shown along with one of them.
local owner_column = {
  render = get_entry_owner,
  parse = function(line)
    -- ":" is required, otherwise with the owner removed a part of the file name would be taken for it
    return line:match("^([^%s:]+:[^%s:]+)%s+(.+)$")
  end,
  compare = function(entry, parsed_owner)
    local owner = get_entry_owner(entry)
    return owner ~= nil and parsed_owner ~= nil and owner ~= parsed_owner
  end,
  render_action = function(action)
    local _, path = require("oil.util").parse_url(action.url)
    local short_path = require("oil.adapters.files").to_short_os_path(path, action.entry_type)
    return ("CHOWN %s %s"):format(action.value, short_path)
  end,
  perform_action = function(action, callback)
    local uid, gid, err = FileOwner.resolve(action.value)
    if not uid or not gid then
      callback(err)
      return
    end
    local _, path = require("oil.util").parse_url(action.url)
    vim.uv.fs_chown(require("oil.fs").posix_to_os_path(path), uid, gid, callback)
  end,
}

local default_columns = { "icon" }
local detailed_columns = { "icon", "permissions", "owner" }

---Akin to dired-hide-details-mode. Applies to all oil buffers.
local function toggle_details()
  require("oil.columns").register("owner", owner_column)
  -- read from oil, as it refuses to change columns when there are unsaved edits
  local is_detailed = vim.deep_equal(require("oil.config").columns, detailed_columns)
  require("oil").set_columns(is_detailed and default_columns or detailed_columns)
end

return {
  {
    "stevearc/oil.nvim",
    ---@module 'oil'
    ---@type oil.SetupOpts
    opts = {
      columns = default_columns,
      float = {
        -- Padding around the floating window
        padding = 2,
        -- max_width and max_height can be integers or a float between 0 and 1 (e.g. 0.4 for 40%)
        max_width = 0.85,
        max_height = 0.85,
        -- see :help 'winborder' and :help nvim_open_win
        border = "double",
        override = zoomed_float_layout,
      },
      keymaps = {
        q = { float_only_close, mode = "n", desc = "Close float window" },
        ["<Esc><Esc>"] = { float_only_close, mode = "n", desc = "Close float window" },
        ["<C-w>z"] = { toggle_zoom, mode = "n", desc = "Zoom window" },
        ["<C-w>f"] = { toggle_zoom, mode = "n", desc = "Zoom window" },
        ["<C-s>"] = false,
        ["<C-d>"] = { scroll_preview("<C-d>"), mode = "n", desc = "Scroll preview/listing down" },
        ["<C-u>"] = { scroll_preview("<C-u>"), mode = "n", desc = "Scroll preview/listing up" },
        -- nav
        ["H"] = { "actions.parent", mode = "n", desc = "Go to parent directory" },
        ["L"] = { "actions.select", mode = "n", desc = "Open file / enter directory" },
        ["g<C-v>"] = { "actions.select", opts = { vertical = true }, desc = "Open file in VSplit" },
        ["<leader>yy"] = {
          function()
            FileUtils.yank_relative_path(get_selection_path())
          end,
          mode = "n",
          desc = "Yank relative file path",
        },
        ["<leader>yY"] = {
          function()
            FileUtils.yank_absolute_path(get_selection_path())
          end,
          mode = "n",
          desc = "Yank absolute file path",
        },
        ["<leader>yn"] = {
          function()
            FileUtils.yank_file_name(get_selection_path())
          end,
          mode = "n",
          desc = "Yank file name",
        },
        ["<leader>yf"] = {
          function()
            if vim.fn.mode() ~= "n" then
              local oil = require("oil")
              local dir = oil.get_current_dir()
              FileUtils.copy_visual_selection_to_clipboard(function(lnum)
                local entry = oil.get_entry_on_line(0, lnum)
                return dir and entry and (dir .. entry.name)
              end)
            else
              FileUtils.copy_files_to_clipboard { get_selection_path() }
            end
          end,
          mode = { "n", "x" },
          desc = "Yank file(s) to system clipboard",
        },
        ["!"] = { shell_command_on_entries, mode = { "n", "x" }, desc = "Run shell command on file(s)" },
        ["("] = { toggle_details, mode = "n", desc = "Toggle details (mode, owner)" },
        ["<localleader>d"] = { toggle_details, mode = "n", desc = "Toggle details (mode, owner)" },
        ["<leader>e"] = {
          function()
            FileUtils.open_file(get_selection_path())
          end,
          mode = "n",
          desc = "Open in the system app",
        },
        ["<leader>o"] = {
          function()
            local oil = require("oil")
            local dir = oil.get_current_dir()
            if not dir then
              vim.notify("No directory", vim.log.levels.WARN)
              return
            end
            float_only_close()
            require("mini.files").open(dir)
          end,
          mode = "n",
          desc = "Open current directory in mini.files",
        },
      },
      preview_win = {
        -- Read the whole file, not just the first screen. fast_scratch (default)
        -- only reads vim.o.lines lines, which breaks scrolling the preview.
        preview_method = "scratch",
      },
      view_options = {
        show_hidden = true,
      },
      confirmation = {
        border = "rounded",
      },
    },
    keys = {
      {
        "<leader>O",
        "<cmd>lua require('oil').toggle_float()<CR>",
        -- toggle with extra tricks to cleanup buffer contents on open. in case there are some edits left
        -- function()
        --   local oil = require("oil")
        --   if vim.w.is_oil_win then
        --     oil.close()
        --   else
        --     oil.open_float(nil, nil, function()
        --       local bufnr = vim.api.nvim_get_current_buf()
        --       local wins = vim.fn.win_findbuf(bufnr)
        --       -- Only the float itself has this buffer -- we're calling render
        --       -- to clean up potential edits in the float
        --       if #wins == 1 then
        --         require("oil.view").render_buffer_async(bufnr, {})
        --       end
        --     end)
        --   end
        -- end,
        desc = "Open Oil in the current folder",
        mode = { "n" },
        silent = true,
      },
    },
    -- Optional dependencies
    dependencies = { { "nvim-mini/mini.icons", opts = {} } },
    -- dependencies = { "nvim-tree/nvim-web-devicons" }, -- use if you prefer nvim-web-devicons
    --
    -- Lazy loading is not recommended because it is very tricky to make it work correctly in all situations.
    lazy = false,
  },
  -- {
  --   -- that's a fork of benomahony/oil-git.nvim, as that plugin has really bad performance
  --   "smiggiddy/git-oil.nvim",
  --   dependencies = { "stevearc/oil.nvim" },
  --   opts = {},
  -- },
}
