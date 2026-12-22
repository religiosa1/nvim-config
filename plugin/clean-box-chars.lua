-- Clean up CLI drawboxes in markdown: tables drawn by claude or duckdb.
-- Plain config, not a plugin spec: creating the command is cheap and its body
-- only runs on invocation, so there's nothing to lazy-load.
-- Box-drawing chars (U+2500 block) are all 3 bytes in UTF-8, so the first 3
-- bytes of a trimmed line tell what kind of box line it is.
local BORDER_STARTS = { ["┌"] = true, ["├"] = true, ["└"] = true }

-- "border", "row", or nil for a line that isn't part of a box table.
local function box_line_kind(line)
  local head = vim.trim(line):sub(1, 3)
  if head == "│" then
    return "row"
  elseif BORDER_STARTS[head] then
    return "border"
  end
end

-- Trimmed cell texts of a `│ a │ b │` line, with `|` escaped for markdown.
local function box_cells(line)
  local parts = vim.split(vim.trim(line), "│", { plain = true })
  local cells = {}
  for i = 2, #parts - 1 do
    cells[#cells + 1] = (vim.trim(parts[i]):gsub("|", "\\|"))
  end
  return cells
end

-- Join the physical lines of one wrapped row column by column.
local function merge_lines(lines)
  local row, ncols = {}, 0
  for _, cells in ipairs(lines) do
    ncols = math.max(ncols, #cells)
    for c, text in ipairs(cells) do
      if text ~= "" then
        row[c] = row[c] and (row[c] .. " " .. text) or text
      end
    end
  end
  for c = 1, ncols do
    row[c] = row[c] or ""
  end
  return row
end

-- Lines of one box table -> lines of an aligned markdown table.
local function box_to_markdown(lines)
  -- Border lines split content lines into groups.
  local groups, group = {}, {}
  for _, line in ipairs(lines) do
    if box_line_kind(line) == "border" then
      if #group > 0 then
        groups[#groups + 1] = group
        group = {}
      end
    else
      group[#group + 1] = box_cells(line)
    end
  end
  if #group > 0 then
    groups[#groups + 1] = group
  end
  if #groups == 0 then
    return {}
  end

  -- Claude separates every row, so each group is one row wrapped over several
  -- lines. With a header separator only (duckdb), body lines are rows of their
  -- own, while the header group still merges (duckdb puts column types on a
  -- second header line).
  local rows = {}
  for i, g in ipairs(groups) do
    if #groups >= 3 or (i == 1 and #groups == 2) then
      rows[#rows + 1] = merge_lines(g)
    else
      for _, cells in ipairs(g) do
        rows[#rows + 1] = merge_lines { cells }
      end
    end
  end

  local ncols = 0
  for _, r in ipairs(rows) do
    ncols = math.max(ncols, #r)
  end
  local widths = {}
  for c = 1, ncols do
    widths[c] = 1
    for _, r in ipairs(rows) do
      widths[c] = math.max(widths[c], vim.fn.strdisplaywidth(r[c] or ""))
    end
  end

  local indent = lines[1]:match("^%s*")
  local function md_row(cells)
    local parts = {}
    for c = 1, ncols do
      local text = cells[c] or ""
      parts[c] = " " .. text .. string.rep(" ", widths[c] - vim.fn.strdisplaywidth(text)) .. " "
    end
    return indent .. "|" .. table.concat(parts, "|") .. "|"
  end

  local dashes = {}
  for c = 1, ncols do
    dashes[c] = string.rep("-", widths[c] + 2)
  end
  local out = { md_row(rows[1]), indent .. "|" .. table.concat(dashes, "|") .. "|" }
  for i = 2, #rows do
    out[#out + 1] = md_row(rows[i])
  end
  return out
end

-- Box tables in range -> markdown tables; other lines are kept as they are.
vim.api.nvim_create_user_command("MarkdownTableFromBox", function(opts)
  local lines = vim.api.nvim_buf_get_lines(0, opts.line1 - 1, opts.line2, false)
  local out, table_lines = {}, {}
  local function flush_table()
    vim.list_extend(out, box_to_markdown(table_lines))
    table_lines = {}
  end
  for _, line in ipairs(lines) do
    if box_line_kind(line) then
      table_lines[#table_lines + 1] = line
    else
      flush_table()
      out[#out + 1] = line
    end
  end
  flush_table()
  vim.api.nvim_buf_set_lines(0, opts.line1 - 1, opts.line2, false, out)
end, { range = true, desc = "Box-drawing table -> markdown table" })

-- Split a markdown table row into trimmed cells, dropping the outer pipes.
-- does not handle escaped `\|` inside cells
local function parse_row(line)
  line = vim.trim(line):gsub("^|", ""):gsub("|$", "")
  local cells = {}
  for cell in (line .. "|"):gmatch("(.-)|") do
    cells[#cells + 1] = vim.trim(cell)
  end
  return cells
end

-- A markdown separator row is all `:?-+:?` cells, e.g. `|---|:--:|`.
local function is_separator(cells)
  for _, c in ipairs(cells) do
    if not c:match("^:?%-+:?$") then
      return false
    end
  end
  return #cells > 0
end

-- Alignment encoded by the `:` markers on a separator cell: `:--`=left,
-- `--:`=right, `:--:`=center, `---`=left (default).
local function cell_align(c)
  local l, r = c:sub(1, 1) == ":", c:sub(-1) == ":"
  if l and r then
    return "center"
  elseif r then
    return "right"
  end
  return "left"
end

-- Markdown pipe table -> box-drawing table.
vim.api.nvim_create_user_command("MarkdownTableToBox", function(opts)
  local lines = vim.api.nvim_buf_get_lines(0, opts.line1 - 1, opts.line2, false)

  -- Parse rows, remembering where the header separator sat so we can redraw it
  -- and capturing per-column alignment from its `:` markers.
  local rows, sep_after, aligns = {}, nil, {}
  for _, line in ipairs(lines) do
    if vim.trim(line) ~= "" then
      local cells = parse_row(line)
      if is_separator(cells) then
        sep_after = #rows -- divider goes after this many leading rows
        for c, cell in ipairs(cells) do
          aligns[c] = cell_align(cell)
        end
      else
        rows[#rows + 1] = cells
      end
    end
  end

  if #rows == 0 then
    vim.notify("MarkdownTableToBox: no table rows in selection", vim.log.levels.WARN)
    return
  end

  -- Normalize column count and compute per-column display widths.
  local ncols = 0
  for _, r in ipairs(rows) do
    ncols = math.max(ncols, #r)
  end
  local widths = {}
  for c = 1, ncols do
    local w = 0
    for _, r in ipairs(rows) do
      w = math.max(w, vim.fn.strdisplaywidth(r[c] or ""))
    end
    widths[c] = w
  end

  local function border(left, mid, right)
    local segs = {}
    for c = 1, ncols do
      segs[c] = string.rep("─", widths[c] + 2)
    end
    return left .. table.concat(segs, mid) .. right
  end

  local function data_row(r)
    local parts = {}
    for c = 1, ncols do
      local cell = r[c] or ""
      local pad = widths[c] - vim.fn.strdisplaywidth(cell)
      local lp, rp = 0, pad -- left-align (default)
      if aligns[c] == "right" then
        lp, rp = pad, 0
      elseif aligns[c] == "center" then
        lp = math.floor(pad / 2)
        rp = pad - lp
      end
      parts[c] = " " .. string.rep(" ", lp) .. cell .. string.rep(" ", rp) .. " "
    end
    return "│" .. table.concat(parts, "│") .. "│"
  end

  local out = { border("┌", "┬", "┐") }
  for i, r in ipairs(rows) do
    out[#out + 1] = data_row(r)
    if sep_after and i == sep_after then
      out[#out + 1] = border("├", "┼", "┤")
    end
  end
  out[#out + 1] = border("└", "┴", "┘")

  vim.api.nvim_buf_set_lines(0, opts.line1 - 1, opts.line2, false, out)
end, { range = true, desc = "Markdown table -> box table" })

vim.keymap.set("x", "<leader>jb", ":<C-u>'<,'>MarkdownTableFromBox<CR>", {
  desc = "Clean out box-drawing characters",
})
vim.keymap.set("x", "<leader>jB", ":<C-u>'<,'>MarkdownTableToBox<CR>", {
  desc = "Markdown table to box-drawing table",
})
