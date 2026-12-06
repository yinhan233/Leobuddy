import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:leobuddy_app/core/adaptive_shell.dart';
import 'package:leobuddy_app/core/api_client.dart';
import 'package:leobuddy_app/main.dart';
import 'package:leobuddy_app/screens/login_demo_screen.dart';

const _studentIdField = Key('student-id-field');
const _passwordField = Key('password-field');
const _visibilityButton = Key('password-visibility-button');
const _loginButton = Key('login-submit-button');
const _demoButton = Key('demo-login-button');

Future<void> _pumpLogin(WidgetTester tester,
    {List<http.Request>? requests}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      httpClientProvider.overrideWithValue(() => MockClient((request) async {
            requests?.add(request);
            final body = switch (request.url.path) {
              '/api/hzau/login-init' => {
                  'session_id': 'fixture',
                  'captcha_required': false
                },
              '/api/hzau/portal-login' => {
                  'access_token': 'test-token',
                  'user': {
                    'is_demo': false,
                    'username': '验收账号',
                    'student_no': '2024317220001'
                  },
                },
              '/api/chat/sessions' => {'sessions': []},
              '/api/kb/documents' => {'documents': []},
              '/api/settings/llm/test' => {'ok': true, 'latency_ms': 20},
              '/api/chat/demo' => {'reply': 'DeepSeek 测试回复'},
              _ => <String, dynamic>{},
            };
            return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
          })),
    ],
    child: const LeoBuddyApp(),
  ));
}

TextField _textField(WidgetTester tester, Key key) {
  return tester.widget<TextField>(find.byKey(key));
}

void _expectWorkspace() {
  expect(find.byType(LoginDemoScreen), findsNothing);
  expect(find.byType(AdaptiveShell), findsOneWidget);
  final navigation = find.byType(BottomNavigationBar);
  expect(navigation, findsOneWidget);
  for (final label in ['对话', '课表日程', '校园查询', '设置']) {
    expect(find.descendant(of: navigation, matching: find.text(label)),
        findsOneWidget);
  }
}

void main() {
  testWidgets('demo settings test and use a DeepSeek key without campus login',
      (tester) async {
    final requests = <http.Request>[];
    await _pumpLogin(tester, requests: requests);
    await tester.ensureVisible(find.byKey(_demoButton));
    await tester.tap(find.byKey(_demoButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-model')));
    await tester.pumpAndSettle();
    expect(find.text('DeepSeek · deepseek-flash'), findsOneWidget);
    expect(find.text('API 地址'), findsNothing);
    await tester.enterText(find.byType(TextField), 'sk-demo-fixture');
    await tester.tap(find.text('测试连接'));
    await tester.pumpAndSettle();
    expect(find.textContaining('连接成功'), findsOneWidget);
    await tester.tap(find.text('保存配置'));
    await tester.pumpAndSettle();
    expect(find.text('模型配置已保存。'), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-chat')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('chat-draft-field')), '演示问题');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-message-button')));
    await tester.pumpAndSettle();
    expect(requests.map((request) => request.url.path), [
      '/api/settings/llm/test',
      '/api/chat/demo',
    ]);
    for (final request in requests) {
      expect(request.headers['authorization'], isNull);
      expect(jsonDecode(request.body)['api_key'], 'sk-demo-fixture');
    }
  });

  testWidgets('empty student id is rejected and focused', (tester) async {
    await _pumpLogin(tester);
    await tester.enterText(find.byKey(_passwordField), '123456');
    await tester.tap(find.byKey(_loginButton));
    await tester.pump();

    expect(find.text('请输入华农学号'), findsOneWidget);
    expect(find.text('密码至少 6 位'), findsNothing);
    expect(_textField(tester, _studentIdField).focusNode!.hasFocus, isTrue);
    expect(find.byType(AdaptiveShell), findsNothing);
  });

  testWidgets('password five fails and six enters the shared shell',
      (tester) async {
    await _pumpLogin(tester);
    await tester.enterText(find.byKey(_studentIdField), ' 2024317220001 ');
    await tester.enterText(find.byKey(_passwordField), '12345');
    await tester.tap(find.byKey(_loginButton));
    await tester.pump();

    expect(find.text('密码至少 6 位'), findsOneWidget);
    expect(_textField(tester, _passwordField).focusNode!.hasFocus, isTrue);
    expect(find.byType(AdaptiveShell), findsNothing);

    await tester.enterText(find.byKey(_passwordField), '123456');
    await tester.pump();
    expect(find.text('密码至少 6 位'), findsNothing);

    await tester.tap(find.byKey(_loginButton));
    await tester.pumpAndSettle();
    _expectWorkspace();
    expect(find.text('演示模式'), findsNothing);
  });

  testWidgets('demo bypasses invalid fields and enters the same shell',
      (tester) async {
    await _pumpLogin(tester);
    await tester.enterText(find.byKey(_passwordField), '1');
    await tester.tap(find.byKey(_loginButton));
    await tester.pump();
    expect(find.text('请输入华农学号'), findsOneWidget);
    expect(find.text('密码至少 6 位'), findsOneWidget);

    await tester.ensureVisible(find.byKey(_demoButton));
    await tester.tap(find.byKey(_demoButton));
    await tester.pump();
    _expectWorkspace();
  });

  testWidgets('three non-BMP graphemes do not pass six-character validation',
      (tester) async {
    await _pumpLogin(tester);
    await tester.enterText(find.byKey(_studentIdField), '2024317220001');
    await tester.enterText(find.byKey(_passwordField), '𐐀𐐁𐐂');
    expect(_textField(tester, _passwordField).controller!.text.length, 6);

    await tester.tap(find.byKey(_loginButton));
    await tester.pump();

    expect(find.text('密码至少 6 位'), findsOneWidget);
    expect(find.byType(AdaptiveShell), findsNothing);
  });

  testWidgets('password visibility preserves text and selection',
      (tester) async {
    await _pumpLogin(tester);
    await tester.enterText(find.byKey(_passwordField), 'abcdef');
    final controller = _textField(tester, _passwordField).controller!;
    const selection = TextSelection(baseOffset: 2, extentOffset: 4);
    controller.selection = selection;
    await tester.pump();

    await tester.tap(find.byKey(_visibilityButton));
    await tester.pump();
    expect(_textField(tester, _passwordField).obscureText, isFalse);
    expect(controller.text, 'abcdef');
    expect(controller.selection, selection);

    await tester.tap(find.byKey(_visibilityButton));
    await tester.pump();
    expect(_textField(tester, _passwordField).obscureText, isTrue);
    expect(controller.text, 'abcdef');
    expect(controller.selection, selection);
  });
}
