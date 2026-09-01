# Inline Comments

## Introduction

This document describes when and how to write inline comments. The default
should be **no comment**: well-named functions, types, and variables are the
primary way to communicate intent. Reach for a comment only when the code alone
cannot carry the meaning.

## Keep them concise

An inline comment is a single short note, not a paragraph. State the one thing
the reader cannot get from the code, then stop.

Avoid — wordy, restates the obvious:

```swift
// Here we are going to iterate over every entry in the entries array, and for
// each one of them we will call the process function so that it gets processed.
for entry in entries {
    process(entry)
}
```

Prefer — no comment needed; the code is self-explanatory:

```swift
for entry in entries {
    process(entry)
}
```

## Mark longer notes with `NOTE:`

Most comments stay short. When a comment genuinely needs a longer explanation or
acts as documentation — multi-line reasoning, background, or a caveat the reader
must not miss — prefix it with `NOTE:` so it stands out from ordinary one-line
comments.

Prefer:

```rust
// NOTE: The chunk header doubles as the AES-GCM AAD, so its byte layout is part
// of the on-disk format and must stay identical across implementations. Changing
// any field here requires the matching change on the Swift side plus a passing
// interop run. See DESIGN.md §7.

let header = ChunkHeader::new(compressor_id, encryptor_id, flags);
```

## Comment *why*, not *what*

Code already says *what* it does. A comment that merely narrates the next line
adds noise and rots the moment the code changes. Comment the reasoning,
constraint, or intent that the code cannot express.

Avoid — describes what the code obviously does:

```rust
// increment the counter by one
counter += 1;

// open the repository
let repo = Repository::open(path)?;
```

## Valid reasons to add a comment

Add a comment only when it serves one of these purposes.

### 1. Non-obvious logic

When the *why* behind a piece of logic is not self-evident, explain the
reasoning so the next reader does not have to reverse-engineer it.

Prefer:

```swift
// Process in reverse so that removing an element does not shift the indices
// of the entries we have not visited yet.
for i in stride(from: entries.count - 1, through: 0, by: -1) {
    ...
}
```

### 2. A specific algorithm or spec being implemented

When code implements a named algorithm, formula, or an externally defined
format/spec, point at the source so the implementation can be checked against
it. In this repo that means citing the design-doc section (`§N`).

Prefer:

```rust
// buzhash rolling update: drop the byte leaving the window, then mix in the
// new one. See DESIGN.md §6 — the table and rotation must stay byte-identical
// across implementations.
hash = hash.rotate_left(1) ^ table[out] ^ table[inp];
```

### 3. A workaround or special circumstance

When code looks wrong, redundant, or oddly specific because of an external
constraint — a platform bug, an API quirk, a spec requirement — say so, and
ideally link the issue. Without the note someone will "clean it up" and
reintroduce the problem.

Prefer:

```swift
// LZFSE leaves the output buffer length unset on empty input, so guard the
// zero-length case explicitly rather than trusting the returned count.
guard !input.isEmpty else { return Data() }
```

## Do not narrate change history

Comments describe the code as it is now. Version control is the record of how it
got here — do not duplicate it in comments. No "changed X to Y", no dates, no
"previously this used Z", no commented-out old code.

Avoid — narrates history that belongs in version control:

```rust
// 2026-06-17: switched from SHA-1 to SHA-256 because the old one was changed
// after the review feedback from the previous PR; used to be `Sha1::new()`.
let mut hasher = Sha256::new();
```

Prefer — just the current code, no history:

```rust
let mut hasher = Sha256::new();
```

If *why* the current choice was made still matters, state it as a present-tense
reason ("SHA-256 because the on-disk format requires it"), not as a diff against
the past.
