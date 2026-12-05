package at.htl.admin.catalogimport.persistence;

import java.io.Serializable;
import java.util.Objects;
import java.util.UUID;

public class ImportRowId implements Serializable {
    public UUID sessionId;
    public int rowNo;

    public ImportRowId() {
    }

    public ImportRowId(UUID sessionId, int rowNo) {
        this.sessionId = sessionId;
        this.rowNo = rowNo;
    }

    @Override
    public boolean equals(Object o) {
        return o instanceof ImportRowId other && rowNo == other.rowNo && Objects.equals(sessionId, other.sessionId);
    }

    @Override
    public int hashCode() {
        return Objects.hash(sessionId, rowNo);
    }
}
