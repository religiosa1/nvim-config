--- Snacks picker over the `fuzzy-vault` CLI: searches note names, tags, headings
--- and text at once. Source: https://github.com/religiosa1/fuzzy-vault
local M = {}

---@class ObsidianSearchRow one JSON line printed by fuzzy-vault
---@field file string
---@field dir string
---@field name string
---@field name_positions integer[] 0-based byte offsets of the matches in name
---@field tags string[]
---@field line integer
---@field col integer
---@field positions integer[] 0-based byte offsets of the matches in the line
---@field text string excerpt of the line
---@field text_col integer byte offset of the excerpt in the line

--- Shift 0-based byte offsets to the 1-based ones snacks expects
---@param positions integer[]
---@param by? integer
---@return integer[]
local function shift(positions, by)
  return vim.tbl_map(function(pos)
    return pos + 1 + (by or 0)
  end, positions)
end

--- Turn a line of fuzzy-vault output into a picker item
---@param json string
---@return snacks.picker.finder.Item
function M.to_item(json)
  local row = vim.json.decode(json) ---@type ObsidianSearchRow
  return {
    text = row.name,
    file = row.file,
    pos = { row.line, row.col },
    -- used by the preview
    positions = #row.positions > 0 and shift(row.positions) or nil,
    row = row,
  }
end

---@param opts snacks.picker.Config
---@type snacks.picker.finder
local function find(opts, ctx)
  local args = opts.ignored and { "--archive", "--" } or { "--" }
  for _, dir in ipairs(opts.dirs) do
    args[#args + 1] = vim.fs.normalize(dir)
  end
  args[#args + 1] = ctx.filter.search
  return require("snacks.picker.source.proc").proc(
    ctx:opts {
      cmd = "fuzzy-vault",
      args = args,
      transform = function(item)
        return M.to_item(item.text)
      end,
    },
    ctx
  )
end

--- Set `formatters.file.filename_first` to show the folder last instead of
--- before the note name
---@param item snacks.picker.Item
---@param picker snacks.Picker
---@return snacks.picker.Highlight[]
function M.format(item, picker)
  local row = item.row ---@type ObsidianSearchRow
  local highlight = Snacks.picker.highlight
  local ret = {} ---@type snacks.picker.Highlight[]
  local filename_first = picker.opts.formatters.file.filename_first
  if row.dir ~= "" and not filename_first then
    ret[#ret + 1] = { row.dir .. "/", "SnacksPickerDir" }
  end
  highlight.matches(ret, shift(row.name_positions), highlight.offset(ret))
  ret[#ret + 1] = { row.name, "SnacksPickerFile" }
  for _, tag in ipairs(row.tags) do
    ret[#ret + 1] = { " #" .. tag, "SnacksPickerLabel" }
  end
  if row.text ~= "" then
    ret[#ret + 1] = { "  " }
    local visible = vim.tbl_filter(function(pos)
      return pos >= row.text_col and pos < row.text_col + #row.text
    end, row.positions)
    highlight.matches(ret, shift(visible, -row.text_col), highlight.offset(ret))
    ret[#ret + 1] = { row.text, "SnacksPickerComment" }
  end
  if row.dir ~= "" and filename_first then
    ret[#ret + 1] = { "  " .. row.dir, "SnacksPickerDir" }
  end
  return ret
end

--- Search as soon as the input changes. Snacks refreshes live pickers at most
--- once in 200 ms, and a query takes under 10.
---@param picker snacks.Picker
local function search_without_throttle(picker)
  picker.input.win:on({ "TextChangedI", "TextChanged" }, function()
    -- snacks' own throttled update then sees an unchanged search and does nothing
    picker.input.filter.search = picker.input:get()
    picker:find { refresh = false }
  end, { buf = true })
end

--- Open the picker
---@param opts snacks.picker.Config must have `dirs`, the vaults to search
function M.open(opts)
  if vim.fn.executable("fuzzy-vault") == 0 then
    vim.notify("fuzzy-vault is not installed, see https://github.com/religiosa1/fuzzy-vault", vim.log.levels.ERROR)
    return
  end
  Snacks.picker.pick(vim.tbl_deep_extend("force", {
    title = "Notes",
    finder = find,
    format = M.format,
    -- NOTE: uncomment to show the folder last instead of before the note name
    -- formatters = { file = { filename_first = true } },
    live = true,
    -- `ignored` (<a-i>) stands for the archive folder here
    toggles = { ignored = "archive" },
    on_show = search_without_throttle,
  }, opts))
end

return M
