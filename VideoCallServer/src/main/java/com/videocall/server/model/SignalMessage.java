package com.videocall.server.model;

import com.fasterxml.jackson.annotation.JsonInclude;

import java.util.List;

/**
 * Bản tin JSON truyền qua WebSocket để điều phối cuộc gọi WebRTC.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public class SignalMessage {

    private SignalType type;
    private String from;
    private String to;
    private String sdp;
    private String candidate;
    private String sdpMid;
    private Integer sdpMLineIndex;
    private String message;
    private List<String> users;
    private String groupId;
    private List<String> pending;
    private List<String> groupUsers;
    private Boolean groupCapable;
    private Integer attempt;

    public String getGroupId() { return groupId; }
    public void setGroupId(String id) { groupId = id; }
    public List<String> getPending() { return pending; }
    public void setPending(List<String> names) { pending = names; }
    public List<String> getGroupUsers() { return groupUsers; }
    public void setGroupUsers(List<String> names) { groupUsers = names; }
    public Boolean getGroupCapable() { return groupCapable; }
    public void setGroupCapable(Boolean capable) { groupCapable = capable; }
    public Integer getAttempt() { return attempt; }
    public void setAttempt(Integer value) { attempt = value; }

    public SignalMessage() {
    }

    public SignalMessage(SignalType type) {
        this.type = type;
    }

    public SignalType getType() {
        return type;
    }

    public void setType(SignalType type) {
        this.type = type;
    }

    public String getFrom() {
        return from;
    }

    public void setFrom(String from) {
        this.from = from;
    }

    public String getTo() {
        return to;
    }

    public void setTo(String to) {
        this.to = to;
    }

    public String getSdp() {
        return sdp;
    }

    public void setSdp(String sdp) {
        this.sdp = sdp;
    }

    public String getCandidate() {
        return candidate;
    }

    public void setCandidate(String candidate) {
        this.candidate = candidate;
    }

    public String getSdpMid() {
        return sdpMid;
    }

    public void setSdpMid(String sdpMid) {
        this.sdpMid = sdpMid;
    }

    public Integer getSdpMLineIndex() {
        return sdpMLineIndex;
    }

    public void setSdpMLineIndex(Integer sdpMLineIndex) {
        this.sdpMLineIndex = sdpMLineIndex;
    }

    public String getMessage() {
        return message;
    }

    public void setMessage(String message) {
        this.message = message;
    }

    public List<String> getUsers() {
        return users;
    }

    public void setUsers(List<String> users) {
        this.users = users;
    }
}
