import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_state.dart';

const deepSeekBaseUrl = 'https://api.deepseek.com';
const deepSeekDefaultModel = 'deepseek-flash';
const deepSeekModels = [deepSeekDefaultModel, 'deepseek-v4-pro'];

class DemoModelConfig {
  const DemoModelConfig({required this.apiKey, required this.model});

  final String apiKey;
  final String model;
}

final demoModelProvider = StateProvider<DemoModelConfig?>((ref) {
  ref.watch(authSessionProvider);
  return null;
});
