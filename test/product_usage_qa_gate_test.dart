import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_qa_gate.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_service.dart';
import 'package:vetdosis_pro/modules/core/domain/build_channel.dart';

void main() {
  UsagePlatform? platform({bool enabled = true, String channel = 'beta',
    String backend = betaSupabaseUrl, bool web = true,
    String uri = 'https://vetdosis-registro-qa.pages.dev/app/',
    TargetPlatform native = TargetPlatform.android}) => connectedUsageQaPlatform(
      enabled: enabled, channel: channel, backend: backend, web: web,
      browserUri: Uri.parse(uri), nativePlatform: native,
    );
  test('explicit QA build, exact origin and backend required', () {
    expect(platform(), UsagePlatform.web);
    expect(platform(web: false), UsagePlatform.android);
    expect(platform(enabled: false), isNull);
    expect(platform(channel: 'production'), isNull);
    expect(platform(backend: 'https://other.supabase.co'), isNull);
    expect(platform(uri: 'https://vetdosis-pro.pages.dev/app/'), isNull);
    expect(platform(uri: 'https://foo.vetdosis-registro-qa.pages.dev/app/'), isNull);
    expect(platform(uri: 'http://vetdosis-registro-qa.pages.dev/app/'), isNull);
    expect(platform(uri: 'https://vetdosis-registro-qa.pages.dev:444/app/'), isNull);
    expect(platform(web: false, native: TargetPlatform.iOS), isNull);
  });
}
