import 'package:flutter/material.dart';

class PunchyColors {
  static const Color pink = Color(0xFFE246AB);
  static const Color pinkLight = Color(0xFFFA78CC);
  static const Color white = Color(0xFFFEFEFE);
  static const Color graySoft = Color(0xFF979797);
  static const Color iconbar = Color(0xFFB4B4B4);
  static const Color grayDark = Color(0xFF2E2E2E);
  static const Color black = Color(0xFF000000);

  // Paleta para tarjetas / bloques de playlists
  static const Color cardSteelBlue = Color(0xFF4C7C94);
  static const Color cardBlue = Color(0xFF3E78B2);
  static const Color cardPurple = Color(0xFF7D5BA6);
  static const Color cardMagenta = Color(0xFF9B2C82);
  static const Color cardAmber = Color(0xFFB86B19);
  static const Color cardCoralRed = Color(0xFFC92A2A);
  static const Color cardTeal = Color(0xFF2B8A78);

  static const List<Color> playlistCardPalette = [
    cardSteelBlue,
    cardBlue,
    cardPurple,
    cardMagenta,
    cardAmber,
    cardCoralRed,
    pink,
    cardTeal,
  ];

  static Color playlistCardColor(String playlistId, int fallbackIndex) {
    final seed = playlistId.isNotEmpty ? playlistId.codeUnits.fold<int>(0, (acc, code) => acc + code) : fallbackIndex;
    return playlistCardPalette[seed.abs() % playlistCardPalette.length];
  }
}
