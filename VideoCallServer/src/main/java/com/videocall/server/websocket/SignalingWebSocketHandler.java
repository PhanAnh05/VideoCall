package com.videocall.server.websocket;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.videocall.server.model.SignalMessage;
import com.videocall.server.model.SignalType;
import com.videocall.server.service.CallSignalingService;
import com.videocall.server.service.UserSessionService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.PongMessage;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.handler.TextWebSocketHandler;

/**
 * WebSocket Handler tiếp nhận mọi kết nối và bản tin text JSON tại /ws/signaling.
 */
@Component
public class SignalingWebSocketHandler extends TextWebSocketHandler {

    private static final Logger log = LoggerFactory.getLogger(SignalingWebSocketHandler.class);

    private final CallSignalingService callSignalingService;
    private final UserSessionService userSessionService;
    private final ObjectMapper objectMapper;

    public SignalingWebSocketHandler(
            CallSignalingService callSignalingService,
            UserSessionService userSessionService,
            ObjectMapper objectMapper
    ) {
        this.callSignalingService = callSignalingService;
        this.userSessionService = userSessionService;
        this.objectMapper = objectMapper;
    }

    @Override
    public void afterConnectionEstablished(WebSocketSession session) {
        log.debug("Ket noi WebSocket moi: id={}", session.getId());
    }

    @Override
    protected void handleTextMessage(WebSocketSession session, TextMessage textMessage) {
        try {
            SignalMessage signal = objectMapper.readValue(textMessage.getPayload(), SignalMessage.class);
            callSignalingService.handleMessage(session, signal);
        } catch (Exception ex) {
            log.warn("Loi doc JSON tu session {}: {}", session.getId(), ex.getMessage());
            SignalMessage error = new SignalMessage(SignalType.ERROR);
            error.setMessage("Định dạng bản tin JSON không hợp lệ.");
            userSessionService.sendMessage(session, error);
        }
    }

    @Override
    protected void handlePongMessage(WebSocketSession session, PongMessage message) {
        callSignalingService.touchSession(session);
    }

    @Override
    public void afterConnectionClosed(WebSocketSession session, CloseStatus status) {
        callSignalingService.handleDisconnect(session);
    }

    @Override
    public void handleTransportError(WebSocketSession session, Throwable exception) {
        log.warn("Loi ket noi WebSocket {}: {}", session.getId(), exception.getMessage());
        callSignalingService.handleDisconnect(session);
    }
}
