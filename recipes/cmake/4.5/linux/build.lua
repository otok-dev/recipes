-- The release binaries of the build machine, copied whole into the prefix: cmake finds its modules (share/cmake-4.5)
-- beside its bin/. Kitware's are for glibc: on a machine of musl (no resource active) CMake is built from source, by
-- its bootstrap and the make of the toolchain (not Ninja, whose recipe builds with CMake), without OpenSSL (a build tool
-- here: the builds run offline).
function build(slice, options, deps)
    local r = slice.resources
    local release = r.linux_x86_64 or r.linux_arm64
    local p = slice.prefix
    if release then
        for _, dir in ipairs{ "bin", "share" } do
            otok.copy(release .. "/" .. dir, p .. "/" .. dir)
        end
    else
        local make = slice.toolchains.make
        otok.run({ slice.source .. "/bootstrap", "--prefix=" .. p, "--parallel=" .. slice.jobs, "--",
                   "-DCMAKE_USE_OPENSSL=OFF", "-DBUILD_TESTING=OFF", "-DCMAKE_BUILD_TYPE=Release" },
                 { cwd = slice.build, env = { MAKE = make, CC = slice.toolchain.cc, CXX = slice.toolchain.cxx } })
        otok.make{ "install", cwd = slice.build }
    end
    return { programs = { cmake = p .. "/bin/cmake", ctest = p .. "/bin/ctest", cpack = p .. "/bin/cpack" } }
end
