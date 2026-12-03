-- Ninja's own CMake build with make (the generator Unix Makefiles: no ninja yet), without its tests (they fetch
-- GoogleTest) or re2c (the generated lexers come with the source), installed as bin/ninja.
function build(slice, options, deps)
    otok.cmake{ generator = "Unix Makefiles", defines = { BUILD_TESTING = false } }
    return { programs = { ninja = slice.prefix .. "/bin/ninja" } }
end
