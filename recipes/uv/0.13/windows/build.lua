-- The release binaries of the build machine: uv.exe and uvx.exe of the release archive, into the prefix's bin/.
-- uv needs nothing beside them; it finds Python through the paths it is given, never by a registry of its own
-- choosing for the project.
function build(slice, options, deps)
    local r = slice.resources
    local release = r.windows_x86_64 or r.windows_arm64
    if not release then error("uv publishes no release binaries for this build machine") end
    local bin = slice.prefix .. "/bin"
    otok.copy(release .. "/uv.exe", bin .. "/uv.exe")
    otok.copy(release .. "/uvx.exe", bin .. "/uvx.exe")
    return { programs = { uv = bin .. "/uv.exe", uvx = bin .. "/uvx.exe" } }
end
