package at.htl.config;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertTrue;

class LoggingConfigTest {

    @Test
    void textFormatContainsRequestId() throws Exception {
        String props = java.nio.file.Files.readString(java.nio.file.Path.of("src/main/resources/application.properties"));
        assertTrue(props.contains("quarkus.log.console.format=") && props.contains("%X{requestId}"));
        assertTrue(props.contains("quarkus.log.console.json=${LOG_JSON:false}"));
    }
}
