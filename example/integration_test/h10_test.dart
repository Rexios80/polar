import 'dart:io';

import 'package:integration_test/integration_test.dart';
import 'package:polar/polar.dart';

import '../../test/tests.dart';

const identifier = 'D780C525';

void main() async {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  await requestPermissions();
  testSearch(identifier);
  testConnection(identifier);
  testBasicData(identifier);
  testBleSdkFeatures(
    identifier,
    features: PolarSdkFeature.values.toSet().difference({
      PolarSdkFeature.offlineRecording,
      PolarSdkFeature.sdkMode,
      PolarSdkFeature.ledAnimation,
      PolarSdkFeature.activityData,
      PolarSdkFeature.hts,
      PolarSdkFeature.sleepData,
      PolarSdkFeature.temperatureData,
      PolarSdkFeature.watchFacesConfiguration,
      PolarSdkFeature.telemetry,
      if (Platform.isIOS) PolarSdkFeature.offlineExerciseV2,
      if (Platform.isAndroid) PolarSdkFeature.trainingData,
    }),
  );
  testHrService(identifier);
  testStreaming(
    identifier,
    features: {
      PolarDataType.hr,
      PolarDataType.acc,
      PolarDataType.ecg,
    },
  );
  testRecording(identifier);
  testMisc(identifier, supportsLedConfig: false);
  testShutDown(identifier);
}
