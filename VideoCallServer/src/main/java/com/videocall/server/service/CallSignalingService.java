package com.videocall.server.service;

import com.videocall.server.model.SignalMessage;
import com.videocall.server.model.SignalType;
import com.videocall.server.model.UserSession;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.socket.WebSocketSession;

import java.time.Duration;
import java.time.Instant;

/**
 * Điều phối cuộc gọi 1-1 và nhóm, kiểm tra trạng thái bận trong cùng một khóa.
 * đăng nhập danh sách online, gửi lời mời gọi, chấp nhận/từ chối và chuyển tiếp SDP/ICE.
 */
@Service
public class CallSignalingService {

    private static final Logger log = LoggerFactory.getLogger(CallSignalingService.class);
    private static final Duration STALE_TIMEOUT = Duration.ofSeconds(35);
    private static final Duration REJOIN_STALE_TIMEOUT = Duration.ofSeconds(25);

    private final UserSessionService userSessionService;
    private final GroupRooms groups;

    public CallSignalingService(UserSessionService userSessionService) {
        this.userSessionService = userSessionService;
        this.groups = new GroupRooms(userSessionService);
    }

    @org.springframework.scheduling.annotation.Scheduled(fixedDelay = 2000)
    public synchronized void expireInvites() {
        groups.expire(java.time.Instant.now());
    }

    @org.springframework.scheduling.annotation.Scheduled(fixedDelay = 15000)
    public synchronized void pruneStaleSessions() {
        pruneStaleSessions(Instant.now());
    }

    public synchronized void pruneStaleSessions(Instant now) {
        Instant cutoff = now.minus(STALE_TIMEOUT);
        for (UserSession user : userSessionService.getAllSessions()) {
            WebSocketSession session = user.getSession();
            if (!session.isOpen()
                    || user.getLastSeenAt().isBefore(cutoff)
                    || !userSessionService.sendPing(session)) {
                log.info("Xoa phien treo cua nguoi dung '{}' (sessionId={})",
                        user.getUsername(), session.getId());
                handleDisconnect(session);
                userSessionService.closeQuietly(session);
            }
        }
    }

    public synchronized void touchSession(WebSocketSession session) {
        if (session == null) {
            return;
        }
        UserSession user = userSessionService.getBySessionId(session.getId());
        if (user != null) {
            user.touch();
        }
    }

    public synchronized void handleMessage(WebSocketSession session, SignalMessage message) {
        touchSession(session);
        if (message == null || message.getType() == null) {
            sendError(session, "Bản tin không hợp lệ hoặc thiếu trường type.");
            return;
        }

        switch (message.getType()) {
            case GROUP_CREATE, GROUP_ACCEPT, GROUP_LEAVE, GROUP_OFFER, GROUP_ANSWER, GROUP_ICE, GROUP_RETRY:
                groups.handle(userSessionService.getBySessionId(session.getId()), message);
                break;
            case JOIN:
                handleJoin(session, message);
                break;
            case CALL_REQUEST:
                handleCallRequest(session, message);
                break;
            case CALL_ACCEPT:
                handleCallAccept(session, message);
                break;
            case CALL_REJECT:
                handleCallReject(session, message);
                break;
            case OFFER:
            case ANSWER:
            case ICE_CANDIDATE:
                relayWebRtcSignal(session, message);
                break;
            case END_CALL:
                handleEndCall(session, message);
                break;
            default:
                sendError(session, "Loại bản tin không được hỗ trợ: " + message.getType());
                break;
        }
    }

    public synchronized void handleDisconnect(WebSocketSession session) {
        if (session == null) {
            return;
        }
        UserSession removed = userSessionService.removeBySessionId(session.getId());
        if (removed == null) {
            return;
        }

        groups.leave(removed.getUsername());
        String peerName = removed.getActivePeer();
        if (peerName != null && !peerName.isBlank()) {
            UserSession peer = userSessionService.getByUsername(peerName);
            if (peer != null) {
                if (removed.getUsername().equals(peer.getActivePeer())) {
                    peer.setActivePeer(null);
                }
                SignalMessage endNotice = new SignalMessage(SignalType.END_CALL);
                endNotice.setFrom(removed.getUsername());
                endNotice.setTo(peerName);
                endNotice.setMessage("Đối phương đã ngắt kết nối.");
                userSessionService.sendMessage(peer.getSession(), endNotice);
            }
        }

        userSessionService.broadcastOnlineUsers();
    }

