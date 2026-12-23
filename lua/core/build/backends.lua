-- One function per kind of project. Each runs inside the build coroutine and returns
--   the program to start: { name, path, lang, env }, or nil when there is none
--   nil, output lines, directory they are relative to: when the build failed
local M = {}

-- The first one is created when none exists
local BUILD_DIRS = {
  Debug = { "build/debug", "build", "build-debug", "cmake-build-debug" },
  Release = { "build/release", "build", "build-release", "cmake-build-release" },
  RelWithDebInfo = { "build/relwithdebinfo", "build" },
  Sanitize = { "build/asan", "build-asan" },
}
local SANITIZE = "-fsanitize=address,undefined -fno-omit-frame-pointer"
-- Abort at the first problem, so the debugger stops right there. Leak checking is
-- off: it doesn't work under a debugger and mostly reports the graphics driver.
local SANITIZE_ENV = {
  ASAN_OPTIONS = "abort_on_error=1:detect_leaks=0",
  UBSAN_OPTIONS = "abort_on_error=1:halt_on_error=1:print_stacktrace=1",
}

M.errorformat = table.concat({
  "%DEntering directory '%f',%Dmake%.%#: Entering directory '%f',%Xmake%.%#: Leaving directory '%f'",
  "%EERROR: %f:%l: %m", -- glslangValidator
  "%Eerror: %m,%Eerror[%.%#]: %m,%Wwarning: %m,%C %#--> %f:%l:%c,%-C %#|%.%#,%-C%*\\d |%.%#", -- rustc, before the catch-all of the next one
  "%ECMake Error at %f:%l (%.%#):,%-C,%C  %m",
  "%f:%l:%c: fatal %trror: %m,%f:%l:%c: %trror: %m,%f:%l:%c: %tarning: %m,%f:%l:%c: %tote: %m",
  "%f:%l: %trror: %m", -- glslc
  "%E%*[^ ]ld: %f:%l:(%*[^)]): %m,%E%f:%l:(%*[^)]): %m", -- undefined references
  "%Eld.lld: error: %m,%C>>> referenced by %.%#(%f:%l)%.%#,%-C>>>%.%#",
  "%-G%.%#",
}, ",")

--- Status text and percentage from an output line
function M.progress(line)
  local done, total, what = line:match("^%[(%d+)/(%d+)%] .-([^/ ]+)$")
  if done then
    return what, math.floor(100 * done / total)
  end
  return line:match("^%s*Compiling (%S+)") or line:match("^%-%- (.*)")
end

local function exists(...)
  return vim.uv.fs_stat(vim.fs.joinpath(...)) ~= nil
end

function M.detect(file, ft)
  local found
  for dir in vim.fs.parents(file) do
    if dir == vim.env.HOME then
      break
    end
    local kind = exists(dir, "CMakeLists.txt") and "cmake"
      or exists(dir, "Cargo.toml") and "cargo"
      or exists(dir, "Makefile") and "make"
    -- A CMake subdirectory is built from the top of the project
    if kind and (not found or (kind == "cmake" and found.kind == "cmake")) then
      found = { kind = kind, root = dir, file = file, ft = ft }
    end
  end
  if not found and (ft == "c" or ft == "cpp" or ft == "rust") and not file:find("%.h%w*$") then
    found = { kind = "single", root = vim.fs.dirname(file), file = file, ft = ft }
  end
  return found
end

--- Build types to choose from: the presets when a CMake project has them
function M.configs(project)
  if project.kind == "make" then
    return { "Debug" } -- the Makefile has its own flags
  elseif
    project.kind == "cmake"
    and (exists(project.root, "CMakePresets.json") or exists(project.root, "CMakeUserPresets.json"))
  then
    local out = vim.system({ "cmake", "--list-presets" }, { cwd = project.root }):wait().stdout
    return vim.iter(out:gmatch('\n%s+"([^"]+)"')):totable(), true
  end
  return { "Debug", "Release", "RelWithDebInfo", project.kind ~= "cargo" and "Sanitize" or nil }
end

function M.config(project, settings)
  local names = M.configs(project)
  if vim.list_contains(names, settings.config) then
    return settings.config
  end
  return vim.iter(names):find(function(name)
    return name:lower():find("debug")
  end) or names[1]
end

--- Which program to start. Asks once when there are several, then remembers.
local function choose(ctx, programs)
  local names = vim.tbl_keys(programs)
  table.sort(names)
  if #names < 2 then
    return names[1] or ctx.notify("Built, but there is no program to start", "WARN")
  elseif not programs[ctx.settings.target] then
    ctx.settings.target = ctx.ask(names, "Program to start with F5")
    ctx.save()
  end
  return ctx.settings.target
