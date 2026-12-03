-- The recipe's CMakeLists.txt and fficonfig.h put into the source, built with otok.cmake: libffi.lib, or libffi-8.dll
-- with its import library libffi-8.lib, and ffi.h, ffitarget.h.
function build(slice, options, deps)
    otok.copy(slice.recipe .. "/CMakeLists.txt", slice.source .. "/CMakeLists.txt")
    otok.copy(slice.recipe .. "/fficonfig.h", slice.source .. "/fficonfig.h")
    otok.cmake{}
    local p = slice.prefix
    if slice.linkage == "dynamic" then
        return { libraries = { ffi = { link = p .. "/lib/libffi-8.lib", runtime = p .. "/bin/libffi-8.dll" } }, headers = p .. "/include" }
    end
    return { libraries = { ffi = p .. "/lib/libffi.lib" }, headers = p .. "/include" }
end
