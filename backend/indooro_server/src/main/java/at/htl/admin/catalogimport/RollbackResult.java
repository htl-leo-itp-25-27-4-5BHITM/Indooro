package at.htl.admin.catalogimport;

import java.util.List;

/** Outcome of a rollback: restored rows, deleted rows (products the session created) and preserved rows with reasons. */
public record RollbackResult(int restored, int deleted, List<Skipped> skipped) {

    public record Skipped(int id, String reason) {
    }
}
