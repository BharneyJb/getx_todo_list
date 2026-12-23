/// The single place this app imports Flutter's Material library from.
///
/// Flutter now ships Material as the separate `material_ui` package, but GetX
/// still uses the built-in one, and widgets and themes from the two don't mix.
/// Once GetX moves over, changing this export migrates the whole app.
library;

// ignore: deprecated_member_use
export 'package:flutter/material.dart';
