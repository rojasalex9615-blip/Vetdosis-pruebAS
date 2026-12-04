import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:vetdosis_pro/core/sentry_privacy.dart';

void main() {
  test('Android native SDK auto-init and NDK capture are disabled', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    expect(
      manifest,
      contains(
        'android:name="io.sentry.auto-init" android:value="false"',
      ),
    );
    expect(
      manifest,
      contains(
        'android:name="io.sentry.ndk.enable" android:value="false"',
      ),
    );
  });

  group('Sentry initialization gate', () {
    const dsn = 'https://public-key@sentry.example/123';

    test('requires beta, explicit opt-in, and a valid HTTPS DSN', () {
      expect(
        shouldInitializeSentry(channel: 'beta', enabled: true, dsn: dsn),
        isTrue,
      );
      expect(
        shouldInitializeSentry(channel: 'beta', enabled: false, dsn: dsn),
        isFalse,
      );
      expect(
        shouldInitializeSentry(channel: 'production', enabled: true, dsn: dsn),
        isFalse,
      );
      expect(
        shouldInitializeSentry(channel: 'beta', enabled: true, dsn: ''),
        isFalse,
      );
      expect(
        shouldInitializeSentry(
          channel: 'beta',
          enabled: true,
          dsn: 'http://public-key@sentry.example/123',
        ),
        isFalse,
      );
      expect(
        shouldInitializeSentry(
          channel: 'beta',
          enabled: true,
          dsn: 'https://public-key@sentry.example',
        ),
        isFalse,
      );
    });
  });

  test('sanitizes the complete event to an allowlist', () {
    final event = SentryEvent.fromJson({
      'event_id': '0123456789abcdef0123456789abcdef',
      'message': {'formatted': 'patient=PATIENT-123 owner=OWNER-456'},
      'exception': {
        'values': [
          {
            'type': 'Exception',
            'value': 'Authorization: ******; patient=PATIENT-123',
          },
        ],
      },
      'user': {'id': 'OWNER-456', 'email': 'owner@example.test'},
      'request': {
        'url': 'https://api.example.test/patients/PATIENT-123',
        'method': 'POST',
        'data': 'synthetic clinical record',
        'headers': {'Authorization': '******'},
      },
      'breadcrumbs': [
        {
          'message': 'request body: synthetic clinical record',
          'data': {'patient_id': 'PATIENT-123'},
        },
      ],
      'tags': {'patient_id': 'PATIENT-123'},
      'extra': {
        'owner_email': 'owner@example.test',
        'clinical_record': 'synthetic clinical record',
      },
      'contexts': {
        'patient': {'id': 'PATIENT-123'},
      },
      'throwable': 'synthetic-token',
      'transaction': '/patients/PATIENT-123',
      'server_name': 'owner-workstation',
      'culprit': 'patient detail',
    });

    final sanitized = sanitizeSentryEvent(event).toJson().toString();

    expect(sanitized, contains('Application error'));
    expect(sanitized, contains('Unhandled application error'));
    expect(sanitized, isNot(contains('PATIENT-123')));
    expect(sanitized, isNot(contains('OWNER-456')));
    expect(sanitized, isNot(contains('owner@example.test')));
    expect(sanitized, isNot(contains('synthetic-token')));
    expect(sanitized, isNot(contains('clinical record')));
    expect(sanitized, isNot(contains('Authorization')));
    expect(sanitized, isNot(contains('owner-workstation')));
    expect(sanitized, isNot(contains('/patients/')));
  });

  test('configures privacy-sensitive SDK features off', () async {
    final options = SentryFlutterOptions();

    configureSentryPrivacy(
      options,
      'https://public-key@sentry.example/123',
    );

    expect(options.sendDefaultPii, isFalse);
    expect(options.attachScreenshot, isFalse);
    expect(options.attachViewHierarchy, isFalse);
    expect(options.enableNativeCrashHandling, isFalse);
    expect(options.anrEnabled, isFalse);
    expect(options.enableTombstone, isFalse);
    expect(options.enableWatchdogTerminationTracking, isFalse);
    expect(options.enableAutoSessionTracking, isFalse);
    expect(options.enableUserInteractionBreadcrumbs, isFalse);
    expect(options.enableUserInteractionTracing, isFalse);
    expect(options.enableAutoPerformanceTracing, isFalse);
    expect(options.captureFailedRequests, isFalse);
    expect(options.captureNativeFailedRequests, isFalse);
    expect(options.recordHttpBreadcrumbs, isFalse);
    expect(options.sendClientReports, isFalse);
    expect(options.enableScopeSync, isFalse);
    expect(options.tracesSampleRate, 0);
    expect(options.replay.sessionSampleRate, 0);
    expect(options.replay.onErrorSampleRate, 0);
    expect(
      options.beforeBreadcrumb!(Breadcrumb(message: 'synthetic data'), Hint()),
      isNull,
    );
    final hint = Hint.withAttachment(
      SentryAttachment.fromIntList([1, 2, 3], 'synthetic-private.txt'),
    );
    hint.screenshot = SentryAttachment.fromIntList([4, 5, 6], 'screenshot.png');
    hint.viewHierarchy = SentryAttachment.fromIntList(
      [7, 8, 9],
      'view-hierarchy.json',
    );
    hint.addAll(const {'patient_id': 'PATIENT-123'});
    final sanitized = await options.beforeSend!(SentryEvent(), hint);

    expect(hint.attachments, isEmpty);
    expect(hint.screenshot, isNull);
    expect(hint.viewHierarchy, isNull);
    expect(hint.get('patient_id'), isNull);
    expect(sanitized, isNotNull);
    final filtered = sanitized!;
    expect(filtered.user, isNull);
    expect(filtered.request, isNull);
    expect(filtered.breadcrumbs, isEmpty);
  });
}
