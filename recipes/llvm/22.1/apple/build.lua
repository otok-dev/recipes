-- A part of the release binaries: the archive holds every LLVM tool and the static libraries, and a project delivering
-- this tool gets the whole prefix. libclang.dylib and clang load nothing but the system's (/usr/lib). bin/clang of the
-- archive is a link to clang-<major>, copied as the file. Clang's builtin headers (stddef.h, the intrinsics) are in
-- lib/clang/<major>/include, where libclang would find them (<lib dir>/clang/<major>), but LLVM 22's driver adds the
-- include directory of a resource directory of its own (a relative lib/clang/<major>), so a consumer passes
-- -resource-dir=<prefix>/lib/clang/<major>. The licenses go into licenses/.
function build(slice, options, deps)
    local release = slice.resources.macos_arm64
    if not release then error("LLVM publishes no release binaries of macOS but for Apple silicon") end
    local p = slice.prefix
    local major = slice.version:match("^(%d+)%.")
    otok.copy(release .. "/bin/clang-" .. major, p .. "/bin/clang")
    otok.copy(release .. "/lib/libclang.dylib", p .. "/lib/libclang.dylib")
    local resources = "lib/clang/" .. major .. "/include"
    otok.copy(release .. "/" .. resources, p .. "/" .. resources)
    for _, project in ipairs{ "llvm", "clang" } do
        otok.copy(slice.source .. "/" .. project .. "/LICENSE.TXT", p .. "/licenses/" .. project .. "/LICENSE.TXT")
    end
    return { programs = { clang = p .. "/bin/clang" } }
end
