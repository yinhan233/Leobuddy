import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:leobuddy_app/core/api_client.dart';
import 'package:leobuddy_app/screens/campus_query_screen.dart';

void main() {
  testWidgets('five columns map to periods and row indices map to room numbers',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        httpClientProvider.overrideWithValue(() => MockClient((request) async {
              expect(request.url.path, '/api/hzau/empty-rooms');
              expect(request.url.queryParameters['allow_mock'], 'false');
              return http.Response.bytes(
                  utf8.encode(jsonEncode({
                    'source': 'HZAU_REAL_FREE_ROOMS',
                    'site_name': '三教A2',
                    'date_str': '2026-12-06',
                    'matrix': [
                      [0, 1, 1, 1, 0],
                      [1, 0, 1, 0, 1],
                    ],
                  })),
                  200);
            })),
      ],
      child: const MaterialApp(
        home: Scaffold(body: CampusQueryScreen(wideLayout: false)),
      ),
    ));
    await tester.ensureVisible(find.text('空闲教室'));
    await tester.tap(find.text('空闲教室'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查询'));
    await tester.pumpAndSettle();
    final room201 = find.widgetWithText(ListTile, '教室 201');
    final room202 = find.widgetWithText(ListTile, '教室 202');
    expect(
        find.descendant(
            of: room201, matching: find.text('第 1–2 节空闲 · 第 9–11 节空闲')),
        findsOneWidget);
    expect(
        find.descendant(
            of: room202, matching: find.text('第 3–4 节空闲 · 第 7–8 节空闲')),
        findsOneWidget);
  });
}
