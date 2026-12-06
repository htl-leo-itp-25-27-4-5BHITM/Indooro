package at.htl.service;

import at.htl.admin.util.BeaconIdentityUtil;
import at.htl.testsupport.JsonArbitraries;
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
import jakarta.ws.rs.WebApplicationException;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.Combinators;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.Provide;

import java.math.BigInteger;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.Random;
import java.util.function.Consumer;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Property tests of {@link LayoutDocumentValidator} (OpenSpec change add-backend-property-tests, design decision 4).
 * Plain unit properties: no application start, no database.
 */
class LayoutDocumentValidatorPropertyTest {

    private static final JsonNodeFactory F = JsonNodeFactory.instance;
    private static final List<String> SHAPE_TYPES = List.of("shelf", "wall", "entrance", "checkout", "anchor", "poi");
    private static final String LABEL_CHARS = "abcXYZ 019-_/.:äöüßÄ€中";

    private final LayoutDocumentValidator validator = new LayoutDocumentValidator();

    // ------------------------------------------------------------------ generators

    record ShapeSpec(String type, double fx, double fy, double fw, double fh, boolean textId,
                     String label, String category, Integer meter) {
    }

    record BeaconSpec(long hi, long lo, int minor, boolean upper, boolean dashes, boolean textId, boolean withKey) {
    }

    private Arbitrary<ShapeSpec> shapeSpec() {
        Arbitrary<Double> fraction = Arbitraries.doubles().between(0.0, 1.0);
        Arbitrary<String> text = Arbitraries.strings().withChars(LABEL_CHARS.toCharArray()).ofMaxLength(200);
        return Combinators.combine(Arbitraries.of(SHAPE_TYPES), fraction, fraction, fraction, fraction,
                        Arbitraries.of(true, false), text.injectNull(0.5), text.injectNull(0.5))
                .as((type, fx, fy, fw, fh, textId, label, category) -> new ShapeSpec(type, fx, fy, fw, fh, textId,
                        label, category, null))
                .flatMap(spec -> Arbitraries.integers().between(0, 100000).injectNull(0.5)
                        .map(meter -> new ShapeSpec(spec.type(), spec.fx(), spec.fy(), spec.fw(), spec.fh(),
                                spec.textId(), spec.label(), spec.category(), meter)));
    }

    private Arbitrary<BeaconSpec> beaconSpec() {
        return Combinators.combine(Arbitraries.longs(), Arbitraries.longs(), Arbitraries.integers().between(0, 65535),
                        Arbitraries.of(true, false), Arbitraries.of(true, false), Arbitraries.of(true, false),
                        Arbitraries.of(true, false))
                .as(BeaconSpec::new);
    }

    /** Layout that is valid by construction. Shapes are placed on a quarter-metre raster so that sums are exact. */
    private Arbitrary<ObjectNode> validLayout(int minShapes, int minBeacons) {
        return Combinators.combine(
                        Arbitraries.integers().between(1, 60), Arbitraries.integers().between(1, 60),
                        shapeSpec().list().ofMinSize(minShapes).ofMaxSize(Math.max(minShapes, 40)),
                        beaconSpec().list().ofMinSize(minBeacons).ofMaxSize(Math.max(minBeacons, 6)),
                        Arbitraries.integers().between(1, 1_000_000), Arbitraries.integers().between(0, 60000))
                .as(this::buildLayout);
    }

    @Provide
    Arbitrary<ObjectNode> validLayout() {
        return validLayout(0, 0);
    }

    @Provide
    Arbitrary<ObjectNode> validLayoutForMutation() {
        return validLayout(2, 2);
    }

