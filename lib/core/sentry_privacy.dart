import 'package:sentry_flutter/sentry_flutter.dart';

bool shouldInitializeSentry({
  required String channel,
  required bool enabled,
  required String dsn,
}) {
  final uri = Uri.tryParse(dsn.trim());
  return channel == 'beta' &&
      enabled &&
      uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isNotEmpty &&
      uri.pathSegments.isNotEmpty &&
      uri.query.isEmpty &&
      uri.fragment.isEmpty;
}

void configureSentryPrivacy(SentryFlutterOptions options, String dsn) {
  options
    ..dsn = dsn
    ..sendDefaultPii = false
    ..reportPackages = false
    ..enableAutoSessionTracking = false
    ..enableNativeCrashHandling = false
    ..anrEnabled = false
    ..enableTombstone = false
    ..enableWatchdogTerminationTracking = false
    ..enableAutoNativeBreadcrumbs = false
    ..enablePrintBreadcrumbs = false
    ..enableUserInteractionBreadcrumbs = false
    ..enableUserInteractionTracing = false
    ..enableAutoPerformanceTracing = false
    ..enableAppHangTracking = false
    ..attachScreenshot = false
    ..attachViewHierarchy = false
    ..reportViewHierarchyIdentifiers = false
    ..enableNativeTraceSync = false
    ..captureFailedRequests = false
    ..captureNativeFailedRequests = false
    ..recordHttpBreadcrumbs = false
    ..sendClientReports = false
    ..enableScopeSync = false
    ..attachStacktrace = false
    ..tracesSampleRate = 0
    ..maxCacheItems = 0
    ..beforeBreadcrumb = (breadcrumb, hint) => null;
  options.beforeSend = (event, hint) {
    hint
      ..attachments.clear()
      ..screenshot = null
      ..viewHierarchy = null
      ..response = null
      ..clear();
    return sanitizeSentryEvent(event);
  };
  options.replay
    ..sessionSampleRate = 0
    ..onErrorSampleRate = 0;
}

SentryEvent sanitizeSentryEvent(SentryEvent event) => SentryEvent(
  eventId: event.eventId,
  timestamp: event.timestamp,
  platform: 'flutter',
  environment: 'beta',
  level: event.level ?? SentryLevel.error,
  message: SentryMessage('Application error'),
  exceptions: event.exceptions
      ?.map(
        (_) => SentryException(
          type: 'ApplicationError',
          value: 'Unhandled application error',
        ),
      )
      .toList(growable: false),
  breadcrumbs: const [],
  contexts: Contexts(),
  tags: const {},
  fingerprint: const ['vetdosis', 'sanitized-error'],
  threads: const [],
);
