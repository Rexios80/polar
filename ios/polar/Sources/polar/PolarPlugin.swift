import CoreBluetooth
import Flutter
import PolarBleSdk
import UIKit

private let encoder = JSONEncoder()
private let decoder = JSONDecoder()

private func jsonEncode(_ value: Encodable) -> String? {
  guard let data = try? encoder.encode(value),
    let data = String(data: data, encoding: .utf8)
  else {
    return nil
  }

  return data
}

private func streamToSink<T, E: Encodable>(
  _ stream: AsyncThrowingStream<T, Error>,
  events: @escaping FlutterEventSink,
  errorCode: String,
  encode: @escaping (T) -> E
) -> Task<Void, Never> {
  Task { @MainActor in
    do {
      for try await data in stream {
        guard !Task.isCancelled else { return }
        guard let encoded = jsonEncode(encode(data)) else { continue }
        events(encoded)
      }
      guard !Task.isCancelled else { return }
      events(FlutterEndOfEventStream)
    } catch is CancellationError {
      return
    } catch {
      guard !Task.isCancelled else { return }
      events(
        FlutterError(
          code: errorCode, message: error.localizedDescription, details: nil))
    }
  }
}

public class PolarPlugin:
  NSObject,
  FlutterPlugin,
  FlutterStreamHandler,
  PolarBleApiObserver,
  PolarBleApiPowerStateObserver,
  PolarBleApiDeviceFeaturesObserver,
  PolarBleApiDeviceInfoObserver
{
  /// Binary messenger for dynamic EventChannel registration
  let messenger: FlutterBinaryMessenger

  /// Method channel
  let methodChannel: FlutterMethodChannel

  /// Event channel
  let eventChannel: FlutterEventChannel

  /// Search channel
  let searchChannel: FlutterEventChannel

  /// Streaming channels
  var streamingChannels = [String: StreamingChannel]()

  var api: PolarBleApi!
  var sinks: [Int: FlutterEventSink] = [:]

  init(
    messenger: FlutterBinaryMessenger,
    methodChannel: FlutterMethodChannel,
    eventChannel: FlutterEventChannel,
    searchChannel: FlutterEventChannel
  ) {
    self.messenger = messenger
    self.methodChannel = methodChannel
    self.eventChannel = eventChannel
    self.searchChannel = searchChannel
  }

  private func initApi() {
    guard api == nil else { return }
    api = PolarBleApiDefaultImpl.polarImplementation(
      DispatchQueue.main, features: Set(PolarBleSdkFeature.allCases))

    api.observer = self
    api.powerStateObserver = self
    api.deviceFeaturesObserver = self
    api.deviceInfoObserver = self
  }

  private func shutDown() {
    for channel in streamingChannels.values {
      channel.dispose()
    }
    streamingChannels.removeAll()
    searchTask?.cancel()
    searchTask = nil
    guard api != nil else { return }
    api.cleanup()
    api.observer = nil
    api.powerStateObserver = nil
    api.deviceFeaturesObserver = nil
    api.deviceInfoObserver = nil
    api = nil
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let methodChannel = FlutterMethodChannel(
      name: "polar/methods", binaryMessenger: registrar.messenger())
    let eventChannel = FlutterEventChannel(
      name: "polar/events", binaryMessenger: registrar.messenger())
    let searchChannel = FlutterEventChannel(
      name: "polar/search", binaryMessenger: registrar.messenger())

    let instance = PolarPlugin(
      messenger: registrar.messenger(),
      methodChannel: methodChannel,
      eventChannel: eventChannel,
      searchChannel: searchChannel)

    registrar.addMethodCallDelegate(instance, channel: methodChannel)
    eventChannel.setStreamHandler(instance)
    searchChannel.setStreamHandler(instance.searchHandler)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    initApi()

    do {
      switch call.method {
      case "shutDown":
        shutDown()
        result(nil)
      case "connectToDevice":
        try api.connectToDevice(call.arguments as! String)
        result(nil)
      case "disconnectFromDevice":
        try api.disconnectFromDevice(call.arguments as! String)
        result(nil)
      case "getAvailableOnlineStreamDataTypes":
        getAvailableOnlineStreamDataTypes(call, result)
      case "getAvailableHrServiceDataTypes":
        getAvailableHrServiceDataTypes(call, result)
      case "requestStreamSettings":
        try requestStreamSettings(call, result)
      case "createStreamingChannel":
        createStreamingChannel(call, result)
      case "startRecording":
        startRecording(call, result)
      case "stopRecording":
        stopRecording(call, result)
      case "requestRecordingStatus":
        requestRecordingStatus(call, result)
      case "listExercises":
        listExercises(call, result)
      case "fetchExercise":
        fetchExercise(call, result)
      case "removeExercise":
        removeExercise(call, result)
      case "setLedConfig":
        setLedConfig(call, result)
      case "doFactoryReset":
        doFactoryReset(call, result)
      case "enableSdkMode":
        enableSdkMode(call, result)
      case "disableSdkMode":
        disableSdkMode(call, result)
      case "isSdkModeEnabled":
        isSdkModeEnabled(call, result)
      case "doFirstTimeUse":
        doFirstTimeUse(call, result)
      case "isFtuDone":
        isFtuDone(call, result)
      case "get247HrSamples":
        get247HrSamples(call, result)
      default: result(FlutterMethodNotImplemented)
      }
    } catch {
      result(
        FlutterError(
          code: "Error in Polar plugin", message: error.localizedDescription, details: nil))
    }
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    initApi()
    self.sinks[arguments as! Int] = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    guard let id = arguments as? Int else { return nil }
    self.sinks.removeValue(forKey: id)
    return nil
  }

  var searchTask: Task<Void, Never>?
  lazy var searchHandler = StreamHandler(
    onListen: { _, events in
      self.initApi()

      self.searchTask?.cancel()
      self.searchTask = streamToSink(
        self.api.searchForDevice(),
        events: events,
        errorCode: "Error in searchForDevice",
        encode: PolarDeviceInfoCodable.init
      )
      return nil
    },
    onCancel: { _ in
      self.searchTask?.cancel()
      self.searchTask = nil
      return nil
    })

  private func createStreamingChannel(_ call: FlutterMethodCall, _ result: @escaping FlutterResult)
  {
    let arguments = call.arguments as! [Any]
    let name = arguments[0] as! String
    let identifier = arguments[1] as! String
    let feature = PolarDeviceDataType.allCases[arguments[2] as! Int]

    if streamingChannels[name] == nil {
      streamingChannels[name] = StreamingChannel(messenger, name, api, identifier, feature)
    }

    result(nil)
  }

  private func runAsync(
    _ result: @escaping FlutterResult,
    errorCode: String,
    _ operation: @escaping () async throws -> Void
  ) {
    Task { @MainActor in
      do {
        try await operation()
        result(nil)
      } catch {
        result(
          FlutterError(code: errorCode, message: error.localizedDescription, details: nil))
      }
    }
  }

  private func runAsyncValue(
    _ result: @escaping FlutterResult,
    errorCode: String,
    _ operation: @escaping () async throws -> Any?
  ) {
    Task { @MainActor in
      do {
        if let value = try await operation() {
          result(value)
        }
      } catch {
        result(
          FlutterError(code: errorCode, message: error.localizedDescription, details: nil))
      }
    }
  }

  func getAvailableOnlineStreamDataTypes(
    _ call: FlutterMethodCall, _ result: @escaping FlutterResult
  ) {
    let identifier = call.arguments as! String

    runAsyncValue(result, errorCode: "Unable to get available online stream data types") {
      let data = try await self.api.getAvailableOnlineStreamDataTypes(identifier)
      guard let data = jsonEncode(data.map { PolarDeviceDataType.allCases.firstIndex(of: $0)! })
      else {
        return FlutterError(
          code: "Unable to get available online stream data types", message: nil, details: nil)
      }
      return data
    }
  }

  func getAvailableHrServiceDataTypes(
    _ call: FlutterMethodCall, _ result: @escaping FlutterResult
  ) {
    let identifier = call.arguments as! String

    runAsyncValue(result, errorCode: "Unable to get available HR service data types") {
      let data = try await self.api.getAvailableHRServiceDataTypes(identifier: identifier)
      guard let data = jsonEncode(data.map { PolarDeviceDataType.allCases.firstIndex(of: $0)! })
      else {
        return FlutterError(
          code: "Unable to get available HR service data types", message: nil, details: nil)
      }
      return data
    }
  }

  func requestStreamSettings(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) throws {
    let arguments = call.arguments as! [Any]
    let identifier = arguments[0] as! String
    let feature = PolarDeviceDataType.allCases[arguments[1] as! Int]

    runAsyncValue(result, errorCode: "Unable to request stream settings") {
      jsonEncode(
        PolarSensorSettingCodable(
          try await self.api.requestStreamSettings(identifier, feature: feature)))
    }
  }

  func startRecording(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as! [Any]
    let identifier = arguments[0] as! String
    let exerciseId = arguments[1] as! String
    let interval = RecordingInterval(rawValue: arguments[2] as! Int)!
    let sampleType = SampleType(rawValue: arguments[3] as! Int)!

    runAsync(result, errorCode: "Error starting recording") {
      try await self.api.startRecording(
        identifier, exerciseId: exerciseId, interval: interval, sampleType: sampleType)
    }
  }

  func stopRecording(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let identifier = call.arguments as! String

    runAsync(result, errorCode: "Error stopping recording") {
      try await self.api.stopRecording(identifier)
    }
  }

  func requestRecordingStatus(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let identifier = call.arguments as! String

    runAsyncValue(result, errorCode: "Error requesting recording status") {
      let data = try await self.api.requestRecordingStatus(identifier)
      return [data.ongoing, data.entryId]
    }
  }

  func listExercises(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let identifier = call.arguments as! String

    runAsyncValue(result, errorCode: "Error listing exercises") {
      var exercises = [String]()
      for try await data in self.api.listExercises(identifier) {
        guard let data = jsonEncode(PolarExerciseEntryCodable(data)) else { continue }
        exercises.append(data)
      }
      return exercises
    }
  }

  func fetchExercise(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as! [Any]
    let identifier = arguments[0] as! String
    let entry = try! decoder.decode(
      PolarExerciseEntryCodable.self,
      from: (arguments[1] as! String)
        .data(using: .utf8)!
    ).data

    runAsyncValue(result, errorCode: "Error fetching exercise") {
      jsonEncode(
        PolarExerciseDataCodable(try await self.api.fetchExercise(identifier, entry: entry)))
    }
  }

  func removeExercise(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as! [Any]
    let identifier = arguments[0] as! String
    let entry = try! decoder.decode(
      PolarExerciseEntryCodable.self,
      from: (arguments[1] as! String)
        .data(using: .utf8)!
    ).data

    runAsync(result, errorCode: "Error removing exercise") {
      try await self.api.removeExercise(identifier, entry: entry)
    }
  }

  func setLedConfig(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as! [Any]
    let identifier = arguments[0] as! String
    let config = try! decoder.decode(
      LedConfigCodable.self,
      from: (arguments[1] as! String)
        .data(using: .utf8)!
    ).data
    runAsync(result, errorCode: "Error setting led config") {
      try await self.api.setLedConfig(identifier, ledConfig: config)
    }
  }

  func doFactoryReset(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let identifier = call.arguments as! String
    runAsync(result, errorCode: "Error doing factory reset") {
      try await self.api.doFactoryReset(identifier)
    }
  }

  func enableSdkMode(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let identifier = call.arguments as! String
    runAsync(result, errorCode: "Error enabling SDK mode") {
      try await self.api.enableSDKMode(identifier)
    }
  }

  func disableSdkMode(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let identifier = call.arguments as! String
    runAsync(result, errorCode: "Error disabling SDK mode") {
      try await self.api.disableSDKMode(identifier)
    }
  }

  func isSdkModeEnabled(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let identifier = call.arguments as! String
    runAsyncValue(result, errorCode: "Error checking SDK mode status") {
      try await self.api.isSDKModeEnabled(identifier)
    }
  }

  func doFirstTimeUse(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as! [Any]
    let identifier = arguments[0] as! String
    let config = try! decoder.decode(
      PolarFirstTimeUseConfigCodable.self,
      from: (arguments[1] as! String).data(using: .utf8)!
    ).data

    runAsync(result, errorCode: "Error doing first time use") {
      try await self.api.doFirstTimeUse(identifier, ftuConfig: config)
    }
  }

  func isFtuDone(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let identifier = call.arguments as! String

    runAsyncValue(result, errorCode: "Error checking FTU status") {
      try await self.api.isFtuDone(identifier)
    }
  }

  func get247HrSamples(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as! [Any]
    let identifier = arguments[0] as! String
    let fromDate = Date(milliseconds: arguments[1] as! Int64)
    let toDate = Date(milliseconds: arguments[2] as! Int64)

    runAsyncValue(result, errorCode: "Error getting 24/7 HR samples") {
      jsonEncode(
        try await self.api.get247HrSamples(
          identifier: identifier, fromDate: fromDate, toDate: toDate
        ).map(Polar247HrSamplesDataCodable.init))
    }
  }

  private func success(_ event: String, data: Any? = nil) {
    DispatchQueue.main.async {
      for sink in self.sinks {
        sink.value(["event": event, "data": data])
      }
    }
  }

  public func deviceConnecting(_ polarDeviceInfo: PolarDeviceInfo) {
    guard let data = jsonEncode(PolarDeviceInfoCodable(polarDeviceInfo))
    else {
      return
    }
    success("deviceConnecting", data: data)
  }

  public func deviceConnected(_ polarDeviceInfo: PolarDeviceInfo) {
    guard let data = jsonEncode(PolarDeviceInfoCodable(polarDeviceInfo))
    else {
      return
    }
    success("deviceConnected", data: data)
  }

  public func deviceDisconnected(_ polarDeviceInfo: PolarDeviceInfo, info: PolarBleDisconnectInfo) {
    guard let data = jsonEncode(PolarDeviceInfoCodable(polarDeviceInfo)),
      let disconnectInfo = jsonEncode(PolarBleDisconnectInfoCodable(info))
    else {
      return
    }
    success("deviceDisconnected", data: [data, disconnectInfo])
  }

  public func batteryLevelReceived(_ identifier: String, batteryLevel: UInt) {
    success("batteryLevelReceived", data: [identifier, batteryLevel])
  }

  public func batteryChargingStatusReceived(
    _ identifier: String, chargingStatus: BleBasClient.ChargeState
  ) {
    success(
      "batteryChargingStatusReceived", data: [identifier, String(describing: chargingStatus)])
  }

  public func blePowerOn() {
    success("blePowerStateChanged", data: true)
  }

  public func blePowerOff() {
    success("blePowerStateChanged", data: false)
  }

  public func bleSdkFeatureReady(_ identifier: String, feature: PolarBleSdkFeature) {
    success(
      "sdkFeatureReady",
      data: [identifier, String(describing: feature)])
  }

  public func bleSdkFeaturesReadiness(
    _ identifier: String, ready: [PolarBleSdkFeature], unavailable: [PolarBleSdkFeature]
  ) {
    success(
      "sdkFeaturesReadiness",
      data: [
        identifier,
        ready.map { String(describing: $0) },
        unavailable.map { String(describing: $0) },
      ])
  }

  public func disInformationReceived(_ identifier: String, uuid: CBUUID, value: String) {
    success(
      "disInformationReceived", data: [identifier, uuid.uuidString, value])
  }

  public func disInformationReceivedWithKeysAsStrings(
    _ identifier: String, key: String, value: String
  ) {
    success("disInformationReceived", data: [identifier, key, value])
  }
}

