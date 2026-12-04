import 'package:flutter/material.dart';

import 'pdf_observation_host.dart';

/// Separate entry. The shelf, catalog, text reader, and scan reader stay on
/// the production `main`.
///
/// ```bash
/// flutter run -t lib/pdf_probe/observation_main.dart
/// flutter run -d ios -t lib/pdf_probe/observation_main.dart
/// ```
///
/// The iOS command uses the existing `ios/` runner. It has not been executed
/// in this Linux environment.
void main() {
  runApp(const PdfObservationApp());
}
