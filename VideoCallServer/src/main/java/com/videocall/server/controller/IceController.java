package com.videocall.server.controller;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.io.IOException;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

@RestController
public class IceController {
    private static final List<String> STUN = List.of(
            "stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302");
    private static final Pattern FREE_URL = Pattern.compile(
            "turn:[a-z0-9-]+\\.c\\.rstream\\.io:3478\\?transport=(udp|tcp)"
            + "|turns:[a-z0-9-]+\\.c\\.rstream\\.io:5349\\?transport=tcp");
    private static final Pattern FREE_USER = Pattern.compile("^[a-z]\\d+:(\\d{10}):[!-~]+$");
    private final Path freeFile;
    private final ObjectMapper mapper;
    private final String keyId;
    private final String token;
    private final List<String> staticTurnUrls;
    private final String staticTurnUsername;
    private final String staticTurnCredential;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build();

    public IceController(ObjectMapper mapper,
                         String code,
                         String keyId,
                         String token,
                         String freePath) {
        this(mapper, code, keyId, token, freePath, "", "", "");
    }

    @Autowired
    public IceController(ObjectMapper mapper,
                         @Value("${VIDEO_CALL_CODE:}") String code,
                         @Value("${TURN_KEY_ID:}") String keyId,
                         @Value("${TURN_KEY_API_TOKEN:}") String token,
                         @Value("${VIDEO_CALL_FREE_TURN_FILE:}") String freePath,
                         @Value("${TURN_URLS:}") String turnUrls,
                         @Value("${TURN_USERNAME:}") String turnUsername,
                         @Value("${TURN_CREDENTIAL:}") String turnCredential) {
        this.mapper = mapper;
        this.keyId = keyId;
        this.token = token;
        this.freeFile = freePath.isBlank() ? null : Path.of(freePath);
        this.staticTurnUrls = parseTurnUrls(turnUrls);
        this.staticTurnUsername = turnUsername == null ? "" : turnUsername.trim();
        this.staticTurnCredential = turnCredential == null ? "" : turnCredential.trim();
        if (freeFile != null && (code.isBlank() || !keyId.isBlank() || !token.isBlank())) {
            throw new IllegalArgumentException("Free TURN requires access protection and a single provider.");
        }
        if ((!keyId.isBlank() || !token.isBlank()) &&
                (code.isBlank() || !keyId.matches("[a-zA-Z0-9_-]+") || token.isBlank())) {
            throw new IllegalArgumentException("TURN cần đủ VIDEO_CALL_CODE, TURN_KEY_ID và TURN_KEY_API_TOKEN.");
        }
    }

    private static List<String> parseTurnUrls(String raw) {
        if (raw == null || raw.isBlank()) {
            return List.of();
        }
        List<String> urls = new ArrayList<>();
        for (String part : raw.split(",")) {
            String trimmed = part.trim();
            if ((trimmed.startsWith("turn:") || trimmed.startsWith("turns:")) && !urls.contains(trimmed)) {
                urls.add(trimmed);
            }
        }
        return List.copyOf(urls);
    }

    // Prefer a relay on the same address family as the peer's IPv4 STUN path.
    // Preserve the TLS hostname for certificate verification and the original DNS fallback.
    private static void preferIpv4(List<String> urls) {
        if (urls.isEmpty() || !urls.get(0).startsWith("turn:")) return;
        String first = urls.get(0);
        String host = first.split(":")[1];
        try {
            for (InetAddress address : InetAddress.getAllByName(host)) {
                if (address instanceof Inet4Address && !address.isSiteLocalAddress()
                        && !address.isLoopbackAddress() && !address.isLinkLocalAddress()
                        && !address.isAnyLocalAddress() && !address.isMulticastAddress()) {
                    urls.add(0, first.replace(host, address.getHostAddress()));
                    return;
                }
            }
        } catch (UnknownHostException ignored) {
            // Android can still use its own resolver.
        }
    }

    // Reload per call so renewing an evaluation file doesn't interrupt WSS sessions.
    private List<Map<String, Object>> freeServers() {
        List<Map<String, Object>> servers = new ArrayList<>();
        servers.add(Map.of("urls", STUN));
        appendFreeFileTurn(servers);
        if (!staticTurnUrls.isEmpty() && !staticTurnUsername.isBlank() && !staticTurnCredential.isBlank()) {
            servers.add(Map.of(
                    "urls", staticTurnUrls,
                    "username", staticTurnUsername,
                    "credential", staticTurnCredential));
        }
        return servers;
    }

    private void appendFreeFileTurn(List<Map<String, Object>> servers) {
        if (freeFile == null || !Files.isRegularFile(freeFile)) return;
        try {
            if (Files.size(freeFile) > 16384) return;
            JsonNode config = mapper.readTree(Files.readAllBytes(freeFile));
            String username = config.path("username").asText("");
            String credential = config.path("credential").asText("");
            var match = FREE_USER.matcher(username);
            if (!match.matches() || credential.isBlank()
                    || Long.parseLong(match.group(1)) <= Instant.now().getEpochSecond() + 30) {
                return;
            }
            List<String> urls = new ArrayList<>();
            for (JsonNode url : config.path("urls")) {
                if (FREE_URL.matcher(url.asText()).matches() && !urls.contains(url.asText())) {
                    urls.add(url.asText());
                }
            }
            if (!urls.isEmpty()) {
                preferIpv4(urls);
                servers.add(Map.of("urls", urls, "username", username, "credential", credential));
            }
        } catch (IOException ignored) {
            // Keep direct calls available during a file replacement. Never log the file.
        }
    }

    @GetMapping("/api/ice")
    public ResponseEntity<?> ice() {
        if (keyId.isBlank()) {
            return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(Map.of("iceServers", freeServers()));
        }
        // Chỉ mã tạm thời của từng cuộc gọi được gửi tới điện thoại.
        HttpRequest request = HttpRequest.newBuilder(URI.create(
                "https://rtc.live.cloudflare.com/v1/turn/keys/" + keyId + "/credentials/generate-ice-servers"))
                .header("Authorization", "Bearer " + token)
                .header("Content-Type", "application/json")
                .timeout(Duration.ofSeconds(7))
                .POST(HttpRequest.BodyPublishers.ofString("{\"ttl\":14400}"))
                .build();
        try {
            var response = http.send(request, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() / 100 == 2) {
                JsonNode servers = mapper.readTree(response.body()).path("iceServers");
                if (servers.isArray() && !servers.isEmpty()) {
                    return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                            .body(Map.of("iceServers", servers));
                }
            }
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        } catch (IOException ignored) {
            // Không trả lại nội dung lỗi hoặc thông tin xác thực của nhà cung cấp.
        }
        return ResponseEntity.status(503).build();
    }
}
