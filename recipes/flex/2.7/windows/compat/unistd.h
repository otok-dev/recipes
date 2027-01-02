/* The <unistd.h> flex needs from MSVC's C library, for building flex on Windows (the otok recipe apotocki/flex):
 * isatty, fileno, dup, dup2, close and unlink of <io.h>; its scanner scan.c includes it too. Since 2.7.24 main.c
 * also uses S_ISREG and lstat, which MSVC's <sys/stat.h> lacks: Windows has no symbolic links to tell apart, so
 * lstat is stat. */
#ifndef OTOK_FLEX_UNISTD_H
#define OTOK_FLEX_UNISTD_H
#include <io.h>
#include <process.h>
#include <sys/stat.h>
#ifndef S_ISREG
#define S_ISREG(mode) (((mode) & _S_IFMT) == _S_IFREG)
#endif
#define lstat(path, buf) stat(path, buf)
/* In 2.7.31 main.c deletes a failed run's files by fstatat and unlinkat on the descriptor of their directory;
 * Windows has none (the patch gives open_directory_of() only AT_FDCWD), so the name is used as it is. */
#define AT_FDCWD (-100)
#define AT_SYMLINK_NOFOLLOW 0
#define fstatat(dirfd, path, buf, flags) stat(path, buf)
#define unlinkat(dirfd, path, flags) unlink(path)
#endif
