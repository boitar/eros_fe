import 'package:flutter/foundation.dart';
import 'package:quiver/core.dart';

import 'index.dart';

@immutable
class SimpleTag {

  const SimpleTag({
    this.text,
    this.translat,
    this.color,
    this.backgrondColor,
    this.namespace,
  });

  final String? text;
  final String? translat;
  final String? color;
  final String? backgrondColor;
  final String? namespace;

  factory SimpleTag.fromJson(Map<String,dynamic> json) => SimpleTag(
    text: json['text']?.toString(),
    translat: json['Translat']?.toString(),
    color: json['color']?.toString(),
    backgrondColor: json['backgrondColor']?.toString(),
    namespace: json['namespace']?.toString(),
  );
  
  Map<String, dynamic> toJson() => {
    'text': text,
    'Translat': translat,
    'color': color,
    'backgrondColor': backgrondColor,
    if (namespace != null) 'namespace': namespace,
  };

  SimpleTag clone() => SimpleTag(
    text: text,
    translat: translat,
    color: color,
    backgrondColor: backgrondColor,
    namespace: namespace,
  );


  SimpleTag copyWith({
    Optional<String?>? text,
    Optional<String?>? translat,
    Optional<String?>? color,
    Optional<String?>? backgrondColor,
    Optional<String?>? namespace,
  }) => SimpleTag(
    text: checkOptional(text, () => this.text),
    translat: checkOptional(translat, () => this.translat),
    color: checkOptional(color, () => this.color),
    backgrondColor: checkOptional(backgrondColor, () => this.backgrondColor),
    namespace: checkOptional(namespace, () => this.namespace),
  );

  @override
  bool operator ==(Object other) => identical(this, other)
    || other is SimpleTag && text == other.text && translat == other.translat && color == other.color && backgrondColor == other.backgrondColor && namespace == other.namespace;

  @override
  int get hashCode => text.hashCode ^ translat.hashCode ^ color.hashCode ^ backgrondColor.hashCode ^ namespace.hashCode;
}
