import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_call_flutter/screens/user_list_screen.dart';
import 'package:video_call_flutter/services/signaling_service.dart';
import 'package:video_call_flutter/models/signal_message.dart';

class FakeGroup extends SignalingService {
  final online = StreamController<List<String>>.broadcast();
  final group = StreamController<SignalMessage>.broadcast();
  final sent = <SignalMessage>[];

  @override
  String get currentUsername => 'Me';
  @override
  List<String> get latestOnlineUsers => [
    'Me',
    'An',
    'Bao',
    'Chi',
    'Dao',
    'Old',
  ];
  @override
  Stream<List<String>> get onlineUsersStream => online.stream;
  @override
  bool canGroupCall(String name) => name != 'Old';
  @override
  Stream<SignalMessage> get groupEvents => group.stream;
  @override
  void sendGroup(SignalMessage msg) => sent.add(msg);
}

void main() {
  test('preserve group state and retry generation', () {
    for (final message in [
      const SignalMessage(
        type: SignalType.groupState,
        groupId: 'x',
        users: ['A', 'B'],
        pending: ['C'],
      ),
      const SignalMessage(
        type: SignalType.groupIce,
        groupId: 'y',
        to: 'C',
        attempt: 1,
        candidate: 'candidate',
      ),
      const SignalMessage(
        type: SignalType.onlineUsers,
        users: ['A', 'B'],
        groupUsers: ['A'],
      ),
    ]) {
      expect(
        SignalMessage.fromJson(message.toJson()).toJson(),
        message.toJson(),
      );
    }
  });

  testWidgets(
    'select 2 or 3 invitees, exclude older clients and remove offline users',
    (tester) async {
      final mock = FakeGroup();
      await tester.pumpWidget(
        MaterialApp(home: UserListScreen(signalingService: mock)),
      );
      await tester.tap(find.text('Gọi nhóm'));
      await tester.pumpAndSettle();
      expect(find.text('Cần cập nhật ứng dụng'), findsOneWidget);
      for (final name in ['An', 'Bao', 'Chi', 'Dao']) {
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
      }
      expect(find.text('Gọi nhóm 4 người'), findsOneWidget);
      mock.online.add(['Me', 'An', 'Chi', 'Dao']);
      await tester.pumpAndSettle();
      expect(find.text('Gọi nhóm 3 người'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.text('Gọi Video'), findsNWidgets(3));
    },
  );

  testWidgets('decline or cancel an invitation without joining', (
    tester,
  ) async {
    final mock = FakeGroup();
    await tester.pumpWidget(
      MaterialApp(home: UserListScreen(signalingService: mock)),
    );
    const invite = SignalMessage(
      type: SignalType.groupInvite,
      groupId: 'x',
      from: 'An',
      pending: ['Me', 'Chi'],
    );
    mock.group.add(invite);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Từ chối'));
    await tester.pumpAndSettle();
    expect(mock.sent.single.type, SignalType.groupLeave);
    mock.group.add(invite);
    await tester.pumpAndSettle();
    mock.group.add(
      const SignalMessage(type: SignalType.groupEnd, groupId: 'x'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tham gia'), findsNothing);
    expect(mock.sent, hasLength(1));
    expect(find.text('Gọi nhóm'), findsOneWidget);
  });
}
