-- toml++: its headers (include/toml++), or with the option `compiled` the library of src/toml.cpp through the
-- recipe's CMakeLists.txt. The headers of a compiled toml++ state TOML_HEADER_ONLY 0 (and TOML_SHARED_LIB 1 for a
-- shared library) themselves, in toml++/impl/preprocessor.hpp, so that every consumer compiles with the configuration
-- the library was built with, also C++ on Apple, which the defines of a product do not reach without modules.
-- visionOS: the SDKs of visionOS (the simulator's 27.2 at least) mark libc++'s floating-point std::from_chars unavailable,
-- while toml++ takes it from the deployment target's flags, so those headers use strtod instead (TOML_FLOAT_CHARCONV 0,
-- the same values and text). The headers state it for every consumer, header-only ones included.
local no_float_charconv = { xros = true, xrossim = true }

-- writes the definitions into the headers of the slice, after their #pragma once
local function patch_header(p, text_to_add)
    local header = p .. "/include/toml++/impl/preprocessor.hpp"
    local text, n = otok.read(header):gsub("#pragma once\r?\n", "#pragma once\n\n" .. text_to_add, 1)
    if n ~= 1 then error("no #pragma once in " .. header) end
    otok.write(header, text)
end

function build(slice, options, deps)
    local p = slice.prefix
    local config = ""
    if no_float_charconv[slice.platform] then
        config = "// otok: visionOS has no floating-point std::from_chars\n"
            .. "#ifndef TOML_FLOAT_CHARCONV\n#define TOML_FLOAT_CHARCONV 0\n#endif\n"
    end
    if not options.compiled then
        otok.copy(slice.source .. "/include/toml++", p .. "/include/toml++")
        if config ~= "" then patch_header(p, config) end
        return { libraries = {}, headers = p .. "/include" }
    end
    otok.copy(slice.recipe .. "/CMakeLists.txt", slice.source .. "/CMakeLists.txt")
    otok.cmake{ defines = { TOMLPP_VERSION = slice.version } }
    config = "// otok: toml++ compiled as a library\n#ifndef TOML_HEADER_ONLY\n#define TOML_HEADER_ONLY 0\n#endif\n" .. config
    if slice.linkage == "dynamic" then config = config .. "#ifndef TOML_SHARED_LIB\n#define TOML_SHARED_LIB 1\n#endif\n" end
    patch_header(p, config)
    return { libraries = { tomlplusplus = p .. "/lib/libtomlplusplus.a" }, headers = p .. "/include" }
end
