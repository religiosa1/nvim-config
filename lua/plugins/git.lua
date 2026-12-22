--- jump to the diff window, execute a cmd and jump back
--- @param cmd string command to execute
local function diffViewCmd(cmd)
  return function()
    vim.cmd("wincmd l")
    vim.cmd(cmd)
    vim.cmd("wincmd h")
  end
end

--- Scroll the window under the *mouse pointer* (not the focused one), honoring
--- scrollbind so both diff panels stay in sync even when the wheel is used over
--- an unfocused window. Native mouse-wheel scrolls the window under the pointer
--- directly, which bypasses scrollbind; <C-e>/<C-y> via win_execute don't.
--- @param key string the scroll key, e.g. "<C-e>" or "<C-y>"
local function scrollMouseWin(key)
  local seq = "normal! 3" .. vim.keycode(key)
  return function()
    local winid = vim.fn.getmousepos().winid
    if winid ~= 0 then
      vim.fn.win_execute(winid, seq)
    end
  end
end

--- Global mouse-wheel maps that sync scrollbound windows. Installed only while a
--- diffview is entered (see hooks) so normal per-window mouse scroll is
--- unaffected elsewhere. Must be global, not buffer-local: a buffer-local map
--- only fires for the *focused* buffer, so it can't act on an unfocused window
--- the pointer happens to be over.
local wheelMaps = {
  ["<ScrollWheelDown>"] = scrollMouseWin("<C-e>"),
  ["<ScrollWheelUp>"] = scrollMouseWin("<C-y>"),
}
local function setWheelMaps()
  for lhs, rhs in pairs(wheelMaps) do
    vim.keymap.set({ "n", "x" }, lhs, rhs, { desc = "Diff-synced scroll under mouse" })
  end
end
local function delWheelMaps()
  for lhs in pairs(wheelMaps) do
    pcall(vim.keymap.del, { "n", "x" }, lhs)
  end
end

--- Branch a PR from the current one would target: the remote on main/master,
--- the PR base if a PR exists, otherwise the local branch with the closest fork point.
--- @return string|nil
local function baseBranch()
  local current = vim.fn.systemlist({ "git", "branch", "--show-current" })[1]
  if current == "main" or current == "master" then
    local upstream = vim.fn.systemlist({ "git", "rev-parse", "--abbrev-ref", "@{upstream}" })[1]
    return vim.v.shell_error == 0 and upstream or nil
  end

  local prBase = vim.fn.systemlist({ "gh", "pr", "view", "--json", "baseRefName", "--jq", ".baseRefName" })[1]
  if vim.v.shell_error == 0 and prBase and prBase ~= "" then
    return prBase
  end

  local branches = vim.fn.systemlist { "git", "for-each-ref", "--format=%(refname:short)", "refs/heads" }
  local best, bestDistance
  for _, branch in ipairs(branches) do
    if branch ~= current then
      -- commits on HEAD since forking from branch; 0 means branch contains HEAD
      local distance = tonumber(vim.fn.systemlist({ "git", "rev-list", "--count", branch .. "..HEAD" })[1])
      if distance and distance > 0 and (not bestDistance or distance < bestDistance) then
        best, bestDistance = branch, distance
      end
    end
  end
  return best
end

