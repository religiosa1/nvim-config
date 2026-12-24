local lists = require("util.markdown_lists")

describe("markdown_lists", function()
  after_each(function()
    vim.cmd.stopinsert()
    vim.cmd("%bwipeout!")
  end)

  --- "|" marks the cursor
  local function set_buffer(lines)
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
  end

  local function insert_item(direction, lines, count)
    set_buffer(lines)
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

  for _, case in ipairs {
    { "at the end", { "- ab|", "  - k", "- c" }, { "- ab", "  - k", "- ", "- c" }, 3 },
    { "at the text", { "- |ab" }, { "- ", "- ab" }, 1 },
    { "before the marker", { "|1. ab" }, { "1. ", "2. ab" }, 1 },
    { "at the text after a checkbox", { "- [x] |ab" }, { "- [ ] ", "- [x] ab" }, 1 },
    { "continuation line", { "- a", "|  cont" }, { "- a", "  cont", "- " }, 3 },
    { "empty item", { "- a", "- |" }, { "- a", "- ", "- " }, 3 },
    { "empty item under text", { "- a", "  - |" }, { "- a", "  - ", "  - " }, 3 },
  } do
    local name, before, after, cursor_row = unpack(case)
    it("inserts at cursor: " .. name, function()
      set_buffer(before)
      local acted = lists.insert_item_at_cursor()
      assert.are_not.equal(false, acted)
      assert.are.same(after, vim.api.nvim_buf_get_lines(0, 0, -1, false))
      assert.are.equal(cursor_row, vim.fn.line("."))
    end)
  end

  -- a nil expectation: refused with a warning, buffer untouched
  for _, case in ipairs {
    { "bullets", "indent", { "- a", "- b|b", "- c" }, { "- a", "  - b|b", "- c" } },
    { "first item", "indent", { "- a|a", "- b" } },
    { "first kid", "indent", { "- a", "  - b|b", "  - c" } },
    { "leaves children", "indent", { "- a", "- b|b", "  - k" }, { "- a", "  - b|b", "  - k" } },
    { "joins children", "indent", { "- a", "  * x", "- b|b" }, { "- a", "  * x", "  * b|b" } },
    { "body", "indent", { "- a", "- b|b", "  cont", "", "  p" }, { "- a", "  - b|b", "    cont", "", "    p" } },
    { "numbers", "indent", { "1. a", "2. b|b", "3. c" }, { "1. a", "   1. b|b", "2. c" } },
    { "same numbers", "indent", { "1. a", "1. b|b", "1. c" }, { "1. a", "   1. b|b", "1. c" } },
    { "narrower number", "indent", { "8. a", "9. b|b", "10. c", "    d" }, { "8. a", "   1. b|b", "9. c", "   d" } },
    {
      "number to bullet",
      "indent",
      { "1. a", "   - x", "2. b|b", "   d" },
      { "1. a", "   - x", "   - b|b", "     d" },
    },
    {
      "kids' numbers",
      "indent",
      { "1. a", "2. b|b", "   - k", "     d" },
      { "1. a", "   1. b|b", "   2. k", "      d" },
    },
    { "block quote", "indent", { "> - a", "> - b|b", ">   d" }, { "> - a", ">   - b|b", ">     d" } },
    { "empty item", "indent", { "- a", "- |" }, { "- a", "  - |" } },
    { "bullets", "outdent", { "- a", "  - b|b", "- c" }, { "- a", "- b|b", "- c" } },
    { "adopts siblings", "outdent", { "- a", "  - b|b", "  - c" }, { "- a", "- b|b", "  - c" } },
    { "has children", "outdent", { "- a", "  - b|b", "    - k" } },
    { "top level", "outdent", { "- a|a", "- b" } },
    { "indented top level", "outdent", { "  - a|a", "  - b" } },
    {
      "numbers",
      "outdent",
      { "1. a", "   1. b|b", "   2. c", "2. d" },
      { "1. a", "2. b|b", "   1. c", "3. d" },
    },
    {
      "wider number",
      "outdent",
      { "9. a", "   - b|b", "     d", "   - c", "10. e" },
      { "9. a", "10. b|b", "    d", "    - c", "11. e" },
    },
    { "block quote", "outdent", { "> - a", ">   - b|b", ">     d" }, { "> - a", "> - b|b", ">   d" } },
    { "empty item under text", "outdent", { "- a", "  - |" }, { "- a", "- |" } },
  } do
    local name, direction, before, after = unpack(case)
    it(direction .. "s: " .. name, function()
      after = after or vim.deepcopy(before)
      set_buffer(before)
      local notify, warned = vim.notify, false
      vim.notify = function()
        warned = true
      end
      vim.wo.virtualedit = "onemore" -- the insert mode cursor may be past the end
      local cursor = vim.fn.getline("."):match("%s$") and { vim.fn.line("."), #vim.fn.getline(".") }
      if cursor then
        vim.api.nvim_win_set_cursor(0, cursor)
      end
      local ok, acted = pcall(lists.change_level, direction)
      vim.notify = notify
      assert.is_true(ok, acted)
      assert.are_not.equal(false, acted)
      assert.are.equal(case[4] == nil, warned)
      local row, col = unpack(vim.api.nvim_win_get_cursor(0))
      local line = vim.fn.getline(row)
      vim.fn.setline(row, line:sub(1, col) .. "|" .. line:sub(col + 1))
      assert.are.same(after, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    end)
  end

  it("changes level back and forth", function()
    set_buffer { "1. a", "2. b|b", "   d", "3. c" }
    lists.change_level("indent")
    lists.change_level("outdent")
    assert.are.same({ "1. a", "2. bb", "   d", "3. c" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("opts out of changing level outside of lists", function()
    set_buffer { "plain|" }
    assert.is_false(lists.change_level("indent"))
    assert.is_false(lists.insert_item_at_cursor())
  end)
end)
