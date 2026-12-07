package at.htl.config.health;

import io.agroal.api.AgroalDataSource;
import org.junit.jupiter.api.Test;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.transport.endpoints.BooleanResponse;

import java.io.IOException;
import java.sql.Connection;
import java.sql.SQLException;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class OpenSearchAndPostgresProbeTest {

    private static OpenSearchProbe openSearch(OpenSearchClient client) {
        OpenSearchProbe probe = new OpenSearchProbe();
        probe.client = client;
        return probe;
    }

    private static PostgresProbe postgres(AgroalDataSource dataSource) {
        PostgresProbe probe = new PostgresProbe();
        probe.dataSource = dataSource;
        return probe;
    }

    @Test
    void openSearchPingTrueFalseAndThrows() throws IOException {
        OpenSearchClient client = mock(OpenSearchClient.class);
        when(client.ping()).thenReturn(new BooleanResponse(true));
        assertTrue(openSearch(client).check().up());

        when(client.ping()).thenReturn(new BooleanResponse(false));
        DependencyProbe.Result down = openSearch(client).check();
        assertFalse(down.up());
        assertEquals("unreachable", down.detail());

        when(client.ping()).thenThrow(new IOException("secret-host:9200 refused"));
        DependencyProbe.Result failed = openSearch(client).check();
        assertFalse(failed.up());
        assertEquals("unreachable", failed.detail());
    }

    @Test
    void postgresConnectionValidInvalidAndThrows() throws SQLException {
        AgroalDataSource dataSource = mock(AgroalDataSource.class);
        Connection connection = mock(Connection.class);
        when(dataSource.getConnection()).thenReturn(connection);
        when(connection.isValid(1)).thenReturn(true);
        assertTrue(postgres(dataSource).check().up());

        when(connection.isValid(1)).thenReturn(false);
        assertFalse(postgres(dataSource).check().up());

        when(dataSource.getConnection()).thenThrow(new SQLException("jdbc:postgresql://secret-host/db"));
        DependencyProbe.Result failed = postgres(dataSource).check();
        assertFalse(failed.up());
        assertEquals("unreachable", failed.detail());
    }
}