end

-- CMake -----------------------------------------------------------------------

local function read_json(path)
  return vim.json.decode(vim.fn.readblob(path))
end

--- Build type of an already configured directory
local function configured_as(dir, root)
  local ok, cache = pcall(vim.fn.readblob, dir .. "/CMakeCache.txt")
  if ok and cache:find("CMAKE_HOME_DIRECTORY:INTERNAL=" .. root .. "\n", 1, true) then
    return cache:match("\nCMAKE_BUILD_TYPE:%u+=([^\n]*)") or ""
  end
end

--- { name = path } of the project's own executables, from CMake's file API.
--- nil until CMake has run with our query file in place.
local function cmake_programs(dir, root)
  local api = dir .. "/.cmake/api/v1/reply/"
  local index = vim.fn.glob(api .. "index-*.json", true, true)
  local reply = index[1] and vim.tbl_get(read_json(index[#index]), "reply", "client-nvim", "codemodel-v2", "jsonFile")
  if not reply then
    return
  end
  local programs = {}
  for _, ref in ipairs(read_json(api .. reply).configurations[1].targets) do
    local target = read_json(api .. ref.jsonFile)
    -- Sources of dependencies (_deps, system packages) are given as absolute paths
    if
      target.type == "EXECUTABLE"
      and target.artifacts
      and not vim.startswith(target.paths.source, "/")
      and not target.paths.source:find("_deps/")
    then
      programs[target.name] = vim.fs.joinpath(dir, target.artifacts[1].path)
    end
  end
  return programs
end

local function cmake_dir(root, config)
  for i, name in ipairs(BUILD_DIRS[config]) do
    local dir = vim.fs.joinpath(root, name)
    local built_as = configured_as(dir, root)
    -- A plain "build" only counts when it has this very build type: turning
    -- somebody's Release build into a Debug one would be a nasty surprise
    if built_as and (i == 1 or config == "Sanitize" or built_as == config) then
      return dir, built_as
    end
  end
  return vim.fs.joinpath(root, BUILD_DIRS[config][1])
end

--- clangd looks for compile_commands.json in every parent folder and in a "build"
--- folder there, so a link inside build/ is enough and the project stays clean.
local function link_compile_commands(root, dir)
  local link = root .. "/build/compile_commands.json"
  local target = vim.fs.relpath(root .. "/build", dir)
  if target and target ~= "." and not exists(link) and not exists(root, "compile_commands.json") then
    vim.uv.fs_unlink(link) -- may dangle
    vim.uv.fs_symlink(target .. "/compile_commands.json", link)
  end
end

function M.cmake(project, ctx)
  local root, config = project.root, ctx.config
  local _, is_preset = M.configs(project)
  local dir, built_as, configure
  if is_preset then
    dir = vim.tbl_get(ctx.settings, "preset_dirs", config)
    built_as = dir and configured_as(dir, root)
    configure = { "cmake", "--preset", config }
  else
    local build_type = config == "Sanitize" and "Debug" or config
    dir, built_as = cmake_dir(root, config)
    configure = { "cmake", "-S", root, "-B", dir, "-DCMAKE_BUILD_TYPE=" .. build_type }
    if not built_as and vim.fn.executable("ninja") == 1 then
      vim.list_extend(configure, { "-G", "Ninja" })
    end
    if config == "Sanitize" then
      vim.list_extend(configure, { "-DCMAKE_C_FLAGS=" .. SANITIZE, "-DCMAKE_CXX_FLAGS=" .. SANITIZE })
    end
    if built_as and built_as ~= build_type then
      ctx.notify(
        ('%s had the build type "%s", switched it to %s'):format(vim.fs.relpath(root, dir), built_as, build_type)
      )
      built_as = nil
    end
  end

  if ctx.reconfigure or not built_as or not cmake_programs(dir, root) then
    table.insert(configure, "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON")
    -- CMake lists its targets when it finds a query file in the build directory.
    -- Only configuring tells which directory a preset uses, so that needs two rounds.
    repeat
      local known = dir
      if known then
        vim.fn.mkdir(dir .. "/.cmake/api/v1/query/client-nvim/codemodel-v2", "p")
      end
      local code, lines = ctx.sh(configure, root)
      if code ~= 0 then
        return nil, lines, root
      end
      dir = dir or table.concat(lines, "\n"):match("written to: ([^\n]+)")
    until known
    if is_preset then
      ctx.settings.preset_dirs = vim.tbl_extend("force", ctx.settings.preset_dirs or {}, { [config] = dir })
      ctx.save()
    end
    link_compile_commands(root, dir)
  end

  local build = { "cmake", "--build", dir, "--parallel" }
  local name = ctx.need_program and choose(ctx, cmake_programs(dir, root))
  if name then
    vim.list_extend(build, { "--target", name })
  elseif ctx.need_program then
    return
  end
  local code, lines = ctx.sh(build, dir)
  if code ~= 0 then
    return nil, lines, dir
  end
  local env = config == "Sanitize" and SANITIZE_ENV or nil
  return name and { name = name, path = cmake_programs(dir, root)[name], lang = "cpp", env = env }
end

-- Everything else -------------------------------------------------------------

function M.cargo(project, ctx)
  local cmd = { "cargo", "build", "--message-format=json-render-diagnostics" }
  if ctx.config ~= "Debug" then
    table.insert(cmd, "--release")
  end
  if ctx.config == "RelWithDebInfo" then
    vim.list_extend(cmd, { "--config", "profile.release.debug=true" })
  end
  local code, lines = ctx.sh(cmd, project.root)
  if code ~= 0 then
    local _, manifest = ctx.sh({ "cargo", "locate-project", "--workspace", "--message-format=plain" }, project.root)
    lines = vim.tbl_filter(function(line)
      return line:sub(1, 1) ~= "{"
    end, lines)
    return nil, lines, vim.fs.dirname(manifest[1] or project.root .. "/Cargo.toml")
  end
  local programs = {}
  for _, line in ipairs(lines) do
    if line:find('"executable":"', 1, true) then
      local artifact = vim.json.decode(line)
      programs[artifact.target.name] = artifact.executable
    end
  end
  local name = ctx.need_program and choose(ctx, programs)
  return name and { name = name, path = programs[name], lang = "rust" }
end

function M.make(project, ctx)
  local code, lines = ctx.sh({ "make", "-w", "-j" .. vim.uv.available_parallelism() }, project.root)
  if code ~= 0 then
    return nil, lines, project.root
  end
  -- A Makefile doesn't say what it produces, so look for programs in the folder
  local programs = {}
  for path, type in vim.fs.dir(project.root, { depth = 4 }) do
    local full = vim.fs.joinpath(project.root, path)
    if type == "file" and not path:find("%.s?o[.%d]*$") and vim.uv.fs_access(full, "X") then
      programs[path] = vim.fn.readblob(full, 0, 4) == "\127ELF" and full or nil
    end
  end
  local name = ctx.need_program and choose(ctx, programs)
  if name and not vim.system({ "readelf", "-S", programs[name] }):wait().stdout:find(".debug_info", 1, true) then
    ctx.notify("No debug info, so breakpoints won't work: add -g to the compiler flags in the Makefile", "WARN")
  end
  return name and { name = name, path = programs[name], lang = "cpp" }
end

--- A loose .c, .cpp or .rs file. The program goes to the cache, not next to it.
function M.single(project, ctx)
  local file, ft, config = project.file, project.ft, ctx.config
  local name = vim.fs.basename(file):gsub("%.%w+$", "")
  local out = ("%s/build/%s-%s"):format(vim.fn.stdpath("cache"), name, vim.fn.sha256(file .. config):sub(1, 8))
  vim.fn.mkdir(vim.fs.dirname(out), "p")
  local optimised = config:find("Rel") ~= nil

  local cmd
  if ft == "rust" then
    cmd = { "rustc", "--edition=2024", "-g", "-Copt-level=" .. (optimised and 3 or 0), "-o", out, file }
  else
    cmd = ft == "c" and { "gcc", "-std=c23" } or { "g++", "-std=c++23" }
    vim.list_extend(cmd, { "-g", optimised and "-O2" or "-O0", "-Wall", "-Wextra" })
    vim.list_extend(cmd, config == "Sanitize" and vim.split(SANITIZE, " ") or {})
    -- clangd takes the flags of loose files from here too
    local flags = vim.fs.find("compile_flags.txt", { path = project.root, upward = true, stop = vim.env.HOME })[1]
    vim.list_extend(cmd, flags and vim.fn.readfile(flags) or {})
    vim.list_extend(cmd, { file, "-o", out, "-lm" })
  end
  local code, lines = ctx.sh(cmd, project.root)
  if code ~= 0 then
    return nil, lines, project.root
  end
  local env = config == "Sanitize" and ft ~= "rust" and SANITIZE_ENV or nil
  return { name = name, path = out, lang = ft == "rust" and "rust" or "cpp", env = env }
end

return M
