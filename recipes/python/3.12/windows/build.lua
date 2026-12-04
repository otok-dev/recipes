-- Python from source with PCbuild (pcbuild.proj by MSBuild of Visual Studio's environment), the way CPython's own Windows
-- builds make it, with otok's libraries in place of the externals PCbuild fetches:
-- - zlib and bzip2, whose sources PCbuild compiles into python312.dll and _bz2.pyd: their source files are taken out of
--   those projects and otok's static libraries linked instead (a .targets file every C++ project imports, through
--   ForceImportAfterCppTargets); xz and SQLite, which PCbuild builds as projects of their own (liblzma.vcxproj,
--   sqlite3.vcxproj): the references to them taken out, otok's static libraries linked;
-- - OpenSSL and libffi, which PCbuild takes prebuilt from directories of its own layout: otok's static libraries laid
--   out so (a tool slice links its dependencies statically: OpenSSL inside _ssl and _hashlib, libffi inside _ctypes);
-- - with the option tkinter, Tcl/Tk of otok's tree.
-- PCbuild runs a Python of the build machine for its generated sources (PythonForBuild): all but
-- Python/deepfreeze/deepfreeze.c come with the source archive, and that one, the same on every platform, comes with
-- the recipe (deepfreeze.c.xz, made by `make Python/deepfreeze/deepfreeze.c` of the Unix build of this source);
-- PythonForBuild is `echo`, so each generator's command is only shown (not `rem`: the deepfreeze command goes on over
-- lines ending in ^, which a comment of cmd does not take).
-- The result is an installation in bin/, as the installer lays it out: python.exe, python312.dll, DLLs/, Lib/ (without
-- the test suite), include/, libs/, and tcl/ with tkinter.

local function win(p) return (p:gsub("/", "\\")) end

local function with_slash(p) return win(p):gsub("\\?$", "\\") end

-- python-build-standalone's installation, as it is
local function prebuilt(slice)
    local r = slice.resources
    local dir = r.prebuilt_x86_64 or r.prebuilt_arm64
    if not dir then error("python-build-standalone has no Python for this build machine") end
    local bin = slice.prefix .. "/bin"
    otok.copy(dir, bin)
    return { programs = { python = bin .. "/python.exe" } }
end

local function link_of(library) return type(library) == "table" and library.link or library end

