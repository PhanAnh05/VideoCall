/// Các loại bản tin điều phối (Signaling) trao đổi qua WebSocket với Backend Java.
enum SignalType {
  join('JOIN'),
  joinOk('JOIN_OK'),
  onlineUsers('ONLINE_USERS'),
  groupCreate('GROUP_CREATE'),
  groupInvite('GROUP_INVITE'),
  groupAccept('GROUP_ACCEPT'),
  groupLeave('GROUP_LEAVE'),
  groupState('GROUP_STATE'),
  groupEnd('GROUP_END'),
  groupOffer('GROUP_OFFER'),
  groupAnswer('GROUP_ANSWER'),
  groupIce('GROUP_ICE'),
  groupRetry('GROUP_RETRY'),
  callRequest('CALL_REQUEST'),
  callAccept('CALL_ACCEPT'),
  callReject('CALL_REJECT'),
  offer('OFFER'),
  answer('ANSWER'),
  iceCandidate('ICE_CANDIDATE'),
  endCall('END_CALL'),
  error('ERROR');

  const SignalType(this.wireValue);

  final String wireValue;

  static SignalType? fromWireValue(String? value) {
    if (value == null) return null;
    for (final item in SignalType.values) {
      if (item.wireValue == value) {
        return item;
      }
    }
    return null;
  }
}

/// Bản tin JSON tương thích 1-1 với `com.videocall.server.model.SignalMessage` ở Backend Java.
class SignalMessage {
  final SignalType type;
  final String? from;
  final String? to;
  final String? sdp;
  final String? candidate;
  final String? sdpMid;
  final int? sdpMLineIndex;
  final String? message;
  final List<String>? users;
  final String? groupId;
  final List<String>? pending;
  final List<String>? groupUsers;
  final bool? groupCapable;
  final int? attempt;

  const SignalMessage({
    required this.type,
    this.from,
    this.to,
    this.sdp,
    this.candidate,
    this.sdpMid,
    this.sdpMLineIndex,
    this.message,
    this.users,
    this.groupId,
    this.pending,
    this.groupUsers,
    this.groupCapable,
    this.attempt,
  });

  factory SignalMessage.fromJson(Map<String, dynamic> json) {
    final parsedType = SignalType.fromWireValue(json['type'] as String?);
    if (parsedType == null) {
      throw FormatException('Loai ban tin khong hop le: ${json['type']}');
    }

    final rawUsers = json['users'];
    List<String>? usersList;
    if (rawUsers is List) {
      usersList = rawUsers.map((e) => e.toString()).toList();
    }

    return SignalMessage(
      type: parsedType,
      from: json['from'] as String?,
      to: json['to'] as String?,
      sdp: json['sdp'] as String?,
      candidate: json['candidate'] as String?,
      sdpMid: json['sdpMid'] as String?,
      sdpMLineIndex: (json['sdpMLineIndex'] as num?)?.toInt(),
      message: json['message'] as String?,
      users: usersList,
      groupId: json['groupId'] as String?,
      pending: (json['pending'] as List?)?.cast<String>(),
      groupUsers: (json['groupUsers'] as List?)?.cast<String>(),
      groupCapable: json['groupCapable'] as bool?,
      attempt: json['attempt'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{'type': type.wireValue};
    if (from != null) map['from'] = from;
    if (to != null) map['to'] = to;
    if (sdp != null) map['sdp'] = sdp;
    if (candidate != null) map['candidate'] = candidate;
    if (sdpMid != null) map['sdpMid'] = sdpMid;
    if (sdpMLineIndex != null) map['sdpMLineIndex'] = sdpMLineIndex;
    if (message != null) map['message'] = message;
    if (users != null) map['users'] = users;
    if (groupId != null) map['groupId'] = groupId;
    if (pending != null) map['pending'] = pending;
    if (groupUsers != null) map['groupUsers'] = groupUsers;
    if (groupCapable != null) map['groupCapable'] = groupCapable;
    if (attempt != null) map['attempt'] = attempt;
    return map;
  }
}
