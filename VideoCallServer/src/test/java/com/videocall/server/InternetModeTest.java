package com.videocall.server;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.videocall.server.config.AccessCodeFilter;
import com.videocall.server.controller.IceController;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.util.Map;
import java.util.List;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import static org.junit.jupiter.api.Assertions.*;

class InternetModeTest {
    private static final String CODE = "testcode0123456789";

    @Test
    void internetRequiresCodeAndTurnCannotBePublic() {
        assertThrows(IllegalArgumentException.class, () -> new AccessCodeFilter("", true));
        assertThrows(IllegalArgumentException.class, () -> new AccessCodeFilter("1234", true));
        assertThrows(IllegalArgumentException.class, () -> new IceController(new ObjectMapper(), "", "abc", "test", ""));
        assertThrows(IllegalArgumentException.class, () -> new IceController(new ObjectMapper(), CODE, "abc", "", ""));
        assertThrows(IllegalArgumentException.class, () -> new IceController(new ObjectMapper(), "", "", "", "turn.json"));
        assertThrows(IllegalArgumentException.class, () -> new IceController(new ObjectMapper(), CODE, "abc", "test", "turn.json"));
    }

    @Test
    void checksAccessBeforeUpgradeAndRest() throws Exception {
        var filter = new AccessCodeFilter(CODE, true);
        for (String path : new String[]{"/", "/api/users", "/api/ice", "/ws/signaling"}) {
            var request = new MockHttpServletRequest("GET", path);
            var response = new MockHttpServletResponse();
            var chain = new MockFilterChain();
            filter.doFilter(request, response, chain);
            assertEquals(401, response.getStatus());
            assertNull(chain.getRequest());
            request.addHeader("Authorization", "Bearer " + CODE);
            filter.doFilter(request, new MockHttpServletResponse(), chain);
            assertSame(request, chain.getRequest());
        }
    }

    @Test
    void noTurnUsesStunWithNoCredentials() throws Exception {
        var mapper = new ObjectMapper();
        var response = new IceController(mapper, CODE, "", "", "").ice();
        var result = mapper.writeValueAsString(response.getBody());
        assertTrue(result.contains("stun:"));
        assertFalse(result.contains("credential"));
        assertFalse(result.contains(CODE));
        assertEquals("no-store", response.getHeaders().getCacheControl());
    }

    @Test
    void freeTurnReloadsAndExpiresWithoutLeakingSecrets(@TempDir Path dir) throws Exception {
        var file = dir.resolve("turn.json");
        var mapper = new ObjectMapper();
        var controller = new IceController(mapper, CODE, "", "", file.toString());
        assertFalse(mapper.writeValueAsString(controller.ice().getBody()).contains("credential"));
        String allowed = "turns:example.c.rstream.io:5349?transport=tcp";
        var config = Map.of("username", "v1:" + (Instant.now().getEpochSecond() + 900) + ":demo",
                "credential", "example", "urls", List.of(allowed, "turn:other.example:3478",
                "turns:example.c.rstream.io:5349?transport=udp"));
        mapper.writeValue(file.toFile(), config);
        var response = controller.ice();
        var servers = mapper.valueToTree(response.getBody()).path("iceServers");
        assertEquals(2, servers.size());
        assertEquals(mapper.valueToTree(List.of(allowed)), servers.get(1).path("urls"));
        assertEquals("no-store", response.getHeaders().getCacheControl());
        Files.writeString(file, mapper.writeValueAsString(config).replaceAll("v1:[0-9]+:", "v1:1000000000:"));
        assertFalse(mapper.writeValueAsString(controller.ice().getBody()).contains("credential"));
        Files.writeString(file, "{");
        assertTrue(mapper.writeValueAsString(controller.ice().getBody()).contains("stun:"));
    }

    @Test
    void healthzIsExemptFromAccessCodeFilter() throws Exception {
        var filter = new AccessCodeFilter(CODE, true);
        var request = new MockHttpServletRequest("GET", "/healthz");
        var response = new MockHttpServletResponse();
        var chain = new MockFilterChain();
        filter.doFilter(request, response, chain);
        assertEquals(200, response.getStatus());
        assertSame(request, chain.getRequest());
    }

    @Test
    void staticTurnWorksInPublicModeWithoutLeakingWhenBlank() throws Exception {
        var mapper = new ObjectMapper();
        var blankTurn = new IceController(mapper, "", "", "", "", "turn:relay.example.com:3478", "", "");
        var blankJson = mapper.writeValueAsString(blankTurn.ice().getBody());
        assertTrue(blankJson.contains("stun:"));
        assertFalse(blankJson.contains("credential"));
        assertFalse(blankJson.contains("relay.example.com"));

        var configured = new IceController(
                mapper,
                "",
                "",
                "",
                "",
                " turn:relay.example.com:3478 , turns:relay.example.com:443?transport=tcp ",
                "demoUser",
                "demoPass");
        var servers = mapper.valueToTree(configured.ice().getBody()).path("iceServers");
        assertEquals(2, servers.size());
        assertEquals("demoUser", servers.get(1).path("username").asText());
        assertEquals("demoPass", servers.get(1).path("credential").asText());
        assertEquals(
                List.of("turn:relay.example.com:3478", "turns:relay.example.com:443?transport=tcp"),
                mapper.convertValue(servers.get(1).path("urls"), List.class));
    }
}
