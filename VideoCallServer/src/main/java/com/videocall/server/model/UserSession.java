package com.videocall.server.model;

import org.springframework.web.socket.WebSocketSession;

import java.time.Instant;

/**
 * Lưu thông tin phiên WebSocket của một thiết bị đang trực tuyến.
 */
public class UserSession {

    private final String username;
    private final WebSocketSession session;
    private final Instant connectedAt;
    private volatile String activePeer;
    private volatile boolean groupCapable;
    public boolean isGroupCapable() { return groupCapable; }
    public void setGroupCapable(boolean capable) { groupCapable = capable; }

    public UserSession(String username, WebSocketSession session) {
        this.username = username;
        this.session = session;
        this.connectedAt = Instant.now();
    }

    public String getUsername() {
        return username;
    }

    public WebSocketSession getSession() {
        return session;
    }

    public Instant getConnectedAt() {
        return connectedAt;
    }

    public String getActivePeer() {
        return activePeer;
    }

    public void setActivePeer(String activePeer) {
        this.activePeer = activePeer;
    }
}
