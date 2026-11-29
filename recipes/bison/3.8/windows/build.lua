-- Bison built by its configure and make under the MSYS2 of the make recipe, with MSVC: cl compiles through the compile
-- script of the release (automake's), GNU ar of the tree makes the archive of gnulib. Relocatable (gnulib's
-- relocatable): the program finds the m4 configure was given and its skeletons from its own directory, so the m4 is
-- copied into libexec/bison/ of the prefix before configure, and the program into bin/, the skeletons of data/ into
-- share/bison/, where configure placed them. Not installed: the documentation is in the archive, nothing needs it.

-- A path as the programs of MSYS2 name it: C:/x is /c/x.
local function msys(path)
    return (path:gsub("^(%a):/", function(drive) return "/" .. drive:lower() .. "/" end))
end

-- MSVC's options with '-': MSYS2 takes /O2 for a path and turns it into C:/…/O2 for native programs
local function joined(flags)
    local all = {}
    for _, f in ipairs(flags) do all[#all + 1] = (f:gsub("^/", "-")) end
    return table.concat(all, " ")
end

function build(slice, options, deps)
    local p = slice.prefix
    local m4 = p .. "/libexec/bison/m4.exe"
    otok.copy(deps.tools.m4.bin .. "/m4.exe", m4)
    local bin = msys(slice.toolchains.make):match("^(.*)/[^/]*$")
    local args = {
        -- native Windows as gnulib knows it, the build machine the same: configure runs its test programs
        "--build=x86_64-w64-mingw32", "--host=x86_64-w64-mingw32",
        "CC=" .. msys(slice.source) .. "/build-aux/compile cl -nologo",
        "CFLAGS=" .. joined(slice.toolchain.cflags),
        "AR=" .. bin .. "/ar",
        -- the m4 as a file of the prefix, written as the prefix is (/c/…), so that the program relocates it
        "M4=" .. msys(m4),
        "--enable-relocatable",
        -- free of the UCRT leaves errno as it is when it frees; the gnulib of Bison 3.8.2 would replace it, and its
        -- `#define free rpl_free` before the UCRT's headers declares rpl_free twice (C2375)
        "gl_cv_func_free_preserves_errno=yes",
        -- without NLS and yacc: the program alone, which needs no library of the machine
        "--disable-nls", "--disable-yacc", "--disable-dependency-tracking",
        -- the manual is in the release; nothing remakes it
        "MAKEINFO=true",
    }
    -- configure by a relative path, as cl cannot open the /c/… of $srcdir
    otok.autotools{
        configure = "../" .. slice.source:match("([^/]+)$") .. "/configure", args = args, cwd = slice.build,
        -- all: the headers gnulib makes for MSVC (BUILT_SOURCES) come only with it
        targets = { "all" },
        -- -DINSTALLDIR="/c/…/bin", the directory of the program for gnulib's relocation, as configure wrote the prefix:
        -- MSYS2 would make it C:/…/bin for cl, which is then no file of the prefix, and nothing is relocated
        env = { CC = false, CFLAGS = false, CPPFLAGS = false, LDFLAGS = false, MSYS2_ARG_CONV_EXCL = "-DINSTALLDIR=" },
    }
    local program = p .. "/bin/bison.exe"
    otok.copy(slice.build .. "/src/bison.exe", program)
    local data = p .. "/share/bison"
    otok.copy(slice.source .. "/data", data)
    otok.remove(data .. "/local.mk")
    return { programs = { bison = program } }
end
