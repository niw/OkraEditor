---
name: swift-filesystem-apis
description: "Modern Swift file system APIs — URL construction, percent encoding and path strings, existence checks, CocoaError codes, and iCloud / File Provider files whose bytes may not be local. Read it before writing or reviewing Swift that touches the file system: FileManager, a URL built from a path string, reading, writing, moving, deleting or enumerating files, fileExists, or handing a path to a POSIX/C API. The URL-era APIs are not always drop-in replacements for the NSString-era ones, so check here rather than working from memory."
---

# Modern Swift file system APIs

Baseline: iOS 16 / macOS 13 / tvOS 16 / watchOS 9.

This guide distinguishes documented API behavior from measured implementation
behavior. A statement labeled **observed** or **measured** is useful for choosing
an implementation, but it is not an API guarantee. Keep a regression test when
correctness depends on one of those statements, and verify it on every supported
OS family and deployment target.

## 1. Make `URL` the currency type

Do not use an `NSURL`- or `NSString`-derived API when a Swift-native replacement
exists. Build `URL`s at the boundary (CLI arguments, config files, C interop) and
convert back to `String` only where the call being made needs one, as §2 spells
out. Almost every percent-encoding headache comes from round-tripping through
`String`.

| Don't | Do |
|---|---|
| `URL(fileURLWithPath:)`, `URL(fileURLWithPath:isDirectory:)`, and their `relativeTo:` overloads | `URL(filePath:directoryHint:)`, `URL(filePath:directoryHint:relativeTo:)` |
| `appendingPathComponent(_:)`, `appendingPathComponent(_:isDirectory:)` | `appending(path:directoryHint:)` / `appending(component:)` |
| `NSTemporaryDirectory()`, `NSHomeDirectory()`, `NSSearchPathForDirectoriesInDomains(_:_:_:)`, `FileManager.default.urls(for:in:).first!` | `URL.temporaryDirectory`, `.homeDirectory`, `.documentsDirectory`, `.cachesDirectory`, `.applicationSupportDirectory` |
| `url.path()` handed to a file system API | A decoded form — `.path` or `path(percentEncoded: false)`, chosen per §2 |
| Any `FileManager` method taking `atPath:` that has an `at url:` overload | The `at url:` overload — but see §5 for observed symlink caveats |
| `NSString` path helpers via `(str as NSString)` — `appendingPathComponent(_:)`, `deletingLastPathComponent`, `standardizingPath` | Build a `URL` and use its methods |

**Recognizing one:** the Objective-C selector shape gives it away — a
`fileURLWith…` or `stringBy…` prefix, an `atPath:` or `isDirectory:` label, an
`NS`-prefixed free function. The Swift-native replacements read `filePath:`,
`directoryHint:`, `appending(path:)`, `appending(component:)`, `at url:`, or a
static property on `URL`.

These are `NSURL`-derived too, but keep using them — there is no Swift-native
replacement: `lastPathComponent`, `pathExtension`, `deletingLastPathComponent()`,
`appendingPathExtension(_:)`, `standardizedFileURL`, `resolvingSymlinksInPath()`.
Likewise `NSFileCoordinator` (§3.7) and `NSUnderlyingErrorKey` (§3.4) are the
current names, prefix and all.

### 1.1 Append to a `URL`, never join `String`s on `"/"`

`URL(filePath:).standardizedFileURL` plus `appending(component:)` collapses
duplicate and trailing separators for you. A hand-written join is one more place
to get separators wrong. A `String` path is correct only where the value *is* a
string by definition — an entry path recorded inside an archive or a manifest,
say — not merely because a POSIX call is the destination.

### 1.2 Always pass `directoryHint` when you know the answer

The old `appendingPathComponent(_:)` hit the file system on every call to decide
whether the component was a directory. The new API makes that explicit:

| Value | Behavior |
|---|---|
| `.inferFromPath` | **Default.** Trailing slash means directory. No disk access. |
| `.isDirectory` | Treat the path as a directory. Does not validate the disk. |
| `.notDirectory` | Treat the path as a non-directory. Does not validate the disk. |
| `.checkFileSystem` | Old behavior. Stats the path. Use only when genuinely unknown. |