    private ObjectNode buildLayout(int gridWidth, int gridHeight, List<ShapeSpec> shapes, List<BeaconSpec> beacons,
                                   int idBase, int majorBase) {
        ObjectNode root = F.objectNode();
        ObjectNode grid = root.putObject("gridSize");
        grid.put("width", gridWidth);
        grid.put("height", gridHeight);
        ArrayNode elements = root.putArray("elements");
        int unitsX = gridWidth * 4;
        int unitsY = gridHeight * 4;
        int index = 0;
        for (ShapeSpec s : shapes) {
            ObjectNode e = elements.addObject();
            putId(e, index++, idBase, s.textId());
            e.put("type", s.type());
            int w4 = 1 + (int) Math.min(unitsX - 1, Math.floor(s.fw() * unitsX));
            int h4 = 1 + (int) Math.min(unitsY - 1, Math.floor(s.fh() * unitsY));
            int x4 = (int) Math.min(unitsX - w4, Math.floor(s.fx() * (unitsX - w4 + 1)));
            int y4 = (int) Math.min(unitsY - h4, Math.floor(s.fy() * (unitsY - h4 + 1)));
            e.put("x", x4 / 4.0);
            e.put("y", y4 / 4.0);
            e.put("width", w4 / 4.0);
            e.put("height", h4 / 4.0);
            if (s.label() != null) {
                e.put("label", s.label());
            }
            if (s.category() != null) {
                e.put("category", s.category());
            }
            if (s.meter() != null) {
                e.put("meter", s.meter());
            }
        }
        int beaconIndex = 0;
        for (BeaconSpec b : beacons) {
            ObjectNode e = elements.addObject();
            putId(e, index++, idBase, b.textId());
            e.put("type", "beacon");
            e.put("x", Math.min(gridWidth, beaconIndex % 7));
            e.put("y", Math.min(gridHeight, beaconIndex % 5));
            e.put("beaconId", "beacon-" + beaconIndex);
            int major = majorBase + beaconIndex; // unique major keeps identities unique
            e.put("uuid", spell(hex32(b.hi(), b.lo()), b.upper(), b.dashes()));
            e.put("major", major);
            e.put("minor", b.minor());
            if (b.withKey()) {
                e.put("identityKey", BeaconIdentityUtil.toIdentityKey(hex32(b.hi(), b.lo()), major, b.minor()));
            }
            beaconIndex++;
        }
        return root;
    }

    private static void putId(ObjectNode element, int index, int idBase, boolean text) {
        if (text) {
            element.put("id", "e" + (idBase + index));
        } else {
            element.put("id", (long) idBase + index);
        }
    }

    private static String hex32(long hi, long lo) {
        return String.format(Locale.ROOT, "%016x%016x", hi, lo);
    }

    private static String spell(String hex, boolean upper, boolean dashes) {
        String s = upper ? hex.toUpperCase(Locale.ROOT) : hex;
        if (!dashes) {
            return s;
        }
        return s.substring(0, 8) + "-" + s.substring(8, 12) + "-" + s.substring(12, 16) + "-" + s.substring(16, 20)
                + "-" + s.substring(20);
    }

    @Provide
    Arbitrary<JsonNode> anyJson() {
        return JsonArbitraries.json(4);
    }

    /** A document that looks like a layout: objects with the field names of the validator and arbitrary values. */
    @Provide
    Arbitrary<JsonNode> layoutShapedJson() {
        Arbitrary<JsonNode> value = JsonArbitraries.json(2);
        Arbitrary<JsonNode> element = Combinators.combine(Arbitraries.of(JsonArbitraries.KEYS).list().ofMaxSize(8), value.list().ofSize(8))
                .as((keys, values) -> {
                    ObjectNode o = F.objectNode();
                    for (int i = 0; i < keys.size(); i++) {
                        o.set(keys.get(i), values.get(i));
                    }
                    return (JsonNode) o;
                });
        return Combinators.combine(element.list().ofMaxSize(6), value, value).as((elements, grid, extra) -> {
            ObjectNode o = F.objectNode();
            o.set("gridSize", grid);
            ArrayNode a = o.putArray("elements");
            elements.forEach(a::add);
            return (JsonNode) o;
        });
    }

