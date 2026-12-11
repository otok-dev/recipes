-- libffi's own configure and make, the library alone: libffi.a and its ffi.h, ffitarget.h beside it. The documentation
-- is not built (it needs texinfo), and the shared library is not wanted for a static Python.
function build(slice, options, deps)
    local args = { "--disable-docs", "--disable-multi-os-directory" }
    if slice.arch == "arm64_32" then
        -- arm64_32 is AArch64 with 32-bit pointers, which libffi's aarch64 port handles (__ILP32__); the host otok gives
        -- autotools for it, arm-apple-darwin, would build the 32-bit ARM port, all of it behind __arm__, into nothing.
        -- configure takes the last --host.
        args[#args + 1] = "--host=aarch64-apple-darwin"
    end
    otok.autotools{ args = args }
    local p = slice.prefix
    return { libraries = { ffi = p .. "/lib/libffi.a" }, headers = p .. "/include" }
end
