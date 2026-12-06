-- Qt's CMake build of qtbase, without examples, tests, benchmarks or an SBOM, with otok's zlib, libpng, libjpeg, HarfBuzz,
-- PCRE2 and OpenSSL (static, inside Qt's libraries) instead of the bundled ones, Brotli and zstd (HTTP's content
-- encodings, rcc's compression) and, as the option icu asks, ICU; the system's FreeType and fontconfig, xcb, OpenGL,
-- AT-SPI, CUPS and libSM, and libdbus loaded at run time. What it installs is the tree: bin/ (qmake, qtpaths, qt-cmake
-- and the like), lib/ (the shared objects, lib/cmake/Qt6*), include/, plugins/, mkspecs/, metatypes/, modules/ and
-- libexec/ (moc, rcc, uic).

-- The libraries of otok Qt links, as imported targets of the slice's configuration, under the names of the targets
-- Qt's FindWrapSystem<Name> modules make: each of them returns at once when its target exists, and neither the
-- dependencies' own CMake files nor pkg-config are asked.
local function dependency_targets(slice, deps)
    local text = { "# The libraries of otok's recipes Qt links (written by the recipe's build.lua)" }
    local function line(s) text[#text + 1] = s end
    -- dep: the library of deps; library: the name of its library; wrap: the target of Qt; links: the targets it needs
    local function target(dep, library, wrap, links)
        local d = deps[dep]
        local name = "otok_" .. library:gsub("[^%w]", "_")
        line("add_library(" .. name .. " STATIC IMPORTED GLOBAL)")
        local imported = {}
        for _, c in ipairs(slice.configurations) do
            local of = d.configurations and d.configurations[c] or d
            local file = of.libraries[library]
            assert(type(file) == "string", dep .. " is not static: " .. tostring(file))
            imported[#imported + 1] = c:upper()
            line("set_property(TARGET " .. name .. " PROPERTY IMPORTED_LOCATION_" .. c:upper() .. " \"" .. file .. "\")")
            line("set_property(TARGET " .. name .. " PROPERTY IMPORTED_LOCATION \"" .. file .. "\")")
        end
        line("set_property(TARGET " .. name .. " PROPERTY IMPORTED_CONFIGURATIONS " .. table.concat(imported, ";") .. ")")
        line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_INCLUDE_DIRECTORIES \"" .. d.include .. "\")")
        if #d.defines > 0 then
            line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_COMPILE_DEFINITIONS \"" .. table.concat(d.defines, ";") .. "\")")
        end
        if links then line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_LINK_LIBRARIES \"" .. links .. "\")") end
        line("add_library(" .. wrap .. " INTERFACE IMPORTED GLOBAL)")
        line("set_property(TARGET " .. wrap .. " PROPERTY INTERFACE_LINK_LIBRARIES " .. name .. ")")
    end
    target("zlib", "z", "WrapSystemZLIB::WrapSystemZLIB")
    target("libpng", "png16", "WrapSystemPNG::WrapSystemPNG", "otok_z;m")
    target("libjpeg-turbo", "jpeg", "WrapSystemJpeg::WrapSystemJpeg")
    -- the condition of the feature system-jpeg is JPEG_FOUND, the variable of CMake's FindJPEG
    line("set(JPEG_FOUND TRUE)")
    target("harfbuzz", "harfbuzz", "WrapSystemHarfbuzz::WrapSystemHarfbuzz", "m")
    target("pcre2", "pcre2-16", "WrapSystemPCRE2::WrapSystemPCRE2")
    target("brotli", "brotlicommon", "WrapBrotli::WrapBrotliCommon")
    target("brotli", "brotlidec", "WrapBrotli::WrapBrotliDec", "otok_brotlicommon")
    target("zstd", "zstd", "WrapZSTD::WrapZSTD")
    -- FindWrapZSTD keeps a WrapZSTD::WrapZSTD it finds, after it has looked for zstd's own package and for the library
    -- (given here)
    line("set(CMAKE_DISABLE_FIND_PACKAGE_zstd TRUE)")
    line("set(WrapZSTD_VERSION \"" .. deps.zstd.version .. "\")")
    line("set(ZSTD_INCLUDE_DIRS \"" .. deps.zstd.include .. "\" CACHE PATH \"\")")
    line("set(ZSTD_LIBRARY_RELEASE \"" .. deps.zstd.libraries.zstd .. "\" CACHE FILEPATH \"\")")
    if deps.icu4c then
        -- CMake's FindICU keeps the targets ICU::<component> it finds
        target("icu4c", "data", "ICU::data", "dl")
        target("icu4c", "uc", "ICU::uc", "otok_data;pthread")
        target("icu4c", "i18n", "ICU::i18n", "otok_uc")
    end
    -- the Vulkan headers, which Qt only includes (it loads the Vulkan library at run time), as FindWrapVulkanHeaders
    -- makes their target
    line("add_library(WrapVulkanHeaders::WrapVulkanHeaders INTERFACE IMPORTED GLOBAL)")
    line("set_target_properties(WrapVulkanHeaders::WrapVulkanHeaders PROPERTIES INTERFACE_INCLUDE_DIRECTORIES \"" ..
        deps["vulkan-headers"].include .. "\" _qt_is_nolink_target TRUE _qt_skip_include_dir_for_pri TRUE)")
    return table.concat(text, "\n") .. "\n"
