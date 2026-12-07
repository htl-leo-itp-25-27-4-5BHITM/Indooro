package at.htl.config;

import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import jakarta.ws.rs.container.ContainerRequestContext;
import jakarta.ws.rs.core.UriInfo;
import org.junit.jupiter.api.Test;

import java.net.URI;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

class MobileRateLimitFilterTest {

    @Test
    void mapsLimitedRoutesToRuleGroups() {
        assertEquals("upsell", MobileRateLimitFilter.routeGroup("/api/mobile/upsell/plan"));
        assertEquals("upsell", MobileRateLimitFilter.routeGroup("/api/mobile/upsell/suggestions"));
        assertEquals("upsell-event", MobileRateLimitFilter.routeGroup("/api/mobile/upsell/events"));
        assertEquals("upsell-event", MobileRateLimitFilter.routeGroup("/api/mobile/upsell/dismiss"));
        assertEquals("heavy", MobileRateLimitFilter.routeGroup("/api/export/pdf"));
        assertEquals("heavy", MobileRateLimitFilter.routeGroup("/api/convert/pdf-to-json"));
        assertEquals("route-order", MobileRateLimitFilter.routeGroup(
                "/api/mobile/stores/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/route-order"));
    }

    @Test
    void leavesOtherRoutesUnlimited() {
        assertNull(MobileRateLimitFilter.routeGroup("/api/mobile/recipes"));
        assertNull(MobileRateLimitFilter.routeGroup("/api/mobile/upsell/unknown"));
        assertNull(MobileRateLimitFilter.routeGroup("/api/products"));
        assertNull(MobileRateLimitFilter.routeGroup(null));
        // route-order: only the UUID segment form, nothing else under /api/mobile/stores
        assertNull(MobileRateLimitFilter.routeGroup("/api/mobile/stores/not-a-uuid/route-order"));
        assertNull(MobileRateLimitFilter.routeGroup("/api/mobile/stores/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/layout/current"));
        assertNull(MobileRateLimitFilter.routeGroup("/api/mobile/stores/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/route-order/extra"));
        assertNull(MobileRateLimitFilter.routeGroup("/api/mobile/stores/route-order"));
    }

    @Test
    void clientKeyUsesFirstForwardedForHop() {
        assertEquals("203.0.113.7", MobileRateLimitFilter.clientKey("203.0.113.7, 10.0.0.1", "10.0.0.9"));
        assertEquals("203.0.113.7", MobileRateLimitFilter.clientKey(" 203.0.113.7 ", "10.0.0.9"));
    }

    @Test
    void clientKeyFallsBackToRemoteAddress() {
        assertEquals("10.0.0.9", MobileRateLimitFilter.clientKey(null, "10.0.0.9"));
        assertEquals("10.0.0.9", MobileRateLimitFilter.clientKey("  ", "10.0.0.9"));
        assertEquals("unknown", MobileRateLimitFilter.clientKey(null, null));
    }

    @Test
    void countsRejectedRequestsPerGroup() {
        SimpleMeterRegistry registry = new SimpleMeterRegistry();
        MobileRateLimitFilter filter = new MobileRateLimitFilter();
        filter.upsellMaxRequests = 1;
        filter.upsellWindowSeconds = 600;
        filter.upsellEventMaxRequests = 5;
        filter.upsellEventWindowSeconds = 600;
        filter.heavyMaxRequests = 5;
        filter.heavyWindowSeconds = 60;
        filter.routeOrderMaxRequests = 5;
        filter.routeOrderWindowSeconds = 600;
        filter.maxKeys = 100;
        filter.meterRegistry = registry;
        filter.init();

        ContainerRequestContext request = mock(ContainerRequestContext.class);
        UriInfo uriInfo = mock(UriInfo.class);
        when(request.getMethod()).thenReturn("POST");
        when(request.getUriInfo()).thenReturn(uriInfo);
        when(uriInfo.getRequestUri()).thenReturn(URI.create("http://localhost/api/mobile/upsell/plan"));
        when(request.getHeaderString("X-Forwarded-For")).thenReturn("203.0.113.7");

        assertNull(filter.filter(request));
        assertEquals(429, filter.filter(request).getStatus());

        assertEquals(1.0, registry.get("indooro.ratelimit.rejected").tag("group", "upsell").counter().count());
    }
}
