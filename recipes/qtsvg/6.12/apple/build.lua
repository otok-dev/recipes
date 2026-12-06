-- Qt SVG's CMake build against qtbase's tree (found by CMAKE_PREFIX_PATH, which holds the prefixes of the dependencies),
-- without examples, tests or an SBOM, with zlib of the SDK. What it installs is the tree of its own files beside
-- qtbase's: lib/QtSvg.framework, lib/QtSvgWidgets.framework, lib/cmake/Qt6Svg*, plugins/imageformats/libqsvg.dylib,
-- plugins/iconengines/libqsvgicon.dylib, mkspecs/modules/, metatypes/, modules/.
function build(slice, options, deps)
    otok.cmake{ defines = {
        QT_BUILD_EXAMPLES = false, QT_BUILD_TESTS = false, QT_BUILD_BENCHMARKS = false, QT_GENERATE_SBOM = false,
    } }
    return { tree = slice.prefix }
end
