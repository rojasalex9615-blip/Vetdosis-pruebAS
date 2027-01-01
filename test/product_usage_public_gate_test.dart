import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_public_gate.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_service.dart';
import 'package:vetdosis_pro/modules/core/domain/build_channel.dart';

void main() {
  UsagePlatform? platform({
    bool enabled = true,
    String channel = 'beta',
    String backend = betaSupabaseUrl,
    bool web = true,
    String url = 'https://vetdosis-pro.pages.dev/app/',
  }) => connectedUsagePublicPlatform(
    enabled: enabled, channel: channel, backend: backend, web: web,
    browserUri: Uri.parse(url),
  );

  test('public opt-in requires explicit gate and exact beta HTTPS origin', () {
    expect(platform(), UsagePlatform.web);
    expect(platform(enabled: false), isNull);
    expect(platform(channel: 'production'), isNull);
    expect(platform(channel: 'integration'), isNull);
    expect(platform(backend: 'https://example.invalid'), isNull);
    expect(platform(web: false), isNull);
    for (final url in [
      'https://vetdosis-registro-qa.pages.dev/app/',
      'https://preview.vetdosis-pro.pages.dev/app/',
      'https://vetdosis-pro.pages.dev.evil.invalid/app/',
      'http://vetdosis-pro.pages.dev/app/',
      'https://vetdosis-pro.pages.dev:444/app/',
      'https://someone@vetdosis-pro.pages.dev/app/',
      'https://localhost/app/',
    ]) {
      expect(platform(url: url), isNull, reason: url);
    }
  });
}
