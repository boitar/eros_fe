import 'package:flutter/foundation.dart';
import 'package:quiver/core.dart';

import 'index.dart';

@immutable
class EhHome {

  const EhHome({
    this.currentLimit,
    this.totLimit,
    this.resetCost,
    this.highResolutionLimited,
    this.unlockCost,
    this.ipBasedLimits,
    this.hdRestricted,
    this.moderationPower,
  });

  final int? currentLimit;
  final int? totLimit;
  final int? resetCost;
  final bool? highResolutionLimited;
  final int? unlockCost;
  final bool? ipBasedLimits;
  final bool? hdRestricted;
  final int? moderationPower;

  factory EhHome.fromJson(Map<String,dynamic> json) => EhHome(
    currentLimit: json['currentLimit'] != null ? int.tryParse('${json['currentLimit']}') ?? 0 : null,
    totLimit: json['totLimit'] != null ? int.tryParse('${json['totLimit']}') ?? 0 : null,
    resetCost: json['resetCost'] != null ? int.tryParse('${json['resetCost']}') ?? 0 : null,
    highResolutionLimited: json['high-resolutionLimited'] != null ? bool.tryParse('${json['high-resolutionLimited']}', caseSensitive: false) ?? false : null,
    unlockCost: json['unlockCost'] != null ? int.tryParse('${json['unlockCost']}') ?? 0 : null,
    ipBasedLimits: json['ipBasedLimits'] != null ? bool.tryParse('${json['ipBasedLimits']}', caseSensitive: false) : null,
    hdRestricted: json['hdRestricted'] != null ? bool.tryParse('${json['hdRestricted']}', caseSensitive: false) : null,
    moderationPower: json['moderationPower'] != null ? int.tryParse('${json['moderationPower']}') : null,
  );

  double get ratio {
    final total = totLimit ?? 0;
    if (total <= 0) {
      return 0.0;
    }
    return ((currentLimit ?? 0) / total).clamp(0.0, 1.0);
  }

  int get remaining {
    final total = totLimit ?? 0;
    if (total <= 0) {
      return 0;
    }
    return (total - (currentLimit ?? 0)).clamp(0, total);
  }

  bool get isExhausted =>
      (totLimit ?? 0) > 0 && (currentLimit ?? 0) >= totLimit!;

  bool get isNear => !isExhausted && (totLimit ?? 0) > 0 && ratio >= 0.8;

  bool get isIpBased => ipBasedLimits == true;

  bool get isHdLocked => isIpBased && (hdRestricted == true);

  bool get isIpUnrestricted => isIpBased && !isHdLocked;

  bool get hasQuotaData =>
      isIpBased ||
      ((totLimit ?? 0) > 0 && currentLimit != null && currentLimit! >= 0);

  Map<String, dynamic> toJson() => {
    'currentLimit': currentLimit,
    'totLimit': totLimit,
    'resetCost': resetCost,
    'high-resolutionLimited': highResolutionLimited,
    'unlockCost': unlockCost,
    'ipBasedLimits': ipBasedLimits,
    'hdRestricted': hdRestricted,
    'moderationPower': moderationPower,
  };

  EhHome clone() => EhHome(
    currentLimit: currentLimit,
    totLimit: totLimit,
    resetCost: resetCost,
    highResolutionLimited: highResolutionLimited,
    unlockCost: unlockCost,
    ipBasedLimits: ipBasedLimits,
    hdRestricted: hdRestricted,
    moderationPower: moderationPower,
  );


  EhHome copyWith({
    Optional<int?>? currentLimit,
    Optional<int?>? totLimit,
    Optional<int?>? resetCost,
    Optional<bool?>? highResolutionLimited,
    Optional<int?>? unlockCost,
    Optional<bool?>? ipBasedLimits,
    Optional<bool?>? hdRestricted,
    Optional<int?>? moderationPower,
  }) => EhHome(
    currentLimit: checkOptional(currentLimit, () => this.currentLimit),
    totLimit: checkOptional(totLimit, () => this.totLimit),
    resetCost: checkOptional(resetCost, () => this.resetCost),
    highResolutionLimited: checkOptional(highResolutionLimited, () => this.highResolutionLimited),
    unlockCost: checkOptional(unlockCost, () => this.unlockCost),
    ipBasedLimits: checkOptional(ipBasedLimits, () => this.ipBasedLimits),
    hdRestricted: checkOptional(hdRestricted, () => this.hdRestricted),
    moderationPower: checkOptional(moderationPower, () => this.moderationPower),
  );

  @override
  bool operator ==(Object other) => identical(this, other)
    || other is EhHome &&
      currentLimit == other.currentLimit &&
      totLimit == other.totLimit &&
      resetCost == other.resetCost &&
      highResolutionLimited == other.highResolutionLimited &&
      unlockCost == other.unlockCost &&
      ipBasedLimits == other.ipBasedLimits &&
      hdRestricted == other.hdRestricted &&
      moderationPower == other.moderationPower;

  @override
  int get hashCode =>
      currentLimit.hashCode ^
      totLimit.hashCode ^
      resetCost.hashCode ^
      highResolutionLimited.hashCode ^
      unlockCost.hashCode ^
      ipBasedLimits.hashCode ^
      hdRestricted.hashCode ^
      moderationPower.hashCode;
}
