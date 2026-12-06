package at.htl.admin.catalogimport;

import java.util.List;

public record ImportPlan(List<PlannedRow> rows, ImportSummary summary) {
}
