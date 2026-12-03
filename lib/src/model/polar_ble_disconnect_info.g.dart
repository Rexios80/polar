// GENERATED CODE - DO NOT MODIFY BY HAND

// ignore_for_file: document_ignores, unnecessary_cast, require_trailing_commas, rexios_lints/not_null_assertion

part of 'polar_ble_disconnect_info.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PolarBleDisconnectInfo _$PolarBleDisconnectInfoFromJson(
  Map<String, dynamic> json,
) => PolarBleDisconnectInfo(
  reason: PolarBleDisconnectReason.fromJson(json['reason']),
  recoveryAction: PolarBleRecoveryAction.fromJson(json['recoveryAction']),
  gattStatus: (json['gattStatus'] as num?)?.toInt(),
  deviceCommand: _deviceCommandFromJson(json['deviceCommand']),
);

Map<String, dynamic> _$PolarBleDisconnectInfoToJson(
  PolarBleDisconnectInfo instance,
) => <String, dynamic>{
  'reason': _$PolarBleDisconnectReasonEnumMap[instance.reason]!,
  'recoveryAction': _$PolarBleRecoveryActionEnumMap[instance.recoveryAction]!,
  'gattStatus': instance.gattStatus,
  'deviceCommand': _$PolarBleDeviceCommandEnumMap[instance.deviceCommand],
};

const _$PolarBleDisconnectReasonEnumMap = {
  PolarBleDisconnectReason.connectionLost: 'connectionLost',
  PolarBleDisconnectReason.insufficientEncryption: 'insufficientEncryption',
  PolarBleDisconnectReason.insufficientAuthentication:
      'insufficientAuthentication',
  PolarBleDisconnectReason.encryptionTimeout: 'encryptionTimeout',
  PolarBleDisconnectReason.pairingInformationRemoved:
      'pairingInformationRemoved',
  PolarBleDisconnectReason.pairingNegotiationFailed: 'pairingNegotiationFailed',
  PolarBleDisconnectReason.serviceDiscoveryFailed: 'serviceDiscoveryFailed',
  PolarBleDisconnectReason.gattError: 'gattError',
  PolarBleDisconnectReason.peerTerminated: 'peerTerminated',
  PolarBleDisconnectReason.uuidNotAllowed: 'uuidNotAllowed',
  PolarBleDisconnectReason.deviceCommand: 'deviceCommand',
  PolarBleDisconnectReason.unknown: 'unknown',
};

const _$PolarBleRecoveryActionEnumMap = {
  PolarBleRecoveryAction.none: 'none',
  PolarBleRecoveryAction.retryOperation: 'retryOperation',
  PolarBleRecoveryAction.retryConnection: 'retryConnection',
  PolarBleRecoveryAction.removePairingAndPairAgain: 'removePairingAndPairAgain',
  PolarBleRecoveryAction.retryPairing: 'retryPairing',
};

const _$PolarBleDeviceCommandEnumMap = {
  PolarBleDeviceCommand.restart: 'restart',
  PolarBleDeviceCommand.factoryReset: 'factoryReset',
  PolarBleDeviceCommand.warehouseSleep: 'warehouseSleep',
  PolarBleDeviceCommand.hibernate: 'hibernate',
  PolarBleDeviceCommand.turnOff: 'turnOff',
};
