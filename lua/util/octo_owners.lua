-- Marks PR files owned by me or my GitHub teams in Octo's review file panel,
-- with a summary in its header and jumps between owned files.
-- Ownership comes from CODEOWNERS via gh-co.nvim; it's read from the local checkout, not the PR base.
local M = {}

local ns = vim.api.nvim_create_namespace("octo_owners")

---@type table<string, true>? lowercased "@login" and "@org/team" handles; nil until fetched
local my_handles
local fetching = false
---@type fun()[]
local waiting = {}

---@type table<table, boolean> ownership per Octo FileEntry
local owned_cache = setmetatable({}, { __mode = "k" })

--- Fetch my login and direct teams once per session (parent teams aren't returned).
---@param callback fun()
local function with_handles(callback)
  if my_handles then
    return callback()
  end
  table.insert(waiting, callback)
  if fetching then
    return
  end
  fetching = true

  local handles, pending = {}, 2
  local function collect(result)
    if result.code ~= 0 then
      vim.schedule(function()
        vim.notify("Octo owners: gh api failed: " .. result.stderr, vim.log.levels.ERROR)
      end)
    end
    for handle in (result.stdout or ""):gmatch("%S+") do
      handles[handle:lower()] = true
    end
    pending = pending - 1
    if pending == 0 then
      vim.schedule(function()
        my_handles, fetching = handles, false
        for _, waiter in ipairs(waiting) do
          waiter()
        end
        waiting = {}
      end)
    end
  end
  vim.system({ "gh", "api", "user", "--jq", '"@" + .login' }, { text = true }, collect)
  vim.system(
    { "gh", "api", "user/teams", "--paginate", "--jq", '.[] | "@" + .organization.login + "/" + .slug' },
    { text = true },
    collect
  )
end

--- CODEOWNERS of the cwd repo; gh-co caches the first one it finds, so refresh it per review.
---@return boolean
local function has_codeowners()
  return require("gh-co.fs").getCodeownersFilePath() ~= nil
end

---@param file table Octo FileEntry
---@return boolean
local function is_ours(file)
  if owned_cache[file] == nil then
    -- leading "/" lets root-anchored patterns like /apps/ match the repo-relative path
    local owners = require("gh-co.co").matchFilesToCodeowner { "/" .. file.path }
    owned_cache[file] = vim.iter(owners):any(function(owner)
      return my_handles[owner:lower()] ~= nil
    end)
  end
  return owned_cache[file]
end

---@param bufnr integer file panel buffer
local function decorate(bufnr)
  local layout = require("octo.reviews").get_current_layout()
  if not (my_handles and layout and layout.file_panel.bufid == bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
    return
  end
  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
  local files = layout.file_panel.files
  if not has_codeowners() then
    vim.api.nvim_buf_set_extmark(bufnr, ns, 0, 0, { virt_text = { { "  no CODEOWNERS", "Comment" } } })
    return
  end

  local owned = 0
  for i, file in ipairs(files) do
    local ours = is_ours(file)
    owned = owned + (ours and 1 or 0)
    -- line 0 is the panel header, so file i sits on line i.
    -- Not a circle: Octo already shows viewed state as green/blue circles on each line.
    vim.api.nvim_buf_set_extmark(bufnr, ns, i, 0, {
      virt_text = { ours and { "󰡉 ", "Special" } or { "· ", "Comment" } },
      virt_text_pos = "inline",
    })
  end
  vim.api.nvim_buf_set_extmark(bufnr, ns, 0, 0, {
    virt_text = { { ("  󰡉 %d/%d ours"):format(owned, #files), "Special" } },
  })
end

--- Start decorating a freshly created file panel buffer; Octo rewrites it on every change.
---@param bufnr integer
function M.attach(bufnr)
  vim.api.nvim_buf_attach(bufnr, false, {
    on_lines = function()
      vim.schedule(function()
        decorate(bufnr)
      end)
    end,
  })
  with_handles(function()
    decorate(bufnr)
  end)
end

--- Select the next (1) or previous (-1) owned file, wrapping around like ]q.
---@param direction 1|-1
function M.jump(direction)
  local layout = require("octo.reviews").get_current_layout()
  if not layout or #layout.files == 0 then
    return
  end
  if not has_codeowners() then
    vim.notify("No CODEOWNERS in this repo", vim.log.levels.WARN)
    return
  end
  with_handles(function()
    local files = layout.files
    for step = 1, #files do
      local file = files[(layout.selected_file_idx - 1 + direction * step) % #files + 1]
      if is_ours(file) then
        return layout:set_current_file(file)
      end
    end
    vim.notify("No files owned by your teams", vim.log.levels.INFO)
  end)
end

return M