    /** A valid layout in which one field (top level, gridSize or one element) is replaced by any JSON value. */
    @Provide
    Arbitrary<JsonNode> mostlyValid() {
        return Combinators.combine(validLayout(), JsonArbitraries.json(2), Arbitraries.doubles().between(0, 1),
                Arbitraries.integers().between(0, 30)).as((layout, replacement, pick, fieldPick) -> {
            ObjectNode root = layout.deepCopy();
            List<ObjectNode> parents = new ArrayList<>();
            parents.add(root);
            parents.add((ObjectNode) root.get("gridSize"));
            root.get("elements").forEach(e -> parents.add((ObjectNode) e));
            ObjectNode parent = parents.get((int) Math.min(parents.size() - 1, Math.floor(pick * parents.size())));
            List<String> names = new ArrayList<>();
            parent.fieldNames().forEachRemaining(names::add);
            String name = names.get(fieldPick % names.size());
            if (replacement.isNull() && fieldPick % 2 == 0) {
                parent.remove(name);
            } else {
                parent.set(name, replacement);
            }
            return (JsonNode) root;
        });
    }

    // ------------------------------------------------------------------ helpers

    /** Returns normally or throws on anything but WebApplicationException with status 400. */
    private static String outcome(Consumer<JsonNode> call, JsonNode document) {
        try {
            call.accept(document);
            return "accepted";
        } catch (WebApplicationException e) {
            assertEquals(400, e.getResponse().getStatus(), "only HTTP 400 is allowed: " + e.getMessage());
            return "rejected";
        } catch (Throwable t) {
            fail("unexpected " + t + " for " + document, t);
            return "unreachable";
        }
    }

    private void assertTotal(JsonNode document) {
        outcome(validator::validate, document);
        outcome(validator::validateMobileElementIds, document);
        outcome(validator::validateAnchors, document);
        outcome(validator::validatePublishedShelfRouting, document);
    }

    private static List<ObjectNode> shapes(ObjectNode layout) {
        List<ObjectNode> out = new ArrayList<>();
        layout.get("elements").forEach(e -> {
            if (!"beacon".equals(e.get("type").asText())) {
                out.add((ObjectNode) e);
            }
        });
        return out;
    }

    private static List<ObjectNode> beacons(ObjectNode layout) {
        List<ObjectNode> out = new ArrayList<>();
        layout.get("elements").forEach(e -> {
            if ("beacon".equals(e.get("type").asText())) {
                out.add((ObjectNode) e);
            }
        });
        return out;
    }

    private static ObjectNode shuffled(ObjectNode layout, long seed) {
        ObjectNode copy = layout.deepCopy();
        JsonNode elements = copy.get("elements");
        if (elements != null && elements.isArray()) {
            List<JsonNode> list = new ArrayList<>();
            elements.forEach(list::add);
            Collections.shuffle(list, new Random(seed));
            ArrayNode replaced = F.arrayNode();
            list.forEach(replaced::add);
            copy.set("elements", replaced);
        }
        return copy;
    }

    private static int pick(double fraction, int size) {
        return (int) Math.min(size - 1, Math.floor(fraction * size));
    }

    // ------------------------------------------------------------------ 1. totality

    @Property
    void arbitraryJsonOnlyEverFailsWithBadRequest(@ForAll("anyJson") JsonNode document) {
        assertTotal(document);
    }

    @Property
    void layoutShapedJsonOnlyEverFailsWithBadRequest(@ForAll("layoutShapedJson") JsonNode document) {
        assertTotal(document);
    }

    @Property
    void mostlyValidLayoutOnlyEverFailsWithBadRequest(@ForAll("mostlyValid") JsonNode document) {
        assertTotal(document);
    }

    @Property(tries = 1)
    void nullDocumentIsBadRequest() {
        assertTotal(null);
        assertTotal(NullNode.getInstance());
        assertTotal(com.fasterxml.jackson.databind.node.MissingNode.getInstance());
    }

    // ------------------------------------------------------------------ 2. accept unchanged

    @Property
    void validLayoutIsAcceptedAndNotModified(@ForAll("validLayout") ObjectNode layout) {
        String before = layout.toString();
        validator.validate(layout);
        assertEquals(before, layout.toString());
    }

