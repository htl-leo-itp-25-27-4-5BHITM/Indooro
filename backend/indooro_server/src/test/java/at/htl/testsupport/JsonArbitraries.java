package at.htl.testsupport;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.BigIntegerNode;
import com.fasterxml.jackson.databind.node.BooleanNode;
import com.fasterxml.jackson.databind.node.DoubleNode;
import com.fasterxml.jackson.databind.node.IntNode;
import com.fasterxml.jackson.databind.node.JsonNodeFactory;
import com.fasterxml.jackson.databind.node.LongNode;
import com.fasterxml.jackson.databind.node.NullNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.fasterxml.jackson.databind.node.TextNode;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.Combinators;
import net.jqwik.api.Tuple;

import java.math.BigInteger;
import java.util.List;
import java.util.Map;

/** Test-only jqwik generators for arbitrary JSON trees (unicode, non-finite and extreme numbers, odd types). */
public final class JsonArbitraries {

    private static final JsonNodeFactory F = JsonNodeFactory.instance;

    private JsonArbitraries() {
    }

    public static Arbitrary<JsonNode> leaf() {
        return Arbitraries.frequencyOf(
                Tuple.of(1, Arbitraries.just((JsonNode) NullNode.getInstance())),
                Tuple.of(1, Arbitraries.of(true, false).map(b -> (JsonNode) BooleanNode.valueOf(b))),
                Tuple.of(3, Arbitraries.integers().map(i -> (JsonNode) IntNode.valueOf(i))),
                Tuple.of(1, Arbitraries.of(0L, -1L, 1L, Long.MAX_VALUE, Long.MIN_VALUE,
                        9_007_199_254_740_991L, 9_007_199_254_740_992L, (long) Integer.MAX_VALUE + 1)
                        .map(l -> (JsonNode) LongNode.valueOf(l))),
                Tuple.of(1, Arbitraries.bigIntegers().between(BigInteger.TEN.pow(20).negate(),
                        BigInteger.TEN.pow(40)).map(b -> (JsonNode) BigIntegerNode.valueOf(b))),
                Tuple.of(2, Arbitraries.of(Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY,
                        0.0, -0.0, Double.MAX_VALUE, Double.MIN_VALUE, 0.5, -1.5)
                        .map(d -> (JsonNode) DoubleNode.valueOf(d))),
                Tuple.of(2, Arbitraries.doubles().map(d -> (JsonNode) DoubleNode.valueOf(d))),
                Tuple.of(3, Arbitraries.strings().all().ofMaxLength(20).map(s -> (JsonNode) TextNode.valueOf(s))),
                Tuple.of(1, Arbitraries.of("", " ", "anchor", "shelf", "beacon", "1/1", "1/1/1/1",
                        "0123456789abcdef0123456789abcdef", "A-1", "a:1:2").map(s -> (JsonNode) TextNode.valueOf(s))));
    }

    public static final List<String> KEYS = List.of("elements", "gridSize", "width", "height", "id", "type", "x", "y",
            "meter", "anchorId", "category", "layoutCode", "productPositions", "beaconId", "identityKey", "uuid",
            "beaconUUID", "major", "minor", "beaconMajor", "beaconMinor", "label", "rotation");

    public static Arbitrary<JsonNode> json(int depth) {
        if (depth == 0) {
            return leaf();
        }
        Arbitrary<String> key = Arbitraries.oneOf(Arbitraries.of(KEYS), Arbitraries.strings().all().ofMaxLength(5));
        Arbitrary<JsonNode> child = Arbitraries.lazy(() -> json(depth - 1));
        Arbitrary<JsonNode> array = child.list().ofMaxSize(4).map(list -> {
            ArrayNode a = F.arrayNode();
            list.forEach(a::add);
            return (JsonNode) a;
        });
        Arbitrary<JsonNode> object = Combinators.combine(key, child).as(Map::entry).list().ofMaxSize(5).map(list -> {
            ObjectNode o = F.objectNode();
            list.forEach(entry -> o.set(entry.getKey(), entry.getValue()));
            return (JsonNode) o;
        });
        return Arbitraries.frequencyOf(Tuple.of(3, leaf()), Tuple.of(2, array),
                Tuple.of(3, object));
    }
}
