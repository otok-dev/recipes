-- Python from source with its own configure and make (no Python of the build machine: the Unix build makes its own
-- _bootstrap_python for the generated sources), installed into slice.prefix: bin/python3, lib/python3.12 without the
-- test suite, include/python3.12. The extension modules take otok's static libraries, each named to configure by its
-- variables (no pkg-config needed); those that would take a library of the machine (curses, readline, dbm, uuid, crypt,
-- nis) are left out, so that the same recipe builds the same Python on every machine. With tkinter: _tkinter with
-- otok's Tcl/Tk, whose libraries and script libraries go to lib/ beside lib/python3.12 (_tkinter finds the libraries
-- through its RUNPATH, Tcl its script library from the executable's directory, ../lib/tcl8.6, Tk its own beside it).

local function link_of(library) return type(library) == "table" and library.link or library end

-- python-build-standalone's installation, as it is
local function prebuilt(slice)
    local r = slice.resources
    local dir = r.prebuilt_x86_64 or r.prebuilt_arm64 or r.prebuilt_x86_64_musl or r.prebuilt_arm64_musl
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
    local zlib_cflags, zlib_libs = flags("zlib", "z")
    local bz2_cflags, bz2_libs = flags("bzip2", "bz2")
    local lzma_cflags, lzma_libs = flags("lzma", "lzma")
    local sqlite_cflags, sqlite_libs = flags("sqlite", "sqlite3")
    local ffi_cflags, ffi_libs = flags("libffi", "ffi")
    local args = {
        "--without-ensurepip", "--disable-test-modules", "--without-readline", "--enable-loadable-sqlite-extensions",
        -- configure's own optimization flags without -g: no debug information in a tool (as on Windows, no .pdb)
        "OPT=-DNDEBUG -O3 -Wall",
        "--with-openssl=" .. deps.openssl.prefix, "--with-openssl-rpath=no",
        "ZLIB_CFLAGS=" .. zlib_cflags, "ZLIB_LIBS=" .. zlib_libs,
        "BZIP2_CFLAGS=" .. bz2_cflags, "BZIP2_LIBS=" .. bz2_libs,
        "LIBLZMA_CFLAGS=" .. lzma_cflags, "LIBLZMA_LIBS=" .. lzma_libs,
        "LIBSQLITE3_CFLAGS=" .. sqlite_cflags, "LIBSQLITE3_LIBS=" .. sqlite_libs .. " -lm",
        "LIBFFI_CFLAGS=" .. ffi_cflags, "LIBFFI_LIBS=" .. ffi_libs,
    }
    -- configure's own switch for a module (Modules/Setup.stdlib): not built
    local without = { "_curses", "_curses_panel", "_dbm", "_gdbm", "readline", "_uuid", "_crypt", "nis" }
    -- Tcl/Tk's dynamic libraries (asked for in recipe.toml): copied to lib/, which _tkinter finds through its RUNPATH
    local tree = options.tkinter and deps["tcl-tk"].prefix
    if tree then
        -- _tkinter calls Xlib itself (XClipBox and others), so it links the machine's libX11 too; RUNPATH of _tkinter
        -- (lib/python3.12/lib-dynload) to lib/, the $ escaped for make, then for its shell
        args[#args + 1] = "TCLTK_CFLAGS=-I" .. tree .. "/include"
        args[#args + 1] = "TCLTK_LIBS=-L" .. tree .. "/lib -ltk8.6 -ltcl8.6 -lX11 -Wl,-rpath,\\$$ORIGIN/../.."
    else
        without[#without + 1] = "_tkinter"
    end
    for _, name in ipairs(without) do args[#args + 1] = "py_cv_module_" .. name .. "=n/a" end
    -- the build imports every extension module it made and drops those that fail: _tkinter of the build tree, whose
    -- RUNPATH reaches lib/ of the installation only, finds Tcl and Tk through LD_LIBRARY_PATH (of the build alone)
    local env = tree and { LD_LIBRARY_PATH = tree .. "/lib" } or nil
    -- compileall of the installation one process at a time: with -j0 its forkserver binds a Unix socket in the slice's
    -- TMPDIR, a path longer than AF_UNIX takes
    otok.autotools{ args = args, env = env, targets = { "install", "COMPILEALL_OPTS=-j1" } }

    otok.remove(p .. "/lib/python3.12/test")
    if tree then
        for _, name in ipairs{ "libtcl8.6.so", "libtk8.6.so", "tcl8", "tcl8.6", "tk8.6" } do
            otok.copy(tree .. "/lib/" .. name, p .. "/lib/" .. name)
        end
    end
    return { programs = { python = p .. "/bin/python3" } }
end
