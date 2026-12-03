import 'package:json_annotation/json_annotation.dart';
import 'package:meta/meta.dart';
import 'package:recase/recase.dart';

part 'polar_ble_disconnect_info.g.dart';

/// SDK-defined reason for a device disconnect
enum PolarBleDisconnectReason {
  /// The connection was lost without a classified pairing/security condition
  connectionLost,

  /// A protected ATT operation lacked link encryption
  insufficientEncryption,

  /// Authentication was insufficient (Android only)
  insufficientAuthentication,

  /// The BLE encryption handshake timed out
  encryptionTimeout,

  /// Peer pairing information was removed or can no longer be used
  pairingInformationRemoved,

  /// The peripheral rejected the pairing negotiation
  pairingNegotiationFailed,

  /// Service discovery failed (Android only)
  serviceDiscoveryFailed,

  /// A BluetoothGatt error occurred (Android only)
  gattError,

  /// The remote device actively terminated the link (Android only)
  peerTerminated,

  /// CoreBluetooth rejected a UUID during service/security handling (iOS only)
  uuidNotAllowed,

  /// Expected disconnect following a device-control command
  deviceCommand,

  /// An error did not match a known SDK classification
  unknown;

  /// Create a [PolarBleDisconnectReason] from json
  static PolarBleDisconnectReason fromJson(dynamic json) {
    return switch ((json as String).camelCase) {
      'encryptionTimedOut' => PolarBleDisconnectReason.encryptionTimeout,
      final name => values.byName(name),
    };
  }
}

/// Recommended recovery category for a disconnect
enum PolarBleRecoveryAction {
  /// No pairing-specific action is required
  none,

  /// Wait for the SDK to restore the session and retry idempotent operations after `deviceConnected`
  retryOperation,

  /// Keep the device nearby and wait for reconnection and security establishment
  retryConnection,

  /// Stop retrying, forget pairing on phone/device, pair again, and reconnect
  removePairingAndPairAgain,

  /// Stop the current attempt, put the peripheral into pairing mode, and reconnect
  retryPairing;

  /// Create a [PolarBleRecoveryAction] from json
  static PolarBleRecoveryAction fromJson(dynamic json) =>
      values.byName((json as String).camelCase);
}

/// Device-control command that caused a [PolarBleDisconnectReason.deviceCommand] disconnect
enum PolarBleDeviceCommand {
  /// Restart command
  restart,

  /// Factory reset command
  factoryReset,

  /// Warehouse sleep command
  warehouseSleep,

  /// Hibernate command
  hibernate,

  /// Turn off command
  turnOff;

  /// Create a [PolarBleDeviceCommand] from json
  static PolarBleDeviceCommand fromJson(dynamic json) =>
      values.byName((json as String).camelCase);
}

/// Detailed disconnect information delivered with [PolarDeviceDisconnectedEvent]
@JsonSerializable()
@immutable
class PolarBleDisconnectInfo {
  /// SDK-defined disconnect classification
  @JsonKey(fromJson: PolarBleDisconnectReason.fromJson)
  final PolarBleDisconnectReason reason;

  /// Recommended next recovery category
  @JsonKey(fromJson: PolarBleRecoveryAction.fromJson)
  final PolarBleRecoveryAction recoveryAction;

  /// Android BluetoothGatt status when reported (Android only)
  final int? gattStatus;

  /// The command that caused the disconnect when [reason] is [PolarBleDisconnectReason.deviceCommand]
  @JsonKey(fromJson: _deviceCommandFromJson)
  final PolarBleDeviceCommand? deviceCommand;

  /// Constructor
  const PolarBleDisconnectInfo({
    required this.reason,
    required this.recoveryAction,
    this.gattStatus,
    this.deviceCommand,
  });

  /// From json
  factory PolarBleDisconnectInfo.fromJson(Map<String, dynamic> json) =>
      _$PolarBleDisconnectInfoFromJson(json);

  /// To json
  Map<String, dynamic> toJson() => _$PolarBleDisconnectInfoToJson(this);
}

PolarBleDeviceCommand? _deviceCommandFromJson(dynamic json) =>
    json == null ? null : PolarBleDeviceCommand.fromJson(json);
