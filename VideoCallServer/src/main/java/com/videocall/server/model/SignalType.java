package com.videocall.server.model;

/**
 * Các loại bản tin điều phối (Signaling) trao đổi qua WebSocket giữa Client và Server.
 */
public enum SignalType {
    JOIN,
    JOIN_OK,
    ONLINE_USERS,
    GROUP_CREATE, GROUP_INVITE, GROUP_ACCEPT, GROUP_LEAVE, GROUP_STATE, GROUP_END,
    GROUP_OFFER, GROUP_ANSWER, GROUP_ICE, GROUP_RETRY,
    CALL_REQUEST,
    CALL_ACCEPT,
    CALL_REJECT,
    OFFER,
    ANSWER,
    ICE_CANDIDATE,
    END_CALL,
    ERROR
}