return {
  {
    "dlyongemallo/diffview-plus.nvim",
    version = "*",
    lazy = true,
    cmd = {
      "DiffviewOpen",
      "DiffviewToggle",
      "DiffviewFileHistory",
      "DiffviewDiffFiles",
      "DiffviewLog",
    },
    opts = {
      show_help_hints = false,
      view = {
        -- added/deleted files: single window instead of a half-empty diff
        one_sided_layout = "raw",
      },
      -- adding ]g to the existing ]c, same as gitsigns hunk nav
      keymaps = {
        view = {
          { "n", "<esc><esc>", "<cmd>DiffviewClose<cr>", { desc = "Close diffview" } },
          { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close diffview" } },
          { "n", "]g", "]c", { desc = "Next diff hunk" } },
          { "n", "[g", "[c", { desc = "Prev diff hunk" } },
          -- Synced mouse-wheel scroll is handled by global maps in the hooks
          -- below (needs to fire over unfocused windows, so can't be buffer-local).
        },
        file_panel = {
          { "n", "<esc><esc>", "<cmd>DiffviewClose<cr>", { desc = "Close diffview" } },
          { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close diffview" } },
          { "n", "]g", "]c", { desc = "Next diff hunk" } },
          { "n", "[g", "[c", { desc = "Prev diff hunk" } },
          -- fold/unfold without switching focus to diff view
          { "n", "zr", diffViewCmd("normal! zr"), { desc = "Open all folds in diff" } },
          { "n", "zR", diffViewCmd("normal! zR"), { desc = "Open all level folds in diff" } },
          { "n", "zm", diffViewCmd("normal! zm"), { desc = "Close all folds in diff" } },
          { "n", "zM", diffViewCmd("normal! zM"), { desc = "Close all level folds in diff" } },
          {
            "n",
            "cc",
            function()
              vim.ui.input({ prompt = "Commit message: " }, function(message)
                if message and message ~= "" then
                  vim.notify(vim.fn.system { "git", "commit", "-m", message })
                end
              end)
            end,
            { desc = "Commit staged changes" },
          },
        },
        file_history_panel = {
          { "n", "<esc><esc>", "<cmd>DiffviewClose<cr>", { desc = "Close diffview" } },
          { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close diffview" } },
          -- same as default <C-A-d>; wrapped since diffview isn't on rtp when opts are parsed
          {
            "n",
            "<localleader>d",
            function()
              require("diffview.actions").open_in_diffview()
            end,
            { desc = "Open commit vs its parent in diffview" },
          },
        },
      },
      hooks = {
        view_enter = function()
          vim.o.showtabline = 0
          setWheelMaps()
        end,
        view_leave = function()
          vim.o.showtabline = 1
          delWheelMaps()
        end,
      },
    },
    keys = {
      {
        "<leader>gd",
        function()
          -- Clean tree has nothing to show, so review the last commit instead
          local closing = require("diffview.lib").get_current_view() ~= nil
          local clean = not closing and vim.fn.system { "git", "status", "--porcelain" } == ""
          vim.cmd(clean and "DiffviewToggle HEAD~1..HEAD" or "DiffviewToggle")
          -- If we want to not show tabs we can do something like this instead.
          -- if next(require("diffview.lib").views) == nil then
          --   vim.cmd("DiffviewOpen")
          -- else
          --   vim.cmd("DiffviewClose")
          -- end
        end,
        desc = "Diffview",
      },
      {
        "<leader>gD",
        function()
          local base = baseBranch()
          if not base then
            vim.notify("Base branch not found", vim.log.levels.WARN)
            return
          end
          -- Diff against the fork point, so commits landed on base later don't show up
          local mergeBase = vim.fn.systemlist({ "git", "merge-base", base, "HEAD" })[1]
          vim.cmd("DiffviewOpen " .. mergeBase)
        end,
        desc = "Diff against base branch",
      },
      {
        "<leader>gm",
        function()
          -- Try main first, fall back to master
          local result = vim.fn.systemlist { "git", "rev-parse", "--verify", "main" }
          local ok = vim.v.shell_error == 0 and result[1] ~= nil and result[1] ~= ""
          local branch = ok and "main" or "master"
          vim.cmd("DiffviewOpen " .. branch)
        end,
        desc = "Diff against main/master",
      },
      {
        "<leader>gb",
        "<cmd>.DiffviewFileHistory --follow<CR>",
        mode = { "n" },
        desc = "Blame line",
      },
      {
        "<leader>gb",
        "<Esc><cmd>'<,'>DiffviewFileHistory --follow<CR>",
        mode = { "x" },
        desc = "Blame Selection",
      },
      {
        "<leader>gf",
        "<cmd>DiffviewFileHistory %<cr>",
        desc = "File history",
      },
      {
        "<leader>gl",
        "<cmd>DiffviewFileHistory<cr>",
        desc = "Git Log",
      },
    },
  },
  -- diffview binds fold keys in diff buffers with desc "diffview_ignore"
  -- (its help panel hides them); hide them from which-key too.
  {
    "folke/which-key.nvim",
    opts = function(_, opts)
      local filter = opts.filter
      opts.filter = function(mapping)
        return mapping.desc ~= "diffview_ignore" and (not filter or filter(mapping))
      end
    end,
  },
}
