package at.htl.admin.catalogimport;

/** Stored result of an apply, replayed for repeated apply calls on an APPLIED session. */
public record ApplyResult(int created, int updated, int removed, int unchanged, int rejectedSkipped, int failed, int unknown,
                          int pending, boolean complete) {
}
