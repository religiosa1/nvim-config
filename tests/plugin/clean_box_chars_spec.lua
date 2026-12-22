vim.cmd.runtime("plugin/clean-box-chars.lua")

describe("MarkdownTableFromBox", function()
  local function convert(lines)
    vim.cmd.enew { bang = true }
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.cmd("%MarkdownTableFromBox")
    return vim.api.nvim_buf_get_lines(0, 0, -1, false)
  end

  it("merges wrapped rows when every row is separated (claude)", function()
    assert.are.same(
      {
        "| Attack                         | Result                    |",
        "|--------------------------------|---------------------------|",
        "| Asking for the prompt. Tricks. | Refused every time.       |",
        "| Shell                          | Only own calls. Never it. |",
      },
      convert {
        "┌────────────────────┬───────────────────┐",
        "│       Attack       │      Result       │",
        "├────────────────────┼───────────────────┤",
        "│ Asking for the     │                   │",
        "│ prompt.            │ Refused every     │",
        "│ Tricks.            │ time.             │",
        "├────────────────────┼───────────────────┤",
        "│ Shell              │ Only own calls.   │",
        "│                    │ Never it.         │",
        "└────────────────────┴───────────────────┘",
      }
    )
  end)

  it("keeps body lines as rows with a header separator only (duckdb)", function()
    assert.are.same(
      {
        "| a int32 | b varchar |",
        "|---------|-----------|",
        "| 1       | x         |",
        "| 2       | y         |",
      },
      convert {
        "┌───────┬─────────┐",
        "│   a   │    b    │",
        "│ int32 │ varchar │",
        "├───────┼─────────┤",
        "│     1 │ x       │",
        "│     2 │ y       │",
        "└───────┴─────────┘",
      }
    )
  end)

  it("keeps surrounding text and indent, escapes pipes", function()
    assert.are.same(
      {
        "text",
        "  | k    |",
        "  |------|",
        "  | a\\|b |",
        "",
      },
      convert {
        "text",
        "  ┌─────┐",
        "  │ k   │",
        "  ├─────┤",
        "  │ a|b │",
        "  └─────┘",
        "",
      }
    )
  end)
end)
