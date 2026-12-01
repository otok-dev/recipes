-- Qt SVG's CMake build against qtbase's tree (found by CMAKE_PREFIX_PATH, which holds the prefixes of the dependencies),
-- without examples, tests or an SBOM, with otok's zlib (static, inside libQt6Svg). What it installs is the tree of its
-- own files beside qtbase's:
-- lib/libQt6Svg*.so*, lib/cmake/Qt6Svg*, include/QtSvg*, plugins/imageformats/libqsvg.so,
-- plugins/iconengines/libqsvgicon.so, mkspecs/modules/, metatypes/, modules/.

-- CMake writes paths with /
local function cmake_path(p) return (p:gsub("\\", "/")) end

-- zlib as an imported target of every configuration of the slice, under the name of the target Qt SVG links
-- (WrapZLIB::WrapZLIB, which it looks for when it does not exist): through zlib's CMake files or CMake's FindZLIB every
-- configuration would link the release library of CMAKE_PREFIX_PATH
local function dependency_targets(slice, deps)
    local z = deps.zlib
    local text = { "# The libraries of otok's recipes Qt SVG links (written by the recipe's build.lua)",
        "add_library(otok_z STATIC IMPORTED GLOBAL)" }
    local imported = {}
    for _, c in ipairs(slice.configurations) do
        local file = (z.configurations and z.configurations[c] or z).libraries.z
        assert(type(file) == "string", "zlib is not static: " .. tostring(file))
        imported[#imported + 1] = c:upper()
        text[#text + 1] = "set_property(TARGET otok_z PROPERTY IMPORTED_LOCATION_" .. c:upper() .. " \"" .. cmake_path(file) .. "\")"
    end
    text[#text + 1] = "set_property(TARGET otok_z PROPERTY IMPORTED_CONFIGURATIONS " .. table.concat(imported, ";") .. ")"
    text[#text + 1] = "set_property(TARGET otok_z PROPERTY INTERFACE_INCLUDE_DIRECTORIES \"" .. cmake_path(z.include) .. "\")"
    text[#text + 1] = "add_library(WrapZLIB::WrapZLIB INTERFACE IMPORTED GLOBAL)"
    text[#text + 1] = "set_property(TARGET WrapZLIB::WrapZLIB PROPERTY INTERFACE_LINK_LIBRARIES otok_z)"
    return table.concat(text, "\n") .. "\n"
end

function build(slice, options, deps)
    local includes = slice.build .. "/otok-dependencies.cmake"
    otok.write(includes, dependency_targets(slice, deps))
    -- Qt's targets name the system libraries of Qt Gui's interface (libGL, libxkbcommon, xcb, ...), and clang's default
    -- link records every one of them as needed, though Qt SVG uses none; the tree would then load what the check does
    -- not know. --as-needed records only what the library uses, as GCC's default does.
    local as_needed = "-Wl,--as-needed"
    otok.cmake{ defines = {
        CMAKE_PROJECT_TOP_LEVEL_INCLUDES = cmake_path(includes),
        QT_BUILD_EXAMPLES = false, QT_BUILD_TESTS = false, QT_BUILD_BENCHMARKS = false, QT_GENERATE_SBOM = false,
        CMAKE_SHARED_LINKER_FLAGS = as_needed, CMAKE_MODULE_LINKER_FLAGS = as_needed, CMAKE_EXE_LINKER_FLAGS = as_needed,
    } }
    return { tree = slice.prefix }
end
