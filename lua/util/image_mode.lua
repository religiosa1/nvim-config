-- Inline/float render mode of document images, persisted between sessions
local M = {}

local state_file = vim.fn.stdpath("state") .. "/image_mode"

-- Max image size in cells. Inline images push the text apart, so they're kept
-- smaller; the float can afford snacks' default size.
local max_size = {
  inline = { max_width = 60, max_height = 15 },
  float = { max_width = 80, max_height = 40 },
}

---Persisted mode, inline unless float was explicitly chosen.
---@return boolean inline
function M.load_inline()
  local ok, lines = pcall(vim.fn.readfile, state_file)
  return not (ok and lines[1] == "float")
end

---@param inline boolean
function M.save_inline(inline)
  local ok, result = pcall(vim.fn.writefile, { inline and "inline" or "float" }, state_file)
  if not ok or result ~= 0 then
    vim.notify("Failed to save image mode to " .. state_file, vim.log.levels.WARN, { title = "Snacks image" })
  end
end

---Snacks `image.doc` options for the mode.
---@param inline boolean
function M.doc_opts(inline)
  return vim.tbl_extend("error", {
    inline = inline,
    float = true, -- fallback whenever inline is off or unsupported by the terminal
  }, inline and max_size.inline or max_size.float)
end

return M
