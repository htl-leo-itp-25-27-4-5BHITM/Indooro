package at.htl.service.offline;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;

class CanonicalJsonTest {

    private static final ObjectMapper MAPPER = new ObjectMapper();

    private static String canonical(String json) throws Exception {
        return new String(CanonicalJson.toBytes(MAPPER.readTree(json)), StandardCharsets.UTF_8);
    }

    @Test
    void keyOrderDoesNotChangeTheBytes() throws Exception {
        JsonNode one = MAPPER.readTree("{\"b\":1,\"a\":{\"y\":2,\"x\":3},\"c\":[{\"q\":1,\"p\":2}]}");
        JsonNode two = MAPPER.readTree("{\"c\":[{\"p\":2,\"q\":1}],\"a\":{\"x\":3,\"y\":2},\"b\":1}");
        assertArrayEquals(CanonicalJson.toBytes(one), CanonicalJson.toBytes(two));
        assertEquals("{\"a\":{\"x\":3,\"y\":2},\"b\":1,\"c\":[{\"p\":2,\"q\":1}]}", canonical("{\"b\":1,\"a\":{\"y\":2,\"x\":3},\"c\":[{\"q\":1,\"p\":2}]}"));
    }

    @Test
    void arrayOrderIsKept() throws Exception {
        assertEquals("[3,1,2]", canonical("[3,1,2]"));
        assertEquals("{\"a\":[{\"z\":1},{\"a\":2}]}", canonical("{\"a\":[{\"z\":1},{\"a\":2}]}"));
    }

    @Test
    void keysSortByUtf16CodeUnitOrder() throws Exception {
        assertEquals("{\"B\":1,\"a\":2,\"ä\":3}", canonical("{\"ä\":3,\"a\":2,\"B\":1}"));
    }

    @Test
    void unicodeIsWrittenAsUtf8WithoutEscapes() throws Exception {
        byte[] bytes = CanonicalJson.toBytes(MAPPER.readTree("{\"name\":\"Käse \\u00fcber 🧀\"}"));
        assertEquals("{\"name\":\"Käse über 🧀\"}", new String(bytes, StandardCharsets.UTF_8));
    }

    @Test
    void numbersKeepTheirTextForm() throws Exception {
        assertEquals("[0,-7,1.99,12345678901234567890,0.5]", canonical("[0,-7,1.99,12345678901234567890,0.5]"));
    }

    @Test
    void outputIsCompactWithoutTrailingNewline() throws Exception {
        String text = canonical("{ \"a\" : 1 ,\n \"b\" : [ true , null ] }");
        assertEquals("{\"a\":1,\"b\":[true,null]}", text);
    }

    @Test
    void sha256OfFixedDocumentEqualsHandComputedConstant() throws Exception {
        // printf '{"a":1,"b":[true,null],"c":"x"}' | sha256sum
        byte[] bytes = CanonicalJson.toBytes(MAPPER.readTree("{\"c\":\"x\",\"b\":[true,null],\"a\":1}"));
        assertEquals("b4d9bb599eed5aa88d49671502b834be9d301293f1054c252deae8d0b5b54c57", CanonicalJson.sha256Hex(bytes));
    }
}
