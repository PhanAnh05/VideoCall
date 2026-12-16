package com.videocall.server;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.videocall.server.model.*;
import com.videocall.server.service.*;
import org.junit.jupiter.api.Test;
import org.springframework.web.socket.WebSocketSession;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;
import static com.videocall.server.model.SignalType.*;

class GroupRoomsTest {
    final ObjectMapper json = new ObjectMapper();
    final UserSessionService users = new UserSessionService(json);
    final CallSignalingService calls = new CallSignalingService(users);
    final Map<String, List<SignalMessage>> inbox = new HashMap<>();
    final Map<String, WebSocketSession> sockets = new HashMap<>();
    final String id = "a".repeat(32);

    GroupRoomsTest() {
        for (String name : List.of("A","B","C","D","E","Old")) {
            inbox.put(name, new ArrayList<>());
            var session = new CallSignalingServiceTest.FakeWebSocketSession(name, inbox.get(name), json);
            sockets.put(name, session);
            var join = new SignalMessage(JOIN);
            join.setFrom(name);
            join.setGroupCapable(!name.equals("Old"));
            calls.handleMessage(session, join);
        }
        inbox.values().forEach(List::clear);
    }

    void send(String name, SignalType type, String target, String... others) {
        SignalMessage msg = new SignalMessage(type);
        msg.setFrom("spoof");
        msg.setGroupId(id);
        msg.setTo(target);
        msg.setUsers(Arrays.asList(others));
        msg.setAttempt(0);
        calls.handleMessage(sockets.get(name), msg);
    }

    SignalMessage last(String name) { return inbox.get(name).getLast(); }

    @Test void fourMembersAndIndependentDepartures() {
        send("A", GROUP_CREATE, null, "B","C","D");
        assertEquals(GROUP_INVITE, last("B").getType());
        send("C", GROUP_ACCEPT, null);
        send("B", GROUP_ACCEPT, null);
        send("D", GROUP_ACCEPT, null);
        assertEquals(List.of("A","C","B","D"), last("D").getUsers());
        send("C", GROUP_OFFER, "D");
        assertEquals("C", last("D").getFrom());
        send("D", GROUP_ANSWER, "C");
        assertEquals(GROUP_ANSWER, last("C").getType());
        calls.handleDisconnect(sockets.get("A"));
        assertEquals(ONLINE_USERS, last("D").getType());
        assertEquals(List.of("C","B","D"), inbox.get("D").reversed().get(1).getUsers());
        send("C", GROUP_LEAVE, null);
        assertEquals(List.of("B","D"), last("D").getUsers());
        send("B", GROUP_LEAVE, null);
        assertEquals(GROUP_END, last("D").getType());
        send("D", CALL_REQUEST, "Old");
        assertEquals(CALL_REQUEST, last("Old").getType());
    }

    @Test void onlyAcceptedPeersInSameRoom() {
        send("A", GROUP_CREATE, null, "B","C");
        send("A", GROUP_OFFER, "B");
        assertEquals(GROUP_INVITE, last("B").getType());
        send("B", GROUP_ACCEPT, null);
        send("C", GROUP_ICE, "B");
        send("E", GROUP_OFFER, "B");
        send("B", GROUP_OFFER, "A");
        assertEquals(GROUP_STATE, last("A").getType());
        assertEquals(GROUP_STATE, last("B").getType());
        send("E", CALL_REQUEST, "C");
        assertEquals(CALL_REJECT, last("E").getType());
        send("A", GROUP_LEAVE, null);
        assertEquals(GROUP_END, last("C").getType());
        assertEquals(GROUP_END, last("B").getType());
    }

    @Test void invalidInvitationsAreAtomicAndDeclinesFreeEveryone() {
        for (String[] list : List.of(new String[]{"B"}, new String[]{"B","B"},
                new String[]{"B","A"}, new String[]{"B","C","D","E"}, new String[]{"B","Old"})) {
            send("A", GROUP_CREATE, null, list);
            assertEquals(GROUP_END, last("A").getType());
            assertTrue(inbox.get("B").isEmpty());
        }
        send("A", GROUP_CREATE, null, "B","C");
        send("B", GROUP_LEAVE, null);
        assertEquals(List.of("C"),last("A").getPending());
        send("C", GROUP_LEAVE, null);
        assertEquals(GROUP_END, last("A").getType());
        send("B", CALL_REQUEST, "A");
        assertEquals(CALL_REQUEST, last("A").getType());
    }
}
