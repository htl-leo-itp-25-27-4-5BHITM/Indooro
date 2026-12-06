package at.htl.admin.readiness;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.util.ArrayDeque;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;

/** Test-only helpers shared by the reachability example and property tests (oracle: independent flood fill). */
final class ReachabilityTestSupport {

    private static final ObjectMapper JSON = new ObjectMapper();

    private ReachabilityTestSupport() {
    }

    record Rect(String id, String type, int x, int y, int w, int h) {
    }

    /** Independent flood fill over integer rectangles: reference set = components with a walkable cell within one cell of the entrance. */
    static Set<String> naiveUnreachable(List<Rect> rects, int width, int height) {
        boolean[][] blocked = new boolean[height][width];
        for (Rect r : rects) {
            if (r.type().equals("entrance")) {
                continue;
            }
            for (int y = r.y(); y < r.y() + r.h(); y++) {
                for (int x = r.x(); x < r.x() + r.w(); x++) {
                    blocked[y][x] = true;
                }
            }
        }
        boolean[][] reached = new boolean[height][width];
        ArrayDeque<int[]> queue = new ArrayDeque<>();
        Rect entrance = rects.get(0);
        for (int y = entrance.y() - 1; y <= entrance.y() + entrance.h(); y++) {
            for (int x = entrance.x() - 1; x <= entrance.x() + entrance.w(); x++) {
                if (x >= 0 && y >= 0 && x < width && y < height && !blocked[y][x] && !reached[y][x]) {
                    reached[y][x] = true;
                    queue.add(new int[]{x, y});
                }
            }
        }
        int[][] steps = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}};
        while (!queue.isEmpty()) {
            int[] c = queue.poll();
            for (int[] s : steps) {
                int nx = c[0] + s[0];
                int ny = c[1] + s[1];
                if (nx >= 0 && ny >= 0 && nx < width && ny < height && !blocked[ny][nx] && !reached[ny][nx]) {
                    reached[ny][nx] = true;
                    queue.add(new int[]{nx, ny});
                }
            }
        }
        Set<String> unreachable = new TreeSet<>();
        for (Rect r : rects) {
            if (!r.type().equals("shelf")) {
                continue;
            }
            boolean ok = false;
            for (int y = r.y() - 1; y <= r.y() + r.h() && !ok; y++) {
                for (int x = r.x() - 1; x <= r.x() + r.w() && !ok; x++) {
                    boolean inside = x >= r.x() && x < r.x() + r.w() && y >= r.y() && y < r.y() + r.h();
                    boolean corner = (x < r.x() || x >= r.x() + r.w()) && (y < r.y() || y >= r.y() + r.h());
                    if (!inside && !corner && x >= 0 && y >= 0 && x < width && y < height && reached[y][x]) {
                        ok = true;
                    }
                }
            }
            if (!ok) {
                unreachable.add(r.id());
            }
        }
        return unreachable;
    }

    static JsonNode layout(List<Rect> rects, int width, int height) {
        ObjectNode root = JSON.createObjectNode();
        ObjectNode grid = root.putObject("gridSize");
        grid.put("width", width);
        grid.put("height", height);
        ArrayNode elements = root.putArray("elements");
        for (Rect r : rects) {
            ObjectNode e = elements.addObject();
            e.put("id", r.id());
            e.put("type", r.type());
            if (r.type().equals("shelf")) {
                e.put("category", "110/1");
            }
            e.put("x", r.x());
            e.put("y", r.y());
            e.put("width", r.w());
            e.put("height", r.h());
        }
        return root;
    }
}
