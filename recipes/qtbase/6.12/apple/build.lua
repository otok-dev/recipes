-- Qt's CMake build of qtbase for macOS, without examples, tests, benchmarks or an SBOM, with otok's libpng, libjpeg,
-- HarfBuzz, PCRE2 and OpenSSL (static, inside Qt's frameworks) instead of the bundled ones, Brotli and zstd (HTTP's
-- content encodings, rcc's compression), zlib of the SDK. What it installs is the tree: bin/ (qmake, qtpaths, qt-cmake,
-- macdeployqt and the like), lib/ (the frameworks, lib/cmake/Qt6*), plugins/, mkspecs/, metatypes/, modules/ and
-- libexec/ (moc, rcc, uic); the headers are inside the frameworks.

-- The libraries of otok Qt links, as imported targets, under the names of the targets Qt's FindWrapSystem<Name> modules
-- make: each of them returns at once when its target exists, and neither the dependencies' own CMake files nor
-- pkg-config are asked.
local function dependency_targets(deps)
    local text = { "# The libraries of otok's recipes Qt links (written by the recipe's build.lua)" }
    local function line(s) text[#text + 1] = s end
    -- dep: the library of deps; library: the name of its library; wrap: the target of Qt; links: the targets it needs
    local function target(dep, library, wrap, links)
        local d = deps[dep]
        local name = "otok_" .. library:gsub("[^%w]", "_")
        local file = d.libraries[library]
        assert(type(file) == "string", dep .. " is not static: " .. tostring(file))
        line("add_library(" .. name .. " STATIC IMPORTED GLOBAL)")
        line("set_property(TARGET " .. name .. " PROPERTY IMPORTED_LOCATION \"" .. file .. "\")")
        line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_INCLUDE_DIRECTORIES \"" .. d.include .. "\")")
        if #d.defines > 0 then
            line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_COMPILE_DEFINITIONS \"" .. table.concat(d.defines, ";") .. "\")")
        end
        if links then line("set_property(TARGET " .. name .. " PROPERTY INTERFACE_LINK_LIBRARIES \"" .. links .. "\")") end
        line("add_library(" .. wrap .. " INTERFACE IMPORTED GLOBAL)")
        line("set_property(TARGET " .. wrap .. " PROPERTY INTERFACE_LINK_LIBRARIES " .. name .. ")")
    end
    -- zlib of the SDK, which libpng of otok's recipe links too
    target("libpng", "png16", "WrapSystemPNG::WrapSystemPNG", "z")
    target("libjpeg-turbo", "jpeg", "WrapSystemJpeg::WrapSystemJpeg")
    -- the condition of the feature system-jpeg is JPEG_FOUND, the variable of CMake's FindJPEG
    line("set(JPEG_FOUND TRUE)")
    target("harfbuzz", "harfbuzz", "WrapSystemHarfbuzz::WrapSystemHarfbuzz")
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
-- - the .pri files of qmake name otok's libraries in the cache, which are inside Qt's frameworks: qmake projects need
--   none.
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

-- whether version a (as "14.4") is lower than b
local function lower(a, b)
    local function parts(v)
        local t = {}
        for n in v:gmatch("%d+") do t[#t + 1] = tonumber(n) end
        return t
    end
    local x, y = parts(a), parts(b)
    for i = 1, math.max(#x, #y) do
        if (x[i] or 0) ~= (y[i] or 0) then return (x[i] or 0) < (y[i] or 0) end
    end
    return false
end

function build(slice, options, deps)
    -- Qt 6.12's QT_SUPPORTED_MIN_MACOS_VERSION
    local minimum = "14.4"
    if lower(slice.apple.min_version, minimum) then
        error("Qt " .. slice.version .. " supports macOS " .. minimum .. " and later, not " .. slice.apple.min_version ..
            ": set deployment = { macos = \"" .. minimum .. "\" } or later in [apple] of otok.toml", 0)
    end
    local includes = slice.build .. "/otok-dependencies.cmake"
    otok.write(includes, dependency_targets(deps))
    local defines = {
        CMAKE_PROJECT_TOP_LEVEL_INCLUDES = includes,
        QT_BUILD_EXAMPLES = false, QT_BUILD_TESTS = false, QT_BUILD_BENCHMARKS = false, QT_GENERATE_SBOM = false,
        FEATURE_framework = true,
        FEATURE_system_zlib = true, FEATURE_system_png = true, FEATURE_system_jpeg = true,
        FEATURE_system_harfbuzz = true, FEATURE_system_pcre2 = true,
        -- Core Text draws the fonts: no FreeType and no fontconfig
        FEATURE_freetype = false, FEATURE_fontconfig = false,
        -- Core Foundation collates and knows the time zones
        FEATURE_icu = false,
        -- libssl and libcrypto inside the TLS plugin of OpenSSL, the default backend; Secure Transport's beside it
        FEATURE_openssl_linked = true, OPENSSL_USE_STATIC_LIBS = true, FEATURE_securetransport = true,
        -- no Vulkan: Qt includes MoltenVK's headers for it on macOS, which otok has no recipe of
        FEATURE_brotli = true, FEATURE_zstd = true, FEATURE_vulkan = false,
    }
    -- What Qt takes of the machine when it finds it, so that the tree is the same wherever it is built: off, or Qt's
    -- own copy. Proxies, Kerberos, the clients of SQL servers, tracing, jemalloc; double-conversion, BLAKE2, md4c and
    -- SQLite bundled.
    for _, feature in ipairs({
        "libproxy", "gssapi", "lttng", "ctf", "jemalloc",
        "sql_psql", "sql_mysql", "sql_odbc", "sql_ibase", "sql_oci", "sql_db2", "sql_mimer",
        "system_doubleconversion", "system_libb2", "system_textmarkdownreader", "system_sqlite",
    }) do defines["FEATURE_" .. feature] = false end
    otok.cmake{ defines = defines }
    local p = slice.prefix
    fix_machine_paths(p, deps)
    return { tree = p }
end
