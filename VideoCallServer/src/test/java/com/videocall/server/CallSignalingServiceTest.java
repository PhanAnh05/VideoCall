package com.videocall.server;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.videocall.server.model.SignalMessage;
import com.videocall.server.model.SignalType;
import com.videocall.server.service.CallSignalingService;
import com.videocall.server.service.UserSessionService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketExtension;
import org.springframework.web.socket.WebSocketMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URI;
import java.security.Principal;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

class CallSignalingServiceTest {

    private ObjectMapper objectMapper;
    private UserSessionService userSessionService;
    private CallSignalingService callSignalingService;

    @BeforeEach
    void setUp() {
        objectMapper = new ObjectMapper();
        userSessionService = new UserSessionService(objectMapper);
        callSignalingService = new CallSignalingService(userSessionService);
    }

    @Test
    void joinRegistersUserRepliesJoinOkAndBroadcastsOnlineUsers() {
        List<SignalMessage> aliceMessages = new ArrayList<>();
        WebSocketSession aliceSession = new FakeWebSocketSession("s1", aliceMessages, objectMapper);

        SignalMessage join = new SignalMessage(SignalType.JOIN);
        join.setFrom("Alice");

        callSignalingService.handleMessage(aliceSession, join);

        assertEquals(List.of("Alice"), userSessionService.getOnlineUsernames());
        assertEquals(2, aliceMessages.size());
        assertEquals(SignalType.JOIN_OK, aliceMessages.get(0).getType());
        assertEquals("Alice", aliceMessages.get(0).getFrom());
        assertEquals(SignalType.ONLINE_USERS, aliceMessages.get(1).getType());
        assertEquals(List.of("Alice"), aliceMessages.get(1).getUsers());
    }

    @Test
    void duplicateUsernameReturnsError() {
        List<SignalMessage> aliceMessages = new ArrayList<>();
        List<SignalMessage> duplicateMessages = new ArrayList<>();
        WebSocketSession s1 = new FakeWebSocketSession("s1", aliceMessages, objectMapper);
        WebSocketSession s2 = new FakeWebSocketSession("s2", duplicateMessages, objectMapper);

        joinUser(s1, "Alice");
        joinUser(s2, "Alice");

        assertEquals(1, duplicateMessages.size());
        assertEquals(SignalType.ERROR, duplicateMessages.get(0).getType());
        assertEquals(1, userSessionService.getOnlineCount());
    }

