# The build of libffi with MSVC for the otok recipe (libffi has none of its own for cl but msvcc.sh under a POSIX shell):
# the generic sources and those of the architecture, x64 (X86_WIN64) or arm64 (ARM_WIN64), the assembler of each run
# through cl's preprocessor and then ml64 or armasm64, as msvcc.sh does. Static or dynamic (libffi-8.dll, the name
# libtool gives it, with libffi-8.lib); headers ffi.h and ffitarget.h. Under libffi's license (MIT).
cmake_minimum_required(VERSION 3.20)
project(libffi VERSION 3.4.7 LANGUAGES C)

if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(ARM64|arm64|aarch64)$" OR CMAKE_C_COMPILER_ARCHITECTURE_ID STREQUAL "ARM64")
  set(FFI_ARCH aarch64)
  set(FFI_ASM_SOURCE src/aarch64/win64_armasm.S)
  set(FFI_C_SOURCES src/aarch64/ffi.c)
  enable_language(ASM_MARMASM)
  set(FFI_ASM_LANGUAGE ASM_MARMASM)
else()
  set(FFI_ARCH x86)
  set(FFI_ASM_SOURCE src/x86/win64_intel.S)
  set(FFI_C_SOURCES src/x86/ffiw64.c)
  enable_language(ASM_MASM)
  set(FFI_ASM_LANGUAGE ASM_MASM)
endif()

# ffi.h from its template, as configure fills it, and ffitarget.h: the same for x64 and arm64, since the consumer gets one
# include/ for both (otok's Windows target): ffi.h names the target by the compiler's architecture, and ffitarget.h
# includes the one of that architecture, both installed as ffitarget-x86.h and ffitarget-aarch64.h
set(VERSION ${PROJECT_VERSION})
set(HAVE_LONG_DOUBLE 0)
set(FFI_EXEC_TRAMPOLINE_TABLE 0)
set(generated ${CMAKE_CURRENT_BINARY_DIR}/include)
file(READ include/ffi.h.in ffi_h)
set(target_block "#ifndef @TARGET@\n#define @TARGET@\n#endif\n")
string(FIND "${ffi_h}" "${target_block}" found)
if(found EQUAL -1)
  message(FATAL_ERROR "ffi.h.in no longer names its target as expected")
endif()
string(REPLACE "${target_block}"
  "#if defined(_M_ARM64)\n#ifndef ARM_WIN64\n#define ARM_WIN64\n#endif\n#else\n#ifndef X86_WIN64\n#define X86_WIN64\n#endif\n#endif\n"
  ffi_h "${ffi_h}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/ffi.h.in "${ffi_h}")
configure_file(${CMAKE_CURRENT_BINARY_DIR}/ffi.h.in ${generated}/ffi.h @ONLY)
configure_file(src/x86/ffitarget.h ${generated}/ffitarget-x86.h COPYONLY)
configure_file(src/aarch64/ffitarget.h ${generated}/ffitarget-aarch64.h COPYONLY)
file(WRITE ${generated}/ffitarget.h
  "/* The ffitarget.h of the architecture (written by the otok recipe's CMakeLists.txt) */\n"
  "#if defined(_M_ARM64)\n#include \"ffitarget-aarch64.h\"\n#else\n#include \"ffitarget-x86.h\"\n#endif\n")
configure_file(fficonfig.h ${generated}/fficonfig.h COPYONLY)

set(includes ${generated} ${CMAKE_CURRENT_SOURCE_DIR}/include ${CMAKE_CURRENT_SOURCE_DIR}/src/${FFI_ARCH})
set(dll_define "")
if(BUILD_SHARED_LIBS)
  set(dll_define /DFFI_BUILDING_DLL)
else()
  set(dll_define /DFFI_STATIC_BUILD)
endif()

# the assembler through cl's preprocessor: it includes fficonfig.h and ffi.h and expands their macros
set(asm ${CMAKE_CURRENT_BINARY_DIR}/win64.asm)
set(include_flags "")
foreach(dir IN LISTS includes)
  list(APPEND include_flags /I${dir})
endforeach()
add_custom_command(OUTPUT ${asm}
  COMMAND ${CMAKE_C_COMPILER} /nologo /EP /P /Fi${asm} ${include_flags} ${dll_define} /DFFI_BUILDING
    ${CMAKE_CURRENT_SOURCE_DIR}/${FFI_ASM_SOURCE}
  DEPENDS ${FFI_ASM_SOURCE} ${generated}/ffi.h ${generated}/fficonfig.h
  VERBATIM)
set_source_files_properties(${asm} PROPERTIES LANGUAGE ${FFI_ASM_LANGUAGE})

add_library(ffi
  src/prep_cif.c src/types.c src/raw_api.c src/java_raw_api.c src/closures.c src/tramp.c
  ${FFI_C_SOURCES} ${asm})
target_include_directories(ffi PRIVATE ${includes})
target_compile_definitions(ffi PRIVATE FFI_BUILDING LIBFFI_VERSION_TEXT="${PROJECT_VERSION}"
  $<IF:$<BOOL:${BUILD_SHARED_LIBS}>,FFI_BUILDING_DLL,FFI_STATIC_BUILD>)
if(BUILD_SHARED_LIBS)
  set_target_properties(ffi PROPERTIES OUTPUT_NAME libffi-8)
else()
  set_target_properties(ffi PROPERTIES OUTPUT_NAME libffi)
endif()
if(FFI_ARCH STREQUAL "x86")
  # ml64 assembles one object; the SEH directives of the source need no option
  set_source_files_properties(${asm} PROPERTIES COMPILE_OPTIONS "/nologo")
endif()

install(TARGETS ffi RUNTIME DESTINATION bin LIBRARY DESTINATION lib ARCHIVE DESTINATION lib)
install(FILES ${generated}/ffi.h ${generated}/ffitarget.h ${generated}/ffitarget-x86.h ${generated}/ffitarget-aarch64.h
  DESTINATION include)
