-- Tcl, then Tk against Tcl's source tree, each with its win/makefile.vc by nmake in Visual Studio's environment, as
-- Python's PCbuild does (tcl.vcxproj, tk.vcxproj): Tcl's core, tclsh and its registry and DDE extensions, Tk's DLL and
-- wish, installed into slice.prefix. In a slice of both configurations each is built once per configuration into its own
-- build directory and installed into the one tree: the debug files have the suffix g (tcl86tg.dll), the script
-- libraries are the same. nmake takes no MAKEFLAGS of make (the jobserver's).

local function win(p) return (p:gsub("/", "\\")) end

-- replaces what pattern finds in a file once: makefile.vc has CRLF line ends, which a patch of the recipe (LF) would
-- not match
local function edit(file, pattern, replacement)
    local text, n = otok.read(file):gsub(pattern, replacement)
    assert(n == 1, file .. ": '" .. pattern .. "' found " .. n .. " times")
    otok.write(file, text)
end

-- Tcl's makefile.vc links a dynamic Tcl with the prebuilt zdll.lib of compat/zlib and installs its zlib1.dll, and puts
-- the prebuilt x86_64-w64-mingw32-nmakehlp.exe into lib/nmake: otok's zlib is given as ZLIBOBJS instead (static, inside
-- the Tcl DLL), and neither prebuilt file is copied
local function no_prebuilt_files(makefile)
    edit(makefile, "(\ndlls:[^\r\n]*) %$%(OUT_DIR%)\\zlib1%.dll", "%1")
    edit(makefile, "\n\t@%$%(CPY%) \"%$%(OUT_DIR%)\\zlib1%.dll\"[^\n]*", "")
    edit(makefile, "\n\t@%$%(CPY%) \"%$%(WIN_DIR%)\\x86_64%-w64%-mingw32%-nmakehlp%.exe\"[^\n]*", "")
end

-- tclUuid.h and tkUuid.h are joined by `copy a+b c`, which in its text mode ends them with Ctrl-Z: cl warns of it (C5298)
-- and a debug build, with -WX, fails. Joined as binary files they end with the last line.
local function binary_uuid_copy(makefile, name)
    edit(makefile, "\tcopy %$%(WIN_DIR%)\\" .. name .. "%.h%.in%+", "\tcopy /b $(WIN_DIR)\\" .. name .. ".h.in+")
end

function build(slice, options, deps)
    local tcl = slice.source
    local tk = slice.source .. "/tk"
    no_prebuilt_files(tcl .. "/win/makefile.vc")
    binary_uuid_copy(tcl .. "/win/makefile.vc", "tclUuid")
    binary_uuid_copy(tk .. "/win/makefile.vc", "tkUuid")
    -- release last: the files both install (tclConfig.sh, the pkgIndex.tcl naming tk86t.dll or tk86tg.dll) are then the
    -- release's
    local order = {}
    for _, c in ipairs(slice.configurations) do
        if c == "debug" then table.insert(order, 1, c) else order[#order + 1] = c end
    end
    for _, configuration in ipairs(order) do
        local debug = configuration == "debug"
        local zlib = deps.zlib.configurations and deps.zlib.configurations[configuration] or deps.zlib
        -- NATIVE_ARCH too: Tk's rules-ext.vc compares MACHINE with it before rules.vc sets it, and else takes the build
        -- for a cross build, copying a prebuilt mingw nmakehlp.exe (which Tk's archive does not have) instead of building
        -- nmakehlp.c
        local settings = {
            "MACHINE=AMD64",
            "NATIVE_ARCH=AMD64",
            "OPTS=" .. (debug and "symbols,msvcrt" or "msvcrt"),
            "BUILDDIRTOP=" .. (debug and "Debug" or "Release"),
            "INSTALLDIR=" .. win(slice.prefix),
        }
        -- zlib.h of otok's zlib before compat/zlib's, through the options cl takes from CL; rules.vc takes its compilers
        -- from CC and RC unquoted (cc32 = $(CC)), which the slice's environment names by their full paths: without them,
        -- nmake's own cl and rc of Visual Studio's PATH
        local env = { MAKEFLAGS = false, MFLAGS = false, CL = "/I" .. win(zlib.include), CC = false, CXX = false, RC = false,
            CFLAGS = false, CXXFLAGS = false, LDFLAGS = false }
        local function nmake(dir, extra, targets)
            local argv = { "nmake", "/nologo", "-f", "makefile.vc" }
            for _, list in ipairs({ settings, extra, targets }) do
                for _, a in ipairs(list) do argv[#argv + 1] = a end
            end
            otok.run(argv, { cwd = dir .. "/win", env = env })
        end
        local tcl_settings = { "ZLIBOBJS=" .. win(zlib.libraries.z) }
        nmake(tcl, tcl_settings, { "core", "shell", "dlls" })
        nmake(tcl, tcl_settings, { "install-binaries", "install-libraries" })
        local tk_settings = { "TCLDIR=" .. win(tcl) }
        nmake(tk, tk_settings, { "all" })
        nmake(tk, tk_settings, { "install-binaries", "install-libraries" })
    end
    -- tclConfig.sh, for extensions built by configure, names the build's prefix (TCL_PREFIX, TCL_LIB_SPEC…), wrong once
    -- the tree is moved, and a file read by `.` cannot name paths relative to itself; builds with nmake use
    -- lib/nmake/tcl.nmake, Python's PCbuild neither
    otok.remove(slice.prefix .. "/lib/tclConfig.sh")
    return { tree = slice.prefix }
end
