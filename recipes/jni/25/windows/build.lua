-- The JNI headers of OpenJDK: jni.h of java.base and the jni_md.h of the system (windows/ on Windows, unix/ elsewhere),
-- what a native library implementing or calling Java methods includes; header-only, nothing to build.
-- The same file in every variant: keep them identical.
function build(slice, options, deps)
    local include = slice.prefix .. "/include"
    local base = slice.source .. "/src/java.base"
    otok.copy(base .. "/share/native/include/jni.h", include .. "/jni.h")
    local system = slice.os == "windows" and "windows" or "unix"
    otok.copy(base .. "/" .. system .. "/native/include/jni_md.h", include .. "/jni_md.h")
    return { libraries = {}, headers = include }
end
