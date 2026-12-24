import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';

void main() {
  String t(String key, [Map<String, Object> params = const {}]) =>
      '$key $params';

  test('a long wait is told in hours, a short one in seconds', () {
    final limited = ApiException('x', status: 429, code: 'app_throttle');
    final down = ApiException('x', status: 503, code: 'circuit_open');
    expect(
      coachBackoffMessage(limited, 14400, t),
      'coach.dailyLimit {hours: 4}',
    );
    expect(
      coachBackoffMessage(limited, 14401, t),
      'coach.dailyLimit {hours: 5}',
    );
    expect(
      coachBackoffMessage(limited, 3600, t),
      'coach.rateLimited {seconds: 3600}',
    );
    expect(
      coachBackoffMessage(down, 14400, t),
      'coach.serviceUnavailable {seconds: 14400}',
    );
  });
}
