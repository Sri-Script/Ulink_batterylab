import 'package:flutter/material.dart';

/// Shared visual tokens for U-Link's presentation layer.
abstract final class AppTokens {
  static const background = Color(0xFF080815);
  static const surface = Color(0xFF14112A);
  static const elevatedSurface = Color(0xFF1D1838);
  static const border = Color(0xFF2E2756);
  static const teal = Color(0xFFD88CE6);
  static const success = Color(0xFF34D399);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFFF7A93);
  static const text = Color(0xFFF3EEFA);
  static const mutedText = Color(0xFFA89FC4);

  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0;
  static const s24 = 24.0;

  static const r12 = 12.0;
  static const r16 = 16.0;
  static const r20 = 20.0;

  static const labelStyle = TextStyle(
    color: mutedText,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );
}