The distinction is not cosmetic: directory URLs carry a trailing slash, which
changes how relative URLs resolve against them.

```swift
let cache = URL.documentsDirectory.appending(path: "cache", directoryHint: .isDirectory)
let file = cache.appending(component: "index.json")
```

## 2. Percent encoding and path strings

`URL` serves both network and file URLs. For a network URL the RFC 3986
percent-encoded form is the correct component representation, so `path()` returns
the encoded form by default. That form is **not** a file system path.

Three spellings, three results. Measured on a URL built for `/tmp/a b` with
`directoryHint: .isDirectory`:

| Expression | Result | Notes |
|---|---|---|
| `url.path()` | `/tmp/a%20b/` | Encoded. Never a file system path. |
| `url.path(percentEncoded: false)` | `/tmp/a b/` | Decoded, keeps the trailing slash. |
| `url.path` | `/tmp/a b` | Decoded, drops the trailing slash. Same string `withUnsafeFileSystemRepresentation` produces. |

That trailing slash is not cosmetic. POSIX requires a path ending in `/` to
resolve to a directory, so with a directory URL in hand:

- `stat` and `lstat` on `file.txt/` fail with `ENOTDIR`, and `fileExists(atPath:)`
  reports `false` for it.
- `lstat` on `link/`, where `link` is a symlink to a directory, reports the
  directory rather than the link itself.

Foundation is not consistent about it, though, so which call tolerates the slash
is not something to reason about. Measured, every row with the same slashed
string:

| Call, given a slashed path | Result |
|---|---|
| `fileExists(atPath:)`, `contentsOfDirectory(atPath:)`, `setAttributes(_:ofItemAtPath:)`, naming a directory that exists | fine |
| `fileExists(atPath:)`, naming a **file** that exists | `false` |
| `removeItem(atPath:)`, naming a file that exists | throws 512 |
| `createFile(atPath:contents:)`, `Data.write(to:)`, `moveItem(atPath:toPath:)`, `createDirectory(atPath:withIntermediateDirectories:)` | fine, the slash is ignored |
| `String.write(toFile:atomically:encoding:)`, `copyItem(atPath:toPath:)` destination, `createSymbolicLink(atPath:withDestinationPath:)` | throw 4 |
| `copyItem(atPath:toPath:)` source, naming a file | throws 256 |

`createFile` and `Data.write` ignore the slash while `String.write(toFile:atomically:encoding:)`
rejects it, and `moveItem` ignores it while `copyItem` rejects it. None of that
is derivable, so treat it as one rule instead: **pass `.path` to any path-string
argument.** Reach for `path(percentEncoded: false)` only where the trailing slash
is the payload — a directory path something else will concatenate onto, or text
for a human.

Avoid the problem instead of managing it:

- **Stay inside Foundation.** Pass `URL` all the way through and no path string
  appears in your code, so the choice above never has to be made.
- **For POSIX / C APIs, do not go through `String` at all.** Use
  `withUnsafeFileSystemRepresentation`, which handles decoding and normalization:

  ```swift
  url.withUnsafeFileSystemRepresentation { filePath in
      guard let filePath else {
          return
      }
      let descriptor = open(filePath, O_RDONLY)
      // ...
  }
  ```

- **For display, do not show a raw path.** Use `url.lastPathComponent` or
  `FileManager.default.displayName(atPath:)`.

If a codebase needs more than one of these shapes, wrap each of them once as a
`URL` extension — the C-pointer form, the `.path`-equivalent string a POSIX
wrapper needs, the text for log lines — and let call sites pick a named helper
instead of re-deciding the encoding question every time.

## 3. Existence checks

`fileExists(atPath:)` is not atomic and follows symlinks (a dangling symlink
reports `false`). That does not make it forbidden. It makes it **advisory**.

### 3.1 Decision rule

If you deleted the `if` and just performed the operation, would anything break?

- **No** → the check is advisory. Use `fileExists`. Move on.
- **Yes** → the check is load-bearing. Rewrite it as a single atomic operation (§3.3).

### 3.2 Advisory uses — `fileExists` is correct here

