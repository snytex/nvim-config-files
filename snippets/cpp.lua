-- Copy / move special members, named after the enclosing class or struct.
--
--   cpmv    copy + move          cpmvd    copy + move, = default
--   cponly  copy only            cponlyd  copy only, = default
--   mvonly  move only            mvonlyd  move only, = default
--   nocpmv  neither (all four = delete)
--
-- Move operations are always noexcept. "Copy only" just leaves the moves
-- undeclared, so rvalues fall back to the copy instead of hitting a deleted move.

local ls = require("luasnip")
local s = ls.snippet
local sn = ls.snippet_node
local t = ls.text_node
local i = ls.insert_node
local d = ls.dynamic_node
local fmt = require("luasnip.extras.fmt").fmt
local rep = require("luasnip.extras").rep

local class_types = { class_specifier = true, struct_specifier = true, union_specifier = true }

-- Name of the innermost class/struct/union around the cursor, without template
-- arguments or qualifiers (the injected class name is valid everywhere inside)
local function enclosing_class_name()
	local ok, parser = pcall(vim.treesitter.get_parser, 0)
	if not ok or not parser then
		return nil
	end
	parser:parse(true)

	local row, col = unpack(vim.api.nvim_win_get_cursor(0))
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
	return nil
end

-- Class name as plain text, or an editable placeholder outside of a class.
-- Looked up in resolveExpandParams (below), while the cursor is still on the
-- trigger: by the time this node is built LuaSnip has already moved it.
local function class_name()
	return d(1, function(_, parent)
		local name = parent.snippet.captures[1]
		if name then
			return sn(nil, t(name))
		end
		return sn(nil, i(1, "Name"))
	end)
end

local function capture_class_name()
	return { captures = { enclosing_class_name() } }
end

local copy_body = [[
{N}(const {N}& other) {{
	{}
}}

{N}& operator=(const {N}& other) {{
	if (this != &other) {{
		{}
	}}
	return *this;
}}]]

local move_body = [[
{N}({N}&& other) noexcept {{
	{}
}}

{N}& operator=({N}&& other) noexcept {{
	if (this != &other) {{
		{}
	}}
	return *this;
}}]]

-- Declarations are left unaligned: clang-format lines up the `=` columns
local copy_default = [[
{N}(const {N}&) = default;
{N}& operator=(const {N}&) = default;]]

local move_default = [[
{N}({N}&&) noexcept = default;
{N}& operator=({N}&&) noexcept = default;]]

local copy_delete = [[
{N}(const {N}&) = delete;
{N}& operator=(const {N}&) = delete;]]

local move_delete = [[
{N}({N}&&) noexcept = delete;
{N}& operator=({N}&&) noexcept = delete;]]

-- Builds a snippet from templates where {N} is the class name and each {} is
-- the next jump target. One-line declarations stay in one block so they align.
local function special_members(trig, desc, sep, ...)
	local body = table.concat({ ... }, sep)
	local nodes = { N = class_name() }
	for _ in body:gmatch("{}") do
		nodes[#nodes + 1] = i(#nodes + 2)
	end
	return s(
		{ trig = trig, desc = desc, resolveExpandParams = capture_class_name },
		fmt(body, nodes, { repeat_duplicates = true })
	)
end

return {
	special_members("cpmv", "Copy + move constructors and assignments", "\n\n", copy_body, move_body),
	special_members("cpmvd", "Defaulted copy + move", "\n", copy_default, move_default),
	special_members("cponly", "Copy constructor and assignment (moves fall back to copy)", "", copy_body),
	special_members("cponlyd", "Defaulted copy (moves fall back to copy)", "", copy_default),
	special_members("mvonly", "Move constructor and assignment, copy deleted", "\n\n", copy_delete, move_body),
	special_members("mvonlyd", "Defaulted move, deleted copy", "\n", copy_delete, move_default),
	special_members("nocpmv", "Non-copyable, non-movable", "\n", copy_delete, move_delete),
}
