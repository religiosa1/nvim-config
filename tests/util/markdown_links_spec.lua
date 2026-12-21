local links = require("util.markdown_links")

describe("markdown_links", function()
  local dir, opened, original_open

  before_each(function()
    dir = vim.fn.tempname()
    vim.fn.mkdir(dir .. "/sub", "p")
    vim.fn.writefile({ "# other" }, dir .. "/other note.md")
    vim.fn.writefile({ "x" }, dir .. "/pic.png")
    opened = nil
    original_open = vim.ui.open
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.ui.open = function(path)
      opened = path
    end
  end)

  after_each(function()
    vim.ui.open = original_open
    vim.cmd("%bwipeout!")
    vim.fn.delete(dir, "rf")
  end)

  --- Puts the cursor on the first occurrence of `at`
  local function open_note(line, at)
    vim.cmd.edit(dir .. "/sub/note.md")
    vim.bo.filetype = "markdown"
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { line })
    vim.api.nvim_win_set_cursor(0, { 1, line:find(at, 1, true) - 1 })
  end

  for _, case in ipairs {
    { "a [[note]] b", "[[", "note" },
    { "a [[note]] b", "] b", "note" },
    { "a [[one]] [[two#Sec|alias]]", "alias", "two#Sec" },
    { "a [[one]] b", "b", nil },
    { "`[[one]]`", "one", nil },
    { "- [ ] todo [single]", "single", nil },
    { "a [text](x.md) b", "text", "x.md" },
    { "a [text](x.md 'title') b", "[", "x.md" },
    { "a [text](<x y.md>) b", "y", "x y.md" },
    { "a [**bold**](x.md) b", "bold", "x.md" },
    { "a <https://e.com/x> b", "e.com", "https://e.com/x" },
    { "a [text](x.md) b", "b", nil },
  } do
    it(("finds %s in %q at %q"):format(case[3], case[1], case[2]), function()
      open_note(case[1], case[2])
      assert.are.equal(case[3], links.target_at_cursor())
    end)
  end

  it("opts out when not on a link", function()
    open_note("plain", "plain")
    assert.is_false(links.follow())
  end)

  it("opens URLs in the system app", function()
    open_note("[w](https://e.com/a_(b))", "w")
    links.follow()
    assert.are.equal("https://e.com/a_(b)", opened)
  end)

  it("opens notes the LSP can't resolve by path", function()
    open_note("[n](../other%20note.md#sec)", "n")
    vim.bo.modified = false
    links.follow()
    assert.are.equal("other note.md", vim.fn.expand("%:t"))
    assert.is_nil(opened)
  end)

  it("opens other files in the system app", function()
    open_note("[p](../pic.png)", "p")
    links.follow()
    assert.are.equal("pic.png", vim.fs.basename(opened))
  end)
end)
