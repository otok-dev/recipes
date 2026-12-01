-- libffi's own configure and make, the library alone: libffi.a and its ffi.h, ffitarget.h beside it. The documentation
-- is not built (it needs texinfo), and the shared library is not wanted for a static Python.
function build(slice, options, deps)
    otok.autotools{ args = { "--disable-docs", "--disable-multi-os-directory" } }
    local p = slice.prefix
    return { libraries = { ffi = p .. "/lib/libffi.a" }, headers = p .. "/include" }
end
