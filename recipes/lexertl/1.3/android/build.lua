-- lexertl14: its headers (include/lexertl, what upstream's CMake installs); header-only, nothing to build.
function build(slice, options, deps)
    local p = slice.prefix
    otok.copy(slice.source .. "/include/lexertl", p .. "/include/lexertl")
    return { libraries = {}, headers = p .. "/include" }
end
