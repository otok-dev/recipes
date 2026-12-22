-- Capstone's CMake project, the library only (no cstool, no tests), with the processors of the option `architectures`.
-- What it installs: capstone.lib, with capstone.dll when dynamic. The headers declare no dllimport and need no define:
-- Capstone exports functions only.
function build(slice, options, deps)
    local static = slice.linkage == "static"
    local defines = {
        BUILD_STATIC_LIBS = static, BUILD_SHARED_LIBS = not static, CAPSTONE_INSTALL = true, CAPSTONE_BUILD_CSTOOL = false,
        CAPSTONE_BUILD_TESTS = false, CAPSTONE_ARCHITECTURE_DEFAULT = false, CMAKE_INSTALL_LIBDIR = "lib",
        BUILD_STATIC_RUNTIME = false,  -- its default for a DLL is the static CRT, whatever the project's
    }
    for _, arch in ipairs(options.architectures) do defines["CAPSTONE_" .. arch:upper() .. "_SUPPORT"] = true end
    otok.cmake{ defines = defines }
    local p = slice.prefix
    if static then return { libraries = { capstone = otok.glob("lib/capstone.lib", p)[1] }, headers = p .. "/include" } end
    return { libraries = { capstone = { link = otok.glob("lib/capstone.lib", p)[1], runtime = otok.glob("bin/capstone.dll", p)[1] } },
             headers = p .. "/include" }
end
