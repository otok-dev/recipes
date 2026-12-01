-- toml++: its headers (include/toml++), or with the option `compiled` the library of src/toml.cpp through the
-- recipe's CMakeLists.txt. The headers of a compiled toml++ state TOML_HEADER_ONLY 0 (and TOML_SHARED_LIB 1 for a
-- shared library) themselves, in toml++/impl/preprocessor.hpp, so that every consumer compiles with the configuration
-- the library was built with, also C++ on Apple, which the defines of a product do not reach without modules.
-- visionOS: its SDKs mark libc++'s floating-point std::from_chars unavailable, while toml++ takes it from the
-- deployment target's flags. The guard below selects strtod there (TOML_FLOAT_CHARCONV 0, the same values and text).
-- The guard is the same text in every slice, because the headers of a product must be identical across its slices.

-- written after the #pragma once of preprocessor.hpp, so that the library's own compilation (src/toml.cpp, built
-- from the source tree) and the installed headers both carry it
local visionos_guard = "// otok: visionOS has no floating-point std::from_chars; toml++ then parses doubles with strtod\n"
    .. "#if defined(__APPLE__)\n"
    .. "#include <TargetConditionals.h>\n"
    .. "#if TARGET_OS_VISION && !defined(TOML_FLOAT_CHARCONV)\n"
    .. "#define TOML_FLOAT_CHARCONV 0\n"
    .. "#endif\n"
    .. "#endif\n"

-- writes text_to_add into the header of the tree at root, after its #pragma once; does nothing if it is there already
local function patch_header(root, text_to_add)
    local header = root .. "/include/toml++/impl/preprocessor.hpp"
    local text = otok.read(header)
    if text:find(text_to_add, 1, true) then return end
    local patched, n = text:gsub("#pragma once\r?\n", "#pragma once\n\n" .. text_to_add, 1)
    if n ~= 1 then error("no #pragma once in " .. header) end
    otok.write(header, patched)
end

function build(slice, options, deps)
    local p = slice.prefix
    patch_header(slice.source, visionos_guard)
    if not options.compiled then
        otok.copy(slice.source .. "/include/toml++", p .. "/include/toml++")
        return { libraries = {}, headers = p .. "/include" }
    end
    otok.copy(slice.recipe .. "/CMakeLists.txt", slice.source .. "/CMakeLists.txt")
    otok.cmake{ defines = { TOMLPP_VERSION = slice.version } }
    local config = "// otok: toml++ compiled as a library\n#ifndef TOML_HEADER_ONLY\n#define TOML_HEADER_ONLY 0\n#endif\n"
    if slice.linkage == "dynamic" then config = config .. "#ifndef TOML_SHARED_LIB\n#define TOML_SHARED_LIB 1\n#endif\n" end
    patch_header(p, config)
    return { libraries = { tomlplusplus = p .. "/lib/libtomlplusplus.a" }, headers = p .. "/include" }
end