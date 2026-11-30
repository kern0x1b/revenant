# 0021: Comments that explain why are allowed

Status: accepted. Supersedes [0006](0006-no-comments.md).

## Context

Decision 0006 rejected every comment so that none could drift. A reason that belongs to one line is then kept away
from the line it explains.

## Decision

Comments that explain why are allowed. Nothing in the build or the checks rejects a comment.

## Consequences

- The tool that found, removed and verified comments is gone, with its check, its tests and the `comments` attribute.
- Existing code is not rewritten: this decision adds no comment and removes none.

## Not enforced

No check reads comments.
