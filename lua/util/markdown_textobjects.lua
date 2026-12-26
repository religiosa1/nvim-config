-- evil-org's textobjects for markdown, as mini.ai specs. Tables only for now.
--   e: object: table cell (org also has links, bold, code etc.)
--   E: element: paragraph, table row, code block (not here yet)
--   r: greater element: table (org also has list items, up to subtrees)
--   R: subtree, see markdown-subtree in plugins/override_mini.lua
local M = {}

local table_ft = { markdown = true, text = true, plaintext = true }

---@return table? spec nil when there's no object at the cursor, to use another meaning of the key
function M.object(ai_type, id, opts)
  if not table_ft[vim.bo.filetype] then
    return nil
  end
  local mt = require("markdown-table")
  return mt.in_table { cell = true } and mt.mini_ai_spec("cell")(ai_type, id, opts) or nil
end

---@return table[] regions
function M.greater_element(ai_type, id, opts)
  if not table_ft[vim.bo.filetype] then
    return {}
  end
  return require("markdown-table").mini_ai_spec("table")(ai_type, id, opts)
end

return M
