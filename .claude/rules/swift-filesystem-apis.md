# Swift file system APIs

Before writing or reviewing Swift that touches the file system, invoke the
**`swift-filesystem-apis`** skill. The URL-era APIs are not always drop-in
replacements for the NSString-era ones. The skill separates documented API
guidance from observed Darwin behavior and covers file-URL construction, path
representations, existence checks and atomic operations, files whose bytes may
not be local, symlink caveats, and POSIX boundaries. Read it there rather than
working from memory.

Invoke it when the work involves any of:

- `FileManager`, or `URL` path construction
- reading, writing, moving, deleting, or enumerating files
- `fileExists`, `checkResourceIsReachable`, or `resourceValues`
- `url.path` / `path(percentEncoded:)`, or handing a path to a POSIX/C API
- catching `CocoaError` for a missing file, permissions, or disk space
- accessing any user-chosen tree, because even listing, metadata, and existence
  checks can block on or materialize cloud or File Provider state. Do not infer
  locality from a path prefix: `~/Desktop` and `~/Documents` can be managed by
  iCloud when the user enables Desktop & Documents sync
