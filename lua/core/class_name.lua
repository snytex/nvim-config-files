-- ${CLASS_NAME} for snippets: the class, struct or union around the cursor.
local M = {}

local class_types = { class_specifier = true, struct_specifier = true, union_specifier = true }

-- Without template arguments or qualifiers: the injected class name is valid
-- everywhere inside the class.
local function enclosing_class()
  local ok, parser = pcall(vim.treesitter.get_parser, 0)
  if not ok or not parser then
    return nil
  end
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  parser:parse({ row - 1, row })

  local node = vim.treesitter.get_node({ pos = { row - 1, math.max(col - 1, 0) }, ignore_injections = true })
  while node do
    if class_types[node:type()] then
      local name = node:field("name")[1]
      while name and (name:type() == "template_type" or name:type() == "qualified_identifier") do
        name = name:field("name")[1]
      end
      if name then
        return vim.treesitter.get_node_text(name, 0)
      end
    end
    node = node:parent()
  end
end

-- Outside of a class the name becomes the first placeholder instead.
function M.fill(body)
  if not body:find("${CLASS_NAME}", 1, true) then
    return body
  end
  local name = enclosing_class()
  if name then
    return (body:gsub("%${CLASS_NAME}", name))
  end
  return (body:gsub("%${CLASS_NAME}", "${1:Name}", 1):gsub("%${CLASS_NAME}", "$1"))
end

return M
