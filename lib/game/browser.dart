import 'package:flutter/foundation.dart';

/// Only browsers have a button for this. Tests can turn it on.
bool canFillScreen = false;

bool get fillsScreen => false;

void toggleFillScreen() {}

/// Only some browsers let a page offer this.
final canInstall = ValueNotifier(false);

void install() {}
