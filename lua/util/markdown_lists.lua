--- New sibling list items, as doom's C-RET / C-S-RET (+org/insert-item-below, -above)
local M = {}

local function get_line(row)
  return vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1] or ""
end

--- Blank lines may still carry block quote markers
local function is_blank(line)
  return line:match("^[%s>]*$") ~= nil
end

---@return TSNode? innermost list item owning the cursor line
local function item_at_cursor()
  local parser = vim.treesitter.get_parser(0, "markdown", { error = false })
  if not parser then
    return nil
  end
  parser:parse()
  local row = vim.fn.line(".") - 1
  -- end of the line: its start may still belong to the parent item
  local col = math.max(#get_line(row):gsub("%s+$", "") - 1, 0)
  local node = vim.treesitter.get_node { pos = { row, col } }
  while node and node:type() ~= "list_item" do
    node = node:parent()
  end
  return node
end

---@return integer row, integer col of the item's marker
local function marker_position(item)
  local row, col = item:start()
  -- the first item of an indented list starts before its indent
  return row, col + #get_line(row):sub(col + 1):match("^%s*")
end

---@return string? digits nil for bullets
local function item_digits(item)
  local row, col = marker_position(item)
  return get_line(row):sub(col + 1):match("^(%d+)[.)]")
end

--- Keeps the zero padding: 01 -> 02
local function add_to_digits(digits, amount)
  return ("%0" .. #digits .. "d"):format(tonumber(digits) + amount)
end

--- Raise the item's number, keeping its content aligned when the number gets longer
local function bump_number(item, amount)
  local row, col = marker_position(item)
  local old = item_digits(item)
  local new = add_to_digits(old, amount)
  vim.api.nvim_buf_set_text(0, row, col, row, col + #old, { new })
  local shift = (" "):rep(#new - #old)
  if shift == "" then
    return
  end
  for child_row = row + 1, item:end_() - 1 do
    if get_line(child_row):sub(col + 1, col + 1) == " " then
      vim.api.nvim_buf_set_text(0, child_row, col, child_row, col, { shift })
    end
  end
end

--- Add empty items next to the current one and start insert mode in the outermost.
--- Like doom, never splits the text: "below" is past the item's children.
---@param direction "above"|"below"
---@param count? integer default 1
---@return boolean? false when not in a list
function M.insert_item(direction, count)
  count = count or 1
  local item = item_at_cursor()
  local list = item and item:parent()
  if not item or not list then
    return false
  end

  local below = direction == "below"
  local siblings, index = {}, 0
  for child in list:iter_children() do
    if child:type() == "list_item" then
      table.insert(siblings, child)
      index = child:equal(item) and #siblings or index
    end
  end

  local start_row, start_col = marker_position(item)
  local digits = item_digits(item)
  local line = get_line(start_row)
  local delimiter, spacing, content = line:sub(start_col + 1):match("^%d*([-*+.)])(%s*)(.*)$")
  local checkbox = (content .. " "):match("^%[[ xX-]%]%s") and "[ ] " or ""

  -- loose lists stay loose: repeat the blank line separating the neighbours
  local separator
  local later_sibling = siblings[index + 1] or (index > 1 and item)
  if later_sibling then
    local before = get_line(later_sibling:start() - 1)
    separator = is_blank(before) and before or nil
  end

  -- "1. 1. 1." lists are numbered by the renderer, leave them so
  local same_numbers = siblings[2] and item_digits(siblings[1]) == item_digits(siblings[2])
  local renumber = digits and not same_numbers
  if renumber then
    for i = #siblings, below and index + 1 or index, -1 do
      bump_number(siblings[i], count)
    end
  end

  -- ponytail: "above" in "- - a" lands before the outer item, handle if such lists ever come up
  local indent = line:sub(1, start_col):gsub("[^>%s]", " ")
  local suffix = delimiter .. (spacing == "" and " " or spacing) .. checkbox
  -- all at once: an empty item right under text isn't parsed as an item, so it can't be a base for the next one
  local lines = {}
  for i = 1, count do
    local number = renumber and add_to_digits(digits, below and i or i - 1) or digits or ""
    local new_line = indent .. number .. suffix
    if below and separator then
      table.insert(lines, separator)
    end
    table.insert(lines, new_line)
    if not below and separator then
      table.insert(lines, separator)
    end
  end

  local row = start_row
  if below then
    row = item:end_()
    while row - 1 > start_row and is_blank(get_line(row - 1)) do
      row = row - 1
    end
  end
  vim.api.nvim_buf_set_lines(0, row, row, false, lines)
  local new_row = below and row + #lines or row + 1
  vim.api.nvim_win_set_cursor(0, { new_row, #get_line(new_row - 1) })
  vim.cmd.startinsert { bang = true }
end

return M