    // ------------------------------------------------------------------ 3. one mutation is rejected

    enum Mutation {
        X_OUTSIDE_GRID, AREA_OUTSIDE_GRID, DUPLICATE_ID, ZERO_OR_NEGATIVE_WIDTH, WIDTH_ABOVE_GRID, LONG_LABEL,
        BAD_METER, NON_NUMERIC_X, DUPLICATE_BEACON_ID
    }

    @Property
    void singleMutationIsRejected(@ForAll("validLayoutForMutation") ObjectNode valid,
                                  @ForAll Mutation mutation,
                                  @ForAll("fraction") double pickA, @ForAll("fraction") double pickB,
                                  @ForAll("badNumbers") JsonNode badNumber, @ForAll("badMeters") JsonNode badMeter) {
        validator.validate(valid);
        ObjectNode layout = valid.deepCopy();
        double gridWidth = layout.get("gridSize").get("width").asDouble();
        List<ObjectNode> shapes = shapes(layout);
        ObjectNode shape = shapes.get(pick(pickA, shapes.size()));
        switch (mutation) {
            case X_OUTSIDE_GRID -> {
                // any element, beacons included: for shapes the area check would reject the same document
                ArrayNode all = (ArrayNode) layout.get("elements");
                ((ObjectNode) all.get(pick(pickB, all.size()))).put("x", gridWidth + 1);
            }
            case AREA_OUTSIDE_GRID -> shape.put("x", gridWidth);
            case DUPLICATE_ID -> {
                ObjectNode other = shapes.get((shapes.indexOf(shape) + 1 + pick(pickB, shapes.size() - 1)) % shapes.size());
                other.set("id", shape.get("id").deepCopy());
            }
            case ZERO_OR_NEGATIVE_WIDTH -> shape.set("width", badNumber.isNumber() && badNumber.doubleValue() <= 0
                    && Double.isFinite(badNumber.doubleValue()) ? badNumber : IntNode.valueOf(0));
            case WIDTH_ABOVE_GRID -> shape.put("width", gridWidth + 0.25);
            case LONG_LABEL -> shape.put("label", "x".repeat(201 + (int) (pickB * 100)));
            case BAD_METER -> shape.set("meter", badMeter);
            case NON_NUMERIC_X -> shape.set("x", badNumber.isNumber() && Double.isFinite(badNumber.doubleValue())
                    ? TextNode.valueOf(badNumber.asText()) : badNumber);
            case DUPLICATE_BEACON_ID -> {
                List<ObjectNode> beacons = beacons(layout);
                ObjectNode first = beacons.get(pick(pickA, beacons.size()));
                ObjectNode second = beacons.get((beacons.indexOf(first) + 1 + pick(pickB, beacons.size() - 1)) % beacons.size());
                second.set("beaconId", first.get("beaconId").deepCopy());
            }
        }
        WebApplicationException e = assertThrows(WebApplicationException.class, () -> validator.validate(layout),
                mutation + " must be rejected: " + layout);
        assertEquals(400, e.getResponse().getStatus());
    }

    @Provide
    Arbitrary<Double> fraction() {
        return Arbitraries.doubles().between(0.0, 1.0);
    }

    @Provide
    Arbitrary<JsonNode> badNumbers() {
        return Arbitraries.of(TextNode.valueOf("5"), TextNode.valueOf(""), NullNode.getInstance(), BooleanNode.TRUE,
                F.objectNode(), F.arrayNode(), DoubleNode.valueOf(Double.NaN), DoubleNode.valueOf(Double.POSITIVE_INFINITY),
                DoubleNode.valueOf(Double.NEGATIVE_INFINITY), IntNode.valueOf(-1), DoubleNode.valueOf(-0.5),
                (JsonNode) IntNode.valueOf(0));
    }

