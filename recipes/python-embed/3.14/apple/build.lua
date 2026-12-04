-- CPython for an iOS app, the cross build of Apple/__main__.py of the source tree: configure with the framework
-- (iOS builds only as a framework configure; libpython3.14.a is made beside it), the dependencies' prefixes given as
-- upstream's configure takes them, make and make install. Then the standard library as python314.zip for the data of
-- the output, and the library: libpython3.14.a for a static build, the framework's binary for a dynamic one.
--
-- Dynamic, tried in the simulator and on an iPhone: otok puts the binary and each extension module of lib-dynload in a
-- framework of its own (otok-toml.md 4.10); the modules link @rpath/python-embed_python.framework/python-embed_python,
-- so the library's framework keeps that name. The standard library is laid out in Frameworks/lib/python3.14, beside
-- Python.framework, as upstream's iOS build has it, and goes to the output as python314.zip, which the app puts on
-- sys.path (PYTHONPATH or PyConfig.module_search_paths); an app that also unpacks it needs os.py there, the landmark
-- Python looks for.
--
-- Open:
--   - Static, not offered ([recipe] linkage is dynamic alone, whose products are the modules' frameworks): its branch
--     below builds in the extension modules of its list (_socket, _ssl, _hashlib, _ctypes, _decimal, _sqlite3, zlib,
--     _bz2, _lzma, _zstd) from Modules/Setup.stdlib with configure's flags (Modules/Setup.local); the others of the
--     standard library are missing, and the products would need a condition on the linkage.
--   - _sysconfigdata__<platform>.py stays out of the zip (it differs between the slices), so sysconfig has no variables.
--   - The test modules (_testcapi and the like) are built and delivered, as upstream does.
function build(slice, options, deps)
    local py = slice.toolchains.python
    local ssl, ffi, mpdec = deps.openssl, deps.libffi, deps.mpdecimal
    local bz2, lzma, zstd = deps.bzip2, deps.lzma, deps.zstd
    -- configure itself, not otok.autotools: its --host is the darwin triple, and configure takes iOS from
    -- arm64-apple-ios[-simulator] (as the upstream build passes it)
    local t = slice.toolchain
    local host = slice.arch .. "-apple-ios" .. (slice.platform == "iossim" and "-simulator" or "")
    local configure = {
        "./configure", "--host=" .. host, "--build=aarch64-apple-darwin",
        "--prefix=" .. slice.prefix, "--enable-framework=" .. slice.prefix .. "/Frameworks",
        "--with-build-python=" .. py, "--with-system-libmpdec", "--with-openssl=" .. ssl.prefix,
        "CC=" .. t.cc, "CPP=" .. t.cc .. " -E", "CXX=" .. t.cxx, "CFLAGS=" .. table.concat(t.cflags, " "), "AR=" .. t.ar, "RANLIB=" .. t.ranlib,
        "LIBFFI_CFLAGS=-I" .. ffi.prefix .. "/include", "LIBFFI_LIBS=-L" .. ffi.prefix .. "/lib -lffi",
        "LIBMPDEC_CFLAGS=-I" .. mpdec.prefix .. "/include", "LIBMPDEC_LIBS=-L" .. mpdec.prefix .. "/lib -lmpdec",
        "LIBLZMA_CFLAGS=-I" .. lzma.prefix .. "/include", "LIBLZMA_LIBS=-L" .. lzma.prefix .. "/lib -llzma",
        "LIBZSTD_CFLAGS=-I" .. zstd.prefix .. "/include", "LIBZSTD_LIBS=-L" .. zstd.prefix .. "/lib -lzstd",
        -- bzip2 has no pkg-config or configure variables here: configure finds it through the flags
        "CPPFLAGS=-I" .. bz2.prefix .. "/include", "LDFLAGS=" .. table.concat(t.ldflags, " ") .. " -L" .. bz2.prefix .. "/lib",
    }
    otok.run(configure, { cwd = slice.source })

    if slice.linkage == "static" then
        -- the extension modules built in: their lines of Modules/Setup.stdlib (the sources configure chose) with the
        -- flags configure gave them in the Makefile (MODULE_<NAME>_CFLAGS and _LDFLAGS), as a Modules/Setup.local
        local setup = otok.read(slice.source .. "/Modules/Setup.stdlib")
        local makefile = otok.read(slice.source .. "/Makefile")
        local lines = { "*static*" }
        -- _socket: _ssl imports it through PyCapsule_Import, so a built-in _ssl needs it built in too
        for _, name in ipairs{ "_socket", "_ssl", "_hashlib", "_ctypes", "_decimal", "_sqlite3", "zlib", "_bz2", "_lzma", "_zstd" } do
            local line = setup:match("\n(" .. name .. " [^\n]*)")
            if not line then error("Modules/Setup.stdlib has no line for " .. name) end
            local var = "MODULE_" .. name:upper()
            -- a token with '=' in a Setup line is read as a variable assignment (maksetup then breaks the Makefile):
            -- _ctypes' -DUSING_MALLOC_CLOSURE_DOT_C=1 is only tested with #ifdef, so the bare macro does the same
            local cflags = (makefile:match("\n" .. var .. "_CFLAGS=([^\n]*)") or ""):gsub("%-DUSING_MALLOC_CLOSURE_DOT_C=1", "-DUSING_MALLOC_CLOSURE_DOT_C")
            local ldflags = makefile:match("\n" .. var .. "_LDFLAGS=([^\n]*)") or ""
            local entry = (line .. " " .. cflags .. " " .. ldflags):gsub("%s+$", "")
            table.insert(lines, entry)
        end
        otok.write(slice.source .. "/Modules/Setup.local", table.concat(lines, "\n") .. "\n")
    end
    otok.make{ cwd = slice.source }
    otok.make{ "install", cwd = slice.source }

    -- the standard library as one zip file, the layout Windows' embeddable package uses; the extension modules of the
    -- framework's lib-dynload stay out of it (a static build has them built in, a dynamic one loads them from frameworks)
    -- the stdlib of the framework build: lib/ beside Python.framework, not inside it, as upstream's iOS build lays it out
    local lib = slice.prefix .. "/Frameworks/lib/python3.14"
    local zip = slice.prefix .. "/python314.zip"
    otok.run({ py, "-I", "-c", [[
import pathlib, sys, zipfile
root, out = pathlib.Path(sys.argv[1]), sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for p in sorted(root.rglob("*.py")):
        # _sysconfigdata__<platform>.py is named for the slice's platform: the data files of every slice must be the
        # same, so it stays out (sysconfig has no variables of the slice: open, see the head of this file)
        if "lib-dynload" in p.parts or "test" in p.parts or "site-packages" in p.parts or p.name.startswith("_sysconfigdata__"):
            continue
        # fixed date and mode: the archive's bytes depend on the content only, so every slice's copy is the same file
        info = zipfile.ZipInfo(p.relative_to(root).as_posix(), date_time=(1980, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o644 << 16
        z.writestr(info, p.read_bytes())
]], lib, zip })

    if slice.linkage == "static" then
        -- the framework build makes libpython3.14.a in the source tree (not installed): taken from there
        local archive = slice.prefix .. "/lib/libpython3.14.a"
        otok.copy(slice.source .. "/libpython3.14.a", archive)
        return { libraries = { python = archive },
                 headers = slice.prefix .. "/Frameworks/Python.framework/Headers", data = { ["python314.zip"] = zip } }
    end
    -- a dynamic build: every extension module of lib-dynload is a dynamic library of its own (one framework each, as the
    -- App Store requires). The module list is written to the build log: the recipe's products are made from it.
    local libraries = { python = slice.prefix .. "/Frameworks/Python.framework/Python" }
    local modules = otok.glob("lib/python3.14/lib-dynload/*.so", slice.prefix .. "/Frameworks")
    if #modules == 0 then error("no extension modules in Frameworks/lib/python3.14/lib-dynload") end
    for _, path in ipairs(modules) do
        local name = path:match("([^/]+)$"):match("^([^%.]+)")   -- _ssl.cpython-314-iphonesimulator.so -> _ssl
        local key = "mod_" .. (name:gsub("^_", ""))                -- mod_ssl, mod_array (the leading _ of _ssl goes)
        libraries[key] = path
        otok.log("module " .. key .. " " .. name)
    end
    return { libraries = libraries,
             headers = slice.prefix .. "/Frameworks/Python.framework/Headers", data = { ["python314.zip"] = zip } }
end
