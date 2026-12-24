import 'package:web/web.dart' as web;

/// Drop the one-time token before initializing authentication or loading UI.
void clearRegistrationLink() {
  web.window.history.replaceState(null, '', '/app/');
}
