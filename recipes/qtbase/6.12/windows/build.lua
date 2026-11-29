-- Qt's CMake build of qtbase, without D-Bus, examples, tests, benchmarks or an SBOM, with otok's zlib, libpng, libjpeg,
-- FreeType, HarfBuzz and PCRE2 (static, inside Qt's DLLs) instead of the bundled ones, and Brotli and zstd (HTTP's
-- content encodings, rcc's compression). In a slice of both configurations
-- it is Qt's -debug-and-release: one build of Ninja Multi-Config, the debug libraries with the suffix d, the tools built
-- once, in release. What it installs is the tree: bin/ (the DLLs, qmake, qtpaths, windeployqt and the like), lib/ (import
-- libraries, lib/cmake/Qt6*), include/, plugins/, mkspecs/, metatypes/, modules/ and libexec/ (moc, rcc, uic).

-- CMake writes paths with /
local function cmake_path(p) return (p:gsub("\\", "/")) end

-- The libraries of otok Qt links, as imported targets of every configuration of the slice, under the names of the
-- targets Qt's FindWrapSystem<Name> modules make: each of them returns at once when its target exists. Through the
-- dependencies' own CMake files or CMake's find modules every configuration would link the release libraries of the
-- prefixes of CMAKE_PREFIX_PATH, which a debug DLL cannot (C++ code of another CRT: LNK2038).
local function dependency_targets(slice, deps)
    local configurations = {}
    for _, c in ipairs(slice.configurations) do configurations[#configurations + 1] = c end
    local text = { "# The libraries of otok's recipes Qt links (written by the recipe's build.lua)" }
    local function line(s) text[#text + 1] = s end
    -- dep: the library of deps; library: the name of its library; wrap: the target of Qt; links: the targets it needs
    local function target(dep, library, wrap, links)
        local d = deps[dep]
        local name = "otok_" .. library:gsub("[^%w]", "_")
        line("add_library(" .. name .. " STATIC IMPORTED GLOBAL)")
        local imported = {}
        for _, c in ipairs(configurations) do
            local of = d.configurations and d.configurations[c] or d
            local file = of.libraries[library]
            assert(type(file) == "string", dep .. " is not static: " .. tostring(file))
            imported[#imported + 1] = c:upper()
            line("set_property(TARGET " .. name .. " PROPERTY IMPORTED_LOCATION_" .. c:upper() .. " \"" .. cmake_path(file) .. "\")")
        end
        line("set_property(TARGET " .. name .. " PROPERTY IMPORTED_CONFIGURATIONS " .. table.concat(imported, ";") .. ")")
        line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_INCLUDE_DIRECTORIES \"" .. cmake_path(d.include) .. "\")")
        if #d.defines > 0 then
            line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_COMPILE_DEFINITIONS \"" .. table.concat(d.defines, ";") .. "\")")
        end
        if links then line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_LINK_LIBRARIES " .. links .. ")") end
        if wrap then
            line("add_library(" .. wrap .. " INTERFACE IMPORTED GLOBAL)")
            line("set_property(TARGET " .. wrap .. " PROPERTY INTERFACE_LINK_LIBRARIES " .. name .. ")")
        end
    end
    target("zlib", "z", "WrapSystemZLIB::WrapSystemZLIB")
    target("libpng", "png16", "WrapSystemPNG::WrapSystemPNG", "otok_z")
    target("libjpeg-turbo", "jpeg", "WrapSystemJpeg::WrapSystemJpeg")
    -- the condition of the feature system-jpeg is JPEG_FOUND, the variable of CMake's FindJPEG
    line("set(JPEG_FOUND TRUE)")
    target("freetype", "freetype", "WrapSystemFreetype::WrapSystemFreetype")
    target("harfbuzz", "harfbuzz", "WrapSystemHarfbuzz::WrapSystemHarfbuzz")
    target("pcre2", "pcre2-16", "WrapSystemPCRE2::WrapSystemPCRE2")
    target("brotli", "brotlicommon", "WrapBrotli::WrapBrotliCommon")
    target("brotli", "brotlidec", "WrapBrotli::WrapBrotliDec", "otok_brotlicommon")
    target("zstd", "zstd", "WrapZSTD::WrapZSTD")
    -- FindWrapZSTD keeps a WrapZSTD::WrapZSTD it finds, after it has looked for zstd's own package (not wanted: the
    -- release libraries) and for the library (found here, given)
    line("set(CMAKE_DISABLE_FIND_PACKAGE_zstd TRUE)")
    line("set(WrapZSTD_VERSION \"" .. deps.zstd.version .. "\")")
    line("set(ZSTD_INCLUDE_DIRS \"" .. cmake_path(deps.zstd.include) .. "\" CACHE PATH \"\")")
    line("set(ZSTD_LIBRARY_RELEASE \"" .. cmake_path(deps.zstd.libraries.zstd) .. "\" CACHE FILEPATH \"\")")
    -- the Vulkan headers, which Qt only includes (it loads the Vulkan library at run time), as FindWrapVulkanHeaders
    -- makes their target
    line("add_library(WrapVulkanHeaders::WrapVulkanHeaders INTERFACE IMPORTED GLOBAL)")
    line("set_target_properties(WrapVulkanHeaders::WrapVulkanHeaders PROPERTIES INTERFACE_INCLUDE_DIRECTORIES \"" ..
        cmake_path(deps["vulkan-headers"].include) .. "\" _qt_is_nolink_target TRUE _qt_skip_include_dir_for_pri TRUE)")
    return table.concat(text, "\n") .. "\n"