-- What every C++ project of PCbuild imports after Microsoft.Cpp.targets: the item expressions are those of the projects,
-- so that the same text matches
local function externals_targets(deps)
    local function sources(dir, names)
        local list = {}
        for _, n in ipairs(names) do list[#list + 1] = "$(" .. dir .. ")\\" .. n .. ".c" end
        return table.concat(list, ";")
    end
    local function link(project, library)
        return "  <ItemDefinitionGroup Condition=\"'$(MSBuildProjectName)' == '" .. project .. "'\">\n" ..
            "    <Link><AdditionalDependencies>" .. win(library) .. ";%(AdditionalDependencies)</AdditionalDependencies></Link>\n" ..
            "  </ItemDefinitionGroup>\n"
    end
    local text = {
        "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n",
        "<!-- otok's libraries in place of PCbuild's externals (written by the recipe's build.lua) -->\n",
        "<Project xmlns=\"http://schemas.microsoft.com/developer/msbuild/2003\">\n",
        "  <ItemGroup Condition=\"'$(MSBuildProjectName)' == 'pythoncore'\">\n",
        "    <ClCompile Remove=\"" .. sources("zlibDir", { "adler32", "compress", "crc32", "deflate", "infback", "inffast",
            "inflate", "inftrees", "trees", "uncompr", "zutil" }) .. "\" />\n",
        "  </ItemGroup>\n",
        link("pythoncore", link_of(deps.zlib.libraries.z)),
        "  <ItemGroup Condition=\"'$(MSBuildProjectName)' == '_bz2'\">\n",
        "    <ClCompile Remove=\"" .. sources("bz2Dir", { "blocksort", "bzlib", "compress", "crctable", "decompress", "huffman",
            "randtable" }) .. "\" />\n",
        "  </ItemGroup>\n",
        link("_bz2", link_of(deps.bzip2.libraries.bz2)),
        "  <ItemGroup Condition=\"'$(MSBuildProjectName)' == '_lzma'\">\n",
        "    <ProjectReference Remove=\"liblzma.vcxproj\" />\n",
        "  </ItemGroup>\n",
        "  <ItemGroup Condition=\"'$(MSBuildProjectName)' == '_sqlite3'\">\n",
        "    <ProjectReference Remove=\"sqlite3.vcxproj\" />\n",
        "  </ItemGroup>\n",
        link("_sqlite3", link_of(deps.sqlite.libraries.sqlite3)),
        -- a static libcrypto calls these (Configure's ex_libs of the VC- targets)
        link("_ssl", "crypt32.lib;user32.lib;advapi32.lib"),
        link("_hashlib", "crypt32.lib;user32.lib;advapi32.lib"),
        -- a static libffi: ffi.h declares nothing dllimport with FFI_STATIC_BUILD, and there is no libffi-8.dll to copy
        "  <ItemDefinitionGroup Condition=\"'$(MSBuildProjectName)' == '_ctypes'\">\n",
        "    <ClCompile><PreprocessorDefinitions>FFI_STATIC_BUILD;%(PreprocessorDefinitions)</PreprocessorDefinitions></ClCompile>\n",
        "  </ItemDefinitionGroup>\n",
        "  <ItemGroup Condition=\"'$(MSBuildProjectName)' == '_ctypes'\">\n",
        "    <_LIBFFIDLL Remove=\"@(_LIBFFIDLL)\" />\n",
        "  </ItemGroup>\n",
        -- Tcl's zlib is inside otok's Tcl DLL: no zlib1.dll to copy
        "  <ItemGroup Condition=\"'$(MSBuildProjectName)' == '_tkinter'\">\n",
        "    <_TclTkDLL Remove=\"$(tcltkdir)\\bin\\$(tclZlibDllName)\" />\n",
        "  </ItemGroup>\n",
        "</Project>\n",
    }
    return table.concat(text)
end

function build(slice, options, deps)
    if options.prebuilt then return prebuilt(slice) end
    local src = slice.source
    local platform = slice.arch == "arm64" and "ARM64" or "x64"
    local arch_name = slice.arch == "arm64" and "arm64" or "amd64"
    local out = src .. "/PCbuild/" .. arch_name
    otok.decompress(slice.recipe .. "/deepfreeze.c.xz", src .. "/Python/deepfreeze/deepfreeze.c")

    -- OpenSSL and libffi (static) as PCbuild finds them: the libraries by its names in a directory of their own
    local stage = slice.build .. "/externals"
    otok.copy(link_of(deps.openssl.libraries.ssl), stage .. "/openssl/libssl.lib")
    otok.copy(link_of(deps.openssl.libraries.crypto), stage .. "/openssl/libcrypto.lib")
    otok.copy(link_of(deps.libffi.libraries.ffi), stage .. "/libffi/libffi-8.lib")
    -- _lzma includes $(lzmaDir)src/liblzma/api and links $(OutDir)liblzma.lib, which liblzma.vcxproj would build
    otok.copy(deps.lzma.include, stage .. "/lzma/src/liblzma/api")
    otok.copy(link_of(deps.lzma.libraries.lzma), out .. "/liblzma.lib")
    local targets = slice.build .. "/otok-externals.targets"
    otok.write(targets, externals_targets(deps))

    -- the four parts MSBuild names an SDK by (10.0.26100.0)
    local sdk_version = slice.windows.sdk_version
    if not sdk_version:match("^%d+%.%d+%.%d+%.%d+$") then sdk_version = sdk_version .. ".0" end
    local tkinter = options.tkinter
    local tree = tkinter and deps["tcl-tk"].prefix
    -- the toolset of the environment's MSVC (14.52 is v145), which PCbuild of 3.12 does not know for Visual Studio 18
    local crt_major, crt_minor = slice.windows.crt_version:match("^(%d+)%.(%d)")
    local properties = {
        Configuration = "Release", Platform = platform, PlatformToolset = "v" .. crt_major .. crt_minor,
        -- the SDK of the slice's environment: MSBuild would ask ToolLocationHelper for the newest, which opens the registry
        -- as the sandbox does not allow
        WindowsTargetPlatformVersion = sdk_version, _LatestWindowsTargetPlatformVersion = sdk_version,
        TargetPlatformSdkPath = with_slash(slice.toolchain.env.WindowsSdkDir),
        TargetPlatformDisplayName = "Windows " .. sdk_version, EnableFrameworkPathOverride = "false",
        IncludeExternals = "true", IncludeSSL = "true", IncludeCTypes = "true", IncludeTkinter = tostring(tkinter),
        IncludeTests = "false", IncludeUwp = "false",
        PythonForBuild = "echo", BuildForRelease = "true",
        -- MSBuild's file tracking (incremental builds only) wants the profile's directories, which a slice's environment
        -- does not name
        TrackFileAccess = "false",
        ForceImportAfterCppTargets = win(targets),
        zlibDir = with_slash(deps.zlib.include),
        bz2Dir = with_slash(deps.bzip2.include),
        lzmaDir = with_slash(stage .. "/lzma"),
        sqlite3Dir = with_slash(deps.sqlite.include),
        opensslOutDir = with_slash(stage .. "/openssl"), opensslIncludeDir = win(deps.openssl.include), SkipCopySSLDLL = "1",
        libffiOutDir = with_slash(stage .. "/libffi"), libffiIncludeDir = win(deps.libffi.include),
    }
    if tkinter then properties.tcltkDir = with_slash(tree) end
    -- one MSBuild process: its worker nodes cannot reach the main one through their pipes in the sandbox (the main one
    -- starts node after node and gives up without an error); cl compiles each project's files in parallel instead (/MP,
    -- which PCbuild turns on, with the slice's jobs)
    properties.CL_MPCount = tostring(slice.jobs)
    local argv = { "msbuild", win(src .. "/PCbuild/pcbuild.proj"), "/t:Build", "/nologo", "/v:m", "/nodeReuse:false", "/m:1" }
    local names = {}
    for name in pairs(properties) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do argv[#argv + 1] = "/p:" .. name .. "=" .. properties[name] end
    otok.run(argv, { cwd = src .. "/PCbuild", env = { MAKEFLAGS = false, MFLAGS = false } })

    -- the installation
    local bin = slice.prefix .. "/bin"
    for _, f in ipairs(otok.glob("*.exe", out)) do
        local name = f:match("[^/]*$")
        if name == "python.exe" or name == "pythonw.exe" then otok.copy(f, bin .. "/" .. name) end
    end
    for _, f in ipairs(otok.glob("python3*.dll", out)) do otok.copy(f, bin .. "/" .. f:match("[^/]*$")) end
    for _, f in ipairs(otok.glob("*.pyd", out)) do otok.copy(f, bin .. "/DLLs/" .. f:match("[^/]*$")) end
    for _, f in ipairs(otok.glob("python3*.lib", out)) do otok.copy(f, bin .. "/libs/" .. f:match("[^/]*$")) end
    otok.copy(src .. "/Include", bin .. "/include")
    otok.copy(src .. "/PC/pyconfig.h", bin .. "/include/pyconfig.h")
    otok.copy(src .. "/Lib", bin .. "/Lib")
    otok.remove(bin .. "/Lib/test")
    if tkinter then
        -- _tkinter takes Tcl's script library from <prefix>\tcl\tcl8.6, the DLLs from DLLs/ beside it
        for _, dir in ipairs({ "tcl8", "tcl8.6", "tk8.6", "dde1.4", "reg1.3" }) do
            if otok.exists(tree .. "/lib/" .. dir) then otok.copy(tree .. "/lib/" .. dir, bin .. "/tcl/" .. dir) end
        end
        for _, dll in ipairs({ "tcl86t.dll", "tk86t.dll" }) do otok.copy(tree .. "/bin/" .. dll, bin .. "/DLLs/" .. dll) end
    end
    return { programs = { python = bin .. "/python.exe" } }
end
