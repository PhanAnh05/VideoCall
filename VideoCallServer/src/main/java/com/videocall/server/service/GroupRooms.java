package com.videocall.server.service;

import com.videocall.server.model.SignalMessage;
import com.videocall.server.model.SignalType;
import com.videocall.server.model.UserSession;

import java.time.Instant;
import java.util.*;

import static com.videocall.server.model.SignalType.*;

/** Owned by CallSignalingService. All changes and notifications run under its lock. */
final class GroupRooms {
    private final UserSessionService sessions;
    private final Map<String, Room> byUser = new HashMap<>();

    private static final class Room {
        final String id, inviter;
        final Instant deadline = Instant.now().plusSeconds(60);
        // Stable join order determines which side offers on each edge.
        final List<String> joined = new ArrayList<>();
        final Set<String> pending = new LinkedHashSet<>();

        Room(String id, String inviter, List<String> invitees) {
            this.id = id;
            this.inviter = inviter;
            joined.add(inviter);
            pending.addAll(invitees);
        }

        SignalMessage snapshot(SignalType type) {
            var m = new SignalMessage(type);
            m.setGroupId(id);
            m.setFrom(inviter);
            m.setUsers(List.copyOf(joined));
            m.setPending(List.copyOf(pending));
            return m;
        }
    }

    GroupRooms(UserSessionService sessions) { this.sessions = sessions; }
    boolean busy(String name) { return byUser.containsKey(name); }

    void handle(UserSession sender, SignalMessage msg) {
        if (sender == null || !sender.isGroupCapable()) return;
        String name = sender.getUsername();
        String id = msg.getGroupId();
        if (id == null || !id.matches("[a-f0-9]{32}")) return;
        Room room = byUser.get(name);
        if (msg.getType() == GROUP_CREATE) {
            create(sender, id, msg.getUsers());
            return;
        }
        if (room == null || !room.id.equals(id)) {
            if (msg.getType() == GROUP_ACCEPT) end(name, id, "Lời mời đã hết hạn.");
            return;
        }
        switch (msg.getType()) {
            case GROUP_LEAVE -> leave(name);
            case GROUP_ACCEPT -> {
                if (!room.pending.contains(name)) return;
                if (!Instant.now().isBefore(room.deadline)) {
                    expire(Instant.now());
                    return;
                }
                room.pending.remove(name);
                room.joined.add(name);
                publish(room);
            }
            case GROUP_OFFER, GROUP_ANSWER, GROUP_ICE, GROUP_RETRY -> {
                int from = room.joined.indexOf(name), to = room.joined.indexOf(msg.getTo());
                if (from < 0 || to < 0 || from == to) return;
                if (msg.getType() == GROUP_OFFER && from > to ||
                    msg.getType() == GROUP_ANSWER && from < to ||
                    msg.getType() == GROUP_RETRY && from > to) return;
                if (msg.getAttempt() == null || msg.getAttempt() < 0 || msg.getAttempt() > 1) return;
                var out = new SignalMessage(msg.getType());
                out.setGroupId(id);
                out.setFrom(name);
                out.setTo(msg.getTo());
                out.setAttempt(msg.getAttempt());
                out.setSdp(msg.getSdp());
                out.setCandidate(msg.getCandidate());
                out.setSdpMid(msg.getSdpMid());
                out.setSdpMLineIndex(msg.getSdpMLineIndex());
                sessions.sendToUser(msg.getTo(), out);
            }
            default -> { }
        }
    }

    private void create(UserSession sender, String id, List<String> invitees) {
        String name = sender.getUsername();
        if (busy(name) || sender.getActivePeer() != null ||
                byUser.values().stream().anyMatch(r -> r.id.equals(id)) ||
                invitees == null || invitees.size() < 2 || invitees.size() > 3 ||
                new HashSet<>(invitees).size() != invitees.size() || invitees.contains(name)) {
            end(name, id, "Không thể tạo nhóm. Hãy chọn 2 hoặc 3 người khác.");
            return;
        }
        for (String target : invitees) {
            UserSession user = sessions.getByUsername(target);
            if (user == null || !user.getUsername().equals(target) || !user.isGroupCapable()
                    || !user.getSession().isOpen() || user.getActivePeer() != null || busy(target)) {
                end(name, id, "Có người đang bận, đã ngoại tuyến hoặc chưa cập nhật ứng dụng.");
                return;
            }
        }
        Room room = new Room(id, name, invitees);
        byUser.put(name, room);
        for (String target : invitees) byUser.put(target, room);
        publish(room);
        var invite = room.snapshot(GROUP_INVITE);
        for (String target : invitees) sessions.sendToUser(target, invite);
    }

    void leave(String name) {
        Room room = byUser.remove(name);
        if (room == null) return;
        room.pending.remove(name);
        room.joined.remove(name);
        if (room.inviter.equals(name)) cancelPending(room, "Người mời đã rời nhóm.");
        publish(room);
    }

    void expire(Instant now) {
        for (Room room : new HashSet<>(byUser.values())) {
            if (!room.pending.isEmpty() && !now.isBefore(room.deadline)) {
                cancelPending(room, "Lời mời đã hết hạn.");
                publish(room);
            }
        }
    }

    private void cancelPending(Room room, String reason) {
        for (String name : room.pending) {
            byUser.remove(name);
            end(name, room.id, reason);
        }
        room.pending.clear();
    }

    private void publish(Room room) {
        if (room.joined.size() < 2 && room.pending.isEmpty()) {
            for (String name : room.joined) {
                byUser.remove(name);
                end(name, room.id, "Không còn ai khác trong nhóm.");
            }
            return;
        }
        var state = room.snapshot(GROUP_STATE);
        for (String name : room.joined) sessions.sendToUser(name, state);
    }

    private void end(String name, String id, String reason) {
        var msg = new SignalMessage(GROUP_END);
        msg.setGroupId(id);
        msg.setMessage(reason);
        sessions.sendToUser(name, msg);
    }
}