- Showing whether an ordinary local cache path currently exists
- Reporting whether a cache exists in a settings screen
- Preflight validation before an expensive operation
- Logging and diagnostics

A race just means the information is slightly stale. Nothing corrupts.

### 3.3 Correctness-critical uses — push atomicity into the syscall

Replace check-then-act with a single flagged operation.

```swift
// Fail if it already exists
do {
    try data.write(to: url, options: [.withoutOverwriting])
} catch CocoaError.fileWriteFileExists {
    // Only branch here, after the fact
}

// Overwrite atomically
try data.write(to: url, options: [.atomic])

// Atomic replace preserving metadata
_ = try FileManager.default.replaceItemAt(url, withItemAt: temporaryURL)

// mkdir -p is already idempotent — never precheck this
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

// Delete
do {
    try FileManager.default.removeItem(at: url)
} catch CocoaError.fileNoSuchFile {
    // Already gone, which is the outcome we wanted
}
```

To claim a previously unused name atomically, go one level down and use exclusive
create — `[.create, .exclusiveCreate]` is `O_CREAT | O_EXCL`:

```swift
import System

let descriptor = try FileDescriptor.open(
    lockPath, .writeOnly,
    options: [.create, .exclusiveCreate],
    permissions: .ownerReadWrite
)
defer {
    try? descriptor.close()
}
```

That is only the acquisition primitive, not a complete single-instance protocol.
A persistent lock file needs an ownership format, stale-lock and crash recovery,
careful unlinking, and a rule for when the name may be reclaimed. Prefer a kernel
lock when release-on-process-exit is the behavior you need.

### 3.4 Catching "not found" after the fact

Foundation throws **different codes** for the same condition depending on which
API you called. This is the most common source of missed catches — check both:

```swift
extension Error {
    var isFileNotFound: Bool {
        guard let error = self as? CocoaError else {
            return false
        }
        return error.code == .fileNoSuchFile      // FileManager APIs (4)
            || error.code == .fileReadNoSuchFile  // Data(contentsOf:) etc. (260)
    }
}
```

Other codes worth handling explicitly:

| Code | Value | Meaning |
|---|---|---|
| `.fileReadNoPermission` | 257 | Read denied |
| `.fileWriteNoPermission` | 513 | Write denied |
| `.fileWriteFileExists` | 516 | Exclusive create hit an existing file |
| `.fileWriteOutOfSpace` | 640 | Disk full |

When you need the raw `errno`, look for a `POSIXError` under `NSUnderlyingErrorKey`
in the error's `userInfo`.

### 3.5 When existence and type both matter

Skip the `ObjCBool` out-parameter overload — it's awkward on non-Darwin platforms.
Use resource values:

```swift
let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
if values.isDirectory == true {
    // ...
}
```

`.isDirectoryKey` reports `false` for a symlink to a directory, so this is not a
drop-in for `fileExists(atPath:isDirectory:)` when the question is whether the
entry may be treated as a directory — see §5.

### 3.6 `checkResourceIsReachable()` is not a `fileExists` replacement

The two answer different questions, and on some inputs they disagree outright.
The following Darwin behavior has been observed with the same path handed to
both; the symlink details are not documented as a portable contract:

| Input | `fileExists(atPath:)` | `checkResourceIsReachable()` |
|---|---|---|
| Regular file, directory, symlink to a file | `true` | `true` |
| Dangling symlink | `false` | `true` |
| File inside a directory with no permissions | `false` | throws `.fileReadNoPermission` (257) |
| Nothing there | `false` | throws `.fileReadNoSuchFile` (260) |
| Non-file URL | not applicable | documented to return `false`; some Foundation versions throw `.fileReadUnsupportedScheme` (262) |

Two consequences follow:

- **Failure may arrive as an error.** Use `do`/`catch` when "denied" and "absent"
  must stay distinguishable. Use `(try? url.checkResourceIsReachable()) == true`
  only when deliberately collapsing every failure into `false`.
- **They treat symlinks differently.** `fileExists` follows the link and answers
  about the target, so a broken link reads as absent. `checkResourceIsReachable`
  answers about the entry itself, so the same broken link reads as present.
  Substituting one for the other silently inverts the behavior of any walk over a
  tree that contains symlinks.