    @Provide
    Arbitrary<JsonNode> badMeters() {
        return Arbitraries.of(IntNode.valueOf(-1), DoubleNode.valueOf(1.5), DoubleNode.valueOf(2.0),
                TextNode.valueOf("3"), BooleanNode.TRUE, LongNode.valueOf((long) Integer.MAX_VALUE + 1),
                BigIntegerNode.valueOf(BigInteger.TEN.pow(30)), F.objectNode(), F.arrayNode(),
                (JsonNode) DoubleNode.valueOf(Double.NaN));
    }

    // ------------------------------------------------------------------ 4. element order

    @Property
    void elementOrderDoesNotChangeTheOutcome(@ForAll("validLayoutForMutation") ObjectNode valid,
                                             @ForAll Mutation mutation, @ForAll("fraction") double pickA,
                                             @ForAll("fraction") double pickB, @ForAll long seed) {
        ObjectNode layout = valid.deepCopy();
        List<ObjectNode> shapes = shapes(layout);
        ObjectNode shape = shapes.get(pick(pickA, shapes.size()));
        switch (mutation) {
            case X_OUTSIDE_GRID -> shape.put("x", layout.get("gridSize").get("width").asDouble() + 1);
            case DUPLICATE_ID -> shapes.get((shapes.indexOf(shape) + 1) % shapes.size()).set("id", shape.get("id").deepCopy());
            case DUPLICATE_BEACON_ID -> {
                List<ObjectNode> beacons = beacons(layout);
                beacons.get(1).set("beaconId", beacons.get(0).get("beaconId").deepCopy());
            }
            case LONG_LABEL -> shape.put("label", "y".repeat(201));
            default -> { // unmodified layout
            }
        }
        assertEquals(outcome(validator::validate, layout), outcome(validator::validate, shuffled(layout, seed)));
    }

    @Property
    void elementOrderDoesNotChangeTheOutcomeOfMostlyValidDocuments(@ForAll("mostlyValid") JsonNode document,
                                                                   @ForAll long seed) {
        if (!document.isObject()) {
            return;
        }
        assertEquals(outcome(validator::validate, document), outcome(validator::validate, shuffled((ObjectNode) document, seed)));
    }

    // ------------------------------------------------------------------ 5. beacon identity

    private ObjectNode layoutWithBeacons(ObjectNode... beacons) {
        ObjectNode root = F.objectNode();
        ObjectNode grid = root.putObject("gridSize");
        grid.put("width", 10);
        grid.put("height", 10);
        ArrayNode elements = root.putArray("elements");
        int i = 0;
        for (ObjectNode beacon : beacons) {
            beacon.put("id", ++i);
            beacon.put("type", "beacon");
            beacon.put("x", 1);
            beacon.put("y", 1);
            beacon.put("beaconId", "b" + i);
            elements.add(beacon);
        }
        return root;
    }

    private ObjectNode beacon(String uuidSpelling, Integer major, Integer minor, String identityKey) {
        ObjectNode b = F.objectNode();
        b.put("uuid", uuidSpelling);
        if (major != null) {
            b.put("major", major);
            b.put("minor", minor);
        }
        if (identityKey != null) {
            b.put("identityKey", identityKey);
        }
        return b;
    }

    @Property
    void beaconIdentityIsAcceptedInEverySpelling(@ForAll long hi, @ForAll long lo, @ForAll boolean upper,
                                                 @ForAll boolean dashes, @ForAll boolean keyUpper, @ForAll boolean keyDashes,
                                                 @ForAll("u16") int major, @ForAll("u16") int minor) {
        String hex = hex32(hi, lo);
        String key = spell(hex, keyUpper, keyDashes) + ":" + major + ":" + minor;
        validator.validate(layoutWithBeacons(beacon(spell(hex, upper, dashes), major, minor,
                BeaconIdentityUtil.toIdentityKey(hex, major, minor))));
        validator.validate(layoutWithBeacons(beacon(spell(hex, upper, dashes), major, minor, key)));
    }

