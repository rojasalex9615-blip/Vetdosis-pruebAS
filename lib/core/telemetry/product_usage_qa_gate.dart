import 'package:flutter/foundation.dart';

import '../../modules/core/domain/build_channel.dart';
import 'product_usage_service.dart';

/// This build flag never grants server access. The server must independently
/// allow the authenticated synthetic test account for a short QA window.
UsagePlatform? connectedUsageQaPlatform({
  required bool enabled,
  required String channel,
  required String backend,
  required bool web,
  required Uri browserUri,
  required TargetPlatform nativePlatform,
}) {
  if (!enabled || channel != 'beta' || backend != betaSupabaseUrl) return null;
  if (web) {
    return browserUri.scheme == 'https' &&
            browserUri.host == 'vetdosis-registro-qa.pages.dev' &&
            browserUri.port == 443 && browserUri.userInfo.isEmpty
        ? UsagePlatform.web
        : null;
  }
  return nativePlatform == TargetPlatform.android ? UsagePlatform.android : null;
}