Use either call only for an advisory reachability decision, such as UI or periodic
maintenance. Neither predicts that a subsequent open will work. If an operation
comes next, perform it directly and handle its failure.

Cloud files add a third answer, and the two representations in §4.1 pull in
opposite directions:

- **Dataless file.** When its parent hierarchy is reachable, the name and metadata
  are there and both calls normally report it present. Neither says anything
  about whether the bytes can be read right now, which is the question you
  probably care about.
- **Promised item.** The item may exist in the user's account without a local
  file-system entry, so ordinary reachability calls can report it missing.

That second case is what `checkPromisedItemIsReachable()` and
`promisedItemResourceValues(forKeys:)` are for: they answer for the promise
rather than for the local file. The SDK header is strict about where they apply —
the URL must have come from the ubiquity APIs, or from a coordinated accessor
opened with `.immediatelyAvailableMetadataOnly` or one of the metadata-only
writing options. Resource keys tied to the contents come back `nil` there.

### 3.7 Where races actually happen

- **Lower risk, not race-free:** the app's own sandbox container, or directories
  only your process touches. Concurrent tasks and threads in the same process can
  still make check-then-act incorrect.
- **Worth handling:** App Group shared containers, iCloud Drive and File Provider
  paths, anything under the user's home on macOS, paths written by helper
  processes or XPC services, locations the user can manipulate in Finder while the
  app runs.
- **Never precheck:** any permission decision made against a path. Symlink
  substitution is a real, exploitable attack. Anchor lookup to an already-open
  directory descriptor. `O_NOFOLLOW` protects only the final component; an
  untrusted multi-component path needs component-by-component descriptor-relative
  traversal or a platform facility that rejects symlinks and path escapes for the
  whole lookup. Plain `openat()` is not sufficient by itself.

For iCloud and shared documents, the intended mechanism is `NSFileCoordinator`,
which coordinates with file presenters and other coordinated access. It does not
turn a check followed by a separate operation into one atomic syscall, and it
does not control uncoordinated code. §4 covers the other half of the problem
there, where the file exists but its bytes do not.

### 3.8 Don't loop `fileExists` over many paths

One directory listing is usually faster than N explicit existence checks and
narrows the race window:

```swift
let existing = Set(
    try FileManager.default.contentsOfDirectory(
        at: directory, includingPropertiesForKeys: [.isRegularFileKey]
    ).map(\.lastPathComponent)
)
let missing = expected.filter { !existing.contains($0) }
```

This is not an atomic snapshot; entries may change while enumeration is in
progress or immediately afterward. Pass `includingPropertiesForKeys:` for values
you'll query afterward so Foundation can prefetch and cache them. The API does
not promise a particular number of underlying syscalls.

## 4. Cloud files whose bytes are not local

A path tells you nothing about whether its bytes are on the disk. iCloud Drive,
third-party File Provider mounts under `~/Library/CloudStorage`, and — once the
user turns on Desktop & Documents sync — `~/Desktop` and `~/Documents` all hand
you ordinary-looking paths whose contents may live only in the cloud.

Those last two are why there is no prefix to match on and no location that is
safely local: they stay where they always were and look like plain directories.
Use provider-supported metadata where available, but keep an `unknown` state —
metadata can be unavailable or stale, and obtaining it can itself block.

### 4.1 Representations you may encounter

**Dataless file** — current iCloud Drive on macOS, and File Provider mounts. When
the parent hierarchy is reachable, the name is present, `stat` succeeds, and
`st_size` is the logical size. While the bytes are absent,
`st_flags & UInt32(SF_DATALESS)` is set (`SF_DATALESS` is `0x40000000`, from
`sys/stat.h`). Reading materializes the file. `SF_DATALESS` is an APFS signal;
its absence does not prove that future I/O is local.

**Promised item** — ubiquity metadata can describe an item whose local file-system
entry does not exist yet. Some older releases have represented this internally
with a hidden `.<name>.icloud` sibling, but that filename is not a public storage
format. Never classify a dot-file by that spelling. Discover promised items via
the ubiquity APIs or `NSMetadataQuery`, then use the promised-item URL APIs.

