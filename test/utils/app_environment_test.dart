import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/utils/app_environment.dart';
import 'package:pkscope_core/pkscope_core.dart';

void main() {
  group('AppEnvironment', () {
    tearDown(() {
      AppEnvironment.resetForTesting();
    });

    test('identifies debug builds as dev even without flavor', () {
      AppEnvironment.debugOverrideIsDebugMode = true;
      AppEnvironment.debugUseFlavorOverride = true;
      AppEnvironment.debugOverrideAppFlavor = null;

      expect(AppEnvironment.isDevBuild, isTrue);
      expect(AppEnvironment.appTitle, 'PKScope Dev');
      expect(AppEnvironment.defaultLocalApiPort, AppIdentity.defaultDevApiPort);
      expect(AppEnvironment.defaultLocalApiPort, 59124);
    });

    test('identifies release builds with dev flavor as dev', () {
      AppEnvironment.debugOverrideIsDebugMode = false;
      AppEnvironment.debugUseFlavorOverride = true;
      AppEnvironment.debugOverrideAppFlavor = 'dev';

      expect(AppEnvironment.isDevBuild, isTrue);
      expect(AppEnvironment.appTitle, 'PKScope Dev');
      expect(AppEnvironment.defaultLocalApiPort, 59124);
    });

    test('identifies release builds with prod flavor as production', () {
      AppEnvironment.debugOverrideIsDebugMode = false;
      AppEnvironment.debugUseFlavorOverride = true;
      AppEnvironment.debugOverrideAppFlavor = 'prod';

      expect(AppEnvironment.isDevBuild, isFalse);
      expect(AppEnvironment.appTitle, 'PKScope');
      expect(AppEnvironment.defaultLocalApiPort, AppIdentity.defaultApiPort);
      expect(AppEnvironment.defaultLocalApiPort, 59123);
    });

    test('identifies release builds without flavor as production', () {
      AppEnvironment.debugOverrideIsDebugMode = false;
      AppEnvironment.debugUseFlavorOverride = true;
      AppEnvironment.debugOverrideAppFlavor = null;

      expect(AppEnvironment.isDevBuild, isFalse);
      expect(AppEnvironment.appTitle, 'PKScope');
      expect(AppEnvironment.defaultLocalApiPort, 59123);
    });

    for (final flavor in ['', 'DEV', 'staging', 'dev ']) {
      test(
        'treats non-exact flavor "$flavor" in release mode as production',
        () {
          AppEnvironment.debugOverrideIsDebugMode = false;
          AppEnvironment.debugUseFlavorOverride = true;
          AppEnvironment.debugOverrideAppFlavor = flavor;

          expect(AppEnvironment.isDevBuild, isFalse);
          expect(AppEnvironment.appTitle, 'PKScope');
          expect(AppEnvironment.defaultLocalApiPort, 59123);
        },
      );
    }
  });
}
