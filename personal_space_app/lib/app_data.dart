import 'package:flutter/foundation.dart';

class AppData {
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  void recordChange() => revision.value++;

  void dispose() => revision.dispose();
}
