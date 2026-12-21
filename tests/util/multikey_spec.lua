local multikey = require("util.multikey")

-- registry is module-global, so each test uses its own lhs
local function press(lhs)
  vim.api.nvim_feedkeys(vim.keycode(lhs), "mx", false)
end

describe("multikey", function()
  local log

  before_each(function()
    log = {}
    vim.cmd("enew!")
  end)

  local function handler(name, pass)
    return function()
      table.insert(log, name)
      if pass then
        return false
      end
    end
  end

  it("runs the first handler and stops", function()
    multikey.set("n", "<F21>", handler("global"))
    multikey.set("n", "<F21>", handler("newer"))
    press("<F21>")
    assert.are.same({ "newer" }, log)
  end)

  it("passes down the chain", function()
    multikey.set("n", "<F22>", handler("global"))
    multikey.set("n", "<F22>", handler("local", true), { buffer = true })
    press("<F22>")
    assert.are.same({ "local", "global" }, log)
  end)

  it("orders by priority, then buffer-local over global", function()
    multikey.set("n", "<F23>", handler("high-global", true), { priority = 10 })
    multikey.set("n", "<F23>", handler("default-local", true), { buffer = true })
    multikey.set("n", "<F23>", handler("default-global", true))
    multikey.set("n", "<F23>", handler("low-local", true), { buffer = true, priority = 1 })
    press("<F23>")
    assert.are.same({ "high-global", "default-local", "default-global", "low-local" }, log)
  end)

  it("ignores other buffers' handlers and drops them on wipeout", function()
    multikey.set("n", "<F24>", handler("other"), { buffer = true })
    local other = vim.api.nvim_get_current_buf()
    vim.cmd("enew!")
    multikey.set("n", "<F24>", handler("global"))
    press("<F24>")
    assert.are.same({ "global" }, log)

    vim.cmd("bwipeout! " .. other)
    vim.api.nvim_set_current_buf(vim.api.nvim_create_buf(true, false))
    press("<F24>")
    assert.are.same({ "global", "global" }, log)
  end)

  it("falls back to the native key with its count", function()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "abcdef" })
    multikey.set("n", "x", handler("pass", true))
    press("2x")
    assert.are.same({ "pass" }, log)
    assert.are.same({ "cdef" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("falls back to <Esc>x for an unmapped insert mode <M-x>, as typed", function()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a" })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    multikey.set("i", "<M-.>", handler("pass", true))
    press("Ab<M-.>")
    assert.are.same({ "pass" }, log)
    assert.are.same({ "abb" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("treats differently spelled lhs as one key", function()
    multikey.set("n", "<f25>", handler("lower", true))
    multikey.set("n", "<F25>", handler("upper", true))
    press("<F25>")
    assert.are.same({ "upper", "lower" }, log)
  end)
end)
