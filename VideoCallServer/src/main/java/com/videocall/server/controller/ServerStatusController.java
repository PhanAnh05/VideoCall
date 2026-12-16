package com.videocall.server.controller;

import com.videocall.server.service.UserSessionService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * REST API kiểm tra trạng thái server và danh sách thiết bị đang kết nối.
 */
@RestController
public class ServerStatusController {

    private final UserSessionService userSessionService;

    public ServerStatusController(UserSessionService userSessionService) {
        this.userSessionService = userSessionService;
    }

    @GetMapping("/healthz")
    public Map<String, Object> healthz() {
        return Map.of("status", "UP");
    }

    @GetMapping("/api/status")
    public Map<String, Object> getStatus() {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("status", "UP");
        body.put("maxGroupSize", 4);
        body.put("service", "VideoCallServer");
        body.put("onlineCount", userSessionService.getOnlineCount());
        body.put("websocketEndpoint", "/ws/signaling");
        return body;
    }

    @GetMapping("/api/users")
    public Map<String, Object> getOnlineUsers() {
        List<String> users = userSessionService.getOnlineUsernames();
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("count", users.size());
        body.put("users", users);
        return body;
    }
}
