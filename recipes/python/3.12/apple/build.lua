-- Python from source with its own configure and make (no Python of the build machine: the Unix build makes its own
-- _bootstrap_python for the generated sources), not as a framework, installed into slice.prefix: bin/python3,
-- lib/python3.12 without the test suite, include/python3.12. The extension modules take otok's static libraries and the
-- SDK's zlib, each named to configure by its variables (no pkg-config needed); curses, readline, dbm and uuid are left
-- out, as on Linux, so that the same recipe builds the same Python everywhere. With tkinter: _tkinter with otok's
-- Tcl/Tk (Aqua), whose libraries and script libraries go to lib/ beside lib/python3.12 (_tkinter finds the libraries
-- through its LC_RPATH, Tcl its script library from the executable's directory, ../lib/tcl8.6, Tk its own beside it).

local function link_of(library) return type(library) == "table" and library.link or library end

-- python-build-standalone's installation, as it is
local function prebuilt(slice)
    local r = slice.resources
    local dir = r.prebuilt_arm64 or r.prebuilt_x86_64
    if not dir then error("python-build-standalone has no Python for this build machine") end
    for _, sub in ipairs{ "bin", "lib", "include", "share" } do
        if otok.exists(dir .. "/" .. sub) then otok.copy(dir .. "/" .. sub, slice.prefix .. "/" .. sub) end
    end
    return { programs = { python = slice.prefix .. "/bin/python3" } }
end

function build(slice, options, deps)
    if options.prebuilt then return prebuilt(slice) end
    local p = slice.prefix
    local function flags(name, library) return "-I" .. deps[name].include, link_of(deps[name].libraries[library]) end
    local bz2_cflags, bz2_libs = flags("bzip2", "bz2")
    local lzma_cflags, lzma_libs = flags("lzma", "lzma")
    local sqlite_cflags, sqlite_libs = flags("sqlite", "sqlite3")
    local ffi_cflags, ffi_libs = flags("libffi", "ffi")
    local args = {
        -- otok.autotools gives --host alone, which CPython's configure takes for a cross build without --build: the same
        -- machine for both
        "--build=" .. (slice.arch == "arm64" and "aarch64" or slice.arch) .. "-apple-darwin",
        "--without-ensurepip", "--disable-test-modules", "--without-readline", "--enable-loadable-sqlite-extensions",
        "--with-openssl=" .. deps.openssl.prefix, "--with-openssl-rpath=no",
        -- configure's own optimization flags without -g: no debug information in a tool
        "OPT=-DNDEBUG -O3 -Wall",
        "ZLIB_CFLAGS=", "ZLIB_LIBS=-lz",
        "BZIP2_CFLAGS=" .. bz2_cflags, "BZIP2_LIBS=" .. bz2_libs,
        "LIBLZMA_CFLAGS=" .. lzma_cflags, "LIBLZMA_LIBS=" .. lzma_libs,
        "LIBSQLITE3_CFLAGS=" .. sqlite_cflags, "LIBSQLITE3_LIBS=" .. sqlite_libs,
        "LIBFFI_CFLAGS=" .. ffi_cflags, "LIBFFI_LIBS=" .. ffi_libs,
    }
    local without = { "_curses", "_curses_panel", "_dbm", "_gdbm", "readline", "_uuid" }
    -- Tcl/Tk's dynamic libraries (asked for in recipe.toml, install names @rpath/…): copied to lib/, which _tkinter
    -- (lib/python3.12/lib-dynload) finds through its LC_RPATH @loader_path/../..
    -- The build imports every extension module it made and drops those that fail: _tkinter of the build tree,
    -- Modules/_tkinter*.so (build/lib.macosx-*/ links to it), finds copies of them beside it through the second LC_RPATH,
    -- @loader_path, which names lib-dynload/ of the installation, where there is nothing of theirs (DYLD_LIBRARY_PATH would
    -- not do: macOS clears it for /bin/sh, which make runs)
    local tree = options.tkinter and deps["tcl-tk"].prefix
    if tree then
        args[#args + 1] = "TCLTK_CFLAGS=-I" .. tree .. "/include"
        args[#args + 1] = "TCLTK_LIBS=-L" .. tree .. "/lib -ltk8.6 -ltcl8.6 -Wl,-rpath,@loader_path/../.. -Wl,-rpath,@loader_path"
        for _, name in ipairs{ "libtcl8.6.dylib", "libtk8.6.dylib" } do
            otok.copy(tree .. "/lib/" .. name, slice.source .. "/Modules/" .. name)
        end
    else
        without[#without + 1] = "_tkinter"
    end
    for _, name in ipairs(without) do args[#args + 1] = "py_cv_module_" .. name .. "=n/a" end
    -- compileall of the installation one process at a time: with -j0 its forkserver binds a Unix socket in the slice's
    -- TMPDIR, a path longer than AF_UNIX takes
    otok.autotools{ args = args, targets = { "install", "COMPILEALL_OPTS=-j1" } }

    otok.remove(p .. "/lib/python3.12/test")
    if tree then
        for _, name in ipairs{ "libtcl8.6.dylib", "libtk8.6.dylib", "tcl8", "tcl8.6", "tk8.6" } do
            otok.copy(tree .. "/lib/" .. name, p .. "/lib/" .. name)
        end
    end
    return { programs = { python = p .. "/bin/python3" } }
end
