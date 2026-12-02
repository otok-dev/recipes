-- Tcl, then Tk against Tcl's source and build trees, each with its unix/configure in a build directory of its own,
-- installed into slice.prefix: the libraries, tclsh and wish, the headers, the script libraries with their message
-- catalogs and time zone data. Not Tcl's bundled packages (pkgs/: Itcl, Thread, TDBC, SQLite), docs or Tk's demos.
-- Their own RPATH to the prefix is off (--disable-rpath): otok.autotools gives the libraries $ORIGIN, and tclsh and wish
-- $ORIGIN/../lib besides, where the libraries are.

function build(slice, options, deps)
    local tcl_build = slice.build .. "/tcl"
    local tk_build = slice.build .. "/tk"
    otok.mkdir(tcl_build)
    otok.mkdir(tk_build)
    -- for the programs of bin/, after the toolchain's flags, to which otok.autotools adds the dependencies' and $ORIGIN;
    -- the shell of configure and make each take one level of the $ (build-lua-api.md 6.2)
    local ldflags = slice.toolchain.env.LDFLAGS
    local env = { LDFLAGS = (ldflags and ldflags .. " " or "") .. "-Wl,-rpath,\\$$ORIGIN/../lib" }
    otok.autotools{
        configure = slice.source .. "/unix/configure",
        cwd = tcl_build,
        env = env,
        args = { "--enable-threads", "--disable-rpath" },
        targets = { "install-binaries", "install-libraries", "install-msgs", "install-tzdata", "install-headers" },
    }
    otok.autotools{
        configure = slice.source .. "/tk/unix/configure",
        cwd = tk_build,
        env = env,
        args = { "--with-tcl=" .. tcl_build, "--enable-threads", "--disable-rpath", "--disable-xss", "--enable-xft" },
        targets = { "install-binaries", "install-libraries", "install-headers" },
    }
    -- tclConfig.sh and tkConfig.sh, for extensions built by configure, name the build's directories and prefix, wrong
    -- once the tree is moved, and a file read by `.` cannot name paths relative to itself; consumers find Tcl and Tk by
    -- lib/pkgconfig/tcl.pc and tk.pc, which otok makes relative to themselves (Python's configure does)
    otok.remove(slice.prefix .. "/lib/tclConfig.sh")
    otok.remove(slice.prefix .. "/lib/tkConfig.sh")
    -- zlib is inside libtcl, hidden (--exclude-libs): tcl.pc requires nothing of it, which pkg-config would otherwise look
    -- for even for --cflags
    local pc = slice.prefix .. "/lib/pkgconfig/tcl.pc"
    local text, n = otok.read(pc):gsub("\nRequires%.private: zlib[^\n]*", "")
    local fixed, m = text:gsub("(\nLibs%.private:[^\n]-) %-lz ", "%1 ")
    assert(n == 1 and m == 1, "tcl.pc no longer names zlib as expected")
    otok.write(pc, fixed)
    return { tree = slice.prefix }
end