    @Test
    void fullCallSignalingFlowRelaysMessagesToCorrectTarget() {
        List<SignalMessage> aliceMessages = new ArrayList<>();
        List<SignalMessage> bobMessages = new ArrayList<>();
        WebSocketSession aliceSession = new FakeWebSocketSession("s1", aliceMessages, objectMapper);
        WebSocketSession bobSession = new FakeWebSocketSession("s2", bobMessages, objectMapper);

        joinUser(aliceSession, "Alice");
        joinUser(bobSession, "Bob");
        aliceMessages.clear();
        bobMessages.clear();

        // 1. Alice -> Bob: CALL_REQUEST
        SignalMessage req = new SignalMessage(SignalType.CALL_REQUEST);
        req.setTo("Bob");
        callSignalingService.handleMessage(aliceSession, req);
        assertEquals(1, bobMessages.size());
        assertEquals(SignalType.CALL_REQUEST, bobMessages.get(0).getType());
        assertEquals("Alice", bobMessages.get(0).getFrom());

        // 2. Bob -> Alice: CALL_ACCEPT
        SignalMessage accept = new SignalMessage(SignalType.CALL_ACCEPT);
        accept.setTo("Alice");
        callSignalingService.handleMessage(bobSession, accept);
        assertEquals(1, aliceMessages.size());
        assertEquals(SignalType.CALL_ACCEPT, aliceMessages.get(0).getType());
        assertEquals("Bob", aliceMessages.get(0).getFrom());

        // 3. Alice -> Bob: OFFER
        SignalMessage offer = new SignalMessage(SignalType.OFFER);
        offer.setTo("Bob");
        offer.setSdp("v=0-offer-sdp");
        callSignalingService.handleMessage(aliceSession, offer);
        assertEquals(SignalType.OFFER, bobMessages.get(1).getType());
        assertEquals("v=0-offer-sdp", bobMessages.get(1).getSdp());

        // 4. Bob -> Alice: ANSWER
        SignalMessage answer = new SignalMessage(SignalType.ANSWER);
        answer.setTo("Alice");
        answer.setSdp("v=0-answer-sdp");
        callSignalingService.handleMessage(bobSession, answer);
        assertEquals(SignalType.ANSWER, aliceMessages.get(1).getType());
        assertEquals("v=0-answer-sdp", aliceMessages.get(1).getSdp());

        // 5. Alice -> Bob: ICE_CANDIDATE
        SignalMessage ice = new SignalMessage(SignalType.ICE_CANDIDATE);
        ice.setTo("Bob");
        ice.setSdpMid("0");
        ice.setSdpMLineIndex(0);
        ice.setCandidate("candidate:1 1 UDP 2122260223 192.168.1.5 50000 typ host");
        callSignalingService.handleMessage(aliceSession, ice);
        assertEquals(SignalType.ICE_CANDIDATE, bobMessages.get(2).getType());
        assertEquals("0", bobMessages.get(2).getSdpMid());
        assertEquals(0, bobMessages.get(2).getSdpMLineIndex());

        // 6. Bob -> Alice: END_CALL
        SignalMessage end = new SignalMessage(SignalType.END_CALL);
        end.setTo("Alice");
        callSignalingService.handleMessage(bobSession, end);
        assertEquals(SignalType.END_CALL, aliceMessages.get(2).getType());
        assertNull(userSessionService.getByUsername("Alice").getActivePeer());
        assertNull(userSessionService.getByUsername("Bob").getActivePeer());
    }

    @Test
    void disconnectMidCallNotifiesPeerWithEndCall() {
        List<SignalMessage> aliceMessages = new ArrayList<>();
        List<SignalMessage> bobMessages = new ArrayList<>();
        WebSocketSession aliceSession = new FakeWebSocketSession("s1", aliceMessages, objectMapper);
        WebSocketSession bobSession = new FakeWebSocketSession("s2", bobMessages, objectMapper);

        joinUser(aliceSession, "Alice");
        joinUser(bobSession, "Bob");

        SignalMessage req = new SignalMessage(SignalType.CALL_REQUEST);
        req.setTo("Bob");
        callSignalingService.handleMessage(aliceSession, req);

        aliceMessages.clear();
        callSignalingService.handleDisconnect(bobSession);

        assertEquals(2, aliceMessages.size());
        assertEquals(SignalType.END_CALL, aliceMessages.get(0).getType());
        assertEquals("Bob", aliceMessages.get(0).getFrom());
        assertEquals(SignalType.ONLINE_USERS, aliceMessages.get(1).getType());
        assertEquals(List.of("Alice"), aliceMessages.get(1).getUsers());
        assertNull(userSessionService.getByUsername("Alice").getActivePeer());
    }

    @Test
    void pruneStaleSessionsRemovesUnresponsiveSession() {
        List<SignalMessage> aliceMessages = new ArrayList<>();
        List<SignalMessage> bobMessages = new ArrayList<>();
        WebSocketSession aliceSession = new FakeWebSocketSession("s1", aliceMessages, objectMapper);
        WebSocketSession bobSession = new FakeWebSocketSession("s2", bobMessages, objectMapper);

        joinUser(aliceSession, "Alice");
        joinUser(bobSession, "Bob");

        SignalMessage req = new SignalMessage(SignalType.CALL_REQUEST);
        req.setTo("Bob");
        callSignalingService.handleMessage(aliceSession, req);

        userSessionService.getByUsername("Bob").setLastSeenAt(Instant.now().minusSeconds(40));
        aliceMessages.clear();

        callSignalingService.pruneStaleSessions(Instant.now());

        assertNull(userSessionService.getByUsername("Bob"));
        assertFalse(bobSession.isOpen());
        assertEquals(List.of("Alice"), userSessionService.getOnlineUsernames());
        assertEquals(2, aliceMessages.size());
        assertEquals(SignalType.END_CALL, aliceMessages.get(0).getType());
        assertEquals("Bob", aliceMessages.get(0).getFrom());
        assertEquals(SignalType.ONLINE_USERS, aliceMessages.get(1).getType());
        assertEquals(List.of("Alice"), aliceMessages.get(1).getUsers());
    }

