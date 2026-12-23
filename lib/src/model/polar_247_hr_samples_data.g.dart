// GENERATED CODE - DO NOT MODIFY BY HAND

// ignore_for_file: document_ignores, unnecessary_cast, require_trailing_commas, rexios_lints/not_null_assertion

part of 'polar_247_hr_samples_data.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Polar247HrSample _$Polar247HrSampleFromJson(Map<String, dynamic> json) =>
    Polar247HrSample(
      startTime: _durationFromJson((json['startTime'] as num).toInt()),
      hrSamples: (json['hrSamples'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(),
      triggerType: AutomaticSampleTriggerType.fromJson(json['triggerType']),
    );

Map<String, dynamic> _$Polar247HrSampleToJson(Polar247HrSample instance) =>
    <String, dynamic>{
      'startTime': _durationToJson(instance.startTime),
      'hrSamples': instance.hrSamples,
      'triggerType': _$AutomaticSampleTriggerTypeEnumMap[instance.triggerType]!,
    };

const _$AutomaticSampleTriggerTypeEnumMap = {
  AutomaticSampleTriggerType.highActivity: 'highActivity',
  AutomaticSampleTriggerType.lowActivity: 'lowActivity',
  AutomaticSampleTriggerType.timed: 'timed',
  AutomaticSampleTriggerType.manual: 'manual',
};

Polar247HrSamplesData _$Polar247HrSamplesDataFromJson(
  Map<String, dynamic> json,
) => Polar247HrSamplesData(
  date: _dateFromJson(json['date'] as String),
  samples: (json['samples'] as List<dynamic>)
      .map((e) => Polar247HrSample.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$Polar247HrSamplesDataToJson(
  Polar247HrSamplesData instance,
) => <String, dynamic>{
  'date': _dateToJson(instance.date),
  'samples': instance.samples,
};
