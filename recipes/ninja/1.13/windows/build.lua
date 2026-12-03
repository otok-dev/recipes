-- Ninja's own CMake build with nmake (the generator NMake Makefiles: no ninja yet), without its tests (they fetch
-- GoogleTest) or re2c (the generated lexers come with the source), installed as bin/ninja.exe.
function build(slice, options, deps)
    otok.cmake{ generator = "NMake Makefiles", defines = { BUILD_TESTING = false },
        env = { MAKEFLAGS = false, MFLAGS = false } }
    return { programs = { ninja = slice.prefix .. "/bin/ninja.exe" } }
end