    @Test
    void rejoinEvictsClosedOrStaleSessionWithSameUsername() {
        List<SignalMessage> firstMessages = new ArrayList<>();
        List<SignalMessage> secondMessages = new ArrayList<>();
        WebSocketSession s1 = new FakeWebSocketSession("s1", firstMessages, objectMapper);
        WebSocketSession s2 = new FakeWebSocketSession("s2", secondMessages, objectMapper);

        joinUser(s1, "Alice");
        userSessionService.getByUsername("Alice").setLastSeenAt(Instant.now().minusSeconds(30));

        joinUser(s2, "Alice");

        assertFalse(s1.isOpen());
        assertEquals(1, userSessionService.getOnlineCount());
        assertSame(s2, userSessionService.getByUsername("Alice").getSession());
        assertEquals(SignalType.JOIN_OK, secondMessages.get(0).getType());
        assertEquals("Alice", secondMessages.get(0).getFrom());
    }

    private void joinUser(WebSocketSession session, String username) {
        SignalMessage join = new SignalMessage(SignalType.JOIN);
        join.setFrom(username);
        callSignalingService.handleMessage(session, join);
    }

    /**
     * WebSocketSession giả lập thuần Java để unit test không phụ thuộc Mockito/ByteBuddy.
     */
    static class FakeWebSocketSession implements WebSocketSession {
        private final String id;
        private final List<SignalMessage> sentMessages;
        private final ObjectMapper mapper;
        private final Map<String, Object> attributes = new HashMap<>();
        private boolean open = true;
        private int textLimit = 65536;
        private int binaryLimit = 65536;

        FakeWebSocketSession(String id, List<SignalMessage> sentMessages, ObjectMapper mapper) {
            this.id = id;
            this.sentMessages = sentMessages;
            this.mapper = mapper;
        }

        @Override
        public String getId() {
            return id;
        }

        @Override
        public URI getUri() {
            return URI.create("ws://localhost:8080/ws/signaling");
        }

        @Override
        public HttpHeaders getHandshakeHeaders() {
            return new HttpHeaders();
        }

        @Override
        public Map<String, Object> getAttributes() {
            return attributes;
        }

        @Override
        public Principal getPrincipal() {
            return null;
        }

        @Override
        public InetSocketAddress getLocalAddress() {
            return null;
        }

        @Override
        public InetSocketAddress getRemoteAddress() {
            return null;
        }

        @Override
        public String getAcceptedProtocol() {
            return null;
        }

        @Override
        public void setTextMessageSizeLimit(int messageSizeLimit) {
            this.textLimit = messageSizeLimit;
        }

        @Override
        public int getTextMessageSizeLimit() {
            return textLimit;
        }

        @Override
        public void setBinaryMessageSizeLimit(int messageSizeLimit) {
            this.binaryLimit = messageSizeLimit;
        }

        @Override
        public int getBinaryMessageSizeLimit() {
            return binaryLimit;
        }

        @Override
        public List<WebSocketExtension> getExtensions() {
            return Collections.emptyList();
        }

        @Override
        public void sendMessage(WebSocketMessage<?> message) throws IOException {
            if (message instanceof TextMessage textMessage) {
                sentMessages.add(mapper.readValue(textMessage.getPayload(), SignalMessage.class));
            }
        }

        @Override
        public boolean isOpen() {
            return open;
        }

        @Override
        public void close() {
            open = false;
        }

        @Override
        public void close(CloseStatus status) {
            open = false;
        }
    }
}
