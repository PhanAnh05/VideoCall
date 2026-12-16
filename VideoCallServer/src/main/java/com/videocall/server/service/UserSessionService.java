package com.videocall.server.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.videocall.server.model.SignalMessage;
import com.videocall.server.model.SignalType;
import com.videocall.server.model.UserSession;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.socket.PingMessage;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Quản lý danh sách người dùng đang kết nối WebSocket và gửi bản tin điều phối.
 */
@Service
public class UserSessionService {

    private static final Logger log = LoggerFactory.getLogger(UserSessionService.class);

    private final ConcurrentHashMap<String, UserSession> usersByName = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<String, String> sessionIdToUsername = new ConcurrentHashMap<>();
    private final ObjectMapper objectMapper;

    public UserSessionService(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
    }

    /**
     * Đăng ký tên người dùng gắn với phiên WebSocket hiện tại.
     *
     * @return true nếu đăng ký thành công, false nếu tên rỗng hoặc đã tồn tại.
     */
    public boolean registerUser(String username, WebSocketSession session) {
        if (username == null || session == null) {
            return false;
        }
        String cleanName = username.trim();
        if (cleanName.isEmpty()) {
            return false;
        }
        if (sessionIdToUsername.containsKey(session.getId())) {
            return false;
        }

        UserSession newUser = new UserSession(cleanName, session);
        UserSession existing = usersByName.putIfAbsent(cleanName, newUser);
        if (existing != null) {
            return false;
        }

        sessionIdToUsername.put(session.getId(), cleanName);
        log.info("Nguoi dung '{}' da tham gia (sessionId={})", cleanName, session.getId());
        return true;
    }

    /**
     * Xóa người dùng khi WebSocket ngắt kết nối.
     */
    public UserSession removeBySessionId(String sessionId) {
        if (sessionId == null) {
            return null;
        }
        String username = sessionIdToUsername.remove(sessionId);
        if (username == null) {
            return null;
        }
        UserSession removed = usersByName.remove(username);
        log.info("Nguoi dung '{}' da ngat ket noi (sessionId={})", username, sessionId);
        return removed;
    }

    public UserSession getByUsername(String username) {
        if (username == null) {
            return null;
        }
        return usersByName.get(username.trim());
    }

    public UserSession getBySessionId(String sessionId) {
        if (sessionId == null) {
            return null;
        }
        String username = sessionIdToUsername.get(sessionId);
        if (username == null) {
            return null;
        }
        return usersByName.get(username);
    }

    public List<String> getOnlineUsernames() {
        List<String> names = new ArrayList<>(usersByName.keySet());
        Collections.sort(names, String.CASE_INSENSITIVE_ORDER);
        return names;
    }

    public int getOnlineCount() {
        return usersByName.size();
    }

    public List<UserSession> getAllSessions() {
        return new ArrayList<>(usersByName.values());
    }

    public boolean sendPing(WebSocketSession session) {
        if (session == null || !session.isOpen()) {
            return false;
        }
        try {
            synchronized (session) {
                if (!session.isOpen()) {
                    return false;
                }
                session.sendMessage(new PingMessage());
            }
            return true;
        } catch (IOException ex) {
            return false;
        }
    }

    public void closeQuietly(WebSocketSession session) {
        if (session == null || !session.isOpen()) {
            return;
        }
        try {
            synchronized (session) {
                if (session.isOpen()) {
                    session.close();
                }
            }
        } catch (IOException ignored) {
        }
    }

    /**
     * Gửi bản tin JSON qua WebSocket theo cách thread-safe trên từng session.
     */
    public void sendMessage(WebSocketSession session, SignalMessage message) {
        if (session == null || message == null || !session.isOpen()) {
            return;
        }
        try {
            String json = objectMapper.writeValueAsString(message);
            TextMessage textMessage = new TextMessage(json);
            synchronized (session) {
                if (session.isOpen()) {
                    session.sendMessage(textMessage);
                }
            }
        } catch (IOException ex) {
            log.warn("Khong the gui ban tin {} toi session {}: {}",
                    message.getType(), session.getId(), ex.getMessage());
        }
    }

    public boolean sendToUser(String username, SignalMessage message) {
        UserSession target = getByUsername(username);
        if (target == null || !target.getSession().isOpen()) {
            return false;
        }
        sendMessage(target.getSession(), message);
        return true;
    }

    /**
     * Phát danh sách người dùng trực tuyến mới nhất tới tất cả thiết bị đang kết nối.
     */
    public void broadcastOnlineUsers() {
        SignalMessage update = new SignalMessage(SignalType.ONLINE_USERS);
        update.setUsers(getOnlineUsernames());
        update.setGroupUsers(usersByName.values().stream().filter(UserSession::isGroupCapable)
                .map(UserSession::getUsername).sorted().toList());

        for (UserSession userSession : usersByName.values()) {
            sendMessage(userSession.getSession(), update);
        }
    }
}
