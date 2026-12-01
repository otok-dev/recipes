-- libmpdec through its own configure and make, the C library alone: libmpdec.a and mpdecimal.h.
function build(slice, options, deps)
    otok.autotools{ args = { "--disable-cxx" } }
    local p = slice.prefix
    return { libraries = { mpdec = p .. "/lib/libmpdec.a" }, headers = p .. "/include" }
end