class StreamHandler: NSObject, FlutterStreamHandler {
  let onListen: (Any?, @escaping FlutterEventSink) -> FlutterError?
  let onCancel: (Any?) -> FlutterError?

  init(
    onListen: @escaping (Any?, @escaping FlutterEventSink) -> FlutterError?,
    onCancel: @escaping (Any?) -> FlutterError?
  ) {
    self.onListen = onListen
    self.onCancel = onCancel
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    return onListen(arguments, events)
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    return onCancel(arguments)
  }
}

class StreamingChannel: NSObject, FlutterStreamHandler {
  let api: PolarBleApi
  let identifier: String
  let feature: PolarDeviceDataType
  let channel: FlutterEventChannel

  var streamTask: Task<Void, Never>?

  init(
    _ messenger: FlutterBinaryMessenger, _ name: String, _ api: PolarBleApi, _ identifier: String,
    _ feature: PolarDeviceDataType
  ) {
    self.api = api
    self.identifier = identifier
    self.feature = feature
    self.channel = FlutterEventChannel(name: name, binaryMessenger: messenger)

    super.init()

    channel.setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    // Will be null for some features
    let settings = try? decoder.decode(
      PolarSensorSettingCodable.self,
      from: (arguments as! String)
        .data(using: .utf8)!
    ).data

    streamTask?.cancel()

    func start<T>(_ stream: AsyncThrowingStream<T, Error>) {
      streamTask = streamToSink(
        stream,
        events: events,
        errorCode: "Error while streaming",
        encode: PolarDataCodable.init
      )
    }

    switch feature {
    case .ecg:
      start(api.startEcgStreaming(identifier, settings: settings!))
    case .acc:
      start(api.startAccStreaming(identifier, settings: settings!))
    case .ppg:
      start(api.startPpgStreaming(identifier, settings: settings!))
    case .ppi:
      start(api.startPpiStreaming(identifier))
    case .gyro:
      start(api.startGyroStreaming(identifier, settings: settings!))
    case .magnetometer:
      start(api.startMagnetometerStreaming(identifier, settings: settings!))
    case .hr:
      start(api.startHrStreaming(identifier))
    case .temperature:
      start(api.startTemperatureStreaming(identifier, settings: settings!))
    case .pressure:
      start(api.startPressureStreaming(identifier, settings: settings!))
    case .skinTemperature:
      start(api.startSkinTemperatureStreaming(identifier, settings: settings!))
    }

    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    streamTask?.cancel()
    streamTask = nil
    return nil
  }

  func dispose() {
    streamTask?.cancel()
    channel.setStreamHandler(nil)
  }
}
