import '../../modules/core/domain/build_channel.dart';
import 'product_usage_service.dart';

/// Independently opt in to the public beta web build; no native builds,
/// preview hosts, or noncanonical origins. Server consent is still required.
UsagePlatform? connectedUsagePublicPlatform({
  required bool enabled,
  required String channel,
  required String backend,
  required bool web,
  required Uri browserUri,
}) {
  if (!enabled || channel != 'beta' || backend != betaSupabaseUrl || !web) {
    return null;
  }
  return browserUri.scheme == 'https' &&
          browserUri.host == 'vetdosis-pro.pages.dev' &&
          browserUri.port == 443 &&
          browserUri.userInfo.isEmpty
      ? UsagePlatform.web
      : null;
}
