-- clang-format's C# lexer predates C# 11 raw strings: it reads `"""` as an empty
-- string plus a stray quote and tears the text behind it apart. It does leave
-- @"verbatim" strings alone, so raw ones go through it dressed up as those:
-- @"<mark>...", with every quote inside swapped for a character that never
-- occurs in source code. Undoing that gives back the literal byte for byte.

local M = {}

local MARK, QUOTE = "\1", "\2"

-- Where the string whose opening quote is at `from` ends, and whether it is a
-- raw one. Nil if a raw string is never closed.
local function string_end(text, from, prefix)
  local quotes = text:match('^"+', from)
  if prefix:find("@", 1, true) then
    -- Verbatim: only a doubled quote doesn't end it
    local pos = from + 1
    while true do
      local _, run_end, run = text:find('("+)', pos)
      if not run or #run % 2 == 1 then
        return run_end or #text, false
      end
      pos = run_end + 1
    end
  elseif #quotes >= 3 then
    local close = text:find(quotes, from + #quotes, true)
    return close and select(2, text:find('^"+', close)), true
  elseif #quotes == 2 then
    return from + 1, false
  end
  local pos = from + 1
  while true do
    local at = text:find('[\\"\n]', pos)
    if not at or text:sub(at, at) ~= "\\" then
      return at or #text, false
    end
    pos = at + 2
  end
end

---@param text string
---@return string? hidden nil if a raw string isn't closed yet
function M.hide(text)
  if not text:find('"""', 1, true) then
    return text
  elseif text:find("[" .. MARK .. QUOTE .. "]") then
    return nil
  end

  local out, copied, pos = {}, 0, 1
  while true do
    local at = text:find("[\"'/]", pos)
    if not at then
      break
    end
    local char, following = text:sub(at, at), text:sub(at + 1, at + 1)
    pos = at + 1
    if char == "/" and following == "/" then
      pos = text:find("\n", at, true) or #text + 1
    elseif char == "/" and following == "*" then
      pos = (select(2, text:find("*/", at + 2, true)) or #text) + 1
    elseif char == "'" then
      local literal = text:match("^'\\.[^'\n]*'", at) or text:match("^'[^\\'\n][\128-\191]*'", at)
      pos = at + (literal and #literal or 1)
    elseif char == '"' then
      local prefix = text:sub(math.max(1, at - 10), at - 1):match("[$@]*$")
      local to, is_raw = string_end(text, at, prefix)
      if not to then
        return nil
      elseif is_raw then
        local from = at - #prefix
        out[#out + 1] = text:sub(copied + 1, from - 1)
        out[#out + 1] = '@"' .. MARK .. text:sub(from, to):gsub('"', QUOTE) .. '"'
        copied = to
      end
      pos = to + 1
    end
  end
  out[#out + 1] = text:sub(copied + 1)
  return table.concat(out)
end

---@param text string
---@return string
function M.show(text)
  return (text:gsub('@"' .. MARK .. '([^"]*)"', function(literal)
    return (literal:gsub(QUOTE, '"'))
  end))
end

return M