    private void handleJoin(WebSocketSession session, SignalMessage message) {
        String rawName = message.getFrom();
        String cleanName = rawName != null ? rawName.trim() : "";

        if (cleanName.isEmpty() || cleanName.length() > 48 || cleanName.chars().anyMatch(Character::isISOControl)) {
            sendError(session, "Tên người dùng phải có từ 1 đến 48 ký tự hợp lệ.");
            return;
        }

        UserSession existing = userSessionService.getByUsername(cleanName);
        if (existing != null && !existing.getSession().getId().equals(session.getId())) {
            WebSocketSession oldSession = existing.getSession();
            boolean stale = !oldSession.isOpen()
                    || existing.getLastSeenAt().isBefore(Instant.now().minus(REJOIN_STALE_TIMEOUT))
                    || !userSessionService.sendPing(oldSession);
            if (stale) {
                log.info("Thu hoi ten '{}' tu phien cu da ngat/treo (sessionId={})",
                        cleanName, oldSession.getId());
                handleDisconnect(oldSession);
                userSessionService.closeQuietly(oldSession);
            }
        }

        boolean registered = userSessionService.registerUser(cleanName, session);
        if (!registered) {
            sendError(session, "Tên '" + cleanName + "' đã được sử dụng. Vui lòng chọn tên khác.");
            return;
        }

        userSessionService.getByUsername(cleanName).setGroupCapable(Boolean.TRUE.equals(message.getGroupCapable()));
        SignalMessage joinOk = new SignalMessage(SignalType.JOIN_OK);
        joinOk.setFrom(cleanName);
        joinOk.setMessage("Kết nối máy chủ thành công.");
        userSessionService.sendMessage(session, joinOk);

        userSessionService.broadcastOnlineUsers();
    }

    private void handleCallRequest(WebSocketSession session, SignalMessage message) {
        UserSession caller = userSessionService.getBySessionId(session.getId());
        if (caller == null) {
            sendError(session, "Bạn chưa đăng ký tên người dùng.");
            return;
        }

        String targetName = message.getTo() != null ? message.getTo().trim() : "";
        if (targetName.isEmpty()) {
            sendError(session, "Thiếu tên người nhận cuộc gọi.");
            return;
        }

        if (targetName.equals(caller.getUsername())) {
            sendError(session, "Không thể tự gọi cho chính mình.");
            return;
        }

        if (caller.getActivePeer() != null || groups.busy(caller.getUsername())) {
            sendError(session, "Bạn đang ở trong một cuộc gọi khác.");
            return;
        }

        UserSession callee = userSessionService.getByUsername(targetName);
        if (callee == null || !callee.getSession().isOpen()) {
            sendReject(session, targetName, caller.getUsername(), "Người dùng hiện không trực tuyến.");
            return;
        }

        if (callee.getActivePeer() != null || groups.busy(callee.getUsername())) {
            sendReject(session, targetName, caller.getUsername(), "Người dùng đang bận trong cuộc gọi khác.");
            return;
        }

        caller.setActivePeer(callee.getUsername());
        callee.setActivePeer(caller.getUsername());

        SignalMessage forward = new SignalMessage(SignalType.CALL_REQUEST);
        forward.setFrom(caller.getUsername());
        forward.setTo(callee.getUsername());
        userSessionService.sendMessage(callee.getSession(), forward);

        log.info("Cuoc goi moi: '{}' -> '{}'", caller.getUsername(), callee.getUsername());
    }

    private void handleCallAccept(WebSocketSession session, SignalMessage message) {
        UserSession callee = userSessionService.getBySessionId(session.getId());
        if (callee == null) {
            sendError(session, "Bạn chưa đăng ký tên người dùng.");
            return;
        }

        String callerName = message.getTo() != null ? message.getTo().trim() : callee.getActivePeer();
        if (callerName == null || !callerName.equals(callee.getActivePeer())) {
            sendError(session, "Không xác định được người gọi.");
            return;
        }

        UserSession caller = userSessionService.getByUsername(callerName);
        if (caller == null || !caller.getSession().isOpen() || !callee.getUsername().equals(caller.getActivePeer())) {
            callee.setActivePeer(null);
            SignalMessage ended = new SignalMessage(SignalType.END_CALL);
            ended.setFrom(callerName);
            ended.setTo(callee.getUsername());
            ended.setMessage("Người gọi đã ngắt kết nối.");
            userSessionService.sendMessage(session, ended);
            return;
        }

        caller.setActivePeer(callee.getUsername());
        callee.setActivePeer(caller.getUsername());

        SignalMessage forward = new SignalMessage(SignalType.CALL_ACCEPT);
        forward.setFrom(callee.getUsername());
        forward.setTo(caller.getUsername());
        userSessionService.sendMessage(caller.getSession(), forward);

        log.info("Cuoc goi duoc chap nhan: '{}' <-> '{}'", caller.getUsername(), callee.getUsername());
    }