Directories can be dataless too. Listing one may have to fetch its remote
enumeration even when no child file contents are read.

### 4.2 Metadata access can materialize too

| Call | On a file that is not local |
|---|---|
| `stat`, `lstat`, `resourceValues`, `fileExists` | May avoid fetching the target's contents, but can materialize dataless intermediate directories and block or fail. |
| `contentsOfDirectory` | May materialize the directory's remote enumeration. |
| `open` + `read`, `Data(contentsOf:)`, `String(contentsOf:)`, `FileHandle` | Materializes the requested content. Can block until the fetch finishes and fail when offline. |
| `copyItem`, or anything else that copies bytes | Materializes, because it reads. |
| `NSFileCoordinator` coordinated read | Materializes and waits, unless you pass `.immediatelyAvailableMetadataOnly`. |

Do not assume that a call is cheap merely because it asks for names or metadata.
Any pass over a user-chosen directory can block on remote work or fail because
the provider is offline. The requested resource keys matter too: a key tied to
contents may require more work or be unavailable to a metadata-only promised-item
accessor. Keep these calls off latency-sensitive threads and executors.

### 4.3 Asking for the download state

```swift
let values = try url.resourceValues(forKeys: [
    .isUbiquitousItemKey,
    .ubiquitousItemDownloadingStatusKey,
])
let hasLocalBytes: Bool?
if values.isUbiquitousItem == true,
   let status = values.ubiquitousItemDownloadingStatus
{
    hasLocalBytes = status != .notDownloaded
} else {
    hasLocalBytes = nil // Unknown or not an iCloud ubiquitous item.
}
```

- `.downloaded` means a local copy exists but a newer one sits in the cloud, and
  `.current` means the local copy is the newest known. Testing `== .downloaded`
  therefore misses every file that is fully up to date. Compare against
  `.notDownloaded` when the question is whether any bytes are here.
- A missing status is `unknown`, not `true`. Do not let optional inequality turn
  `nil != .notDownloaded` into a false claim that bytes are local.
- `ubiquitousItemIsDownloadedKey` is deprecated and, in the SDK header's own
  words, never behaved as documented.
- These keys are iCloud-only. On a Dropbox or Google Drive mount
  `isUbiquitousItem` is `false` while the file is still dataless, so the
  APFS-level signal for a dataless target is
  `st_flags & UInt32(SF_DATALESS)`. It works across File Provider vendors on
  APFS, but is not a universal local-versus-remote test; for example, NFS can
  perform network I/O without setting it.
- `.fileSizeKey` is the logical size and is reported even with nothing local.
  `.fileAllocatedSizeKey` reports allocated file-system blocks, not a download
  state. Sparse, compressed, or cloned files are additional reasons it can differ
  from logical size.
- `URL` caches resource values. When polling a download, call
  `removeCachedResourceValue(forKey:)` first, or you keep reading your own stale
  answer.

### 4.4 Materializing on purpose, not by accident

```swift
try FileManager.default.startDownloadingUbiquitousItem(at: url)
try FileManager.default.evictUbiquitousItem(at: url)
```

`startDownloadingUbiquitousItem` only requests the download and returns right
away. Watch `.ubiquitousItemDownloadingStatusKey`, or an `NSMetadataQuery` over
`NSMetadataQueryUbiquitousDocumentsScope`, to learn when it finished.

For the opposite intent, a synchronous scan that must not drag the user's cloud
storage onto the disk can turn materialization off for its current thread. Save
and restore the previous policy, and check every policy operation:

```swift
import Darwin
import Foundation

func withoutMaterializingDatalessFiles<T>(
    _ body: () throws -> T
) throws -> T {
    let previousPolicy = getiopolicy_np(
        IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES,
        IOPOL_SCOPE_THREAD
    )
    guard previousPolicy >= 0 else {
        throw POSIXError(POSIXErrorCode(rawValue: errno)!)
    }
    guard setiopolicy_np(
        IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES,
        IOPOL_SCOPE_THREAD,
        IOPOL_MATERIALIZE_DATALESS_FILES_OFF
    ) == 0 else {
        throw POSIXError(POSIXErrorCode(rawValue: errno)!)
    }

    let result = Result {
        try body()
    }

    guard setiopolicy_np(
        IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES,
        IOPOL_SCOPE_THREAD,
        previousPolicy
    ) == 0 else {
        throw POSIXError(POSIXErrorCode(rawValue: errno)!)
    }
    return try result.get()
}

try withoutMaterializingDatalessFiles {
    // Perform the synchronous scan here.
}
```

