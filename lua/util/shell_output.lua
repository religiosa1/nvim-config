-- Editable scratch split for shell command output
local M = {}

local output_buf ---@type integer?

---Replace contents of the output split, opening it without taking focus if needed.
---Empty text clears the split, but doesn't open it.
---@param text string
function M.show(text)
  if not (output_buf and vim.api.nvim_buf_is_valid(output_buf)) then
    output_buf = vim.api.nvim_create_buf(false, true)
    vim.bo[output_buf].bufhidden = "hide"
  end
  local lines = vim.split(text:gsub("\n$", ""), "\n")
  vim.api.nvim_buf_set_lines(output_buf, 0, -1, false, lines)

  if text ~= "" and vim.fn.bufwinid(output_buf) == -1 then
    vim.api.nvim_open_win(output_buf, false, {
      split = "below",
      win = -1,
      height = math.floor(vim.o.lines * 0.2),
    })
  end
end

return M