    private void handleCallReject(WebSocketSession session, SignalMessage message) {
        UserSession callee = userSessionService.getBySessionId(session.getId());
        if (callee == null) {
            return;
        }

        String callerName = message.getTo() != null ? message.getTo().trim() : callee.getActivePeer();
        if (callerName == null || !callerName.equals(callee.getActivePeer())) return;
        callee.setActivePeer(null);

        if (callerName != null && !callerName.isEmpty()) {
            UserSession caller = userSessionService.getByUsername(callerName);
            if (caller != null) {
                if (callee.getUsername().equals(caller.getActivePeer())) {
                    caller.setActivePeer(null);
                }
                String reason = message.getMessage() != null && !message.getMessage().isBlank()
                        ? message.getMessage()
                        : "Người nhận đã từ chối cuộc gọi.";
                sendReject(caller.getSession(), callee.getUsername(), caller.getUsername(), reason);
            }
        }
    }

    private void relayWebRtcSignal(WebSocketSession session, SignalMessage message) {
        UserSession sender = userSessionService.getBySessionId(session.getId());
        if (sender == null) {
            sendError(session, "Bạn chưa đăng ký tên người dùng.");
            return;
        }

        String targetName = message.getTo() != null ? message.getTo().trim() : sender.getActivePeer();
        if (targetName == null || !targetName.equals(sender.getActivePeer())) {
            sendError(session, "Thiếu thông tin người nhận tín hiệu WebRTC.");
            return;
        }

        UserSession target = userSessionService.getByUsername(targetName);
        if (target == null || !target.getSession().isOpen() || !sender.getUsername().equals(target.getActivePeer())) {
            if (message.getType() == SignalType.OFFER || message.getType() == SignalType.ANSWER) {
                sendError(session, "Đối phương đã ngoại tuyến.");
            }
            return;
        }

        SignalMessage forward = new SignalMessage(message.getType());
        forward.setFrom(sender.getUsername());
        forward.setTo(target.getUsername());
        forward.setSdp(message.getSdp());
        forward.setCandidate(message.getCandidate());
        forward.setSdpMid(message.getSdpMid());
        forward.setSdpMLineIndex(message.getSdpMLineIndex());
        forward.setMessage(message.getMessage());

        userSessionService.sendMessage(target.getSession(), forward);
    }

    private void handleEndCall(WebSocketSession session, SignalMessage message) {
        UserSession sender = userSessionService.getBySessionId(session.getId());
        if (sender == null) {
            return;
        }

        String peerName = message.getTo() != null && !message.getTo().isBlank()
                ? message.getTo().trim()
                : sender.getActivePeer();
        if (peerName == null || !peerName.equals(sender.getActivePeer())) return;
        sender.setActivePeer(null);

        if (peerName != null && !peerName.isEmpty()) {
            UserSession peer = userSessionService.getByUsername(peerName);
            if (peer != null) {
                if (sender.getUsername().equals(peer.getActivePeer())) {
                    peer.setActivePeer(null);
                }
                SignalMessage forward = new SignalMessage(SignalType.END_CALL);
                forward.setFrom(sender.getUsername());
                forward.setTo(peer.getUsername());
                forward.setMessage(message.getMessage() != null && !message.getMessage().isBlank()
                        ? message.getMessage()
                        : "Cuộc gọi đã kết thúc.");
                userSessionService.sendMessage(peer.getSession(), forward);
            }
            log.info("Ket thuc cuoc goi: '{}' - '{}'", sender.getUsername(), peerName);
        }
    }

    private void sendReject(WebSocketSession targetSession, String from, String to, String reason) {
        SignalMessage reject = new SignalMessage(SignalType.CALL_REJECT);
        reject.setFrom(from);
        reject.setTo(to);
        reject.setMessage(reason);
        userSessionService.sendMessage(targetSession, reject);
    }

    private void sendError(WebSocketSession session, String errorMessage) {
        SignalMessage error = new SignalMessage(SignalType.ERROR);
        error.setMessage(errorMessage);
        userSessionService.sendMessage(session, error);
    }
}
