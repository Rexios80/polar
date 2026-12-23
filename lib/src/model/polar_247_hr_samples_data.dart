import 'package:json_annotation/json_annotation.dart';
import 'package:meta/meta.dart';
import 'package:recase/recase.dart';

part 'polar_247_hr_samples_data.g.dart';

/// Automatic sample trigger type for 24/7 HR samples
enum AutomaticSampleTriggerType {
  /// Automatic measurement triggered by user high activity. Contains 1-n samples
  highActivity,

  /// Automatic measurement triggered by user low activity. Contains 1-n samples
  lowActivity,

  /// Automatic measurement triggered by timer. Contains 1 sample
  timed,

  /// Manual measurement (other than exercise) triggered by user. Contains 1-n samples
  manual;

  static const _androidPrefix = 'TRIGGER_TYPE_';

  /// Create an [AutomaticSampleTriggerType] from json
  static AutomaticSampleTriggerType fromJson(dynamic json) {
    var value = json as String;
    if (value.startsWith(_androidPrefix)) {
      value = value.substring(_androidPrefix.length).camelCase;
    }
    return values.byName(value);
  }
}

/// 24/7 heart rate sample group
@JsonSerializable()
@immutable
class Polar247HrSample {
  /// Time of day since midnight when this sample group started
  @JsonKey(fromJson: _durationFromJson, toJson: _durationToJson)
  final Duration startTime;

  /// Heart rate samples in BPM
  final List<int> hrSamples;

  /// Trigger type that caused this sample group to be recorded
  @JsonKey(fromJson: AutomaticSampleTriggerType.fromJson)
  final AutomaticSampleTriggerType triggerType;

  /// Constructor
  const Polar247HrSample({
    required this.startTime,
    required this.hrSamples,
    required this.triggerType,
  });

  /// From json
  factory Polar247HrSample.fromJson(Map<String, dynamic> json) =>
      _$Polar247HrSampleFromJson(json);

  /// To json
  Map<String, dynamic> toJson() => _$Polar247HrSampleToJson(this);
}

/// 24/7 heart rate samples data for a single day
@JsonSerializable()
@immutable
class Polar247HrSamplesData {
  /// Date of the samples
  @JsonKey(fromJson: _dateFromJson, toJson: _dateToJson)
  final DateTime date;

  /// List of heart rate sample groups for this day
  final List<Polar247HrSample> samples;

  /// Constructor
  const Polar247HrSamplesData({required this.date, required this.samples});

  /// From json
  factory Polar247HrSamplesData.fromJson(Map<String, dynamic> json) =>
      _$Polar247HrSamplesDataFromJson(json);

  /// To json
  Map<String, dynamic> toJson() => _$Polar247HrSamplesDataToJson(this);
}

DateTime _dateFromJson(String json) => DateTime.parse(json);

String _dateToJson(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

Duration _durationFromJson(int json) => Duration(milliseconds: json);

int _durationToJson(Duration duration) => duration.inMilliseconds;
