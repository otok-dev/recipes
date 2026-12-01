-- A part of the release binaries of the build machine: the archive holds every LLVM tool and the static libraries, and
-- a project delivering this tool gets the whole prefix. libclang and clang load the C and C++ runtimes and the
-- system's zlib only. bin/clang of the archive is a link to clang-<major>, copied as the file; libclang.so.<version>
-- is copied as lib/libclang.so, the name the Python bindings (clang.cindex) look for in a directory. Clang's builtin
-- headers (stddef.h, the intrinsics) are in lib/clang/<major>/include, where libclang would find them
-- (<lib dir>/clang/<major>), but LLVM 22's driver adds the include directory of a resource directory of its own (a
-- relative lib/clang/<major>), so a consumer passes -resource-dir=<prefix>/lib/clang/<major>. The licenses go into
-- licenses/.
function build(slice, options, deps)
    local r = slice.resources
    local release = r.linux_x86_64 or r.linux_arm64
    if not release then error("LLVM publishes no release binaries for this build machine (glibc only)") end
    local p = slice.prefix
    local major = slice.version:match("^(%d+)%.")
    otok.copy(release .. "/bin/clang-" .. major, p .. "/bin/clang")
    otok.copy(release .. "/lib/libclang.so." .. slice.version, p .. "/lib/libclang.so")
    local resources = "lib/clang/" .. major .. "/include"
    otok.copy(release .. "/" .. resources, p .. "/" .. resources)
    for _, project in ipairs{ "llvm", "clang" } do
        otok.copy(slice.source .. "/" .. project .. "/LICENSE.TXT", p .. "/licenses/" .. project .. "/LICENSE.TXT")
    end
    return { programs = { clang = p .. "/bin/clang" } }
end