With materialization disabled, any operation can fail with `EDEADLK` when the
target or an intermediate path component is dataless; names and metadata are not
guaranteed to remain available. Decide explicitly whether an incomplete backup or
index is a warning or a failed operation. Keep the work on the same dedicated
thread: a Swift task can resume on another thread across an `await`, where the
thread-scoped policy does not follow it. Process-scoped policy affects unrelated
work and requires correspondingly broader coordination.

## 5. Observed symlink caveats for URL APIs

The cases below were measured on Darwin Foundation rather than inferred from a
documented API contract. They justify targeted fallbacks, but they are neither an
exhaustive list nor a promise that every supported OS release behaves identically.

**A symlink to a directory is not a directory, as far as `URL` is concerned.**
`URLResourceKey.isDirectoryKey` reports `false` for it, where `stat(2)` reports
`true`. So `resourceValues(forKeys: [.isDirectoryKey])` is not a drop-in for
`fileExists(atPath:isDirectory:)` when the question is "may I treat this as a
directory" — the `atPath:` call follows the link and answers `true`.

Go past both to `stat`. The `fileExists` overload gets this one right, but it
returns a bare `Bool` alongside its `ObjCBool`, so "absent" and "denied" arrive
as the same answer and the `errno` is gone, whereas a single `stat` carries the
mode bits, the size, and the timestamps you were likely about to ask for anyway.

```swift
var fileStat = stat()
let result = url.withUnsafeFileSystemRepresentation { filePath in
    filePath.map { stat($0, &fileStat) }
}
guard result == 0 else {
    // ...
}
let isDirectory = fileStat.st_mode & S_IFMT == S_IFDIR   // true for a symlink to a directory
```

**`contentsOfDirectory(at:includingPropertiesForKeys:)` refuses a symlink to a directory outright**, failing
with `.fileReadUnknown` (256) no matter which `directoryHint` built the URL, while
the `atPath:` overload succeeds. Enumerating with `opendir`/`readdir` follows the
link too, and leaves name decoding to you, which matters when a filename is not
valid UTF-8 and you would rather substitute than drop the entry.

Two measurements narrow this one a great deal:

- **Only the last component matters.** With `/tmp/link` a symlink to a directory,
  listing `/tmp/link/inner` succeeds, because the link is resolved as an
  intermediate component like any other. Only listing `/tmp/link` itself throws.
  Code that builds its target by appending known names to a base was not exposed
  in this measurement. Do not turn that observation into a security boundary.
- **`resolvingSymlinksInPath()` keeps you on the URL API.**
  `contentsOfDirectory(at: url.resolvingSymlinksInPath(), includingPropertiesForKeys: nil)` succeeds, so neither
  the `atPath:` overload nor `opendir` is needed for this. Note it resolves
  *every* symlink in the path, so the child URLs come back spelled differently
  from the URL you passed in — a path under `/var` comes back under
  `/private/var`. Do not compare them against unresolved URLs.

**The URL overload cannot preserve a raw relative link payload.**
`URL(filePath: target)` resolves a relative path against the process working
directory before `createSymbolicLink(at:withDestinationURL:)` receives it.
Recreating a link from what
`destinationOfSymbolicLink(atPath:)` returned is the case that breaks, since that
returns the target verbatim, relative and all:

Say a link is being copied from one tree into another:

