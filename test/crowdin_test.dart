import 'dart:convert';

import 'package:crowdin_sdk/src/common/gen_l10n_types.dart';
import 'package:crowdin_sdk/src/crowdin.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_arb.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('setUpdateInterval', () {
    test(
        'when updatesInterval is greater than 15 minutes, returns updatesInterval',
        () {
      const updatesInterval = Duration(minutes: 30);

      final result = setUpdateInterval(updatesInterval);

      expect(result, equals(updatesInterval));
    });

    test(
        'when updatesInterval is less than 15 minutes, returns a Duration of 15 minutes',
        () {
      const updatesInterval = Duration(minutes: 10);

      final result = setUpdateInterval(updatesInterval);

      expect(result, equals(const Duration(minutes: 15)));
    });

    test('when updatesInterval is exactly 15 minutes, returns updatesInterval',
        () {
      const updatesInterval = Duration(minutes: 15);

      final result = setUpdateInterval(updatesInterval);

      expect(result, equals(updatesInterval));
    });
  });

  group('getText', () {
    setUp(() {
      Crowdin.arb = AppResourceBundle(testArb);
    });
    test('should return null if arb is null', () async {
      Crowdin.arb = null;

      String? result = Crowdin.getText('en', 'example');

      expect(result, isNull);
    });

    test('should return null if wrong key specified', () async {
      String? result = Crowdin.getText('en', 'wrong key');

      expect(result, isNull);
    });

    test('should return value if all arguments specified right', () async {
      String? result = Crowdin.getText('en', 'example');

      expect(result, 'Example');
    });

    test('should return value with a single parameter', () async {
      String? result =
          Crowdin.getText('en', 'hello', {'userName': 'test name'});

      expect(result, 'Hello test name');
    });

    test('should return value with a plurals', () async {
      String? zeroPluralResult =
          Crowdin.getText('en', 'nThings', {'count': 0, 'thing': 'test_thing'});
      String? pluralResult =
          Crowdin.getText('en', 'nThings', {'count': 1, 'thing': 'test_thing'});

      expect(zeroPluralResult, 'no test_things');
      expect(pluralResult, '1 test_things');
    });

    test('should return value with a count format param', () async {
      String? resultValue = Crowdin.getText('en', 'counter', {'value': 10});
      String? resultThousand =
          Crowdin.getText('en', 'counter', {'value': 1000});
      String? resultMillion =
          Crowdin.getText('en', 'counter', {'value': 1000000});
      String? resultBillion =
          Crowdin.getText('en', 'counter', {'value': 1000000000});
      String? resultTrillion =
          Crowdin.getText('en', 'counter', {'value': 1000000000000});

      expect(resultValue, 'Counter: 10');
      expect(resultThousand, 'Counter: 1 thousand');
      expect(resultMillion, 'Counter: 1 million');
      expect(resultBillion, 'Counter: 1 billion');
      expect(resultTrillion, 'Counter: 1 trillion');
    });
  });

  group('loadTranslations uses cached translations', () {
    const cachedDistribution = {'@@locale': 'de', 'example': 'Beispiel'};
    final isConnectionTypeAllowed = Crowdin.isConnectionTypeAllowed;

    tearDown(() {
      Crowdin.isConnectionTypeAllowed = isConnectionTypeAllowed;
      Crowdin.manifest = null;
      Crowdin.arb = null;
    });

    Future<void> initWithCache({
      Map<String, Object> storage = const {},
      bool isConnectionAllowed = true,
    }) async {
      SharedPreferences.setMockInitialValues({
        'crowdin_texts': jsonEncode(cachedDistribution),
        'translation_timestamp': 1,
        ...storage,
      });
      Crowdin.arb = null;
      Crowdin.manifest = null;
      Crowdin.isConnectionTypeAllowed = (_) async => isConnectionAllowed;
      // The test binding answers every HTTP request with 400, so the manifest
      // request in init() fails.
      await Crowdin.init(distributionHash: 'test_hash');
    }

    test('when the connection type is not allowed', () async {
      await initWithCache(isConnectionAllowed: false);

      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.getText('de', 'example'), 'Beispiel');
    });

    test('when requests are paused', () async {
      await initWithCache(storage: {'is_paused_permanently': true});

      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.getText('de', 'example'), 'Beispiel');
    });

    test('when the manifest request failed', () async {
      await initWithCache();

      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.getText('de', 'example'), 'Beispiel');
    });

    test('when the download fails', () async {
      await initWithCache();
      Crowdin.manifest = {
        'languages': ['de']
      };

      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.getText('de', 'example'), 'Beispiel');
    });

    test('when the download returns nothing', () async {
      await initWithCache();
      Crowdin.manifest = {
        'languages': ['de'],
        'content': {
          'de': ['/content/de.json']
        },
      };

      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.getText('de', 'example'), 'Beispiel');
    });

    test('not when the locale is not in the manifest', () async {
      await initWithCache(isConnectionAllowed: false);
      Crowdin.manifest = {
        'languages': ['fr']
      };

      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.getText('de', 'example'), isNull);
    });

    test('not when the cache holds another locale', () async {
      await initWithCache(isConnectionAllowed: false);

      await Crowdin.loadTranslations(const Locale('fr'));

      expect(Crowdin.getText('fr', 'example'), isNull);
    });
  });

  group('loadTranslations gets new releases', () {
    late http.Client apiClient;
    final isConnectionTypeAllowed = Crowdin.isConnectionTypeAllowed;
    final now = Crowdin.now;
    late int release;
    late bool manifestAvailable;
    late String? manifestBody;
    late int manifestRequests;
    late int translationRequests;

    setUp(() {
      release = 1;
      manifestAvailable = true;
      manifestBody = null;
      manifestRequests = 0;
      translationRequests = 0;
      apiClient = Crowdin.api.client;
      SharedPreferences.setMockInitialValues({});
      Crowdin.isConnectionTypeAllowed = (_) async => true;
      // The translation file depends on the timestamp in the URL, like the
      // CDN cache.
      Crowdin.api.client = MockClient((request) async {
        if (request.url.path.endsWith('/manifest.json')) {
          manifestRequests++;
          if (!manifestAvailable) return http.Response('', 503);
          if (manifestBody != null) return http.Response(manifestBody!, 200);
          return http.Response(
              jsonEncode({
                'timestamp': release,
                'content': {
                  'de': ['/content/de.json']
                },
                'languages': ['de'],
                'mapping': [],
              }),
              200);
        }
        translationRequests++;
        final timestamp = request.url.queryParameters['timestamp'];
        return http.Response(
            jsonEncode({'example': 'Release $timestamp'}), 200);
      });
    });

    tearDown(() {
      Crowdin.api.client = apiClient;
      Crowdin.isConnectionTypeAllowed = isConnectionTypeAllowed;
      Crowdin.now = now;
      Crowdin.manifest = null;
      Crowdin.arb = null;
    });

    test('does not request the manifest again right after init', () async {
      await Crowdin.init(distributionHash: 'test_hash');

      await Crowdin.loadTranslations(const Locale('de'));

      expect(manifestRequests, 1);
      expect(Crowdin.getText('de', 'example'), 'Release 1');
    });

    test('without updatesInterval, gets a new release', () async {
      await Crowdin.init(distributionHash: 'test_hash');
      await Crowdin.loadTranslations(const Locale('de'));

      release = 2;
      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.getText('de', 'example'), 'Release 2');
    });

    test('without updatesInterval, does not download the same release again',
        () async {
      await Crowdin.init(distributionHash: 'test_hash');
      await Crowdin.loadTranslations(const Locale('de'));

      await Crowdin.loadTranslations(const Locale('de'));

      expect(translationRequests, 1);
      expect(Crowdin.getText('de', 'example'), 'Release 1');
    });

    test('with updatesInterval, gets a new release after the interval ends',
        () async {
      final start = DateTime.now();
      Crowdin.now = () => start;
      await Crowdin.init(
          distributionHash: 'test_hash',
          updatesInterval: const Duration(minutes: 15));
      await Crowdin.loadTranslations(const Locale('de'));
      release = 2;

      Crowdin.now = () => start.add(const Duration(minutes: 14));
      await Crowdin.loadTranslations(const Locale('de'));
      expect(manifestRequests, 1);
      expect(Crowdin.getText('de', 'example'), 'Release 1');

      Crowdin.now = () => start.add(const Duration(minutes: 16));
      await Crowdin.loadTranslations(const Locale('de'));
      expect(Crowdin.getText('de', 'example'), 'Release 2');
    });

    test('requests the manifest again when init could not get it', () async {
      manifestAvailable = false;
      await Crowdin.init(distributionHash: 'test_hash');

      manifestAvailable = true;
      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.getText('de', 'example'), 'Release 1');
    });

    test('keeps the previous manifest when a new one is not valid', () async {
      await Crowdin.init(distributionHash: 'test_hash');
      await Crowdin.loadTranslations(const Locale('de'));

      manifestBody = '{"message": "Service Unavailable"}';
      await Crowdin.loadTranslations(const Locale('de'));

      expect(Crowdin.manifest?['timestamp'], 1);
      expect(Crowdin.getText('de', 'example'), 'Release 1');
    });
  });
}
