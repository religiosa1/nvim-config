--- Follow the markdown link under the cursor
local M = {}

---@return string? target of the [[target|alias]] under the cursor
local function wiki_target()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line, init = vim.api.nvim_get_current_line(), 1
  while true do
    local first, last, target = line:find("%[%[([^%[%]]+)%]%]", init)
    if not first or first > col + 1 then
      return nil
    end
    if col + 1 <= last then
      -- treesitter has no wiki links and sees [[x]] as [x] in brackets; in code it sees no link at all
      local node = vim.treesitter.get_node { pos = { row - 1, first }, ignore_injections = false }
      local is_link = node and node:type() == "shortcut_link"
      return is_link and vim.trim((target:gsub("\\?|.*", ""))) or nil
    end
    init = last + 1
  end
end

---@return string? target of the [text](target) or <url> under the cursor
local function inline_target()
  local node = vim.treesitter.get_node { ignore_injections = false }
  while node do
    if node:type() == "uri_autolink" then
      return (vim.treesitter.get_node_text(node, 0):gsub("^<(.*)>$", "%1"))
    end
    if node:type() == "inline_link" then
      for child in node:iter_children() do
        if child:type() == "link_destination" then
          return (vim.treesitter.get_node_text(child, 0):gsub("^<(.*)>$", "%1"))
        end
      end
      return nil
    end
    node = node:parent()
  end
end

---@return string?
function M.target_at_cursor()
  local parser = vim.treesitter.get_parser(0, "markdown", { error = false })
  if not parser then
    return nil
  end
  local row = vim.fn.line(".") - 1
  parser:parse { row, row + 1 } -- get_node doesn't parse, and links live in an injected tree
  return wiki_target() or inline_target()
end

local function has_definition()
  local responses = vim.lsp.buf_request_sync(0, "textDocument/definition", function(client)
    return vim.lsp.util.make_position_params(0, client.offset_encoding)
  end, 1000)
  for _, response in pairs(responses or {}) do
    if response.result and not vim.tbl_isempty(response.result) then
      return true
    end
  end
  return false
end

local function system_open(target)
  local _, err = vim.ui.open(target)
  if err then
    vim.notify(err, vim.log.levels.ERROR)
  end
end

--- URLs go to the system app, notes to gd, files the LSP can't resolve are opened by path.
---@return boolean? false when there's no link under the cursor
function M.follow()
  local target = M.target_at_cursor()
  if not target then
    return false
  end
  if target:match("^%a[%w+.-]+:") then
    return system_open(target)
  end
  if has_definition() then
    return vim.api.nvim_feedkeys("gd", "m", false)
  end

  -- markdown_oxide resolves neither ../ paths nor non-markdown files
  -- ponytail: #heading is dropped here, search for it if ../note.md#heading links get common
  local path = vim.uri.decode((target:gsub("#.*", "")))
  local file = vim.fs.normalize(path)
  if not vim.startswith(file, "/") then
    file = vim.fs.normalize(vim.fs.joinpath(vim.fn.expand("%:p:h"), path))
  end
  if path == "" or not vim.uv.fs_stat(file) then
    vim.notify("Link target not found: " .. target, vim.log.levels.WARN)
  elseif file:match("%.md$") then
    vim.cmd.edit(vim.fn.fnameescape(file))
  else
    system_open(file)
  end
end

return M
