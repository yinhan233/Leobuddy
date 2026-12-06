import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Local UI session state only; no remote authentication is implied.
final isLoggedInProvider = StateProvider<bool>((ref) => false);