```swift
let fileManager = FileManager.default
let source = URL(filePath: "/tmp/one/inner/link.txt", directoryHint: .notDirectory)
let destination = URL(filePath: "/tmp/two/inner/link.txt", directoryHint: .notDirectory)

// A relative link, so it resolves inside its own tree, to
// "/tmp/one/sibling/file.txt".
try fileManager.createSymbolicLink(
    atPath: source.path, withDestinationPath: "../sibling/file.txt"
)

// The target comes back verbatim, still relative: "../sibling/file.txt".
let target = try fileManager.destinationOfSymbolicLink(atPath: source.path)

// The copy keeps it, and so resolves to "/tmp/two/sibling/file.txt" — the
// same place within its new tree.
try fileManager.createSymbolicLink(
    atPath: destination.path, withDestinationPath: target
)

// The copy points at the process working directory plus
// "/sibling/file.txt" instead, which is in neither tree.
try fileManager.createSymbolicLink(
    at: destination, withDestinationURL: URL(filePath: target)
)
```

So the string overload is the correct one whenever the target may be relative,
which for a link you did not author yourself means always.

Other measured high-level behavior is useful too:

- `copyItem(at:to:)` recreates a symlink as a symlink with its target verbatim,
  both for a link inside a tree and for a link handed in as the source itself. It
  does not follow the link and materialize the target. Prefer it for an unfiltered
  whole-tree copy; a custom walk is still appropriate when filtering, progress,
  or per-entry policy is part of the operation.
- `enumerator(at:includingPropertiesForKeys:)` does not descend into a symlink to a directory. It reports the
  link as one entry and stops there. That is the safe default against cycles, and
  it also means a tree walk silently sees nothing behind a symlink — count it as
  content you did not visit rather than as content that is not there.

Note how short that list is. Nearly every file system operation is expressible
with `URL` and the `at url:` APIs alone, so an `atPath:` method or a raw POSIX
call is something you justify, not something you reach for. Establish first that
no URL API does the job, and leave a comment saying what it could not do.

When the fallback is justified, choose it deliberately. For most of these cases an
`atPath:` API, fed whichever decoded form §2 says fits the call, is enough. Go all
the way to the syscall only when the exact POSIX semantics are the point, as in
the first case above.

## Quick reference

| Situation | Do this |
|---|---|
| Building a path | `URL(filePath:directoryHint:)` + `appending(path:directoryHint:)` — never `fileURLWithPath:` / `appendingPathComponent`, and never a `String` join on `"/"` |
| Need a C string path | `withUnsafeFileSystemRepresentation` |
| Need a Swift `String` path | `.path` for any path-string argument, `path(percentEncoded: false)` only where the trailing slash is the payload — never `path()` (see §2) |
| Existence, for display | `fileExists(atPath:)` — fine |
| Existence, and *why not* | `checkResourceIsReachable()` with `do`/`catch`; dangling-link behavior is an observed Darwin detail, not a portable contract (see §3.6) |
| Existence, before writing | `.withoutOverwriting`, catch `.fileWriteFileExists` |
| Existence, before deleting | Just delete, catch `.fileNoSuchFile` |
| Existence, before mkdir | Don't. `withIntermediateDirectories: true` |
| Existence + type | `resourceValues(forKeys: [.isDirectoryKey])` — **not** when a symlink to a directory must count (see §5) |
| Existence for many files | One `contentsOfDirectory` into a `Set`; efficient, but not an atomic snapshot |
| Listing a directory that might itself be a symlink | On affected Darwin versions, resolve it first if changing the path spelling is acceptable, or use the `atPath:` fallback (see §5) |
| Recreating a symbolic link | `createSymbolicLink(atPath:withDestinationPath:)` when the raw target may be relative; the URL overload cannot preserve that payload (see §5) |
| Copying a tree that holds symlinks | `copyItem`, which keeps them verbatim. An `enumerator(at:includingPropertiesForKeys:)` walk will not descend into one (see §5) |
| Permission decisions | Use a descriptor-anchored lookup; protect every untrusted component, not just the final one |
| Shared or iCloud storage | `NSFileCoordinator` |
| Any user-chosen path, wherever it sits | Assume the bytes may be remote and a read may block (see §4). `~/Desktop` and `~/Documents` are iCloud for many users |
| Is it downloaded? | Preserve `unknown`; use downloading status for iCloud and `SF_DATALESS` only as an APFS dataless signal |
| Scanning without pulling cloud files down | Save, disable, and restore the I/O policy on one synchronous thread; handle `EDEADLK` for any path component |
| Tempted by `atPath:` or a syscall | Only once you have established no URL API does the job, with a comment saying what it could not do |
