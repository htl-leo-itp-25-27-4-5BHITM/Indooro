package at.htl.admin.readiness;

/**
 * Optional work counter of {@link SpatialModel}: integer counts of the loops of the routing substrate, used by the
 * performance benchmarks as a deterministic gate (same code and input give the same counts on every machine).
 * Plain fields, no behaviour; the model never reads them.
 */
final class WorkCounter {

    /** Calls of the footprint consumer while blocked cells are marked. */
    long footprintCells;
    /** Point-in-polygon tests of {@code derive}. */
    long polygonTests;
    /** Cells taken from the flood-fill queue. */
    long floodPops;
    /** Neighbour lookups of the flood fill (four per popped cell). */
    long neighbourChecks;
    /** In-grid neighbour cells examined by {@code access} before the ring is de-duplicated. */
    long ringCells;

    void reset() {
        footprintCells = 0;
        polygonTests = 0;
        floodPops = 0;
        neighbourChecks = 0;
        ringCells = 0;
    }
}
