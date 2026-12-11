-- Spinner notification while Octo waits on GitHub, plus a hook for when it's done.
-- Octo has no loading events (pwntester/octo.nvim#1249), so its gh API helpers are wrapped.
local M = {}

local notif_id = "octo_progress"
local show_delay_ms = 300 -- quick calls (viewed toggles, refreshes) shouldn't flash the spinner
local spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

local pending = 0
---@type fun()[]
local idle_waiters = {}

local function show()
  if pending == 0 then
    return
  end
  Snacks.notifier.notify("Loading from GitHub…", "info", {
    id = notif_id,
    title = "Octo",
    timeout = false,
    opts = function(notif)
      notif.icon = spinner[math.floor(vim.uv.hrtime() / (1e6 * 80)) % #spinner + 1]
    end,
  })
end

local function finish_one()
  pending = pending - 1
  if pending > 0 then
    return
  end
  Snacks.notifier.hide(notif_id)
  local waiters = idle_waiters
  idle_waiters = {}
  for _, fn in ipairs(waiters) do
    fn()
  end
end

--- Run fn once no GitHub request is in flight, e.g. after a PR buffer finished loading.
---@param fn fun()
function M.on_idle(fn)
  if pending == 0 then
    fn()
  else
    table.insert(idle_waiters, fn)
  end
end

--- Count async calls; Octo invokes their callbacks on success and failure alike.
function M.setup()
  local api = require("octo.gh").api
  for _, name in ipairs { "graphql", "get", "post", "patch", "put", "delete" } do
    local original = api[name]
    api[name] = function(opts)
      local run_opts = opts.opts or {}
      local cb = run_opts.cb
      if run_opts.mode == "sync" or not cb then
        return original(opts)
      end
      pending = pending + 1
      if pending == 1 then
        vim.defer_fn(show, show_delay_ms)
      end
      -- callback first, so idle waiters see what it rendered
      run_opts.cb = function(...)
        local ok, err = pcall(cb, ...)
        finish_one()
        if not ok then
          error(err, 0)
        end
      end
      opts.opts = run_opts
      return original(opts)
    end
  end
end

return M
