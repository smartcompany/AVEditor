import 'package:aveditor/services/pro_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('platformOfResponse', () {
    test('picks the subscription matching the active product', () {
      final map = {
        'planTier': 'pro',
        'productId': 'com.smartcompany.aveditor.pro.monthly',
        'subscriptions': [
          {
            'platform': 'android',
            'productId': 'com.smartcompany.aveditor.plus.monthly',
          },
          {
            'platform': 'ios',
            'productId': 'com.smartcompany.aveditor.pro.monthly',
          },
        ],
      };
      expect(
        ProService.platformOfResponse(
          map,
          'com.smartcompany.aveditor.pro.monthly',
        ),
        'ios',
      );
    });

    test('falls back to the first subscription', () {
      final map = {
        'subscriptions': [
          {'platform': 'android', 'productId': 'x'},
        ],
      };
      expect(ProService.platformOfResponse(map, 'y'), 'android');
    });

    test('top-level platform wins; unknown values are ignored', () {
      expect(ProService.platformOfResponse({'platform': 'ios'}, null), 'ios');
      expect(
        ProService.platformOfResponse({
          'subscriptions': [
            {'platform': 'web'},
          ],
        }, null),
        isNull,
      );
      expect(ProService.platformOfResponse({}, null), isNull);
    });
  });
}
