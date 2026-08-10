/*
 * Plain-C view of the unrar API for Swift.
 *
 * unrar ships dll.hpp, which is C++: it uses `wchar_t` as a builtin, pulls in
 * Windows spellings (UINT, LPARAM, HANDLE) and cannot be parsed as C. Importing
 * it directly into a Clang module fails with a wall of "unknown type name".
 *
 * The library itself exports everything under `extern "C"` (dll.hpp:173), so
 * the ABI is plain C and only the *declarations* need restating. That is what
 * this header is: the subset AnyZip uses, spelled in C.
 *
 * The struct layouts are copied verbatim from unrar 7.1.3 dll.hpp and must stay
 * byte-identical — a mismatched field order here is silent memory corruption,
 * not a compile error. Re-check them when bumping UNRAR_VERSION in
 * Scripts/build-clibs.sh.
 */

#ifndef ANYZIP_UNRAR_SHIM_H
#define ANYZIP_UNRAR_SHIM_H

#include <wchar.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ---- Error codes ---- */
#define ERAR_SUCCESS 0
#define ERAR_END_ARCHIVE 10
#define ERAR_NO_MEMORY 11
#define ERAR_BAD_DATA 12
#define ERAR_BAD_ARCHIVE 13
#define ERAR_UNKNOWN_FORMAT 14
#define ERAR_EOPEN 15
#define ERAR_ECREATE 16
#define ERAR_ECLOSE 17
#define ERAR_EREAD 18
#define ERAR_EWRITE 19
#define ERAR_SMALL_BUF 20
#define ERAR_UNKNOWN 21
#define ERAR_MISSING_PASSWORD 22
#define ERAR_EREFERENCE 23
#define ERAR_BAD_PASSWORD 24
#define ERAR_LARGE_DICT 25

/* ---- Open modes ---- */
/* Unsigned: these land in OpenMode, and Swift will not narrow an Int32 for us. */
#define RAR_OM_LIST 0U
#define RAR_OM_EXTRACT 1U
#define RAR_OM_LIST_INCSPLIT 2U

/* ---- Operations for RARProcessFile ---- */
#define RAR_SKIP 0
#define RAR_TEST 1
#define RAR_EXTRACT 2

/* ---- Header flags ---- */
#define RHDF_SPLITBEFORE 0x01U
#define RHDF_SPLITAFTER 0x02U
#define RHDF_ENCRYPTED 0x04U
#define RHDF_SOLID 0x10U
#define RHDF_DIRECTORY 0x20U

struct RAROpenArchiveData {
    char *ArcName;
    unsigned int OpenMode;
    unsigned int OpenResult;
    char *CmtBuf;
    unsigned int CmtBufSize;
    unsigned int CmtSize;
    unsigned int CmtState;
};

/*
 * The Ex variant, not the plain one: only this carries PackSizeHigh /
 * UnpSizeHigh, without which any entry over 4 GB reports a truncated size.
 */
struct RARHeaderDataEx {
    char ArcName[1024];
    wchar_t ArcNameW[1024];
    char FileName[1024];
    wchar_t FileNameW[1024];
    unsigned int Flags;
    unsigned int PackSize;
    unsigned int PackSizeHigh;
    unsigned int UnpSize;
    unsigned int UnpSizeHigh;
    unsigned int HostOS;
    unsigned int FileCRC;
    unsigned int FileTime;
    unsigned int UnpVer;
    unsigned int Method;
    unsigned int FileAttr;
    char *CmtBuf;
    unsigned int CmtBufSize;
    unsigned int CmtSize;
    unsigned int CmtState;
    unsigned int DictSize;
    unsigned int HashType;
    char Hash[32];
    unsigned int RedirType;
    wchar_t *RedirName;
    unsigned int RedirNameSize;
    unsigned int DirTarget;
    unsigned int MtimeLow;
    unsigned int MtimeHigh;
    unsigned int CtimeLow;
    unsigned int CtimeHigh;
    unsigned int AtimeLow;
    unsigned int AtimeHigh;
    wchar_t *ArcNameEx;
    unsigned int ArcNameExSize;
    wchar_t *FileNameEx;
    unsigned int FileNameExSize;
    unsigned int Reserved[982];
};

/* HANDLE is a plain opaque pointer on non-Windows; PASCAL expands to nothing. */
void *RAROpenArchive(struct RAROpenArchiveData *ArchiveData);
int RARCloseArchive(void *hArcData);
int RARReadHeaderEx(void *hArcData, struct RARHeaderDataEx *HeaderData);
int RARProcessFile(void *hArcData, int Operation, char *DestPath, char *DestName);
void RARSetPassword(void *hArcData, char *Password);

#ifdef __cplusplus
}
#endif

#endif /* ANYZIP_UNRAR_SHIM_H */