    @Property
    void sameIdentityInDifferentSpellingsIsRejected(@ForAll long hi, @ForAll long lo, @ForAll boolean upperA,
                                                    @ForAll boolean dashesA, @ForAll boolean upperB, @ForAll boolean dashesB,
                                                    @ForAll("u16") int major, @ForAll("u16") int minor) {
        String hex = hex32(hi, lo);
        ObjectNode layout = layoutWithBeacons(beacon(spell(hex, upperA, dashesA), major, minor, null),
                beacon(spell(hex, upperB, dashesB), major, minor, BeaconIdentityUtil.toIdentityKey(hex, major, minor)));
        assertEquals(400, assertThrows(WebApplicationException.class, () -> validator.validate(layout))
                .getResponse().getStatus());
    }

    @Property
    void identityKeyWithOtherMajorIsRejected(@ForAll long hi, @ForAll long lo, @ForAll("u16") int major,
                                             @ForAll("u16") int otherMajor, @ForAll("u16") int minor) {
        if (major == otherMajor) {
            otherMajor = (major + 1) % 65536;
        }
        String hex = hex32(hi, lo);
        ObjectNode layout = layoutWithBeacons(beacon(spell(hex, false, true), major, minor,
                BeaconIdentityUtil.toIdentityKey(hex, otherMajor, minor)));
        assertEquals(400, assertThrows(WebApplicationException.class, () -> validator.validate(layout))
                .getResponse().getStatus());
    }

    @Provide
    Arbitrary<Integer> u16() {
        return Arbitraries.integers().between(0, 65535);
    }

    // ------------------------------------------------------------------ 6. anchors and shelf routing

    private ObjectNode layoutOf(List<ObjectNode> elements) {
        ObjectNode root = F.objectNode();
        ObjectNode grid = root.putObject("gridSize");
        grid.put("width", 10);
        grid.put("height", 10);
        ArrayNode array = root.putArray("elements");
        elements.forEach(array::add);
        return root;
    }

    private ObjectNode anchor(String anchorId) {
        ObjectNode e = F.objectNode();
        e.put("type", "anchor");
        if (anchorId != null) {
            e.put("anchorId", anchorId);
        }
        return e;
    }

    @Provide
    Arbitrary<String> anchorId() {
        return Arbitraries.strings().withCharRange('A', 'Z').withCharRange('0', '9').withChars('-')
                .ofMinLength(1).ofMaxLength(12);
    }

    @Provide
    Arbitrary<List<String>> anchorIds() {
        return anchorId().list().ofMaxSize(10);
    }

    @Property
    void uniqueWellFormedAnchorIdsAreAccepted(@ForAll("anchorIds") List<String> ids) {
        List<String> unique = ids.stream().distinct().toList();
        validator.validateAnchors(layoutOf(unique.stream().map(this::anchor).toList()));
    }

    @Property
    void duplicateAnchorIdIsRejected(@ForAll("anchorId") String id, @ForAll("anchorIds") List<String> others) {
        List<ObjectNode> elements = new ArrayList<>();
        elements.add(anchor(id));
        others.stream().filter(o -> !o.equals(id)).distinct().forEach(o -> elements.add(anchor(o)));
        elements.add(anchor(id));
        ObjectNode layout = layoutOf(elements);
        assertEquals(400, assertThrows(WebApplicationException.class, () -> validator.validateAnchors(layout))
                .getResponse().getStatus());
    }

    @Property
    void anchorIdOutsideThePatternIsRejected(@ForAll("anchorId") String good, @ForAll("badAnchorChars") String bad,
                                             @ForAll("fraction") double at, @ForAll boolean tooLong) {
        String id;
        if (tooLong) {
            id = good + "A".repeat(13 - Math.min(12, good.length()) + 0);
        } else {
            int cut = Math.min(good.length(), (int) Math.floor(at * (good.length() + 1)));
            id = good.substring(0, cut) + bad + good.substring(cut);
        }
        ObjectNode layout = layoutOf(List.of(anchor(id)));
        assertEquals(400, assertThrows(WebApplicationException.class, () -> validator.validateAnchors(layout),
                "anchorId '" + id + "'").getResponse().getStatus());
    }

