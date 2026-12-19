-- Structural editing for lisps (slurp/barf/raise/drag), like Doom's lispy.
-- mini.pairs still does insert-mode pairing.

-- The list a bracket token right before the cursor belongs to, and whether it opens it.
-- Treesitter, so brackets inside strings/comments don't count.
local function bracket_form()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  row = row - 1
  if col == 0 then
    return nil
  end
  local ok, parser = pcall(vim.treesitter.get_parser, 0)
  if not ok or not parser then
    return nil
  end
  parser:parse()
  local node = vim.treesitter.get_node({ pos = { row, col - 1 }, include_anonymous = true })
  -- delimiter tokens are anonymous children of their list
  if not node or node:named() or not node:parent() then
    return nil
  end
  local form = node:parent()
  local token_row, token_col, _, token_end_col = node:range()
  if node:id() == form:child(0):id() and token_end_col == col then
    return form, true, token_row, token_col
  elseif node:id() == form:child(form:child_count() - 1):id() and token_col == col - 1 then
    return form, false, token_row, token_col
  end
end

local function delete_node(node)
  local start_row, start_col, end_row, end_col = node:range()
  vim.api.nvim_buf_set_text(0, start_row, start_col, end_row, end_col, {})
  vim.api.nvim_win_set_cursor(0, { start_row + 1, start_col })
end

local function backspace()
  local keys = _G.MiniPairs and MiniPairs.bs() or vim.keycode("<BS>")
  -- "i": ahead of any typeahead, so fast typing keeps its order
  vim.api.nvim_feedkeys(keys, "ni", false)
end

-- lispy's default: from either bracket, delete the whole form
local function delete_form_backward()
  local form = bracket_form()
  if form then
    delete_node(form)
  else
    backspace()
  end
end

-- Calva-style: step over a bracket rather than unbalance a form; an empty pair is deleted whole
local function delete_backward_balanced()
  local form, opening, token_row, token_col = bracket_form()
  if not form then
    backspace()
  elseif opening and form:child_count() == 2 then
    delete_node(form)
  else
    vim.api.nvim_win_set_cursor(0, { token_row + 1, token_col })
  end
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = { "lisp", "janet" },
  callback = function(ev)
    vim.keymap.set("i", "<BS>", delete_form_backward, { buffer = ev.buf, desc = "Delete form backward" })
    -- alacritty (and tmux) send Ctrl+Backspace as <C-h>
    for _, lhs in ipairs({ "<C-BS>", "<C-h>" }) do
      vim.keymap.set("i", lhs, delete_backward_balanced, { buffer = ev.buf, desc = "Delete backward, keep balanced" })
    end
  end,
})

return {
  {
    "julienvincent/nvim-paredit",
    ft = { "lisp", "janet" },
    opts = {
      filetypes = { "lisp", "janet" },
    },
  },
}
