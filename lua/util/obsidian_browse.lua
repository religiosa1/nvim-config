--- Snacks picker that walks a vault one folder at a time, like `find-file` in
--- Emacs: opens the picked note, or creates one from the typed text.
local M = {}

local Obsidian = require("util.obsidian")

---@class ObsidianBrowseItem: snacks.picker.finder.Item
---@field name string folder name, or note name without the extension
---@field name_positions integer[] 1-based byte offsets of the matches in name
---@field root string the folder this item was listed for
---@field query string the typed text this item was listed for

--- 1-based offsets of every byte of the matched characters
---@param name string
---@param chars integer[] 0-based character indexes
---@return integer[]
local function byte_positions(name, chars)
  local ret = {} ---@type integer[]
  for _, char in ipairs(chars) do
    for byte = vim.fn.byteidx(name, char) + 1, vim.fn.byteidx(name, char + 1) do
      ret[#ret + 1] = byte
    end
  end
  return ret
end

--- List folders and notes of `dir` matching the query, best match first.
--- A query with slashes looks into a subfolder: `foo/bar` finds `bar` in `foo`.
---@param dir string
---@param query string
---@return ObsidianBrowseItem[]
function M.list(dir, query)
  local root = dir
  local subdir, name_query = query:match("^(.*)/(.*)$")
  if subdir then
    dir = vim.fs.joinpath(dir, subdir)
  end
  name_query = name_query or query

  local items = {} ---@type ObsidianBrowseItem[]
  for name, type in vim.fs.dir(dir) do
    local is_dir = type == "directory"
    if is_dir and Obsidian.is_note_dir(name) or type == "file" and vim.endswith(name, ".md") then
      local path = vim.fs.joinpath(dir, name)
      name = is_dir and name or name:sub(1, -4)
      items[#items + 1] = {
        text = name,
        name = name,
        name_positions = {},
        file = path,
        dir = is_dir,
        root = root,
        query = query,
      }
    end
  end

  if name_query == "" then
    table.sort(items, function(a, b)
      if a.dir ~= b.dir then
        return a.dir
      end
      return vim.fn.tolower(a.name) < vim.fn.tolower(b.name)
    end)
    return items
  end

  -- NOTE: snacks' own matcher is not used, as it treats a leading "!" as a
  -- negation, and ignores case only for latin letters
  local found = vim.fn.matchfuzzypos(items, name_query, { key = "name" })
  for i, item in ipairs(found[1]) do
    item.name_positions = byte_positions(item.name, found[2][i])
  end
  return found[1]
end

---@param item snacks.picker.Item
---@return snacks.picker.Highlight[]
local function format(item)
  local icon, icon_hl = Snacks.util.icon(item.file, item.dir and "directory" or "file")
  local ret = { { icon .. " ", icon_hl, virtual = true } } ---@type snacks.picker.Highlight[]
  Snacks.picker.highlight.matches(ret, item.name_positions, Snacks.picker.highlight.offset(ret))
  ret[#ret + 1] = { item.name, item.dir and "SnacksPickerDirectory" or "SnacksPickerFile" }
  return ret
end

--- Open the picker
---@param root string vault path, the picker doesn't go above it
---@param dir? string folder to start in, defaults to the root
function M.open(root, dir)
  root = vim.fs.normalize(root)
  dir = vim.fs.normalize(dir or root)

  local function title()
    return "Notes: " .. dir:sub(#root + 2) .. "/"
  end

  ---@param picker snacks.Picker
  ---@param target string
  local function enter(picker, target)
    target = vim.fs.normalize(target)
    if target ~= root and not vim.startswith(target, root .. "/") then
      return
    end
    dir = target
    picker.title = title()
    picker.input:set("", "")
    picker.list:set_target()
    picker:find()
  end

  ---@param picker snacks.Picker
  ---@return string
  local function typed(picker)
    return vim.trim(picker.input:get())
  end

  --- Open a note by its path relative to the current folder, creating it if needed
  ---@param picker snacks.Picker
  ---@param name string
  ---@param window_cmd? string
  local function open_note(picker, name, window_cmd)
    picker:norm(function()
      picker:close()
      if window_cmd then
        vim.cmd(window_cmd)
      end
      Obsidian.create_or_open_note(dir, name)
    end)
  end

  ---@param picker snacks.Picker
  local function create(picker)
    local name = typed(picker)
    if vim.endswith(name, "/") then
      enter(picker, vim.fs.joinpath(dir, name))
    elseif name ~= "" then
      open_note(picker, name)
    end
  end

  --- The item under the cursor. The list may lag behind fast typing, in that
  --- case the best match for the typed text is used.
  ---@param picker snacks.Picker
  ---@param item? snacks.picker.Item
  ---@return snacks.picker.Item?
  local function current(picker, item)
    local query = typed(picker)
    if item and item.root == dir and item.query == query then
      return item
    end
    return M.list(dir, query)[1]
  end

  local window_cmds = { split = "split", vsplit = "vsplit", tab = "tab split" }

  Snacks.picker.pick {
    title = title(),
    finder = function(_, ctx)
      return M.list(dir, ctx.filter.search)
    end,
    format = format,
    live = true,
    on_show = require("util.obsidian_search").search_without_throttle,
    actions = {
      confirm = function(picker, item, action)
        item = current(picker, item)
        if not item then
          create(picker)
        elseif item.dir then
          enter(picker, item.file)
        else
          open_note(picker, item.file:sub(#dir + 2), window_cmds[action.cmd])
        end
      end,
      enter_dir = function(picker, item)
        item = current(picker, item)
        if item and item.dir then
          enter(picker, item.file)
        end
      end,
      leave_dir = function(picker)
        if picker.input:get() == "" then
          enter(picker, vim.fs.dirname(dir))
        else
          vim.api.nvim_feedkeys(vim.keycode("<BS>"), "n", false)
        end
      end,
      create_note = create,
    },
    win = {
      input = {
        keys = {
          ["<Tab>"] = { "enter_dir", mode = { "i", "n" }, desc = "Enter folder" },
          ["<BS>"] = { "leave_dir", mode = { "i", "n" }, desc = "Delete, or go to the parent folder" },
          -- same key as in Emacs (vertico-exit-input)
          ["<a-cr>"] = { "create_note", mode = { "i", "n" }, desc = "Create as typed" },
        },
        footer_keys = { "<a-cr>" },
      },
    },
  }
end

return M