    @Provide
    Arbitrary<String> badAnchorChars() {
        return Arbitraries.of("a", "z", " ", "_", "/", "ä", "\n", ".", "Ä", "٣", "１", "Ａ");
    }

    @Property(tries = 1)
    void anchorWithoutOrWithNonTextIdIsRejected() {
        for (ObjectNode element : List.of(anchor(null), anchor("").put("anchorId", 5), anchor("")))
        {
            ObjectNode layout = layoutOf(List.of(element));
            assertEquals(400, assertThrows(WebApplicationException.class, () -> validator.validateAnchors(layout))
                    .getResponse().getStatus());
        }
    }

    private ObjectNode shelf(int a, int b, Integer meter, String layoutCode) {
        ObjectNode e = F.objectNode();
        e.put("type", "shelf");
        e.put("category", a + "/" + b);
        if (meter != null) {
            e.put("meter", meter);
        }
        if (layoutCode != null) {
            e.put("layoutCode", layoutCode);
        }
        return e;
    }

    @Provide
    Arbitrary<Integer> sectionA() {
        return Arbitraries.integers().between(1, 9999);
    }

    @Provide
    Arbitrary<Integer> sectionB() {
        return Arbitraries.integers().between(1, 999);
    }

    @Provide
    Arbitrary<Integer> small() {
        return Arbitraries.integers().between(0, 99);
    }

    @Property
    void shelfWithMatchingMeterAndLayoutCodeIsAccepted(@ForAll("sectionA") int a, @ForAll("sectionB") int b,
                                                       @ForAll("small") int c, @ForAll("small") int d,
                                                       @ForAll boolean withMeter, @ForAll boolean withCode) {
        validator.validatePublishedShelfRouting(layoutOf(List.of(
                shelf(a, b, withMeter ? b : null, withCode ? a + "/" + b + "/" + c + "/" + d : null))));
    }

    @Property
    void shelfWithOtherPrefixIsRejected(@ForAll("sectionA") int a, @ForAll("sectionB") int b,
                                        @ForAll("sectionA") int otherA, @ForAll("sectionB") int otherB,
                                        @ForAll("small") int c, @ForAll("small") int d) {
        if (a == otherA && b == otherB) {
            otherA = a % 9999 + 1;
        }
        ObjectNode layout = layoutOf(List.of(shelf(a, b, b, otherA + "/" + otherB + "/" + c + "/" + d)));
        assertEquals(400, assertThrows(WebApplicationException.class,
                () -> validator.validatePublishedShelfRouting(layout)).getResponse().getStatus());
    }

    @Property
    void shelfWithOtherMeterIsRejected(@ForAll("sectionA") int a, @ForAll("sectionB") int b,
                                       @ForAll("small") int delta) {
        int meter = b + 1 + delta;
        ObjectNode layout = layoutOf(List.of(shelf(a, b, meter, null)));
        assertEquals(400, assertThrows(WebApplicationException.class,
                () -> validator.validatePublishedShelfRouting(layout)).getResponse().getStatus());
    }

    @Property
    void secondShelfOfTheSameCategoryIsRejected(@ForAll("sectionA") int a, @ForAll("sectionB") int b,
                                                @ForAll("small") int c, @ForAll("small") int d) {
        ObjectNode layout = layoutOf(List.of(shelf(a, b, b, null), shelf(a, b, b, a + "/" + b + "/" + c + "/" + d)));
        assertEquals(400, assertThrows(WebApplicationException.class,
                () -> validator.validatePublishedShelfRouting(layout)).getResponse().getStatus());
    }

    @Property
    void layoutCodeWithMoreThanTwoDigitsInTheLastPartsIsRejected(@ForAll("sectionA") int a, @ForAll("sectionB") int b,
                                                                 @ForAll("small") int c) {
        ObjectNode layout = layoutOf(List.of(shelf(a, b, b, a + "/" + b + "/" + c + "/100")));
        assertEquals(400, assertThrows(WebApplicationException.class,
                () -> validator.validatePublishedShelfRouting(layout)).getResponse().getStatus());
    }
}
