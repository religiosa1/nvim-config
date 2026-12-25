-- Running files/commands and showing their output.
local M = {}

-- Shared output buffer, reused across runs.
local output_buf ---@type integer?

---Run a command and show its combined stdout/stderr in a scratch split.
---Reuses the output buffer and its window (in the current tab) when they exist.
---@param cmd string[]
function M.in_split(cmd)
  local ok, err = pcall(vim.system, cmd, { text = true }, function(result)
    local output = (result.stdout or "") .. (result.stderr or "")
    local lines = vim.split(output, "\n", { trimempty = false })
    vim.schedule(function()
      -- is_loaded is false for both wiped (:bw) and unloaded (:bd) buffers
      if not (output_buf and vim.api.nvim_buf_is_loaded(output_buf)) then
        output_buf = vim.api.nvim_create_buf(false, true)
      end
      if vim.fn.bufwinid(output_buf) == -1 then
        vim.cmd("botright split")
        vim.api.nvim_win_set_buf(0, output_buf)
      end
      vim.api.nvim_buf_set_lines(output_buf, 0, -1, false, lines)
    end)
  end)
  -- vim.system throws synchronously when the executable doesn't exist
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR, { title = "Run" })
  end
end

---Launch a GUI app that outlives nvim, ignoring its output.
---@param cmd string[]
function M.detached(cmd)
  -- no pipes: writing to them after nvim exits would kill the app with SIGPIPE
  local ok, err = pcall(vim.system, cmd, { detach = true, stdout = false, stderr = false })
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR, { title = "Run" })
  end
end

---Run the buffer's file with cmd (path appended), offering to save unsaved changes first.
---@param buf integer
---@param cmd string[]
---@param runner? fun(cmd: string[]) defaults to M.in_split
function M.file(buf, cmd, runner)
  runner = runner or M.in_split
  if vim.bo[buf].modified then
    local choice = vim.fn.confirm("File was modified. Save?", "&Yes\n&No\n&Cancel", 1)
    if choice == 1 then
      vim.api.nvim_buf_call(buf, function()
        vim.cmd.update()
      end)
    elseif choice ~= 2 then
      return -- Cancel or <Esc>
    end
  end
  local argv = vim.list_extend({}, cmd)
  table.insert(argv, vim.api.nvim_buf_get_name(buf))
  runner(argv)
end

---Interpreter argv from the buffer's shebang line, or nil if there's none.
---@param buf integer
---@return string[]?
function M.shebang(buf)
  local first = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ""
  local interpreter = first:match("^#!(.+)")
  if not interpreter then
    return nil
  end
  -- split args ourselves instead of exec'ing the file, so it needn't be +x
  return vim.split(vim.trim(interpreter), "%s+", { trimempty = true })
end

return M
