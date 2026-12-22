-- Capstone's CMake project, the library only (no cstool, no tests), with the processors of the option `architectures`.
-- What it installs: libcapstone.a, or libcapstone.so with its links.
function build(slice, options, deps)
    local static = slice.linkage == "static"
    local defines = {
        BUILD_STATIC_LIBS = static, BUILD_SHARED_LIBS = not static, CAPSTONE_INSTALL = true, CAPSTONE_BUILD_CSTOOL = false,
        CAPSTONE_BUILD_TESTS = false, CAPSTONE_ARCHITECTURE_DEFAULT = false, CMAKE_INSTALL_LIBDIR = "lib",
        CMAKE_POSITION_INDEPENDENT_CODE = true,  -- a static Capstone goes into shared libraries too
    }
    for _, arch in ipairs(options.architectures) do defines["CAPSTONE_" .. arch:upper() .. "_SUPPORT"] = true end
    otok.cmake{ defines = defines }
    local p = slice.prefix
    return { libraries = { capstone = otok.glob(static and "lib/libcapstone.a" or "lib/libcapstone.so", p)[1] },
             headers = p .. "/include" }
end
