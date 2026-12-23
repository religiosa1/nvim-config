local lists = require("util.markdown_lists")

describe("markdown_lists", function()
  after_each(function()
    vim.cmd.stopinsert()
    vim.cmd("%bwipeout!")
  end)

  --- "|" marks the cursor
  local function insert_item(direction, lines, count)
    vim.cmd.enew()
    vim.bo.filetype = "markdown"
    local cursor
    for row, line in ipairs(lines) do
      local col = line:find("|", 1, true)
      if col then
        cursor = { row, col - 1 }
        lines[row] = line:gsub("|", "")
      end
    end
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.api.nvim_win_set_cursor(0, cursor)
    local acted = lists.insert_item(direction, count)
    return vim.api.nvim_buf_get_lines(0, 0, -1, false), acted, vim.fn.line(".")
  end

  -- expectations are what doom's +org/insert-item-* do, unless markdown-specific
  for _, case in ipairs {
    { "bullets", "below", { "- a|b", "- c" }, { "- ab", "- ", "- c" }, 2 },
    { "bullets", "above", { "- a|b", "- c" }, { "- ", "- ab", "- c" }, 1 },
    { "past children", "below", { "- a|b", "  - kid", "- c" }, { "- ab", "  - kid", "- ", "- c" }, 3 },
    { "nested, cursor in indent", "below", { "- a", "| - kid", "- c" }, { "- a", " - kid", " - ", "- c" }, 3 },
    { "nested", "below", { "- a", "  - |kid", "- c" }, { "- a", "  - kid", "  - ", "- c" }, 3 },
    { "from continuation", "above", { "- a", "  co|nt" }, { "- ", "- a", "  cont" }, 1 },
    { "checkbox", "below", { "- [x] a|" }, { "- [x] a", "- [ ] " }, 2 },
    { "empty checkbox", "below", { "- [ ]|" }, { "- [ ]", "- [ ] " }, 2 },
    { "loose", "below", { "- a", "", "- c|", "", "para" }, { "- a", "", "- c", "", "- ", "", "para" }, 5 },
    { "loose", "above", { "- a|", "", "- c" }, { "- ", "", "- a", "", "- c" }, 1 },
    { "numbers", "below", { "1. a|", "2. c", "3. d" }, { "1. a", "2. ", "3. c", "4. d" }, 2 },
    { "numbers", "above", { "1) a|", "2) c" }, { "1) ", "2) a", "3) c" }, 1 },
    { "same numbers", "below", { "1. a|", "1. c" }, { "1. a", "1. ", "1. c" }, 2 },
    { "wider number", "below", { "8. a|", "9. b", "   - kid" }, { "8. a", "9. ", "10. b", "    - kid" }, 2 },
    { "block quote", "below", { "> - a|", "> - b" }, { "> - a", "> - ", "> - b" }, 2 },
    { "past code", "below", { "- a|", "  ```", "  - x", "  ```" }, { "- a", "  ```", "  - x", "  ```", "- " }, 5 },
    { "empty item", "below", { "- |" }, { "- ", "- " }, 2 },
    { "indented list", "below", { "  - a|", "  - b" }, { "  - a", "  - ", "  - b" }, 2 },
    { "indented list", "above", { "  1. a|", "  2. b" }, { "  1. ", "  2. a", "  3. b" }, 1 },
    { "indented in quote", "below", { ">   - a|" }, { ">   - a", ">   - " }, 2 },
    { "zero-padded", "below", { "01. a|", "02. b" }, { "01. a", "02. ", "03. b" }, 2 },
    { "count", "below", { "1. a|", "", "2. b" }, { "1. a", "", "2. ", "", "3. ", "", "4. b" }, 5, 2 },
    { "count", "above", { "1. a|", "2. b" }, { "1. ", "2. ", "3. a", "4. b" }, 1, 2 },
    { "count, first kid", "above", { "- a", "  - k|" }, { "- a", "  - ", "  - ", "  - k" }, 2, 2 },
    { "count, under text", "above", { "para", "- k|" }, { "para", "- ", "- ", "- k" }, 2, 2 },
  } do
    local name, direction, before, after, cursor_row, count = unpack(case)
    it(name .. " " .. direction, function()
      local lines, acted, row = insert_item(direction, before, count)
      assert.are.same(after, lines)
      assert.are_not.equal(false, acted)
      assert.are.equal(cursor_row, row)
    end)
  end

  it("can be repeated from the new item", function()
    insert_item("below", { "1. [x] a|", "", "2. b" })
    lists.insert_item("below")
    assert.are.same(
      { "1. [x] a", "", "2. [ ] ", "", "3. [ ] ", "", "4. b" },
      vim.api.nvim_buf_get_lines(0, 0, -1, false)
    )
  end)

  for _, before in ipairs { { "plain|" }, { "```", "- x|", "```" }, { "# h|", "- a" } } do
    it("opts out in " .. before[1], function()
      local _, acted = insert_item("below", before)
      assert.is_false(acted)
    end)
  end
end)