end

-- replaces what pattern finds in a file of the tree, which must find it count times (all when count is nil)
local function edit(p, path, pattern, replacement, count)
    local file = p .. "/" .. path
    local text, n = otok.read(file):gsub(pattern, replacement)
    assert(n > 0 and (count == nil or n == count), path .. ": '" .. pattern .. "' found " .. n .. " times")
    otok.write(file, text)
end

-- What of the tree names the build's machine, gone once it is moved:
-- - QtBuildInternalsExtra.cmake, read when Qt's other modules are built against this one, names the prefix of the
--   build and the source tree: the prefix where the tree is now, and no source tree;
-- - qt-cmake and its kin run the CMake of the build: they take the one of the PATH, as they do when it is not there;
-- - qt.toolchain.cmake loads the toolchain file of the build after its own: there is none;
-- - the .pri files of qmake name otok's libraries in the cache, which are inside Qt's libraries: qmake projects need
--   none.
-- - qmodule.pri names the pkg-config of the build, from otok's cache: qmake takes the one of the PATH.
local function fix_machine_paths(p, deps)
    edit(p, "lib/cmake/Qt6BuildInternals/QtBuildInternalsExtra.cmake", 'set%(qtbi_orig_prefix "[^"]*"%)',
        'set(qtbi_orig_prefix "${QT_BUILD_INTERNALS_RELOCATABLE_INSTALL_PREFIX}")', 1)
    edit(p, "lib/cmake/Qt6BuildInternals/QtBuildInternalsExtra.cmake", 'set%(QT_SOURCE_TREE "[^"]*"', 'set(QT_SOURCE_TREE ""', 1)
    for _, script in ipairs({ "bin/qt-cmake", "bin/qt-cmake-create", "libexec/qt-cmake-private" }) do
        if otok.exists(p .. "/" .. script) then
            edit(p, script, '\noriginal_cmake_path="[^"]*"', '\noriginal_cmake_path="cmake"', 1)
        end
    end
    edit(p, "lib/cmake/Qt6/qt.toolchain.cmake", 'set%(__qt_initially_configured_toolchain_file "[^"]*"%)',
        'set(__qt_initially_configured_toolchain_file "")')
    edit(p, "mkspecs/qmodule.pri", "\nPKG_CONFIG_EXECUTABLE = [^\n]*", "\nPKG_CONFIG_EXECUTABLE = pkg-config", 1)
    local pri = otok.glob("mkspecs/modules/*.pri", p)
    pri[#pri + 1] = p .. "/mkspecs/qmodule.pri"
    for _, file in ipairs(pri) do
        local text = otok.read(file)
        local fixed = text:gsub("(QMAKE_[%u]+_[%w_]+ =)([^\n]*)", function(name, value)
            for _, d in pairs(deps) do
                if d.prefix and value:find(d.prefix, 1, true) then return name end
            end
        end)
        if fixed ~= text then otok.write(file, fixed) end
    end
end

function build(slice, options, deps)
    local includes = slice.build .. "/otok-dependencies.cmake"
    otok.write(includes, dependency_targets(slice, deps))
    local defines = {
        CMAKE_PROJECT_TOP_LEVEL_INCLUDES = includes,
        QT_BUILD_EXAMPLES = false, QT_BUILD_TESTS = false, QT_BUILD_BENCHMARKS = false, QT_GENERATE_SBOM = false,
        FEATURE_system_zlib = true, FEATURE_system_png = true, FEATURE_system_jpeg = true,
        FEATURE_system_freetype = true, FEATURE_fontconfig = true, FEATURE_system_harfbuzz = true, FEATURE_system_pcre2 = true,
        FEATURE_xcb = true, FEATURE_xkbcommon = true, FEATURE_opengl = true, FEATURE_egl = true,
        -- libGL.so.1 of the module gl, which every GLVND system has: CMake's FindOpenGL takes GLVND's libOpenGL.so.0
        -- instead where its development files are (libopengl-dev), and the tree would load what not every machine has
        -- (Qt keeps the choice for its other modules, QtBuildInternalsExtra.cmake)
        OpenGL_GL_PREFERENCE = "LEGACY",
        -- D-Bus by libdbus-1.so.3 loaded at run time (where there is none, no D-Bus), as Qt does without libdbus's headers:
        -- the tray of StatusNotifierItem, portals, global menus, the accessibility bridge of AT-SPI
        FEATURE_dbus = true, FEATURE_dbus_linked = false, FEATURE_accessibility_atspi_bridge = true,
        FEATURE_cups = true, FEATURE_sessionmanager = true, FEATURE_xcb_sm = true,
        -- libssl and libcrypto inside the TLS plugin, not loaded from the system at run time
        FEATURE_openssl_linked = true, OPENSSL_USE_STATIC_LIBS = true,
        FEATURE_brotli = true, FEATURE_zstd = true, FEATURE_vulkan = true, FEATURE_icu = options.icu,
        -- the GNU dialect of the project's standard: in ISO mode libstdc++ has no traits of __int128, without which Qt
        -- does not build where the compiler has it (qtypes.cpp)
        CMAKE_CXX_EXTENSIONS = true,
    }
    -- What Qt takes of the machine when it finds it (by pkg-config only the modules of [system]; some by its headers and
    -- libraries alone), so that the tree is the same wherever it is built: off, or Qt's own copy. GLib, proxies, Kerberos, udev and the input libraries of the console platforms, KMS and GBM, GTK, the clients
    -- of SQL servers, systemd's journal, io_uring, tracing; double-conversion, BLAKE2, md4c, SQLite and xcb-xinput bundled.
    for _, feature in ipairs({
        "glib", "libproxy", "gssapi", "libudev", "libinput", "mtdev", "tslib",
        "kms", "gbm", "eglfs_gbm", "directfb", "gtk3", "journald", "liburing", "lttng", "ctf", "jemalloc",
        "sql_psql", "sql_mysql", "sql_odbc", "sql_ibase", "sql_oci", "sql_db2", "sql_mimer",
        "system_doubleconversion", "system_libb2", "system_textmarkdownreader", "system_sqlite", "system_xcb_xinput",
    }) do defines["FEATURE_" .. feature] = false end
    otok.cmake{ defines = defines }
    local p = slice.prefix
    fix_machine_paths(p, deps)
    return { tree = p }
end