end

-- QtBuildInternalsExtra.cmake, read when Qt's other modules are built against this one, names the prefix of the build
-- and the source tree, both gone once the tree is moved: the prefix where the tree is now, and no source tree
local function fix_build_internals(p)
    local file = p .. "/lib/cmake/Qt6BuildInternals/QtBuildInternalsExtra.cmake"
    local text, n1 = otok.read(file):gsub('set%(qtbi_orig_prefix "[^"]*"%)',
        'set(qtbi_orig_prefix "${QT_BUILD_INTERNALS_RELOCATABLE_INSTALL_PREFIX}")')
    local n2
    text, n2 = text:gsub('set%(QT_SOURCE_TREE "[^"]*"', 'set(QT_SOURCE_TREE ""')
    assert(n1 == 1 and n2 == 1, "QtBuildInternalsExtra.cmake no longer sets qtbi_orig_prefix and QT_SOURCE_TREE")
    otok.write(file, text)
end

-- replaces what pattern finds in a file of the tree, which must find it count times (all when count is nil)
local function edit(p, path, pattern, replacement, count)
    local file = p .. "/" .. path
    local text, n = otok.read(file):gsub(pattern, replacement)
    assert(n > 0 and (count == nil or n == count), path .. ": '" .. pattern .. "' found " .. n .. " times")
    otok.write(file, text)
end

-- What else of the tree names the build's machine, gone once it is moved:
-- - qt-cmake*.bat run the CMake of the build: they take the one of the PATH, as they do when it is not there;
-- - qt.toolchain.cmake loads the toolchain file of the build after its own: there is none;
-- - the .pri files of qmake name otok's libraries in the cache, which are inside Qt's DLLs: qmake projects need none.
local function fix_machine_paths(p)
    for _, bat in ipairs({ "qt-cmake.bat", "qt-cmake-create.bat", "qt-cmake-private.bat" }) do
        edit(p, "bin/" .. bat, "\nset cmake_path=[^\r\n]*", "\nset cmake_path=cmake", 1)
    end
    edit(p, "lib/cmake/Qt6/qt.toolchain.cmake", 'set%(__qt_initially_configured_toolchain_file "[^"]*"%)',
        'set(__qt_initially_configured_toolchain_file "")')
    local pri = otok.glob("mkspecs/modules/*.pri", p)
    pri[#pri + 1] = p .. "/mkspecs/qmodule.pri"
    for _, file in ipairs(pri) do
        local text = otok.read(file)
        local fixed = text:gsub("(QMAKE_[%u]+_[%w_]+ =)[^\r\n]*%a:/[^\r\n]*", "%1")
        if fixed ~= text then otok.write(file, fixed) end
    end
end

function build(slice, options, deps)
    local includes = slice.build .. "/otok-dependencies.cmake"
    otok.write(includes, dependency_targets(slice, deps))
    otok.cmake{ defines = {
        CMAKE_PROJECT_TOP_LEVEL_INCLUDES = cmake_path(includes),
        QT_BUILD_EXAMPLES = false, QT_BUILD_TESTS = false, QT_BUILD_BENCHMARKS = false, QT_GENERATE_SBOM = false,
        FEATURE_dbus = false,
        FEATURE_system_zlib = true, FEATURE_system_png = true, FEATURE_system_jpeg = true,
        FEATURE_system_freetype = true, FEATURE_system_harfbuzz = true, FEATURE_system_pcre2 = true,
        FEATURE_brotli = true, FEATURE_zstd = true, FEATURE_vulkan = true,
    } }
    local p = slice.prefix
    fix_build_internals(p)
    fix_machine_paths(p)
    return { tree = p }
end
