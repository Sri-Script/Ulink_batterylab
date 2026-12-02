import 'package:flutter/widgets.dart';

/// Observes pushed routes so the scanner releases the camera while another
/// Battery Monitor flow is in front of it.
final RouteObserver<ModalRoute<dynamic>> appRouteObserver =
    RouteObserver<ModalRoute<dynamic>>();
