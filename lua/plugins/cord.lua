-- Discord presence. The toggle is remembered, and while it is off cord isn't
-- even loaded, so no server process runs either.
local state_file = vim.fn.stdpath("data") .. "/cord_rpc_disabled"

local function is_disabled()
  return vim.uv.fs_stat(state_file) ~= nil
end

local function toggle()
  local disable = not is_disabled()
  if disable then
    vim.fn.writefile({}, state_file)
  else
    vim.fn.delete(state_file)
  end

  local command = require("cord.api.command")
  if disable then
    command.hide_presence()
  else
    command.show_presence()
  end
  vim.notify("Discord RPC " .. (disable and "disabled" or "enabled"))
end

return {
  "vyfor/cord.nvim",
  build = ":Cord update",
  event = not is_disabled() and "VeryLazy" or nil,
  cmd = "Cord",
  keys = { { "<leader>ud", toggle, desc = "Discord presence on / off" } },
  init = function()
    vim.api.nvim_create_user_command("ToggleRPC", toggle, { desc = "Toggle Discord RPC" })
  end,
  opts = {
    hooks = {
      -- Turned off before Discord had answered
      ready = function(manager)
        if is_disabled() then
          manager:hide()
        end
      end,
    },
  },
}
