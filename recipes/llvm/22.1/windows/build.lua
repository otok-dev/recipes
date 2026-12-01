-- A part of the release binaries of the build machine: the archive holds every LLVM tool and the static libraries, and
-- a project delivering this tool gets the whole prefix. libclang.dll and clang.exe load nothing but Windows' own DLLs.
-- Clang's builtin headers (stddef.h, the intrinsics) are in lib/clang/<major>/include, where libclang would find them
-- (<dll dir>/../lib/clang/<major>), but LLVM 22's driver adds the include directory of a resource directory of its
-- own (a relative lib/clang/<major>), so a consumer passes -resource-dir=<prefix>/lib/clang/<major>. The licenses go
-- into licenses/.
function build(slice, options, deps)
    local r = slice.resources
    local release = r.windows_x86_64 or r.windows_arm64
    if not release then error("LLVM publishes no release binaries for this build machine") end
    local p = slice.prefix
    local major = slice.version:match("^(%d+)%.")
    for _, file in ipairs{ "libclang.dll", "clang.exe" } do
        otok.copy(release .. "/bin/" .. file, p .. "/bin/" .. file)
    end
    local resources = "lib/clang/" .. major .. "/include"
    otok.copy(release .. "/" .. resources, p .. "/" .. resources)
    for _, project in ipairs{ "llvm", "clang" } do
        otok.copy(slice.source .. "/" .. project .. "/LICENSE.TXT", p .. "/licenses/" .. project .. "/LICENSE.TXT")
    end
    return { programs = { clang = p .. "/bin/clang.exe" } }
end
