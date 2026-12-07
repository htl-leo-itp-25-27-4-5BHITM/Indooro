package at.htl.testsupport;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;

/**
 * The one socket probe of the backend test tree ("is something listening on this port"). The decision
 * what to do when nothing listens (skip locally, fail in CI) lives in {@link OpenSearchAvailability} and
 * {@link PostgresAvailabilityCondition}. {@code ServiceProbeGuardTest} fails when another test file opens
 * a socket for this purpose.
 */
public final class ServiceProbe {

    /** Timeout the OpenSearch probes used before they were consolidated. */
    static final int LOCAL_TIMEOUT_MILLIS = 500;

    private ServiceProbe() {}

    public static boolean isReachable(String host, int port, int timeoutMillis) {
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress(host, port), timeoutMillis);
            return true;
        } catch (IOException e) {
            return false;
        }
    }

    public static boolean isLocalReachable(int port) {
        return isReachable("localhost", port, LOCAL_TIMEOUT_MILLIS);
    }
}
