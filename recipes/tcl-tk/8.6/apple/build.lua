-- Tcl, then Tk for Aqua against Tcl's source and build trees, each with its unix/configure in a build directory of its
-- own, installed into slice.prefix: the libraries, tclsh and wish, the headers, the script libraries with their message
-- catalogs and time zone data. Not Tcl's bundled packages (pkgs/: Itcl, Thread, TDBC, SQLite), docs or Tk's demos.
-- The libraries get `@rpath/` install names (DYLIB_INSTALL_DIR of their makefiles) and no RPATH of their own to the prefix
-- (--disable-rpath); tclsh and wish find them through the RPATH @loader_path/../lib.

function build(slice, options, deps)
    local tcl_build = slice.build .. "/tcl"
    local tk_build = slice.build .. "/tk"
    otok.mkdir(tcl_build)
    otok.mkdir(tk_build)
    local ldflags = slice.toolchain.env.LDFLAGS
    local env = { LDFLAGS = (ldflags and ldflags .. " " or "") .. "-Wl,-rpath,@loader_path/../lib" }
    otok.autotools{
        configure = slice.source .. "/unix/configure",
        cwd = tcl_build,
        env = env,
        args = { "--enable-threads", "--disable-rpath" },
        targets = { "DYLIB_INSTALL_DIR=@rpath", "install-binaries", "install-libraries", "install-msgs", "install-tzdata",
            "install-headers" },
    }
    otok.autotools{
        configure = slice.source .. "/tk/unix/configure",
        cwd = tk_build,
        env = env,
        args = { "--with-tcl=" .. tcl_build, "--enable-threads", "--disable-rpath", "--enable-aqua" },
        targets = { "DYLIB_INSTALL_DIR=@rpath", "install-binaries", "install-libraries", "install-headers" },
    }
    -- tclConfig.sh and tkConfig.sh, for extensions built by configure, name the build's directories and prefix, wrong
    -- once the tree is moved, and a file read by `.` cannot name paths relative to itself; consumers find Tcl and Tk by
    -- lib/pkgconfig/tcl.pc and tk.pc, which otok makes relative to themselves (Python's configure does)
    otok.remove(slice.prefix .. "/lib/tclConfig.sh")
    otok.remove(slice.prefix .. "/lib/tkConfig.sh")
    -- the SDK's libz has no pkg-config file, which pkg-config would look for, for --cflags too: tcl.pc links it in
    -- Libs.private alone
    local pc = slice.prefix .. "/lib/pkgconfig/tcl.pc"
    otok.write(pc, (otok.read(pc):gsub("\nRequires%.private: zlib[^\n]*", "")))
    return { tree = slice.prefix }
end
