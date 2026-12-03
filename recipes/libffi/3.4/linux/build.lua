-- libffi's own configure and make, the library alone: libffi.a or libffi.so and its ffi.h, ffitarget.h beside it, in
-- lib/ (not lib64/: --disable-multi-os-directory). The documentation is not built (it needs texinfo).
function build(slice, options, deps)
    otok.autotools{ args = { "--disable-docs", "--disable-multi-os-directory" } }
    local p = slice.prefix
    local library = slice.linkage == "dynamic" and "/lib/libffi.so" or "/lib/libffi.a"
    return { libraries = { ffi = p .. library }, headers = p .. "/include" }
end
